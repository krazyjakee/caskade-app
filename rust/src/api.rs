//! FFI entrypoint functions designed for `flutter_rust_bridge_codegen`.
//!
//! All functions accept and return plain owned Rust types that map cleanly to
//! Dart classes. Secret keys and grants are held inside Rust or the OS
//! keychain; only redacted identifiers and status summaries cross into Dart.

#![forbid(unsafe_code)]

use std::collections::HashMap;
use std::net::SocketAddr;
use std::sync::Arc;
use std::time::{SystemTime, UNIX_EPOCH};

use flutter_rust_bridge::frb;
use iroh::{EndpointAddr, EndpointId, SecretKey, TransportAddr};
use tokio::sync::{Mutex, oneshot};

use crate::client::{ClientError, CompanionClient, PairedPeer};
use crate::pairing::DECISION_TIMEOUT;
use crate::protocol::{CompanionCommand, DeviceInfo, DeviceKind, DeviceOs, InstanceState};
use crate::ticket::{Grant, PairingLink};

/// Redacted summary of a paired Caskade host safe to cross FFI into Dart.
///
/// Grants are retained inside Rust and never exposed across the FFI boundary.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct PairedPeerSummary {
    pub endpoint_id: String,
    pub device_name: String,
    pub kind: DeviceKind,
    pub os: DeviceOs,
}

/// Redacted summary of an in-flight 6-digit code pairing session safe to cross
/// FFI into Dart.
///
/// Nonces and capability grants remain inside Rust and never cross the FFI
/// boundary.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct CodePairingInfo {
    pub endpoint_id: String,
    pub device_name: String,
    pub kind: DeviceKind,
    pub os: DeviceOs,
    pub code: String,
    pub expires_at_ms: i64,
}

struct PendingCodePairing {
    decide: oneshot::Sender<bool>,
    task: tokio::task::JoinHandle<Result<PairedPeer, ClientError>>,
}

/// Opaque FFI handle wrapping a live [`crate::client::CompanionClient`].
///
/// The ed25519 secret key, `iroh` endpoint, pending code-pairing sessions, and
/// paired peer grants stay inside Rust; Dart holds only an opaque reference and
/// receives redacted identifiers and view models.
#[frb(opaque)]
pub struct CompanionClientHandle {
    inner: Arc<Mutex<Option<Arc<CompanionClient>>>>,
    pending_pairings: Arc<Mutex<HashMap<String, PendingCodePairing>>>,
    paired_peers: Arc<Mutex<HashMap<String, PairedPeer>>>,
    endpoint_id: String,
}

impl CompanionClientHandle {
    /// Starts a network-capable `iroh` companion client with an ephemeral
    /// device identity.
    pub async fn bind_ephemeral(device_name: String) -> Result<Self, String> {
        let client = CompanionClient::bind(
            SecretKey::generate(),
            DeviceInfo {
                name: device_name,
                kind: DeviceKind::Handheld,
                os: DeviceOs::Linux,
            },
        )
        .await
        .map_err(|error| error.to_string())?;
        Ok(Self::from_client(client))
    }

    /// Starts a loopback-only `iroh` companion client with no relays, DNS
    /// lookup, or router port mapping, suitable for offline FFI tests.
    pub async fn bind_loopback(device_name: String) -> Result<Self, String> {
        let client = CompanionClient::bind_loopback(
            SecretKey::generate(),
            DeviceInfo {
                name: device_name,
                kind: DeviceKind::Handheld,
                os: DeviceOs::Linux,
            },
        )
        .await
        .map_err(|error| error.to_string())?;
        Ok(Self::from_client(client))
    }

    fn from_client(client: CompanionClient) -> Self {
        let endpoint_id = client.endpoint_id();
        Self {
            inner: Arc::new(Mutex::new(Some(Arc::new(client)))),
            pending_pairings: Arc::new(Mutex::new(HashMap::new())),
            paired_peers: Arc::new(Mutex::new(HashMap::new())),
            endpoint_id,
        }
    }

