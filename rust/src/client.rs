//! Live `iroh` QUIC client speaking `caskade/sync/1` for pairing and
//! `Purpose::Control` remote sessions.

#![forbid(unsafe_code)]

use std::fmt;
use std::net::{Ipv4Addr, SocketAddrV4};
use std::time::{Duration, SystemTime};

use iroh::endpoint::{Connection, PortmapperConfig, RecvStream, SendStream, presets};
use iroh::{Endpoint, EndpointAddr, RelayMode, SecretKey};
use serde::de::DeserializeOwned;
use serde::{Deserialize, Serialize};
use thiserror::Error;

use crate::lan::{LanDiscovery, NearbyDevice, SERVICE as MDNS_SERVICE};
use crate::pairing::{CodePairing, MAX_PAIR_MESSAGE_BYTES, PairMessage, clean_device_info};
use crate::protocol::{
    ALPN, CompanionCommand, CompanionEvent, DeviceInfo, MAX_EVENT_BYTES, MAX_OPENING_BYTES, Purpose,
};
use crate::ticket::{Grant, PairingLink};

const OPENING_TIMEOUT: Duration = Duration::from_secs(15);
const COMMAND_TIMEOUT: Duration = Duration::from_secs(30);
const END_WAIT: Duration = Duration::from_secs(2);
const FRAME_CHUNK_BYTES: usize = 1024;
const DRAIN_LIMIT_BYTES: usize = 1024 * 1024;

#[derive(Debug, Error)]
pub enum ClientError {
    #[error("that link does not look like a Caskade pairing link")]
    InvalidLink,
    #[error("that pairing link has expired")]
    LinkExpired,
    #[error("the Caskade instance refused the connection")]
    Refused,
    #[error("pairing was cancelled")]
    Cancelled,
    #[error("the connection timed out")]
    TimedOut,
    #[error("the peer sent an unexpected message")]
    Malformed,
    #[error("connection interrupted: {0}")]
    Transport(String),
}

#[derive(Debug, Serialize, Deserialize)]
pub(crate) struct Offer {
    pub(crate) purpose: Purpose,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub(crate) grant: Option<Grant>,
}

#[derive(Debug, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub(crate) enum Answer {
    Accepted,
    Refused,
}

#[derive(Debug, Serialize, Deserialize)]
pub(crate) struct AnswerLine {
    pub(crate) answer: Answer,
}

/// Completed pairing result stored inside Rust state / secure storage.
///
/// `grant_in` and `grant_out` must never cross the FFI boundary into Dart.
#[derive(Clone)]
pub struct PairedPeer {
    pub endpoint_id: String,
    pub info: DeviceInfo,
    pub addr: EndpointAddr,
    pub grant_in: Grant,
    pub grant_out: Grant,
}

impl fmt::Debug for PairedPeer {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.debug_struct("PairedPeer")
            .field("endpoint_id", &self.endpoint_id)
            .field("info", &self.info)
            .field("addr_count", &self.addr.addrs.len())
            .field("grant_in", &"<redacted>")
            .field("grant_out", &"<redacted>")
            .finish()
    }
}

/// Companion `iroh` endpoint managing pairing, LAN mDNS discovery, and live
/// control sessions.
pub struct CompanionClient {
    endpoint: Endpoint,
    me: DeviceInfo,
    lan: Option<LanDiscovery>,
}

impl CompanionClient {
    /// Starts a network-capable `iroh` endpoint using `secret_key` (persisted
    /// in iOS Keychain / Android Keystore) and attaches `_caskade._udp` mDNS
    /// discovery on the LAN.
    pub async fn bind(secret_key: SecretKey, me: DeviceInfo) -> Result<Self, ClientError> {
        let endpoint = Endpoint::builder(iroh::endpoint::presets::N0)
            .secret_key(secret_key)
            .alpns(vec![ALPN.to_vec()])
            .bind()
            .await
            .map_err(|error| ClientError::Transport(error.to_string()))?;
        // A network or sandbox that disallows IPv4 and IPv6 multicast still
        // supports pairing links and direct/relay connections.
        let lan = LanDiscovery::start(&endpoint, MDNS_SERVICE, me.clone())
            .await
            .ok();
        Ok(Self { endpoint, me, lan })
    }

