//! Live `iroh` QUIC client speaking `caskade/sync/1` for pairing and
//! `Purpose::Control` remote sessions.

#![forbid(unsafe_code)]

use std::net::{Ipv4Addr, SocketAddrV4};
use std::time::{Duration, SystemTime};

use iroh::endpoint::{Connection, PortmapperConfig, RecvStream, SendStream, presets};
use iroh::{Endpoint, EndpointAddr, RelayMode, SecretKey};
use serde::de::DeserializeOwned;
use serde::{Deserialize, Serialize};
use thiserror::Error;

use crate::protocol::{
    ALPN, CompanionCommand, CompanionEvent, DeviceInfo, MAX_EVENT_BYTES, MAX_OPENING_BYTES, Purpose,
};
use crate::ticket::{Grant, PairingLink};

const OPENING_TIMEOUT: Duration = Duration::from_secs(15);
const COMMAND_TIMEOUT: Duration = Duration::from_secs(30);
const MAX_PAIR_MESSAGE_BYTES: usize = 1024;

#[derive(Debug, Error)]
pub enum ClientError {
    #[error("that link does not look like a Caskade pairing link")]
    InvalidLink,
    #[error("that pairing link has expired")]
    LinkExpired,
    #[error("the Caskade instance refused the connection")]
    Refused,
    #[error("the connection timed out")]
    TimedOut,
    #[error("the peer sent an unexpected message")]
    Malformed,
    #[error("connection interrupted: {0}")]
    Transport(String),
}

#[derive(Debug, Serialize, Deserialize)]
struct Offer {
    purpose: Purpose,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    grant: Option<Grant>,
}

#[derive(Debug, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
enum Answer {
    Accepted,
    Refused,
}

#[derive(Debug, Serialize, Deserialize)]
struct AnswerLine {
    answer: Answer,
}

#[derive(Debug, Serialize, Deserialize)]
#[serde(tag = "type", rename_all = "camelCase")]
enum PairMessage {
    Hello { device: DeviceInfo, grant: Grant },
    Welcome { device: DeviceInfo, grant: Grant },
    Cancel,
}

/// Completed link-pairing result stored by the mobile keystore/database.
#[derive(Debug, Clone)]
pub struct PairedPeer {
    pub endpoint_id: String,
    pub info: DeviceInfo,
    pub addr: EndpointAddr,
    pub grant_in: Grant,
    pub grant_out: Grant,
}

/// Companion `iroh` endpoint managing pairing and live control sessions.
pub struct CompanionClient {
    endpoint: Endpoint,
    me: DeviceInfo,
}

impl CompanionClient {
    /// Starts a network-capable `iroh` endpoint using `secret_key` (persisted
    /// in iOS Keychain / Android Keystore).
    pub async fn bind(secret_key: SecretKey, me: DeviceInfo) -> Result<Self, ClientError> {
        let endpoint = Endpoint::builder(iroh::endpoint::presets::N0)
            .secret_key(secret_key)
            .alpns(vec![ALPN.to_vec()])
            .bind()
            .await
            .map_err(|error| ClientError::Transport(error.to_string()))?;
        Ok(Self { endpoint, me })
    }

    /// Starts a loopback-only `iroh` endpoint with no relays, DNS lookup, or
    /// router port mapping, for offline integration tests.
    pub async fn bind_loopback(secret_key: SecretKey, me: DeviceInfo) -> Result<Self, ClientError> {
        let endpoint = Endpoint::builder(presets::Minimal)
            .relay_mode(RelayMode::Disabled)
            .clear_address_lookup()
            .portmapper_config(PortmapperConfig::Disabled)
            .clear_ip_transports()
            .secret_key(secret_key)
            .alpns(vec![ALPN.to_vec()])
            .bind_addr(SocketAddrV4::new(Ipv4Addr::LOCALHOST, 0))
            .map_err(|error| ClientError::Transport(error.to_string()))?
            .bind()
            .await
            .map_err(|error| ClientError::Transport(error.to_string()))?;
        Ok(Self { endpoint, me })
    }

    pub fn endpoint_id(&self) -> String {
        self.endpoint.id().to_string()
    }

    pub fn addr(&self) -> EndpointAddr {
        self.endpoint.addr()
    }