    async fn live_client(&self) -> Result<Arc<CompanionClient>, String> {
        self.inner
            .lock()
            .await
            .as_ref()
            .cloned()
            .ok_or_else(|| "Companion client has already been shut down.".to_owned())
    }

    /// Returns the public `iroh` endpoint ID for this companion client.
    #[frb(sync)]
    pub fn endpoint_id(&self) -> String {
        self.endpoint_id.clone()
    }

    /// Pairs with a desktop Caskade instance using a `caskade://pair?t=…` link
    /// without exposing the exchanged capability grants to Dart.
    pub async fn pair_with_link(&self, raw_link: String) -> Result<PairedPeerSummary, String> {
        let client = self.live_client().await?;
        let paired = client
            .pair_with_link(&raw_link)
            .await
            .map_err(|error| error.to_string())?;
        let summary = summary_from_peer(&paired);
        self.paired_peers
            .lock()
            .await
            .insert(paired.endpoint_id.clone(), paired);
        Ok(summary)
    }

    /// Initiates a 6-digit nonce-committed code pairing session over
    /// `Purpose::Pair` (without a grant) to a nearby Caskade device.
    ///
    /// Returns the redacted [`CodePairingInfo`] containing the 6-digit
    /// verification code and 120-second deadline while retaining the live
    /// session inside Rust until [`Self::confirm_code_pairing`] or
    /// [`Self::cancel_code_pairing`] is called.
    pub async fn start_code_pairing(
        &self,
        endpoint_id: String,
        direct_addrs: Vec<String>,
    ) -> Result<CodePairingInfo, String> {
        let client = self.live_client().await?;
        let peer_id: EndpointId = endpoint_id
            .trim()
            .parse()
            .map_err(|_| "That peer identifier is not a valid Caskade device ID.".to_owned())?;

        let mut transport_addrs = Vec::with_capacity(direct_addrs.len());
        for raw_addr in direct_addrs {
            let trimmed = raw_addr.trim();
            if trimmed.is_empty() {
                continue;
            }
            let socket_addr: SocketAddr = trimmed
                .parse()
                .map_err(|_| format!("Invalid peer address: {trimmed}"))?;
            transport_addrs.push(TransportAddr::Ip(socket_addr));
        }

        let addr = EndpointAddr::from_parts(peer_id, transport_addrs);
        let pairing = client
            .start_code_pairing(addr)
            .await
            .map_err(|error| error.to_string())?;

        let expires_at_ms = (SystemTime::now() + DECISION_TIMEOUT)
            .duration_since(UNIX_EPOCH)
            .map(|elapsed| i64::try_from(elapsed.as_millis()).unwrap_or(i64::MAX))
            .unwrap_or(0);

        let peer_key = pairing.peer().to_string();
        let info = CodePairingInfo {
            endpoint_id: peer_key.clone(),
            device_name: pairing.peer_info().name.clone(),
            kind: pairing.peer_info().kind,
            os: pairing.peer_info().os,
            code: pairing.code().to_owned(),
            expires_at_ms,
        };

        let (decide_tx, decide_rx) = oneshot::channel::<bool>();
        let task = tokio::spawn(async move {
            pairing
                .finish(
                    async move { decide_rx.await.unwrap_or(false) },
                    Grant::generate(),
                )
                .await
        });

        let previous = self.pending_pairings.lock().await.insert(
            peer_key,
            PendingCodePairing {
                decide: decide_tx,
                task,
            },
        );
        if let Some(previous) = previous {
            let _ = previous.decide.send(false);
            let _ = previous.task.await;
        }

        Ok(info)
    }

    /// Confirms the displayed 6-digit code and waits for mutual confirmation
    /// from the desktop Caskade instance within the 120-second decision window.
    ///
    /// On mutual confirmation, the resulting [`PairedPeer`] (including
    /// `grant_in`, `grant_out`, and addresses) is stored inside Rust and only a
    /// redacted [`PairedPeerSummary`] is returned to Dart.
    pub async fn confirm_code_pairing(
        &self,
        endpoint_id: String,
    ) -> Result<PairedPeerSummary, String> {
        let _client = self.live_client().await?;
        let key = endpoint_id.trim().to_ascii_lowercase();
        let pending = self
            .pending_pairings
            .lock()
            .await
            .remove(&key)
            .ok_or_else(|| "No active code pairing session for that device.".to_owned())?;

        let _ = pending.decide.send(true);
        let paired = pending
            .task
            .await
            .map_err(|error| format!("Code pairing task failed: {error}"))?
            .map_err(|error| error.to_string())?;

        let summary = summary_from_peer(&paired);
        self.paired_peers
            .lock()
            .await
            .insert(paired.endpoint_id.clone(), paired);
        Ok(summary)
    }