    /// Starts a loopback-only `iroh` endpoint with no relays, DNS lookup,
    /// mDNS sockets, or router port mapping, for offline integration tests.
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
        Ok(Self {
            endpoint,
            me,
            lan: None,
        })
    }

    pub fn endpoint_id(&self) -> String {
        self.endpoint.id().to_string()
    }

    pub fn addr(&self) -> EndpointAddr {
        self.endpoint.addr()
    }

    /// Returns the attached LAN mDNS discovery handle, if active.
    pub fn lan(&self) -> Option<&LanDiscovery> {
        self.lan.as_ref()
    }

    /// Returns all Caskade instances currently announcing themselves on the LAN.
    pub fn nearby_instances(&self) -> Vec<NearbyDevice> {
        self.lan
            .as_ref()
            .map(LanDiscovery::nearby)
            .unwrap_or_default()
    }

    /// Opens a `Purpose::Pair` session with `grant: None` and completes the
    /// commit/nonce/reveal exchange, returning an in-flight [`CodePairing`]
    /// holding the 6-digit verification code.
    pub async fn start_code_pairing(&self, addr: EndpointAddr) -> Result<CodePairing, ClientError> {
        let (conn, writer, reader) = self.open_purpose(addr, Purpose::Pair, None).await?;
        CodePairing::begin(conn, writer, reader, self.endpoint.id(), &self.me).await
    }

    /// Pairs with a desktop Caskade instance using a `caskade://pair?t=…` link.
    pub async fn pair_with_link(&self, raw_link: &str) -> Result<PairedPeer, ClientError> {
        let link = PairingLink::parse(raw_link).map_err(|_| ClientError::InvalidLink)?;
        if link.expired(SystemTime::now()) {
            return Err(ClientError::LinkExpired);
        }
        let grant_in = Grant::generate();
        let (conn, mut writer, mut reader) = self
            .open_purpose(link.addr.clone(), Purpose::Pair, Some(link.grant))
            .await?;

        writer
            .write(&PairMessage::Hello {
                device: self.me.clone(),
                grant: grant_in,
            })
            .await?;

        let response: PairMessage =
            tokio::time::timeout(OPENING_TIMEOUT, reader.read(MAX_PAIR_MESSAGE_BYTES))
                .await
                .map_err(|_| ClientError::TimedOut)??;

        end_session(conn, writer, reader).await;

        match response {
            PairMessage::Welcome { device, grant } => Ok(PairedPeer {
                endpoint_id: link.addr.id.to_string(),
                info: clean_device_info(device),
                addr: link.addr,
                grant_in,
                grant_out: grant,
            }),
            PairMessage::Cancel => Err(ClientError::Cancelled),
            _ => Err(ClientError::Malformed),
        }
    }

    /// Opens a live bidirectional `Purpose::Control` session to a paired
    /// Caskade instance presenting `grant_out`.
    pub async fn open_control(
        &self,
        addr: EndpointAddr,
        grant_out: Grant,
    ) -> Result<ControlSession, ClientError> {
        let (conn, writer, reader) = self
            .open_purpose(addr, Purpose::Control, Some(grant_out))
            .await?;
        Ok(ControlSession {
            conn,
            writer,
            reader,
        })
    }

    pub(crate) async fn open_purpose(
        &self,
        addr: EndpointAddr,
        purpose: Purpose,
        grant: Option<Grant>,
    ) -> Result<(Connection, FrameWriter, FrameReader), ClientError> {
        let conn = tokio::time::timeout(OPENING_TIMEOUT, self.endpoint.connect(addr, ALPN))
            .await
            .map_err(|_| ClientError::TimedOut)?
            .map_err(|error| ClientError::Transport(error.to_string()))?;

        let (send, recv) = conn
            .open_bi()
            .await
            .map_err(|error| ClientError::Transport(error.to_string()))?;

        let mut writer = FrameWriter::new(send);
        let mut reader = FrameReader::new(recv);

        writer.write(&Offer { purpose, grant }).await?;
        let answer: AnswerLine =
            tokio::time::timeout(OPENING_TIMEOUT, reader.read(MAX_OPENING_BYTES))
                .await
                .map_err(|_| ClientError::TimedOut)??;

        match answer.answer {
            Answer::Accepted => Ok((conn, writer, reader)),
            Answer::Refused => {
                conn.close(1u32.into(), b"refused");
                Err(ClientError::Refused)
            }
        }
    }

    pub async fn close(&self) {
        if let Some(lan) = &self.lan {
            lan.stop();
        }
        self.endpoint.close().await;
    }

    pub async fn shutdown(self) {
        if let Some(lan) = &self.lan {
            lan.stop();
        }
        self.endpoint.close().await;
    }
}

/// Active bidirectional `Purpose::Control` session with a connected desktop
/// Caskade instance.
pub struct ControlSession {
    conn: Connection,
    writer: FrameWriter,
    reader: FrameReader,
}

impl ControlSession {
    /// Sends a command to the connected Caskade instance.
    pub async fn send_command(&mut self, command: &CompanionCommand) -> Result<(), ClientError> {
        self.writer.write(command).await
    }

    /// Reads the next event or command reply from the connected instance.
    pub async fn next_event(&mut self) -> Result<CompanionEvent, ClientError> {
        tokio::time::timeout(COMMAND_TIMEOUT, self.reader.read(MAX_EVENT_BYTES))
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
        self.writer.finish();
        self.conn.close(0u32.into(), b"bye");
    }
}