    /// Pairs with a desktop Caskade instance using a `caskade://pair?t=…` link.
    pub async fn pair_with_link(&self, raw_link: &str) -> Result<PairedPeer, ClientError> {
        let link = PairingLink::parse(raw_link).map_err(|_| ClientError::InvalidLink)?;
        if link.expired(SystemTime::now()) {
            return Err(ClientError::LinkExpired);
        }
        let grant_in = Grant::generate();
        let (conn, mut send, mut recv) = self
            .open_purpose(link.addr.clone(), Purpose::Pair, Some(link.grant))
            .await?;

        write_line(
            &mut send,
            &PairMessage::Hello {
                device: self.me.clone(),
                grant: grant_in,
            },
        )
        .await?;

        let response: PairMessage = tokio::time::timeout(
            OPENING_TIMEOUT,
            read_line(&mut recv, MAX_PAIR_MESSAGE_BYTES),
        )
        .await
        .map_err(|_| ClientError::TimedOut)??;

        let _ = send.finish();
        conn.close(0u32.into(), b"done");

        match response {
            PairMessage::Welcome { device, grant } => Ok(PairedPeer {
                endpoint_id: link.addr.id.to_string(),
                info: device,
                addr: link.addr,
                grant_in,
                grant_out: grant,
            }),
            PairMessage::Cancel => Err(ClientError::Refused),
            PairMessage::Hello { .. } => Err(ClientError::Malformed),
        }
    }

    /// Opens a live bidirectional `Purpose::Control` session to a paired
    /// Caskade instance presenting `grant_out`.
    pub async fn open_control(
        &self,
        addr: EndpointAddr,
        grant_out: Grant,
    ) -> Result<ControlSession, ClientError> {
        let (conn, send, recv) = self
            .open_purpose(addr, Purpose::Control, Some(grant_out))
            .await?;
        Ok(ControlSession { conn, send, recv })
    }

    async fn open_purpose(
        &self,
        addr: EndpointAddr,
        purpose: Purpose,
        grant: Option<Grant>,
    ) -> Result<(Connection, SendStream, RecvStream), ClientError> {
        let conn = tokio::time::timeout(OPENING_TIMEOUT, self.endpoint.connect(addr, ALPN))
            .await
            .map_err(|_| ClientError::TimedOut)?
            .map_err(|error| ClientError::Transport(error.to_string()))?;

        let (mut send, mut recv) = conn
            .open_bi()
            .await
            .map_err(|error| ClientError::Transport(error.to_string()))?;

        write_line(&mut send, &Offer { purpose, grant }).await?;
        let answer: AnswerLine =
            tokio::time::timeout(OPENING_TIMEOUT, read_line(&mut recv, MAX_OPENING_BYTES))
                .await
                .map_err(|_| ClientError::TimedOut)??;

        match answer.answer {
            Answer::Accepted => Ok((conn, send, recv)),
            Answer::Refused => {
                conn.close(0u32.into(), b"refused");
                Err(ClientError::Refused)
            }
        }
    }

    pub async fn shutdown(self) {
        self.endpoint.close().await;
    }
}

/// Active bidirectional `Purpose::Control` session with a connected desktop
/// Caskade instance.
pub struct ControlSession {
    conn: Connection,
    send: SendStream,
    recv: RecvStream,
}

impl ControlSession {
    /// Sends a command to the connected Caskade instance.
    pub async fn send_command(&mut self, command: &CompanionCommand) -> Result<(), ClientError> {
        write_line(&mut self.send, command).await
    }

    /// Reads the next event or command reply from the connected instance.
    pub async fn next_event(&mut self) -> Result<CompanionEvent, ClientError> {
        tokio::time::timeout(COMMAND_TIMEOUT, read_line(&mut self.recv, MAX_EVENT_BYTES))
            .await
            .map_err(|_| ClientError::TimedOut)?
    }

    /// Sends `command` and waits for the immediate reply event.
    pub async fn request(
        &mut self,
        command: &CompanionCommand,
    ) -> Result<CompanionEvent, ClientError> {
        self.send_command(command).await?;
        self.next_event().await
    }

    pub fn close(mut self) {
        let _ = self.send.finish();
        self.conn.close(0u32.into(), b"bye");
    }
}

async fn write_line<T: Serialize>(send: &mut SendStream, value: &T) -> Result<(), ClientError> {
    let mut bytes =
        serde_json::to_vec(value).map_err(|error| ClientError::Transport(error.to_string()))?;
    bytes.push(b'\n');
    send.write_all(&bytes)
        .await
        .map_err(|error| ClientError::Transport(error.to_string()))
}