    /// Cancels an active code pairing session, notifies the peer with `Cancel`,
    /// and cleans up internal state without storing any peer credentials.
    pub async fn cancel_code_pairing(&self, endpoint_id: String) -> Result<(), String> {
        let _client = self.live_client().await?;
        let key = endpoint_id.trim().to_ascii_lowercase();
        let pending = self.pending_pairings.lock().await.remove(&key);
        if let Some(pending) = pending {
            let _ = pending.decide.send(false);
            let _ = pending.task.await;
        }
        Ok(())
    }

    /// Returns a stored [`PairedPeer`] inside Rust for secure persistence or
    /// subsequent control sessions. Never exposed to Dart via FFI.
    #[frb(ignore)]
    pub async fn paired_peer(&self, endpoint_id: &str) -> Option<PairedPeer> {
        let key = endpoint_id.trim().to_ascii_lowercase();
        self.paired_peers.lock().await.get(&key).cloned()
    }

    /// Gracefully cancels any in-flight pairings and shuts down the underlying
    /// `iroh` endpoint.
    pub async fn shutdown(&self) -> Result<(), String> {
        let pending: Vec<PendingCodePairing> = self
            .pending_pairings
            .lock()
            .await
            .drain()
            .map(|(_, session)| session)
            .collect();
        for session in pending {
            let _ = session.decide.send(false);
            let _ = session.task.await;
        }

        let client = self.inner.lock().await.take();
        if let Some(client) = client {
            client.close().await;
        }
        Ok(())
    }
}

fn summary_from_peer(peer: &PairedPeer) -> PairedPeerSummary {
    PairedPeerSummary {
        endpoint_id: peer.endpoint_id.clone(),
        device_name: peer.info.name.clone(),
        kind: peer.info.kind,
        os: peer.info.os,
    }
}

/// Validates a `caskade://pair?t=caskadepair…` link using the real `postcard`
/// + `iroh-tickets` decoder without exposing the embedded grant to Dart.
pub fn inspect_pairing_link(raw_link: String) -> Result<String, String> {
    let link = PairingLink::parse(&raw_link)
        .map_err(|_| "That link does not look like a Caskade pairing link.".to_owned())?;
    if link.expired(SystemTime::now()) {
        return Err("That pairing link has expired. Ask Caskade to make a new one.".to_owned());
    }
    Ok(link.addr.id.to_string())
}

/// Serialises a [`CompanionCommand`] to its canonical JSON wire representation
/// for diagnostic or FFI transport inspection.
pub fn encode_command_json(command: CompanionCommand) -> Result<String, String> {
    serde_json::to_string(&command).map_err(|error| error.to_string())
}

/// Placeholder snapshot helper illustrating the FFI state DTO shape.
pub fn empty_state(device_name: String) -> InstanceState {
    InstanceState {
        device_name,
        active_account: None,
        console_mode: false,
        running_game_id: None,
        running_game_title: None,
        running_session_id: None,
    }
}

#[cfg(test)]
mod tests {
    use std::net::{Ipv4Addr, SocketAddr, SocketAddrV4};
    use std::time::{Duration, UNIX_EPOCH};

    use iroh::endpoint::{PortmapperConfig, presets};
    use iroh::{Endpoint, EndpointAddr, RelayMode, TransportAddr};

    use super::*;
    use crate::client::{Answer, AnswerLine, FrameReader, FrameWriter, Offer};
    use crate::pairing::CodePairing;
    use crate::protocol::{ALPN, MAX_OPENING_BYTES, Purpose};
    use crate::ticket::Grant;