/// Line-framed JSON writer over an `iroh` QUIC send stream.
pub(crate) struct FrameWriter {
    send: SendStream,
}

impl FrameWriter {
    pub(crate) fn new(send: SendStream) -> Self {
        Self { send }
    }

    pub(crate) async fn write<T: Serialize>(&mut self, value: &T) -> Result<(), ClientError> {
        let mut bytes =
            serde_json::to_vec(value).map_err(|error| ClientError::Transport(error.to_string()))?;
        bytes.push(b'\n');
        self.send
            .write_all(&bytes)
            .await
            .map_err(|error| ClientError::Transport(error.to_string()))
    }

    pub(crate) fn finish(&mut self) {
        let _ = self.send.finish();
    }
}

/// Cancel-safe, bounded line-framed JSON reader over an `iroh` QUIC receive
/// stream, mirroring `crates/caskade-sync/src/frame.rs`.
pub(crate) struct FrameReader {
    recv: RecvStream,
    buffer: Vec<u8>,
}

impl FrameReader {
    pub(crate) fn new(recv: RecvStream) -> Self {
        Self {
            recv,
            buffer: Vec::new(),
        }
    }

    pub(crate) async fn read<T: DeserializeOwned>(
        &mut self,
        limit: usize,
    ) -> Result<T, ClientError> {
        let line = self.read_line(limit).await?;
        serde_json::from_slice(&line).map_err(|_| ClientError::Malformed)
    }

    async fn read_line(&mut self, limit: usize) -> Result<Vec<u8>, ClientError> {
        loop {
            if let Some(end) = self.buffer.iter().position(|&byte| byte == b'\n') {
                if end > limit {
                    return Err(ClientError::Malformed);
                }
                let mut line: Vec<u8> = self.buffer.drain(..=end).collect();
                line.pop();
                return Ok(line);
            }
            if self.buffer.len() > limit {
                return Err(ClientError::Malformed);
            }
            match self
                .recv
                .read_chunk(FRAME_CHUNK_BYTES)
                .await
                .map_err(|error| ClientError::Transport(error.to_string()))?
            {
                Some(chunk) => self.buffer.extend_from_slice(&chunk),
                None => return Err(ClientError::Transport("stream closed".into())),
            }
        }
    }
}

/// Ends a session cooperatively so the peer reads the last message before the
/// QUIC connection closes, mirroring `crates/caskade-sync/src/frame.rs`.
pub(crate) async fn end_session(conn: Connection, writer: FrameWriter, mut reader: FrameReader) {
    let _ = tokio::time::timeout(END_WAIT, async {
        let FrameWriter { mut send } = writer;
        if send.finish().is_err() {
            return;
        }
        let mut drained = reader.buffer.len();
        while drained <= DRAIN_LIMIT_BYTES {
            match reader.recv.read_chunk(FRAME_CHUNK_BYTES).await {
                Ok(Some(chunk)) => drained += chunk.len(),
                Ok(None) | Err(_) => return,
            }
        }
    })
    .await;
    conn.close(0u32.into(), b"done");
}

/// Returns the peer's observed address across this connection's active paths.
pub(crate) fn observed_addr(conn: &Connection) -> EndpointAddr {
    EndpointAddr::from_parts(
        conn.remote_id(),
        conn.paths().iter().map(|path| path.remote_addr().clone()),
    )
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
            let (send, recv) = conn.accept_bi().await.unwrap();
            let mut writer = FrameWriter::new(send);
            let mut reader = FrameReader::new(recv);
            let offer: Offer = reader.read(MAX_OPENING_BYTES).await.unwrap();
            let ok =
                admit && offer.purpose == Purpose::Control && offer.grant == Some(expected_grant);
            if !ok {
                writer
                    .write(&AnswerLine {
                        answer: Answer::Refused,
                    })
                    .await
                    .unwrap();
                writer.finish();
                tokio::time::sleep(Duration::from_millis(50)).await;
                host.close().await;
                return;
            }
            writer
                .write(&AnswerLine {
                    answer: Answer::Accepted,
                })
                .await
                .unwrap();
            // Send initial state snapshot, then answer one command.
            writer
                .write(&CompanionEvent::State(InstanceState {
                    device_name: "Living room TV".into(),
                    active_account: Some("Alex".into()),
                    console_mode: true,
                    running_game_id: Some("hades-ii".into()),
                    running_game_title: Some("Hades II".into()),
                    running_session_id: Some("sess-1".into()),
                }))
                .await
                .unwrap();
            let cmd: CompanionCommand = reader.read(4096).await.unwrap();
            assert_eq!(
                cmd,
                CompanionCommand::PadAction {
                    action: "guide".into()
                }
            );
            writer
                .write(&CompanionEvent::CommandResult {
                    ok: true,
                    message: None,
                })
                .await
                .unwrap();
            writer.finish();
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