async fn read_line<T: DeserializeOwned>(
    recv: &mut RecvStream,
    limit: usize,
) -> Result<T, ClientError> {
    let mut buf = Vec::new();
    let mut byte = [0u8; 1];
    loop {
        match recv.read(&mut byte).await {
            Ok(Some(0)) => continue,
            Ok(Some(_)) => {
                if byte[0] == b'\n' {
                    break;
                }
                if buf.len() >= limit {
                    return Err(ClientError::Malformed);
                }
                buf.push(byte[0]);
            }
            Ok(None) => return Err(ClientError::Transport("stream closed".into())),
            Err(error) => return Err(ClientError::Transport(error.to_string())),
        }
    }
    serde_json::from_slice(&buf).map_err(|_| ClientError::Malformed)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::protocol::{DeviceKind, DeviceOs, InstanceState};

    async fn spawn_mock_host(
        expected_grant: Grant,
        admit: bool,
    ) -> (EndpointAddr, tokio::task::JoinHandle<()>) {
        let host = Endpoint::builder(presets::Minimal)
            .relay_mode(RelayMode::Disabled)
            .clear_address_lookup()
            .portmapper_config(PortmapperConfig::Disabled)
            .clear_ip_transports()
            .alpns(vec![ALPN.to_vec()])
            .bind_addr(SocketAddrV4::new(Ipv4Addr::LOCALHOST, 0))
            .unwrap()
            .bind()
            .await
            .unwrap();
        let addr = host.addr();
        let task = tokio::spawn(async move {
            let Some(incoming) = host.accept().await else {
                return;
            };
            let conn = incoming.await.unwrap();
            let (mut send, mut recv) = conn.accept_bi().await.unwrap();
            let offer: Offer = read_line(&mut recv, MAX_OPENING_BYTES).await.unwrap();
            let ok =
                admit && offer.purpose == Purpose::Control && offer.grant == Some(expected_grant);
            if !ok {
                write_line(
                    &mut send,
                    &AnswerLine {
                        answer: Answer::Refused,
                    },
                )
                .await
                .unwrap();
                let _ = send.finish();
                tokio::time::sleep(Duration::from_millis(50)).await;
                host.close().await;
                return;
            }
            write_line(
                &mut send,
                &AnswerLine {
                    answer: Answer::Accepted,
                },
            )
            .await
            .unwrap();
            // Send initial state snapshot, then answer one command.
            write_line(
                &mut send,
                &CompanionEvent::State(InstanceState {
                    device_name: "Living room TV".into(),
                    active_account: Some("Alex".into()),
                    console_mode: true,
                    running_game_id: Some("hades-ii".into()),
                    running_game_title: Some("Hades II".into()),
                    running_session_id: Some("sess-1".into()),
                }),
            )
            .await
            .unwrap();
            let cmd: CompanionCommand = read_line(&mut recv, 4096).await.unwrap();
            assert_eq!(
                cmd,
                CompanionCommand::PadAction {
                    action: "guide".into()
                }
            );
            write_line(
                &mut send,
                &CompanionEvent::CommandResult {
                    ok: true,
                    message: None,
                },
            )
            .await
            .unwrap();
            let _ = send.finish();
            tokio::time::sleep(Duration::from_millis(50)).await;
            host.close().await;
        });
        (addr, task)
    }

    #[tokio::test]
    async fn control_session_connects_and_exchanges_frames_over_loopback() {
        let grant = Grant::generate();
        let (host_addr, host_task) = spawn_mock_host(grant, true).await;

        let client = CompanionClient::bind_loopback(
            SecretKey::generate(),
            DeviceInfo {
                name: "Phone".into(),
                kind: DeviceKind::Handheld,
                os: DeviceOs::Linux,
            },
        )
        .await
        .unwrap();

        let mut session = client.open_control(host_addr, grant).await.unwrap();
        let initial = session.next_event().await.unwrap();
        match initial {
            CompanionEvent::State(state) => {
                assert_eq!(state.device_name, "Living room TV");
                assert!(state.console_mode);
            }
            other => panic!("expected initial state, got {other:?}"),
        }

        let reply = session
            .request(&CompanionCommand::PadAction {
                action: "guide".into(),
            })
            .await
            .unwrap();
        assert_eq!(
            reply,
            CompanionEvent::CommandResult {
                ok: true,
                message: None
            }
        );

        session.close();
        client.shutdown().await;
        host_task.await.unwrap();
    }

    #[tokio::test]
    async fn control_session_surfaces_refusal_for_wrong_grant() {
        let (host_addr, host_task) = spawn_mock_host(Grant::generate(), false).await;

        let client = CompanionClient::bind_loopback(
            SecretKey::generate(),
            DeviceInfo {
                name: "Phone".into(),
                kind: DeviceKind::Handheld,
                os: DeviceOs::Linux,
            },
        )
        .await
        .unwrap();

        let result = client.open_control(host_addr, Grant::generate()).await;
        assert!(matches!(result, Err(ClientError::Refused)));

        client.shutdown().await;
        host_task.await.unwrap();
    }
}