    fn sample_link(expires_at_secs: u64) -> (String, String) {
        let secret = SecretKey::from_bytes(&[7u8; 32]);
        let id = secret.public();
        let addr = EndpointAddr::from_parts(
            id,
            [TransportAddr::Ip(
                "127.0.0.1:4100".parse::<SocketAddr>().unwrap(),
            )],
        );
        let link = PairingLink::new(
            addr,
            Grant::from_bytes([9u8; 32]),
            UNIX_EPOCH + Duration::from_secs(expires_at_secs),
        );
        (link.to_url(), id.to_string())
    }

    async fn spawn_code_pairing_acceptor(
        device_info: DeviceInfo,
        accept_decision: bool,
    ) -> (
        EndpointId,
        Vec<String>,
        oneshot::Receiver<String>,
        tokio::task::JoinHandle<Result<PairedPeer, ClientError>>,
    ) {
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
        let host_id = host.id();
        let direct_addrs: Vec<String> = host.addr().ip_addrs().map(ToString::to_string).collect();

        let (code_tx, code_rx) = oneshot::channel::<String>();
        let task = tokio::spawn(async move {
            let incoming = host.accept().await.expect("incoming connection");
            let conn = incoming.await.expect("accept connection");
            let (send, recv) = conn.accept_bi().await.expect("accept bi stream");
            let mut writer = FrameWriter::new(send);
            let mut reader = FrameReader::new(recv);
            let offer: Offer = reader.read(MAX_OPENING_BYTES).await.unwrap();
            assert_eq!(offer.purpose, Purpose::Pair);
            assert!(offer.grant.is_none());
            writer
                .write(&AnswerLine {
                    answer: Answer::Accepted,
                })
                .await
                .unwrap();
            let pairing = CodePairing::begin(conn, writer, reader, host_id, &device_info)
                .await
                .unwrap();
            let _ = code_tx.send(pairing.code().to_owned());
            let result = pairing
                .finish(async move { accept_decision }, Grant::generate())
                .await;
            host.close().await;
            result
        });

        (host_id, direct_addrs, code_rx, task)
    }

    #[test]
    fn inspect_pairing_link_accepts_valid_and_rejects_expired_or_malformed() {
        let (valid_url, expected_id) = sample_link(4_102_444_800); // 2100-01-01T00:00:00Z
        assert_eq!(
            valid_url,
            "caskade://pair?t=caskadepairadveu3dd4kofecv66vihwezoyx4zkr3wv27l464siipou2iui3jcyaibab7qaaabqqqascijbeeqscijbeeqscijbeeqscijbeeqscijbeeqscijbeeqscmav2m2idy"
        );
        assert_eq!(
            expected_id,
            "ea4a6c63e29c520abef5507b132ec5f9954776aebebe7b92421eea691446d22c"
        );
        assert_eq!(inspect_pairing_link(valid_url).unwrap(), expected_id);

        let (expired_url, _) = sample_link(1);
        assert_eq!(
            expired_url,
            "caskade://pair?t=caskadepairadveu3dd4kofecv66vihwezoyx4zkr3wv27l464siipou2iui3jcyaibab7qaaabqqqascijbeeqscijbeeqscijbeeqscijbeeqscijbeeqscijbeeqscib"
        );
        assert_eq!(
            inspect_pairing_link(expired_url).unwrap_err(),
            "That pairing link has expired. Ask Caskade to make a new one."
        );

        assert_eq!(
            inspect_pairing_link("not-a-valid-link".to_owned()).unwrap_err(),
            "That link does not look like a Caskade pairing link."
        );
    }

