//! FFI entrypoint functions designed for `flutter_rust_bridge_codegen`.
//!
//! All functions accept and return plain owned Rust types that map cleanly to
//! Dart classes. Secret keys and grants are held inside Rust or the OS
//! keychain; only redacted identifiers and status summaries cross into Dart.

#![forbid(unsafe_code)]

use std::collections::{HashMap, HashSet};
use std::net::SocketAddr;
use std::sync::Arc;
use std::time::{SystemTime, UNIX_EPOCH};

use flutter_rust_bridge::frb;
use iroh::{EndpointAddr, EndpointId, SecretKey, TransportAddr};
use tokio::sync::{Mutex, broadcast, oneshot};

use crate::client::{ClientError, CompanionClient, ControlSession, PairedPeer};
use crate::frb_generated::StreamSink;
use crate::keystore::{IdentityLoadResult, KeystoreVault, MasterKey};
use crate::lan::{NearbyDevice, NearbyEvent};
use crate::pairing::DECISION_TIMEOUT;
use crate::protocol::{CompanionCommand, DeviceInfo, DeviceKind, DeviceOs, InstanceState};
use crate::ticket::{Grant, PairingLink};

/// Result of inspecting the encrypted device keystore before binding an
/// `iroh` endpoint.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum IdentityStatus {
    /// A valid ed25519 identity was loaded from secure storage.
    Ready { endpoint_id: String },
    /// No device identity has been stored yet (for example on first run).
    Missing,
    /// The encrypted keystore or identity entry could not be read and requires
    /// explicit user confirmation before regenerating a new identity.
    Corrupted { message: String },
}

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

/// Redacted summary of a Caskade instance discovered on the local network over
/// mDNS (`_caskade._udp`).
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct NearbyDeviceDto {
    pub endpoint_id: String,
    pub name: String,
    pub kind: DeviceKind,
    pub os: DeviceOs,
    pub addrs: Vec<String>,
}

impl From<NearbyDevice> for NearbyDeviceDto {
    fn from(device: NearbyDevice) -> Self {
        Self {
            endpoint_id: device.endpoint_id.to_string(),
            name: device.info.name,
            kind: device.info.kind,
            os: device.info.os,
            addrs: device.addrs.into_iter().map(|a| a.to_string()).collect(),
        }
    }
}

/// Incremental mDNS LAN discovery event streamed across FFI into Dart.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum NearbyEventDto {
    Found(NearbyDeviceDto),
    Lost { endpoint_id: String },
}