    #[test]
    fn encode_command_json_and_empty_state_match_wire_contract() {
        let encoded = encode_command_json(CompanionCommand::PadAction {
            action: "guide".to_owned(),
        })
        .unwrap();
        assert_eq!(encoded, r#"{"type":"padAction","action":"guide"}"#);

        let state = empty_state("Living room TV".to_owned());
        assert_eq!(state.device_name, "Living room TV");
        assert!(!state.console_mode);
        assert!(state.active_account.is_none());
    }

    #[tokio::test]
    async fn companion_client_loopback_binds_and_shuts_down() {
        let client = CompanionClientHandle::bind_loopback("Phone".to_owned())
            .await
            .unwrap();
        assert_eq!(client.endpoint_id().len(), 64);
        assert!(
            client
                .pair_with_link("not-a-link".to_owned())
                .await
                .is_err()
        );
        assert!(
            client
                .start_code_pairing("not-a-peer-id".to_owned(), vec![])
                .await
                .unwrap_err()
                .contains("not a valid Caskade device ID")
        );
        assert!(
            client
                .confirm_code_pairing("00".repeat(32))
                .await
                .unwrap_err()
                .contains("No active code pairing session")
        );
        client.cancel_code_pairing("00".repeat(32)).await.unwrap();

        client.shutdown().await.unwrap();
        assert!(
            client
                .pair_with_link("not-a-link".to_owned())
                .await
                .unwrap_err()
                .contains("shut down")
        );
        assert!(
            client
                .start_code_pairing("00".repeat(32), vec![])
                .await
                .unwrap_err()
                .contains("shut down")
        );
    }

    #[tokio::test(flavor = "multi_thread")]
    async fn handle_code_pairing_mutual_confirm_persists_grants_inside_rust() {
        let (host_id, direct_addrs, host_code_rx, host_task) = spawn_code_pairing_acceptor(
            DeviceInfo {
                name: "Living room TV".into(),
                kind: DeviceKind::Tv,
                os: DeviceOs::Linux,
            },
            true,
        )
        .await;

        let handle = CompanionClientHandle::bind_loopback("Phone".to_owned())
            .await
            .unwrap();

        let info = handle
            .start_code_pairing(host_id.to_string(), direct_addrs)
            .await
            .unwrap();
        let host_code = host_code_rx.await.unwrap();

        assert_eq!(info.endpoint_id, host_id.to_string());
        assert_eq!(info.device_name, "Living room TV");
        assert_eq!(info.kind, DeviceKind::Tv);
        assert_eq!(info.os, DeviceOs::Linux);
        assert_eq!(info.code, host_code);
        assert!(info.expires_at_ms > 0);
        assert!(handle.paired_peer(&info.endpoint_id).await.is_none());

        let summary = handle
            .confirm_code_pairing(host_id.to_string())
            .await
            .unwrap();
        let host_paired = host_task.await.unwrap().unwrap();

        assert_eq!(summary.endpoint_id, host_id.to_string());
        assert_eq!(summary.device_name, "Living room TV");
        assert_eq!(summary.kind, DeviceKind::Tv);
        assert_eq!(summary.os, DeviceOs::Linux);

        let stored = handle
            .paired_peer(&host_id.to_string())
            .await
            .expect("paired peer must be stored inside Rust after mutual confirmation");
        assert_eq!(stored.grant_out, host_paired.grant_in);
        assert_eq!(stored.grant_in, host_paired.grant_out);
        assert!(!stored.addr.addrs.is_empty());

        handle.shutdown().await.unwrap();
    }

    #[tokio::test(flavor = "multi_thread")]
    async fn handle_code_pairing_cancel_notifies_peer_and_stores_nothing() {
        let (host_id, direct_addrs, _host_code_rx, host_task) = spawn_code_pairing_acceptor(
            DeviceInfo {
                name: "Desktop".into(),
                kind: DeviceKind::Desktop,
                os: DeviceOs::Linux,
            },
            true,
        )
        .await;

        let handle = CompanionClientHandle::bind_loopback("Phone".to_owned())
            .await
            .unwrap();

        let info = handle
            .start_code_pairing(host_id.to_string(), direct_addrs)
            .await
            .unwrap();
        handle
            .cancel_code_pairing(info.endpoint_id.clone())
            .await
            .unwrap();

        let host_res = host_task.await.unwrap();
        assert!(
            matches!(host_res, Err(ClientError::Cancelled)),
            "host should receive Cancel, got {host_res:?}"
        );
        assert!(handle.paired_peer(&info.endpoint_id).await.is_none());

        handle.shutdown().await.unwrap();
    }
}