impl From<NearbyEvent> for NearbyEventDto {
    fn from(event: NearbyEvent) -> Self {
        match event {
            NearbyEvent::Found(device) => Self::Found(device.into()),
            NearbyEvent::Lost(endpoint_id) => Self::Lost { endpoint_id },
        }
    }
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
    vault: Option<Arc<KeystoreVault>>,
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
        Ok(Self::from_client(client, None, HashMap::new()))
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
        Ok(Self::from_client(client, None, HashMap::new()))
    }

    /// Starts a network-capable `iroh` companion client backed by the encrypted
    /// keystore at `vault_dir`, preserving the ed25519 `EndpointId` and paired
    /// peer grants across restarts.
    ///
    /// `master_key_bytes` is consumed and zeroized immediately inside Rust.
    /// Corrupted keystore data is never silently regenerated unless
    /// `allow_regenerate_if_corrupted` is explicitly `true`.
    pub async fn bind_with_keystore(
        vault_dir: String,
        master_key_bytes: Vec<u8>,
        me: DeviceInfo,
        create_if_missing: bool,
        allow_regenerate_if_corrupted: bool,
    ) -> Result<Self, String> {
        let loaded = open_vault_and_load(
            vault_dir,
            master_key_bytes,
            create_if_missing,
            allow_regenerate_if_corrupted,
        )?;
        let client = CompanionClient::bind(loaded.secret_key, me)
            .await
            .map_err(|error| error.to_string())?;
        Ok(Self::from_client(
            client,
            Some(loaded.vault),
            loaded.paired_peers,
        ))
    }

    /// Starts a loopback-only `iroh` companion client backed by the encrypted
    /// keystore at `vault_dir`, suitable for offline persistence and restart
    /// tests.
    ///
    /// `master_key_bytes` is consumed and zeroized immediately inside Rust.
    /// Corrupted keystore data is never silently regenerated unless
    /// `allow_regenerate_if_corrupted` is explicitly `true`.
    pub async fn bind_loopback_with_keystore(
        vault_dir: String,
        master_key_bytes: Vec<u8>,
        me: DeviceInfo,
        create_if_missing: bool,
        allow_regenerate_if_corrupted: bool,
    ) -> Result<Self, String> {
        let loaded = open_vault_and_load(
            vault_dir,
            master_key_bytes,
            create_if_missing,
            allow_regenerate_if_corrupted,
        )?;
        let client = CompanionClient::bind_loopback(loaded.secret_key, me)
            .await
            .map_err(|error| error.to_string())?;
        Ok(Self::from_client(
            client,
            Some(loaded.vault),
            loaded.paired_peers,
        ))
    }

    fn from_client(
        client: CompanionClient,
        vault: Option<Arc<KeystoreVault>>,
        paired_peers: HashMap<String, PairedPeer>,
    ) -> Self {
        let endpoint_id = client.endpoint_id();
        Self {
            inner: Arc::new(Mutex::new(Some(Arc::new(client)))),
            pending_pairings: Arc::new(Mutex::new(HashMap::new())),
            paired_peers: Arc::new(Mutex::new(paired_peers)),
            vault,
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

    /// Returns all Caskade instances currently announcing themselves on the
    /// local network over mDNS (`_caskade._udp`).
    pub async fn nearby_instances(&self) -> Vec<NearbyDeviceDto> {
        let Ok(client) = self.live_client().await else {
            return Vec::new();
        };
        client
            .nearby_instances()
            .into_iter()
            .map(NearbyDeviceDto::from)
            .collect()
    }

    /// Streams live `_caskade._udp` mDNS additions and removals into Dart until
    /// this client shuts down or the Dart listener cancels.
    pub async fn subscribe_nearby_instances(
        &self,
        sink: StreamSink<NearbyEventDto>,
    ) -> Result<(), String> {
        let client = self.live_client().await?;
        let Some(lan) = client.lan().cloned() else {
            return Ok(());
        };
        drop(client);

        let (initial, mut rx) = lan.snapshot_and_subscribe();
        let mut shutdown_rx = lan.subscribe_shutdown();
        let mut sent_ids = HashSet::with_capacity(initial.len());

        for device in initial {
            let dto = NearbyDeviceDto::from(device);
            sent_ids.insert(dto.endpoint_id.clone());
            if sink.add(NearbyEventDto::Found(dto)).is_err() {
                return Ok(());
            }
        }

        loop {
            if *shutdown_rx.borrow() {
                break;
            }
            tokio::select! {
                changed = shutdown_rx.changed() => {
                    if changed.is_err() || *shutdown_rx.borrow() {
                        break;
                    }
                }
                event = rx.recv() => {
                    match event {
                        Ok(event) => {
                            let dto = NearbyEventDto::from(event);
                            match &dto {
                                NearbyEventDto::Found(device) => {
                                    sent_ids.insert(device.endpoint_id.clone());
                                }
                                NearbyEventDto::Lost { endpoint_id } => {
                                    sent_ids.remove(endpoint_id);
                                }
                            }
                            if sink.add(dto).is_err() {
                                break;
                            }
                        }
                        Err(broadcast::error::RecvError::Lagged(_)) => {
                            let current: Vec<NearbyDeviceDto> = lan
                                .nearby()
                                .into_iter()
                                .map(NearbyDeviceDto::from)
                                .collect();
                            let current_ids: HashSet<String> =
                                current.iter().map(|d| d.endpoint_id.clone()).collect();
                            for removed_id in sent_ids.difference(&current_ids) {
                                if sink
                                    .add(NearbyEventDto::Lost {
                                        endpoint_id: removed_id.clone(),
                                    })
                                    .is_err()
                                {
                                    return Ok(());
                                }
                            }
                            for dto in current {
                                if sink.add(NearbyEventDto::Found(dto)).is_err() {
                                    return Ok(());
                                }
                            }
                            sent_ids = current_ids;
                        }
                        Err(broadcast::error::RecvError::Closed) => break,
                    }
                }
            }
        }
        Ok(())
    }

    /// Pairs with a desktop Caskade instance using a `caskade://pair?t=…` link
    /// without exposing the exchanged capability grants to Dart.
    pub async fn pair_with_link(&self, raw_link: String) -> Result<PairedPeerSummary, String> {
        let client = self.live_client().await?;
        let paired = client
            .pair_with_link(&raw_link)
            .await
            .map_err(|error| error.to_string())?;
        self.persist_paired_peer(&paired)?;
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

        self.persist_paired_peer(&paired)?;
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

    /// Returns the sorted endpoint IDs of all paired Caskade hosts known to
    /// this companion handle. Grants are never exposed across FFI.
    pub async fn paired_peer_ids(&self) -> Vec<String> {
        let mut ids: Vec<String> = self.paired_peers.lock().await.keys().cloned().collect();
        ids.sort();
        ids
    }

    /// Returns redacted summaries of all paired Caskade hosts known to this
    /// companion handle. Grants remain strictly inside Rust / encrypted storage.
    pub async fn paired_peers(&self) -> Vec<PairedPeerSummary> {
        let guard = self.paired_peers.lock().await;
        let mut summaries: Vec<PairedPeerSummary> = guard.values().map(summary_from_peer).collect();
        summaries.sort_by(|a, b| a.endpoint_id.cmp(&b.endpoint_id));
        summaries
    }

    /// Forgets a paired peer, removing its grants from memory and from the
    /// encrypted keystore if backed by one.
    pub async fn forget_peer(&self, endpoint_id: String) -> Result<bool, String> {
        let key = endpoint_id.trim().to_ascii_lowercase();
        let removed_mem = self.paired_peers.lock().await.remove(&key).is_some();
        let removed_disk = if let Some(vault) = &self.vault {
            vault
                .delete_peer_grants(&key)
                .map_err(|error| error.to_string())?
        } else {
            false
        };
        Ok(removed_mem || removed_disk)
    }

    /// Returns a stored [`PairedPeer`] inside Rust for secure persistence or
    /// subsequent control sessions. Never exposed to Dart via FFI.
    #[frb(ignore)]
    pub async fn paired_peer(&self, endpoint_id: &str) -> Option<PairedPeer> {
        let key = endpoint_id.trim().to_ascii_lowercase();
        self.paired_peers.lock().await.get(&key).cloned()
    }

    /// Opens a live bidirectional `Purpose::Control` session to a previously
    /// paired peer using the grant persisted inside Rust / the encrypted
    /// keystore. Never exposes raw grants across FFI.
    #[frb(ignore)]
    pub async fn open_control(&self, endpoint_id: &str) -> Result<ControlSession, ClientError> {
        let client = self.live_client().await.map_err(ClientError::Transport)?;
        let peer = self
            .paired_peer(endpoint_id)
            .await
            .ok_or(ClientError::Refused)?;
        client.open_control(peer.addr, peer.grant_out).await
    }

    fn persist_paired_peer(&self, peer: &PairedPeer) -> Result<(), String> {
        if let Some(vault) = &self.vault {
            vault
                .save_peer_grants(peer)
                .map_err(|error| error.to_string())?;
        }
        Ok(())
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

struct LoadedVaultState {
    vault: Arc<KeystoreVault>,
    secret_key: SecretKey,
    paired_peers: HashMap<String, PairedPeer>,
}

fn open_vault_and_load(
    vault_dir: String,
    master_key_bytes: Vec<u8>,
    create_if_missing: bool,
    allow_regenerate_if_corrupted: bool,
) -> Result<LoadedVaultState, String> {
    let master_key = MasterKey::from_vec(master_key_bytes).map_err(|error| error.to_string())?;
    let vault = KeystoreVault::open_encrypted_file(vault_dir, master_key)
        .map_err(|error| error.to_string())?;
    let secret_key = vault
        .load_or_create_identity(create_if_missing, allow_regenerate_if_corrupted)
        .map_err(|error| error.to_string())?;
    let persisted_list = vault
        .load_all_paired_peers()
        .map_err(|error| error.to_string())?;
    let mut paired_peers = HashMap::with_capacity(persisted_list.len());
    for peer in persisted_list {
        paired_peers.insert(peer.endpoint_id.clone(), peer);
    }
    Ok(LoadedVaultState {
        vault: Arc::new(vault),
        secret_key,
        paired_peers,
    })
}

fn summary_from_peer(peer: &PairedPeer) -> PairedPeerSummary {
    PairedPeerSummary {
        endpoint_id: peer.endpoint_id.clone(),
        device_name: peer.info.name.clone(),
        kind: peer.info.kind,
        os: peer.info.os,
    }
}

/// Inspects the encrypted keystore at `vault_dir` using the 32-byte
/// OS-protected `master_key_bytes` without modifying on-disk state.
///
/// `master_key_bytes` is consumed and zeroized immediately inside Rust.
pub fn inspect_keystore_identity(
    vault_dir: String,
    master_key_bytes: Vec<u8>,
) -> Result<IdentityStatus, String> {
    let master_key = MasterKey::from_vec(master_key_bytes).map_err(|error| error.to_string())?;
    let vault = KeystoreVault::open_encrypted_file(vault_dir, master_key)
        .map_err(|error| error.to_string())?;
    match vault
        .inspect_identity()
        .map_err(|error| error.to_string())?
    {
        IdentityLoadResult::Loaded { endpoint_id } => Ok(IdentityStatus::Ready { endpoint_id }),
        IdentityLoadResult::Missing => Ok(IdentityStatus::Missing),
        IdentityLoadResult::Corrupted { reason } => {
            Ok(IdentityStatus::Corrupted { message: reason })
        }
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

    struct TempApiVault(std::path::PathBuf);

    impl TempApiVault {
        fn new(label: &str) -> Self {
            use rand::Rng as _;
            let mut suffix = [0u8; 8];
            rand::rng().fill_bytes(&mut suffix);
            let dir = std::env::temp_dir().join(format!(
                "caskade_api_vault_{label}_{:016x}",
                u64::from_le_bytes(suffix)
            ));
            std::fs::create_dir_all(&dir).expect("create temp api vault dir");
            Self(dir)
        }

        fn path_string(&self) -> String {
            self.0.to_string_lossy().into_owned()
        }
    }

    impl Drop for TempApiVault {
        fn drop(&mut self) {
            let _ = std::fs::remove_dir_all(&self.0);
        }
    }

    #[tokio::test(flavor = "multi_thread")]
    async fn keystore_restart_preserves_endpoint_id_grants_and_opens_control_without_repairing() {
        use crate::pairing::PairMessage;
        use crate::protocol::CompanionEvent;

        let vault_dir = TempApiVault::new("restart_control");
        let master_key = vec![0x5au8; 32];
        let companion_info = DeviceInfo {
            name: "Companion Phone".to_owned(),
            kind: DeviceKind::Handheld,
            os: DeviceOs::Linux,
        };

        assert_eq!(
            inspect_keystore_identity(vault_dir.path_string(), master_key.clone()).unwrap(),
            IdentityStatus::Missing
        );

        // Spawn a mock desktop Caskade host that accepts ONE link pairing, then
        // waits for a subsequent Purpose::Control connection from the SAME
        // companion EndpointId presenting the exact persisted grant_out.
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
        let host_addr = host.addr();
        let host_id = host.id().to_string();
        let link_grant = Grant::generate();
        let link = PairingLink::new(
            host_addr,
            link_grant,
            SystemTime::now() + Duration::from_secs(600),
        );
        let link_url = link.to_url();

        let host_task = tokio::spawn(async move {
            // 1. Accept initial link pairing.
            let incoming = host.accept().await.expect("pairing connection");
            let conn = incoming.await.expect("accept pairing");
            let first_peer_id = conn.remote_id();
            let (send, recv) = conn.accept_bi().await.expect("accept pairing bi");
            let mut writer = FrameWriter::new(send);
            let mut reader = FrameReader::new(recv);
            let offer: Offer = reader.read(MAX_OPENING_BYTES).await.unwrap();
            assert_eq!(offer.purpose, Purpose::Pair);
            assert_eq!(offer.grant, Some(link_grant));
            writer
                .write(&AnswerLine {
                    answer: Answer::Accepted,
                })
                .await
                .unwrap();
            let hello: PairMessage = reader
                .read(crate::pairing::MAX_PAIR_MESSAGE_BYTES)
                .await
                .unwrap();
            let PairMessage::Hello {
                grant: peer_grant_in,
                ..
            } = hello
            else {
                panic!("expected PairMessage::Hello");
            };
            let host_grant_for_companion = Grant::generate();
            writer
                .write(&PairMessage::Welcome {
                    device: DeviceInfo {
                        name: "Desktop Rig".to_owned(),
                        kind: DeviceKind::Desktop,
                        os: DeviceOs::Linux,
                    },
                    grant: host_grant_for_companion,
                })
                .await
                .unwrap();
            crate::client::end_session(conn, writer, reader).await;

            // 2. Accept Purpose::Control after companion restart WITHOUT re-pairing.
            let incoming2 = host.accept().await.expect("control connection");
            let conn2 = incoming2.await.expect("accept control");
            assert_eq!(
                conn2.remote_id(),
                first_peer_id,
                "restarted companion must present identical ed25519 EndpointId"
            );
            let (send2, recv2) = conn2.accept_bi().await.expect("accept control bi");
            let mut writer2 = FrameWriter::new(send2);
            let mut reader2 = FrameReader::new(recv2);
            let offer2: Offer = reader2.read(MAX_OPENING_BYTES).await.unwrap();
            assert_eq!(offer2.purpose, Purpose::Control);
            assert_eq!(
                offer2.grant,
                Some(host_grant_for_companion),
                "restarted companion must present persisted grant_out"
            );
            writer2
                .write(&AnswerLine {
                    answer: Answer::Accepted,
                })
                .await
                .unwrap();
            writer2
                .write(&CompanionEvent::State(InstanceState {
                    device_name: "Desktop Rig".to_owned(),
                    active_account: Some("Alex".to_owned()),
                    console_mode: false,
                    running_game_id: None,
                    running_game_title: None,
                    running_session_id: None,
                }))
                .await
                .unwrap();
            writer2.finish();
            tokio::time::sleep(Duration::from_millis(50)).await;
            host.close().await;
            (
                first_peer_id.to_string(),
                peer_grant_in,
                host_grant_for_companion,
            )
        });

        // Session 1: bind with keystore, pair via link, then shut down.
        let first_handle = CompanionClientHandle::bind_loopback_with_keystore(
            vault_dir.path_string(),
            master_key.clone(),
            companion_info.clone(),
            true,
            false,
        )
        .await
        .unwrap();
        let original_endpoint_id = first_handle.endpoint_id();

        let summary = first_handle.pair_with_link(link_url).await.unwrap();
        assert_eq!(summary.endpoint_id, host_id);
        assert_eq!(summary.device_name, "Desktop Rig");
        assert_eq!(first_handle.paired_peer_ids().await, vec![host_id.clone()]);
        first_handle.shutdown().await.unwrap();

        // Inspect confirms Ready with the exact same endpoint ID.
        assert_eq!(
            inspect_keystore_identity(vault_dir.path_string(), master_key.clone()).unwrap(),
            IdentityStatus::Ready {
                endpoint_id: original_endpoint_id.clone()
            }
        );

        // Session 2 (simulated app restart): bind again from the same keystore.
        let restarted = CompanionClientHandle::bind_loopback_with_keystore(
            vault_dir.path_string(),
            master_key.clone(),
            companion_info.clone(),
            false,
            false,
        )
        .await
        .unwrap();
        assert_eq!(restarted.endpoint_id(), original_endpoint_id);
        assert_eq!(restarted.paired_peer_ids().await, vec![host_id.clone()]);
        assert_eq!(restarted.paired_peers().await, vec![summary]);

        // Open a live Purpose::Control session using persisted grants without re-pairing!
        let mut session = restarted.open_control(&host_id).await.unwrap();
        let event = session.next_event().await.unwrap();
        match event {
            CompanionEvent::State(state) => assert_eq!(state.device_name, "Desktop Rig"),
            other => panic!("expected State event, got {other:?}"),
        }
        session.close();

        let (seen_companion_id, host_expected_in, host_expected_out) = host_task.await.unwrap();
        assert_eq!(seen_companion_id, original_endpoint_id);
        let stored = restarted.paired_peer(&host_id).await.unwrap();
        assert_eq!(stored.grant_in, host_expected_in);
        assert_eq!(stored.grant_out, host_expected_out);

        // Forgetting the peer removes it across restarts as well.
        assert!(restarted.forget_peer(host_id.clone()).await.unwrap());
        assert!(restarted.paired_peer_ids().await.is_empty());
        restarted.shutdown().await.unwrap();

        let third = CompanionClientHandle::bind_loopback_with_keystore(
            vault_dir.path_string(),
            master_key,
            companion_info,
            false,
            false,
        )
        .await
        .unwrap();
        assert_eq!(third.endpoint_id(), original_endpoint_id);
        assert!(third.paired_peer_ids().await.is_empty());
        third.shutdown().await.unwrap();
    }

    #[tokio::test(flavor = "multi_thread")]
    async fn keystore_code_pairing_persists_across_restart_and_corruption_refuses_silent_reset() {
        let vault_dir = TempApiVault::new("code_restart_corrupt");
        let master_key = vec![0x3cu8; 32];
        let companion_info = DeviceInfo {
            name: "Companion Tablet".to_owned(),
            kind: DeviceKind::Handheld,
            os: DeviceOs::Linux,
        };

        let (host_id, direct_addrs, _code_rx, host_task) = spawn_code_pairing_acceptor(
            DeviceInfo {
                name: "Living room TV".into(),
                kind: DeviceKind::Tv,
                os: DeviceOs::Linux,
            },
            true,
        )
        .await;

        let handle = CompanionClientHandle::bind_loopback_with_keystore(
            vault_dir.path_string(),
            master_key.clone(),
            companion_info.clone(),
            true,
            false,
        )
        .await
        .unwrap();
        let original_id = handle.endpoint_id();

        let _ = handle
            .start_code_pairing(host_id.to_string(), direct_addrs)
            .await
            .unwrap();
        let _ = handle
            .confirm_code_pairing(host_id.to_string())
            .await
            .unwrap();
        let host_paired = host_task.await.unwrap().unwrap();
        handle.shutdown().await.unwrap();

        // Restart and confirm code-paired grants survived.
        let restarted = CompanionClientHandle::bind_loopback_with_keystore(
            vault_dir.path_string(),
            master_key.clone(),
            companion_info.clone(),
            false,
            false,
        )
        .await
        .unwrap();
        assert_eq!(restarted.endpoint_id(), original_id);
        let persisted = restarted.paired_peer(&host_id.to_string()).await.unwrap();
        assert_eq!(persisted.grant_out, host_paired.grant_in);
        assert_eq!(persisted.grant_in, host_paired.grant_out);
        restarted.shutdown().await.unwrap();

        // Corrupt vault.enc on disk.
        let vault_file = vault_dir.0.join("vault.enc");
        std::fs::write(&vault_file, b"corrupted-vault-bytes").unwrap();

        assert!(matches!(
            inspect_keystore_identity(vault_dir.path_string(), master_key.clone()).unwrap(),
            IdentityStatus::Corrupted { .. }
        ));

        // Must refuse silent regeneration.
        let err = CompanionClientHandle::bind_loopback_with_keystore(
            vault_dir.path_string(),
            master_key.clone(),
            companion_info.clone(),
            true,
            false,
        )
        .await
        .err()
        .expect("corrupted vault must refuse silent regeneration");
        assert!(err.contains("could not be read"));

        // Explicit regeneration succeeds with a brand-new EndpointId and cleared peers.
        let regenerated = CompanionClientHandle::bind_loopback_with_keystore(
            vault_dir.path_string(),
            master_key.clone(),
            companion_info,
            true,
            true,
        )
        .await
        .unwrap();
        assert_ne!(regenerated.endpoint_id(), original_id);
        assert!(regenerated.paired_peer_ids().await.is_empty());
        assert_eq!(
            inspect_keystore_identity(vault_dir.path_string(), master_key).unwrap(),
            IdentityStatus::Ready {
                endpoint_id: regenerated.endpoint_id()
            }
        );
        regenerated.shutdown().await.unwrap();
    }

    #[tokio::test]
    async fn nearby_instances_is_empty_on_loopback_and_dto_conversions_preserve_fields() {
        let client = CompanionClientHandle::bind_loopback("Phone".to_owned())
            .await
            .unwrap();
        assert!(client.nearby_instances().await.is_empty());
        client.shutdown().await.unwrap();
        assert!(client.nearby_instances().await.is_empty());

        let peer_id = SecretKey::from_bytes(&[42u8; 32]).public();
        let addr: SocketAddr = "192.168.1.50:4100".parse().unwrap();
        let device = NearbyDevice {
            endpoint_id: peer_id,
            info: DeviceInfo {
                name: "Living room TV".into(),
                kind: DeviceKind::Tv,
                os: DeviceOs::Linux,
            },
            addrs: vec![addr],
        };
        let found = NearbyEventDto::from(NearbyEvent::Found(device));
        assert_eq!(
            found,
            NearbyEventDto::Found(NearbyDeviceDto {
                endpoint_id: peer_id.to_string(),
                name: "Living room TV".into(),
                kind: DeviceKind::Tv,
                os: DeviceOs::Linux,
                addrs: vec!["192.168.1.50:4100".into()],
            })
        );
        let lost = NearbyEventDto::from(NearbyEvent::Lost(peer_id.to_string()));
        assert_eq!(
            lost,
            NearbyEventDto::Lost {
                endpoint_id: peer_id.to_string(),
            }
        );
    }
}
