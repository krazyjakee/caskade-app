//! FFI entrypoint functions designed for `flutter_rust_bridge_codegen`.
//!
//! All functions accept and return plain owned Rust types that map cleanly to
//! Dart classes. Secret keys and grants are held inside Rust or the OS
//! keychain; only redacted identifiers and status summaries cross into Dart.

#![forbid(unsafe_code)]

use std::collections::{HashMap, HashSet};
use std::net::{IpAddr, Ipv4Addr, SocketAddr, SocketAddrV4};
use std::sync::Arc;
use std::time::{Duration, SystemTime, UNIX_EPOCH};

use flutter_rust_bridge::frb;
use iroh::endpoint::{PortmapperConfig, presets};
use iroh::{Endpoint, EndpointAddr, EndpointId, RelayMode, SecretKey, TransportAddr};
use tokio::sync::{Mutex, broadcast, oneshot, watch};

use crate::client::{
    ACCEPTED_LINE, Answer, AnswerLine, ClientError, CompanionClient, ControlSession,
    ForgetCoordinator, FrameReader, FrameWriter, LiveControlSession, Offer, PairedPeer,
    REFUSAL_LINE, end_session,
};
use crate::frb_generated::StreamSink;
use crate::install_url::normalise_install_url;
use crate::keystore::{IdentityLoadResult, KeystoreVault, MasterKey};
use crate::lan::{NearbyDevice, NearbyEvent};
use crate::pairing::{DECISION_TIMEOUT, MAX_PAIR_MESSAGE_BYTES, PairMessage};
use crate::peer_store::{PeerMetadataStore, StoredPeerMetadata, now_ms};
use crate::protocol::{
    ALPN, CompanionCommand, CompanionEvent, CompanionGame, DeviceInfo, DeviceKind, DeviceOs,
    InstanceState, MAX_COMMAND_BYTES, MAX_OPENING_BYTES, PowerAction, PowerCapabilities, Purpose,
    result_code,
};
use crate::ticket::{Grant, PairingLink};
use crate::wol::{
    WAKE_PORTS, WakeOptions, WakeOutcome, format_mac_list_preserving_order, normalise_macs,
    wake_and_wait, wake_targets,
};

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
    pub wake_macs: Vec<String>,
    pub wake_macs_user_edited: bool,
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
    control_sessions: Arc<Mutex<HashMap<String, Arc<LiveControlSession>>>>,
    control_channels: Arc<Mutex<HashMap<String, broadcast::Sender<CompanionEvent>>>>,
    active_wakes: Arc<Mutex<HashMap<String, watch::Sender<bool>>>>,
    shutdown_tx: watch::Sender<bool>,
    vault: Option<Arc<KeystoreVault>>,
    peer_store: Option<Arc<PeerMetadataStore>>,
    forget_coordinator: Option<ForgetCoordinator>,
    accept_task: Arc<Mutex<Option<tokio::task::JoinHandle<()>>>>,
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
        Ok(Self::from_client(client, None, None, HashMap::new()))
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
        Ok(Self::from_client(client, None, None, HashMap::new()))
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
            loaded.peer_store,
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
            loaded.peer_store,
            loaded.paired_peers,
        ))
    }

    fn from_client(
        client: CompanionClient,
        vault: Option<Arc<KeystoreVault>>,
        peer_store: Option<Arc<PeerMetadataStore>>,
        paired_peers: HashMap<String, PairedPeer>,
    ) -> Self {
        let endpoint_id = client.endpoint_id();
        let client = Arc::new(client);
        let (shutdown_tx, _) = watch::channel(false);

        let (forget_coordinator, accept_task) = match (&vault, &peer_store) {
            (Some(v), Some(ps)) => {
                let coordinator =
                    ForgetCoordinator::new(Arc::clone(&client), Arc::clone(v), Arc::clone(ps));
                let task = coordinator.spawn_accept_loop();
                (Some(coordinator), Some(task))
            }
            _ => (None, None),
        };

        Self {
            inner: Arc::new(Mutex::new(Some(client))),
            pending_pairings: Arc::new(Mutex::new(HashMap::new())),
            paired_peers: Arc::new(Mutex::new(paired_peers)),
            control_sessions: Arc::new(Mutex::new(HashMap::new())),
            control_channels: Arc::new(Mutex::new(HashMap::new())),
            active_wakes: Arc::new(Mutex::new(HashMap::new())),
            shutdown_tx,
            vault,
            peer_store,
            forget_coordinator,
            accept_task: Arc::new(Mutex::new(accept_task)),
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
        let summary = self.summary_from_peer(&paired);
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
        let summary = self.summary_from_peer(&paired);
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
        let mut summaries: Vec<PairedPeerSummary> = guard
            .values()
            .map(|peer| self.summary_from_peer(peer))
            .collect();
        summaries.sort_by(|a, b| a.endpoint_id.cmp(&b.endpoint_id));
        summaries
    }

    /// Forgets a paired peer, removing its grants from memory and from the
    /// encrypted keystore if backed by one.
    pub async fn forget_peer(&self, endpoint_id: String) -> Result<bool, String> {
        let key = endpoint_id.trim().to_ascii_lowercase();
        let _ = self.disconnect_control(key.clone()).await;
        let removed_mem = self.paired_peers.lock().await.remove(&key).is_some();
        let removed_disk = if let Some(vault) = &self.vault {
            vault
                .delete_peer_grants(&key)
                .map_err(|error| error.to_string())?
        } else {
            false
        };
        if let Some(peer_store) = &self.peer_store {
            let _ = peer_store.remove_peer(&key);
        }
        Ok(removed_mem || removed_disk)
    }

    /// Immediately removes local grants and metadata for `endpoint_id`, closes
    /// any active control session, and sends `Purpose::Forget` to the peer
    /// (queuing an encrypted retry if backed by a keystore and currently
    /// offline).
    pub async fn forget_peer_and_notify(&self, endpoint_id: String) -> Result<(), String> {
        let client = self.live_client().await?;
        let key = endpoint_id.trim().to_ascii_lowercase();
        let _ = self.disconnect_control(key.clone()).await;
        let _ = self.cancel_wake_peer(key.clone()).await;

        let removed = self.paired_peers.lock().await.remove(&key);

        if let Some(coordinator) = &self.forget_coordinator {
            coordinator
                .forget_local_and_notify(&key)
                .await
                .map_err(|error| error.to_string())?;
            return Ok(());
        }

        if let Some(vault) = &self.vault {
            vault
                .delete_peer_grants(&key)
                .map_err(|error| error.to_string())?;
        }
        if let Some(peer_store) = &self.peer_store {
            let _ = peer_store.remove_peer(&key);
        }
        if let Some(peer) = removed {
            let _ = client
                .send_forget_with_timeout(peer.addr, peer.grant_out, Duration::from_secs(5))
                .await;
        }
        Ok(())
    }

    /// Streams endpoint IDs of paired instances that ended pairing remotely
    /// via an incoming authenticated `Purpose::Forget` session.
    pub async fn subscribe_forgotten_peers(&self, sink: StreamSink<String>) -> Result<(), String> {
        let _client = self.live_client().await?;
        let Some(coordinator) = &self.forget_coordinator else {
            return Ok(());
        };
        let mut rx = coordinator.subscribe_forgotten();
        let mut shutdown_rx = self.shutdown_tx.subscribe();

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
                        Ok(forgotten) => {
                            let key = forgotten.endpoint_id.trim().to_ascii_lowercase();
                            self.paired_peers.lock().await.remove(&key);
                            if let Some(session) = self.control_sessions.lock().await.remove(&key) {
                                session.close();
                            }
                            if sink.add(key).is_err() {
                                break;
                            }
                        }
                        Err(broadcast::error::RecvError::Lagged(_)) => continue,
                        Err(broadcast::error::RecvError::Closed) => break,
                    }
                }
            }
        }
        Ok(())
    }

    /// Opens (or reuses) a live multiplexed `Purpose::Control` session to
    /// `endpoint_id`, starts the continuous background reader loop for live
    /// [`CompanionEvent::State`] pushes, and returns the host's current
    /// [`InstanceState`].
    pub async fn connect_control(&self, endpoint_id: String) -> Result<InstanceState, String> {
        let key = endpoint_id.trim().to_ascii_lowercase();
        let existing = {
            let mut sessions = self.control_sessions.lock().await;
            match sessions.get(&key) {
                Some(session) if !session.is_closed() => Some(Arc::clone(session)),
                Some(_) => {
                    sessions.remove(&key);
                    None
                }
                None => None,
            }
        };

        if let Some(session) = existing {
            match session.request(&CompanionCommand::GetState).await {
                Ok(CompanionEvent::State(state)) => {
                    self.record_discovered_wol_macs(&key, &state.wol_macs);
                    return Ok(state);
                }
                Ok(_) => {
                    if let Some(latest) = session.latest_state() {
                        self.record_discovered_wol_macs(&key, &latest.wol_macs);
                        return Ok(latest);
                    }
                }
                Err(_) => {
                    self.control_sessions.lock().await.remove(&key);
                    session.close();
                }
            }
        }

        let (session, initial_state) = self.dial_live_control(&key).await?;
        let previous = self
            .control_sessions
            .lock()
            .await
            .insert(key, Arc::clone(&session));
        if let Some(previous) = previous {
            previous.close();
        }
        Ok(initial_state)
    }

    /// Closes any active `Purpose::Control` session to `endpoint_id`.
    pub async fn disconnect_control(&self, endpoint_id: String) -> Result<(), String> {
        let key = endpoint_id.trim().to_ascii_lowercase();
        if let Some(session) = self.control_sessions.lock().await.remove(&key) {
            session.close();
        }
        self.control_channels.lock().await.remove(&key);
        Ok(())
    }

    /// Notifies the underlying `iroh` endpoint of a mobile network interface
    /// transition (such as Wi-Fi <-> cellular handoff or OS resume) so it
    /// immediately re-probes UDP sockets and direct/relay paths.
    pub async fn notify_network_change(&self) -> Result<(), String> {
        let client = self.live_client().await?;
        client.network_change().await;
        Ok(())
    }

    /// Cleanly closes all active `Purpose::Control` streams and clears cached
    /// session handles so zero QUIC keep-alive or reader tasks drain battery
    /// while the mobile app is backgrounded.
    ///
    /// Preserves `paired_peers`, the underlying `iroh` `Endpoint`, and
    /// broadcast channels so resuming reconnects cleanly.
    pub async fn suspend_control_sessions(&self) -> Result<(), String> {
        let _client = self.live_client().await?;
        let sessions: Vec<Arc<LiveControlSession>> = self
            .control_sessions
            .lock()
            .await
            .drain()
            .map(|(_, session)| session)
            .collect();
        for session in sessions {
            session.close();
        }
        Ok(())
    }

    /// Re-probes network interfaces via `iroh::Endpoint::network_change` and
    /// opens a fresh live `Purpose::Control` stream to `endpoint_id` with a
    /// tight reconnect budget (fast retry backoff targeting < 3 seconds on LAN),
    /// resuming live [`CompanionEvent::State`] push streaming to subscribers.
    pub async fn resume_control_session(
        &self,
        endpoint_id: String,
    ) -> Result<InstanceState, String> {
        const RESUME_RECONNECT_BUDGET: Duration = Duration::from_millis(2800);
        const RESUME_ATTEMPT_TIMEOUT: Duration = Duration::from_millis(1200);
        const RESUME_RETRY_BACKOFFS: [Duration; 2] =
            [Duration::from_millis(150), Duration::from_millis(300)];

        let client = self.live_client().await?;
        let key = endpoint_id.trim().to_ascii_lowercase();

        // Drop any stale cached handle first so we always open a fresh QUIC
        // control stream over the current network interface.
        if let Some(stale) = self.control_sessions.lock().await.remove(&key) {
            stale.close();
        }

        let started = tokio::time::Instant::now();
        client.network_change().await;

        let mut last_error: Option<ClientError> = None;
        for attempt in 0..=RESUME_RETRY_BACKOFFS.len() {
            let elapsed = started.elapsed();
            let attempt_timeout = if attempt == 0 {
                RESUME_ATTEMPT_TIMEOUT
            } else {
                let Some(remaining) = RESUME_RECONNECT_BUDGET.checked_sub(elapsed) else {
                    break;
                };
                if remaining < Duration::from_millis(200) {
                    break;
                }
                remaining.min(RESUME_ATTEMPT_TIMEOUT)
            };

            match self
                .dial_live_control_with_timeout(&key, attempt_timeout)
                .await
            {
                Ok((session, initial_state)) => {
                    let previous = self
                        .control_sessions
                        .lock()
                        .await
                        .insert(key, Arc::clone(&session));
                    if let Some(previous) = previous {
                        previous.close();
                    }
                    return Ok(initial_state);
                }
                Err(error) => {
                    if matches!(error, ClientError::Refused | ClientError::Malformed) {
                        return Err(error.to_string());
                    }
                    last_error = Some(error);
                    if let Some(&backoff) = RESUME_RETRY_BACKOFFS.get(attempt) {
                        if started.elapsed() + backoff >= RESUME_RECONNECT_BUDGET {
                            break;
                        }
                        tokio::time::sleep(backoff).await;
                        client.network_change().await;
                    }
                }
            }
        }

        Err(last_error.unwrap_or(ClientError::TimedOut).to_string())
    }

    /// Streams live [`CompanionEvent::State`] pushes received on the open
    /// `Purpose::Control` session for `endpoint_id` directly into Dart until
    /// shutdown or cancellation.
    pub async fn subscribe_control_events(
        &self,
        endpoint_id: String,
        sink: StreamSink<CompanionEvent>,
    ) -> Result<(), String> {
        let _client = self.live_client().await?;
        let key = endpoint_id.trim().to_ascii_lowercase();
        let tx = self.control_channel(&key).await;
        let mut rx = tx.subscribe();
        let mut shutdown_rx = self.shutdown_tx.subscribe();

        // If a live push already arrived after initial connect before Dart
        // attached its stream listener, deliver the latest state immediately.
        let pending_latest = {
            let sessions = self.control_sessions.lock().await;
            sessions.get(&key).and_then(|session| {
                if !session.is_closed() && session.push_seq() > 0 {
                    session.latest_state()
                } else {
                    None
                }
            })
        };
        if let Some(state) = pending_latest
            && sink.add(CompanionEvent::State(state)).is_err()
        {
            return Ok(());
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
                        Ok(ev) => {
                            if let CompanionEvent::State(ref state) = ev {
                                self.record_discovered_wol_macs(&key, &state.wol_macs);
                            }
                            if sink.add(ev).is_err() {
                                break;
                            }
                        }
                        Err(broadcast::error::RecvError::Lagged(_)) => {
                            let latest = {
                                let sessions = self.control_sessions.lock().await;
                                sessions.get(&key).and_then(|s| s.latest_state())
                            };
                            if let Some(state) = latest {
                                self.record_discovered_wol_macs(&key, &state.wol_macs);
                                if sink.add(CompanionEvent::State(state)).is_err() {
                                    break;
                                }
                            }
                        }
                        Err(broadcast::error::RecvError::Closed) => break,
                    }
                }
            }
        }
        Ok(())
    }

    /// Sends a [`CompanionCommand`] over the live `Purpose::Control` session
    /// for `endpoint_id` (auto-connecting if needed) and awaits its matched
    /// reply while asynchronous [`CompanionEvent::State`] pushes keep flowing.
    pub async fn send_control_command(
        &self,
        endpoint_id: String,
        command: CompanionCommand,
    ) -> Result<CompanionEvent, String> {
        let key = endpoint_id.trim().to_ascii_lowercase();
        let session = self.ensure_live_control(&key).await?;
        match session.request(&command).await {
            Ok(event) => {
                if let CompanionEvent::State(ref state) = event {
                    self.record_discovered_wol_macs(&key, &state.wol_macs);
                }
                Ok(event)
            }
            Err(error) => {
                if session.is_closed() {
                    self.control_sessions.lock().await.remove(&key);
                }
                Err(error.to_string())
            }
        }
    }

    /// Requests a host OS power action (`Sleep`, `Reboot`, or `Shutdown`) on
    /// `endpoint_id` over `Purpose::Control` via `CompanionCommand::PowerAction`.
    pub async fn power_action(
        &self,
        endpoint_id: String,
        action: PowerAction,
    ) -> Result<CompanionEvent, String> {
        self.send_control_command(endpoint_id, CompanionCommand::PowerAction { action })
            .await
    }

    /// Asks `endpoint_id` to queue an install of the game at `url` for its
    /// user to confirm (`CompanionCommand::RequestInstall`).
    ///
    /// `url` is validated first (see [`crate::install_url`]): an HTTP(S) URL,
    /// a magnet link, or a `caskade://install?url=…` link (unwrapped);
    /// `file:` URLs, `?path=` links and local paths are refused before
    /// anything is sent. Returns the host's `CompanionEvent::CommandResult`:
    /// `ok` with the host's `request_id`, or a refusal with a `code` (see
    /// [`crate::protocol::result_code`]). The URL is never logged.
    pub async fn request_install(
        &self,
        endpoint_id: String,
        url: String,
    ) -> Result<CompanionEvent, String> {
        let url = normalise_install_url(&url).map_err(|error| error.to_string())?;
        self.send_control_command(endpoint_id, CompanionCommand::RequestInstall { url })
            .await
    }

    /// Relays the four-digit code the phone's Moonlight shows while it pairs
    /// with `endpoint_id`'s streaming host (`CompanionCommand::PairStream`).
    ///
    /// The code is checked first: anything but four digits is refused before
    /// it is sent. Returns the host's `CompanionEvent::CommandResult`: `ok`,
    /// or a refusal with a `code` (see [`crate::protocol::result_code`]).
    pub async fn pair_stream(
        &self,
        endpoint_id: String,
        code: String,
    ) -> Result<CompanionEvent, String> {
        let code = code.trim().to_owned();
        if code.len() != 4 || !code.bytes().all(|b| b.is_ascii_digit()) {
            return Err("The code is four digits.".to_owned());
        }
        self.send_control_command(endpoint_id, CompanionCommand::PairStream { code })
            .await
    }

    /// Persists a manual Wake-on-LAN MAC address override (when `user_edited`
    /// is `true` and `wake_macs` is non-empty) or clears the manual override
    /// so future host-advertised `InstanceState.wol_macs` updates can be
    /// learned automatically.
    pub async fn set_peer_wake_macs(
        &self,
        endpoint_id: String,
        wake_macs: Vec<String>,
        user_edited: bool,
    ) -> Result<Vec<String>, String> {
        let _client = self.live_client().await?;
        let key = endpoint_id.trim().to_ascii_lowercase();
        let has_non_empty_input = wake_macs.iter().any(|item| !item.trim().is_empty());
        let cleaned = format_mac_list_preserving_order(&wake_macs);
        if has_non_empty_input && cleaned.is_empty() {
            return Err("Enter a valid MAC address such as aa:bb:cc:dd:ee:ff.".to_owned());
        }
        if let Some(peer_store) = &self.peer_store {
            return peer_store
                .set_peer_wake_macs(&key, &cleaned, user_edited)
                .map_err(|error| error.to_string());
        }
        Ok(cleaned)
    }

    /// Sends Wake-on-LAN magic packets to `macs` for `endpoint_id` and polls
    /// until the Caskade instance becomes reachable (`Ok(true)`), the attempt
    /// is cancelled (`Ok(false)`), or the timeout expires (`Err(...)`).
    pub async fn wake_peer(&self, endpoint_id: String, macs: Vec<String>) -> Result<bool, String> {
        let client = self.live_client().await?;
        let key = endpoint_id.trim().to_ascii_lowercase();
        let parsed_macs = normalise_macs(&macs);
        if parsed_macs.is_empty() {
            return Err("No Wake-on-LAN MAC address is saved for that device.".to_owned());
        }
        let mac_octets: Vec<[u8; 6]> = parsed_macs.into_iter().map(|m| m.octets()).collect();

        let peer = self
            .paired_peer(&key)
            .await
            .ok_or_else(|| ClientError::Refused.to_string())?;
        let peer_addr = self.resolved_peer_addr(&client, &peer);
        let peer_ipv4s: Vec<Ipv4Addr> = peer_addr
            .ip_addrs()
            .filter_map(|addr| match addr.ip() {
                IpAddr::V4(v4) => Some(v4),
                IpAddr::V6(_) => None,
            })
            .collect();
        let targets = wake_targets(&peer_ipv4s);

        let (cancel_tx, cancel_rx) = watch::channel(false);
        if let Some(prev) = self
            .active_wakes
            .lock()
            .await
            .insert(key.clone(), cancel_tx)
        {
            let _ = prev.send(true);
        }

        let probe_client = Arc::clone(&client);
        let probe_grant = peer.grant_out;
        let outcome = wake_and_wait(
            &mac_octets,
            &targets,
            &WAKE_PORTS,
            WakeOptions::default(),
            cancel_rx,
            move || {
                let probe_client = Arc::clone(&probe_client);
                let probe_addr = peer_addr.clone();
                async move {
                    match probe_client
                        .open_control_with_timeout(probe_addr, probe_grant, Duration::from_secs(3))
                        .await
                    {
                        Ok(session) => {
                            session.close();
                            true
                        }
                        Err(_) => false,
                    }
                }
            },
        )
        .await;

        self.active_wakes.lock().await.remove(&key);

        match outcome {
            Ok(WakeOutcome::Awake) => Ok(true),
            Ok(WakeOutcome::Cancelled) => Ok(false),
            Ok(WakeOutcome::TimedOut) => Err("Wake-on-LAN timed out".to_owned()),
            Err(error) => Err(error.to_string()),
        }
    }

    /// Cancels an in-flight Wake-on-LAN attempt for `endpoint_id`, if any.
    pub async fn cancel_wake_peer(&self, endpoint_id: String) -> Result<(), String> {
        let key = endpoint_id.trim().to_ascii_lowercase();
        if let Some(cancel_tx) = self.active_wakes.lock().await.remove(&key) {
            let _ = cancel_tx.send(true);
        }
        Ok(())
    }

    async fn control_channel(&self, key: &str) -> broadcast::Sender<CompanionEvent> {
        let mut channels = self.control_channels.lock().await;
        channels
            .entry(key.to_owned())
            .or_insert_with(|| broadcast::channel(64).0)
            .clone()
    }

    fn resolved_peer_addr(&self, client: &CompanionClient, peer: &PairedPeer) -> EndpointAddr {
        let mut addrs: Vec<TransportAddr> = peer.addr.addrs.iter().cloned().collect();
        for nearby in client.nearby_instances() {
            if nearby.endpoint_id == peer.addr.id {
                for socket in nearby.addrs {
                    let transport = TransportAddr::Ip(socket);
                    if !addrs.contains(&transport) {
                        addrs.push(transport);
                    }
                }
            }
        }
        EndpointAddr::from_parts(peer.addr.id, addrs)
    }

    async fn dial_live_control(
        &self,
        key: &str,
    ) -> Result<(Arc<LiveControlSession>, InstanceState), String> {
        let client = self.live_client().await?;
        let peer = self
            .paired_peer(key)
            .await
            .ok_or_else(|| ClientError::Refused.to_string())?;
        let addr = self.resolved_peer_addr(&client, &peer);
        let mut raw_session = client
            .open_control(addr, peer.grant_out)
            .await
            .map_err(|error| error.to_string())?;

        let initial_state = match raw_session
            .next_event()
            .await
            .map_err(|error| error.to_string())?
        {
            CompanionEvent::State(state) => state,
            _ => {
                raw_session.close();
                return Err(ClientError::Malformed.to_string());
            }
        };

        self.record_discovered_wol_macs(key, &initial_state.wol_macs);
        let event_tx = self.control_channel(key).await;
        let live = Arc::new(raw_session.into_live(Some(initial_state.clone()), event_tx));
        Ok((live, initial_state))
    }

    async fn dial_live_control_with_timeout(
        &self,
        key: &str,
        timeout: Duration,
    ) -> Result<(Arc<LiveControlSession>, InstanceState), ClientError> {
        let client = self.live_client().await.map_err(ClientError::Transport)?;
        let peer = self.paired_peer(key).await.ok_or(ClientError::Refused)?;
        let addr = self.resolved_peer_addr(&client, &peer);
        let mut raw_session = client
            .open_control_with_timeout(addr, peer.grant_out, timeout)
            .await?;

        let initial_state = match raw_session.next_event_with_timeout(timeout).await? {
            CompanionEvent::State(state) => state,
            _ => {
                raw_session.close();
                return Err(ClientError::Malformed);
            }
        };

        self.record_discovered_wol_macs(key, &initial_state.wol_macs);
        let event_tx = self.control_channel(key).await;
        let live = Arc::new(raw_session.into_live(Some(initial_state.clone()), event_tx));
        Ok((live, initial_state))
    }

    async fn ensure_live_control(&self, key: &str) -> Result<Arc<LiveControlSession>, String> {
        {
            let mut sessions = self.control_sessions.lock().await;
            if let Some(session) = sessions.get(key) {
                if !session.is_closed() {
                    return Ok(Arc::clone(session));
                }
                sessions.remove(key);
            }
        }

        let (session, _) = self.dial_live_control(key).await?;
        let previous = self
            .control_sessions
            .lock()
            .await
            .insert(key.to_owned(), Arc::clone(&session));
        if let Some(previous) = previous {
            previous.close();
        }
        Ok(session)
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

    fn record_discovered_wol_macs(&self, key: &str, wol_macs: &[String]) {
        if wol_macs.is_empty() {
            return;
        }
        if let Some(peer_store) = &self.peer_store {
            let _ = peer_store.update_discovered_wake_macs(key, wol_macs);
        }
    }

    fn summary_from_peer(&self, peer: &PairedPeer) -> PairedPeerSummary {
        let stored = self
            .peer_store
            .as_ref()
            .and_then(|store| store.get_peer(&peer.endpoint_id).ok().flatten());
        PairedPeerSummary {
            endpoint_id: peer.endpoint_id.clone(),
            device_name: peer.info.name.clone(),
            kind: peer.info.kind,
            os: peer.info.os,
            wake_macs: stored
                .as_ref()
                .map(|meta| meta.wake_macs.clone())
                .unwrap_or_default(),
            wake_macs_user_edited: stored
                .as_ref()
                .is_some_and(|meta| meta.wake_macs_user_edited),
        }
    }

    fn persist_paired_peer(&self, peer: &PairedPeer) -> Result<(), String> {
        if let Some(vault) = &self.vault {
            vault
                .save_peer_grants(peer)
                .map_err(|error| error.to_string())?;
        }
        if let Some(peer_store) = &self.peer_store {
            let _ = peer_store.upsert_peer(StoredPeerMetadata::from_paired_peer(peer, now_ms()));
        }
        Ok(())
    }

    /// Gracefully cancels any in-flight pairings, closes active control
    /// sessions, and shuts down the underlying `iroh` endpoint.
    pub async fn shutdown(&self) -> Result<(), String> {
        let _ = self.shutdown_tx.send(true);

        let wakes: Vec<watch::Sender<bool>> = self
            .active_wakes
            .lock()
            .await
            .drain()
            .map(|(_, tx)| tx)
            .collect();
        for tx in wakes {
            let _ = tx.send(true);
        }

        let sessions: Vec<Arc<LiveControlSession>> = self
            .control_sessions
            .lock()
            .await
            .drain()
            .map(|(_, session)| session)
            .collect();
        for session in sessions {
            session.close();
        }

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

        if let Some(task) = self.accept_task.lock().await.take() {
            let _ = task.await;
        }
        Ok(())
    }
}

/// Loopback-only mock Caskade desktop host speaking `caskade/sync/1`
/// (`Purpose::Pair`, `Purpose::Control`, and `Purpose::Forget`) over real
/// `iroh` QUIC TLS 1.3 for offline Dart-to-Rust end-to-end integration tests.
///
/// Binds strictly to `127.0.0.1` with relays, DNS, and port mapping disabled.
#[frb(opaque)]
pub struct LoopbackMockHostHandle {
    endpoint_id: String,
    pairing_link: String,
    state_tx: watch::Sender<InstanceState>,
    push_tx: broadcast::Sender<InstanceState>,
    next_refusal: Arc<std::sync::Mutex<Option<String>>>,
    recorded_commands: Arc<std::sync::Mutex<Vec<String>>>,
    shutdown_tx: watch::Sender<bool>,
    endpoint: Endpoint,
    task: Arc<Mutex<Option<tokio::task::JoinHandle<()>>>>,
}

impl LoopbackMockHostHandle {
    /// Spawns a loopback-only mock Caskade host initialised with
    /// `initial_state` and `games`.
    pub async fn spawn(
        initial_state: InstanceState,
        games: Vec<CompanionGame>,
    ) -> Result<Self, String> {
        let endpoint = Endpoint::builder(presets::Minimal)
            .relay_mode(RelayMode::Disabled)
            .clear_address_lookup()
            .portmapper_config(PortmapperConfig::Disabled)
            .clear_ip_transports()
            .alpns(vec![ALPN.to_vec()])
            .bind_addr(SocketAddrV4::new(Ipv4Addr::LOCALHOST, 0))
            .map_err(|error| error.to_string())?
            .bind()
            .await
            .map_err(|error| error.to_string())?;

        let endpoint_id = endpoint.id().to_string();
        let link_grant = Grant::generate();
        let pairing_link = PairingLink::new(
            endpoint.addr(),
            link_grant,
            SystemTime::now() + Duration::from_secs(600),
        )
        .to_url();

        let (state_tx, _) = watch::channel(initial_state.clone());
        let (push_tx, _) = broadcast::channel(32);
        let (shutdown_tx, mut shutdown_rx) = watch::channel(false);

        let games_store = Arc::new(std::sync::Mutex::new(games));
        let authorized_grants = Arc::new(std::sync::Mutex::new(HashMap::<String, Grant>::new()));
        let next_refusal = Arc::new(std::sync::Mutex::new(None::<String>));
        let recorded_commands = Arc::new(std::sync::Mutex::new(Vec::<String>::new()));

        let accept_ep = endpoint.clone();
        let host_device_name = initial_state.device_name.clone();
        let state_tx_ref = state_tx.clone();
        let push_tx_ref = push_tx.clone();
        let games_ref = Arc::clone(&games_store);
        let grants_ref = Arc::clone(&authorized_grants);
        let refusal_ref = Arc::clone(&next_refusal);
        let commands_ref = Arc::clone(&recorded_commands);
        let shutdown_ref = shutdown_tx.clone();

        let task = tokio::spawn(async move {
            loop {
                let incoming = tokio::select! {
                    changed = shutdown_rx.changed() => {
                        if changed.is_err() || *shutdown_rx.borrow() {
                            break;
                        }
                        continue;
                    }
                    inc = accept_ep.accept() => match inc {
                        Some(inc) => inc,
                        None => break,
                    }
                };

                let host_name = host_device_name.clone();
                let state_tx = state_tx_ref.clone();
                let push_tx = push_tx_ref.clone();
                let games = Arc::clone(&games_ref);
                let grants = Arc::clone(&grants_ref);
                let refusal = Arc::clone(&refusal_ref);
                let commands = Arc::clone(&commands_ref);
                let mut conn_shutdown = shutdown_ref.subscribe();

                tokio::spawn(async move {
                    let Ok(conn) = incoming.await else {
                        return;
                    };
                    let peer_id = conn.remote_id().to_string();
                    let Ok((send, recv)) = conn.accept_bi().await else {
                        return;
                    };
                    let mut writer = FrameWriter::new(send);
                    let mut reader = FrameReader::new(recv);
                    let Ok(offer) = reader.read::<Offer>(MAX_OPENING_BYTES).await else {
                        return;
                    };

                    match offer.purpose {
                        Purpose::Pair if offer.grant == Some(link_grant) => {
                            if writer
                                .write(&AnswerLine {
                                    answer: Answer::Accepted,
                                })
                                .await
                                .is_err()
                            {
                                return;
                            }
                            let Ok(PairMessage::Hello { .. }) =
                                reader.read::<PairMessage>(MAX_PAIR_MESSAGE_BYTES).await
                            else {
                                return;
                            };
                            let issued_grant = Grant::generate();
                            if let Ok(mut guard) = grants.lock() {
                                guard.insert(peer_id, issued_grant);
                            }
                            let _ = writer
                                .write(&PairMessage::Welcome {
                                    device: DeviceInfo {
                                        name: host_name,
                                        kind: DeviceKind::Tv,
                                        os: DeviceOs::Linux,
                                    },
                                    grant: issued_grant,
                                })
                                .await;
                            end_session(conn, writer, reader).await;
                        }
                        Purpose::Forget => {
                            let ok = match offer.grant {
                                Some(presented) => grants
                                    .lock()
                                    .ok()
                                    .and_then(|g| g.get(&peer_id).copied())
                                    .is_some_and(|expected| expected.ct_eq(&presented)),
                                None => false,
                            };
                            if !ok {
                                let _ = writer.write_raw(REFUSAL_LINE).await;
                                end_session(conn, writer, reader).await;
                                return;
                            }
                            if let Ok(mut guard) = grants.lock() {
                                guard.remove(&peer_id);
                            }
                            let _ = writer.write_raw(ACCEPTED_LINE).await;
                            end_session(conn, writer, reader).await;
                        }
                        Purpose::Control => {
                            let ok = match offer.grant {
                                Some(presented) => grants
                                    .lock()
                                    .ok()
                                    .and_then(|g| g.get(&peer_id).copied())
                                    .is_some_and(|expected| expected.ct_eq(&presented)),
                                None => false,
                            };
                            if !ok {
                                let _ = writer.write_raw(REFUSAL_LINE).await;
                                end_session(conn, writer, reader).await;
                                return;
                            }
                            if writer.write_raw(ACCEPTED_LINE).await.is_err() {
                                return;
                            }
                            let initial = state_tx.borrow().clone();
                            if writer.write(&CompanionEvent::State(initial)).await.is_err() {
                                return;
                            }

                            let mut push_rx = push_tx.subscribe();
                            loop {
                                tokio::select! {
                                    changed = conn_shutdown.changed() => {
                                        if changed.is_err() || *conn_shutdown.borrow() {
                                            break;
                                        }
                                    }
                                    pushed = push_rx.recv() => {
                                        match pushed {
                                            Ok(next_state) => {
                                                if writer.write(&CompanionEvent::State(next_state)).await.is_err() {
                                                    break;
                                                }
                                            }
                                            Err(broadcast::error::RecvError::Lagged(_)) => continue,
                                            Err(broadcast::error::RecvError::Closed) => break,
                                        }
                                    }
                                    cmd_res = reader.read::<CompanionCommand>(MAX_COMMAND_BYTES) => {
                                        let Ok(cmd) = cmd_res else {
                                            break;
                                        };
                                        if let Ok(line) = serde_json::to_string(&cmd)
                                            && let Ok(mut log) = commands.lock()
                                        {
                                            log.push(line);
                                        }
                                        let forced_refusal = refusal.lock().ok().and_then(|mut r| r.take());
                                        let reply = if let Some(msg) = forced_refusal {
                                            CompanionEvent::CommandResult {
                                                ok: false,
                                                message: Some(msg),
                                                code: None,
                                                request_id: None,
                                            }
                                        } else {
                                            match cmd {
                                                CompanionCommand::GetState => {
                                                    CompanionEvent::State(state_tx.borrow().clone())
                                                }
                                                CompanionCommand::ListGames { offset, limit } => {
                                                    let guard = games.lock().unwrap();
                                                    let total = guard.len() as u64;
                                                    let start = (offset as usize).min(guard.len());
                                                    let count = (limit as usize).clamp(1, 200);
                                                    let end = (start + count).min(guard.len());
                                                    CompanionEvent::Games {
                                                        games: guard[start..end].to_vec(),
                                                        total,
                                                    }
                                                }
                                                CompanionCommand::GetGameDetails { game_id } => {
                                                    CompanionEvent::GameDetails(
                                                        crate::game_details::GameDetailsPayload {
                                                            game_id,
                                                            releases: Vec::new(),
                                                            playtime_sources: Vec::new(),
                                                            tags: Vec::new(),
                                                            age_rating: None,
                                                            recent_sessions: Vec::new(),
                                                            achievements: None,
                                                            saves: None,
                                                        },
                                                    )
                                                }
                                                CompanionCommand::LaunchGame { game_id, .. } => {
                                                    let title = games
                                                        .lock()
                                                        .ok()
                                                        .and_then(|g| {
                                                            g.iter()
                                                                .find(|item| item.id == game_id)
                                                                .map(|item| item.title.clone())
                                                        })
                                                        .unwrap_or_else(|| game_id.clone());
                                                    let mut next = state_tx.borrow().clone();
                                                    next.running_game_id = Some(game_id);
                                                    next.running_game_title = Some(title);
                                                    next.running_session_id = Some("mock-session".to_owned());
                                                    state_tx.send_replace(next);
                                                    CompanionEvent::CommandResult {
                                                        ok: true,
                                                        message: None,
                                                        code: None,
                                                        request_id: None,
                                                    }
                                                }
                                                CompanionCommand::StopGame { .. } => {
                                                    let mut next = state_tx.borrow().clone();
                                                    next.running_game_id = None;
                                                    next.running_game_title = None;
                                                    next.running_session_id = None;
                                                    state_tx.send_replace(next);
                                                    CompanionEvent::CommandResult {
                                                        ok: true,
                                                        message: None,
                                                        code: None,
                                                        request_id: None,
                                                    }
                                                }
                                                CompanionCommand::ToggleFavourite { game_id } => {
                                                    if let Ok(mut guard) = games.lock()
                                                        && let Some(game) = guard.iter_mut().find(|g| g.id == game_id)
                                                    {
                                                        game.favorite = !game.favorite;
                                                    }
                                                    CompanionEvent::CommandResult {
                                                        ok: true,
                                                        message: None,
                                                        code: None,
                                                        request_id: None,
                                                    }
                                                }
                                                CompanionCommand::SetConsoleMode { enabled } => {
                                                    let mut next = state_tx.borrow().clone();
                                                    next.console_mode = enabled;
                                                    state_tx.send_replace(next);
                                                    CompanionEvent::CommandResult {
                                                        ok: true,
                                                        message: None,
                                                        code: None,
                                                        request_id: None,
                                                    }
                                                }
                                                CompanionCommand::PadAction { .. }
                                                | CompanionCommand::TypeText { .. }
                                                | CompanionCommand::OpenView { .. }
                                                | CompanionCommand::SyncNow => {
                                                    CompanionEvent::CommandResult {
                                                        ok: true,
                                                        message: None,
                                                        code: None,
                                                        request_id: None,
                                                    }
                                                }
                                                CompanionCommand::RequestInstall { url } => {
                                                    let can_install =
                                                        state_tx.borrow().can_request_install;
                                                    if !can_install {
                                                        CompanionEvent::refused(
                                                            result_code::DISABLED,
                                                            "Install requests are turned off on this host.",
                                                        )
                                                    } else if normalise_install_url(&url).is_err() {
                                                        CompanionEvent::refused(
                                                            result_code::INVALID_URL,
                                                            "This host can't install from that link.",
                                                        )
                                                    } else {
                                                        let seq = commands
                                                            .lock()
                                                            .map(|log| log.len())
                                                            .unwrap_or_default();
                                                        CompanionEvent::CommandResult {
                                                            ok: true,
                                                            message: None,
                                                            code: None,
                                                            request_id: Some(format!(
                                                                "mock-install-{seq}"
                                                            )),
                                                        }
                                                    }
                                                }
                                                CompanionCommand::PairStream { code } => {
                                                    let can_pair =
                                                        state_tx.borrow().can_pair_stream;
                                                    if !can_pair {
                                                        CompanionEvent::refused(
                                                            result_code::NOT_HOSTING,
                                                            "This host isn't hosting streams.",
                                                        )
                                                    } else if code == "0000" {
                                                        CompanionEvent::refused(
                                                            result_code::NO_PAIR_REQUEST,
                                                            "No device is waiting to pair.",
                                                        )
                                                    } else {
                                                        CompanionEvent::CommandResult {
                                                            ok: true,
                                                            message: None,
                                                            code: None,
                                                            request_id: None,
                                                        }
                                                    }
                                                }
                                                CompanionCommand::PowerAction { action } => {
                                                    let caps = state_tx.borrow().power_capabilities;
                                                    if caps.supports(action) {
                                                        CompanionEvent::CommandResult {
                                                            ok: true,
                                                            message: None,
                                                            code: None,
                                                            request_id: None,
                                                        }
                                                    } else {
                                                        CompanionEvent::CommandResult {
                                                            ok: false,
                                                            message: Some(
                                                                "Remote power actions are disabled on this host."
                                                                    .to_owned(),
                                                            ),
                                                            code: None,
                                                            request_id: None,
                                                        }
                                                    }
                                                }
                                            }
                                        };
                                        if writer.write(&reply).await.is_err() {
                                            break;
                                        }
                                    }
                                }
                            }
                            end_session(conn, writer, reader).await;
                        }
                        _ => {
                            let _ = writer.write_raw(REFUSAL_LINE).await;
                            end_session(conn, writer, reader).await;
                        }
                    }
                });
            }
        });

        Ok(Self {
            endpoint_id,
            pairing_link,
            state_tx,
            push_tx,
            next_refusal,
            recorded_commands,
            shutdown_tx,
            endpoint,
            task: Arc::new(Mutex::new(Some(task))),
        })
    }

    #[frb(sync)]
    pub fn endpoint_id(&self) -> String {
        self.endpoint_id.clone()
    }

    #[frb(sync)]
    pub fn pairing_link(&self) -> String {
        self.pairing_link.clone()
    }

    /// Pushes an unsolicited [`CompanionEvent::State`] update immediately to
    /// all connected `Purpose::Control` sessions.
    pub async fn push_state(&self, state: InstanceState) -> Result<(), String> {
        self.state_tx.send_replace(state.clone());
        let _ = self.push_tx.send(state);
        Ok(())
    }

    /// Configures the next received control command to reply with
    /// `CommandResult { ok: false, message }`.
    pub async fn set_next_refusal(&self, message: Option<String>) -> Result<(), String> {
        if let Ok(mut guard) = self.next_refusal.lock() {
            *guard = message;
        }
        Ok(())
    }

    /// Returns the compact JSON wire strings of all commands received so far.
    pub async fn recorded_commands(&self) -> Vec<String> {
        self.recorded_commands
            .lock()
            .map(|guard| guard.clone())
            .unwrap_or_default()
    }

    /// Shuts down the loopback mock host endpoint cleanly.
    pub async fn shutdown(&self) -> Result<(), String> {
        let _ = self.shutdown_tx.send(true);
        self.endpoint.close().await;
        if let Some(task) = self.task.lock().await.take() {
            let _ = task.await;
        }
        Ok(())
    }
}

struct LoadedVaultState {
    vault: Arc<KeystoreVault>,
    peer_store: Option<Arc<PeerMetadataStore>>,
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
    let vault = KeystoreVault::open_encrypted_file(&vault_dir, master_key)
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
    let peer_store = PeerMetadataStore::open_in_dir(&vault_dir)
        .ok()
        .map(Arc::new);
    Ok(LoadedVaultState {
        vault: Arc::new(vault),
        peer_store,
        secret_key,
        paired_peers,
    })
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
        wol_macs: Vec::new(),
        power_capabilities: PowerCapabilities::default(),
        can_request_install: false,
        stream_host_id: None,
        can_pair_stream: false,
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
                    wol_macs: Vec::new(),
                    power_capabilities: PowerCapabilities::default(),
                    can_request_install: false,
                    stream_host_id: None,
                    can_pair_stream: false,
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

    #[tokio::test(flavor = "multi_thread")]
    async fn handle_live_control_commands_pushes_and_forget_over_loopback() {
        use crate::protocol::CompanionGameStatus;

        let host = LoopbackMockHostHandle::spawn(
            InstanceState {
                device_name: "Living room TV".into(),
                active_account: Some("Alex".into()),
                console_mode: true,
                running_game_id: None,
                running_game_title: None,
                running_session_id: None,
                wol_macs: Vec::new(),
                power_capabilities: PowerCapabilities::default(),
                can_request_install: false,
                stream_host_id: None,
                can_pair_stream: false,
            },
            vec![CompanionGame {
                id: "hades-ii".into(),
                title: "Hades II".into(),
                platform: "PC".into(),
                source: "Steam".into(),
                status: CompanionGameStatus::Installed,
                playtime_ms: 120_000,
                favorite: false,
                last_played_at_ms: None,
                release_date: Some("2025-05-06".into()),
                genres: vec!["Roguelike".into()],
                description: "Battle beyond the Underworld.".into(),
                stream_app: None,
            }],
        )
        .await
        .unwrap();
        let host_id = host.endpoint_id();

        let client = CompanionClientHandle::bind_loopback("Phone".into())
            .await
            .unwrap();
        let summary = client.pair_with_link(host.pairing_link()).await.unwrap();
        assert_eq!(summary.endpoint_id, host_id);

        let initial = client.connect_control(host_id.clone()).await.unwrap();
        assert_eq!(initial.device_name, "Living room TV");
        assert!(initial.running_game_id.is_none());

        // Subscribe on the Rust channel directly to verify unsolicited pushes arrive immediately.
        let mut push_rx = client.control_channel(&host_id).await.subscribe();

        // Send ListGames, PadAction, SetConsoleMode, LaunchGame, StopGame, and refusal.
        let games_ev = client
            .send_control_command(
                host_id.clone(),
                CompanionCommand::ListGames {
                    offset: 0,
                    limit: 50,
                },
            )
            .await
            .unwrap();
        assert!(matches!(games_ev, CompanionEvent::Games { total: 1, .. }));

        let pad_ev = client
            .send_control_command(
                host_id.clone(),
                CompanionCommand::PadAction {
                    action: "guide".into(),
                },
            )
            .await
            .unwrap();
        assert_eq!(
            pad_ev,
            CompanionEvent::CommandResult {
                ok: true,
                message: None,
                code: None,
                request_id: None,
            }
        );

        // Push unsolicited GameStarted from desktop host and verify receipt < 500ms.
        host.push_state(InstanceState {
            device_name: "Living room TV".into(),
            active_account: Some("Alex".into()),
            console_mode: true,
            running_game_id: Some("hades-ii".into()),
            running_game_title: Some("Hades II".into()),
            running_session_id: Some("sess-9".into()),
            wol_macs: Vec::new(),
            power_capabilities: PowerCapabilities::default(),
            can_request_install: false,
            stream_host_id: None,
            can_pair_stream: false,
        })
        .await
        .unwrap();

        let pushed = tokio::time::timeout(Duration::from_millis(500), push_rx.recv())
            .await
            .unwrap()
            .unwrap();
        match pushed {
            CompanionEvent::State(state) => {
                assert_eq!(state.running_game_id.as_deref(), Some("hades-ii"));
                assert_eq!(state.running_game_title.as_deref(), Some("Hades II"));
            }
            other => panic!("expected pushed State, got {other:?}"),
        }

        // Forced refusal surfaces verbatim message.
        host.set_next_refusal(Some("Admin PIN is required on Living room TV.".into()))
            .await
            .unwrap();
        let refused = client
            .send_control_command(
                host_id.clone(),
                CompanionCommand::LaunchGame {
                    game_id: "hades-ii".into(),
                    release_id: None,
                },
            )
            .await
            .unwrap();
        assert_eq!(
            refused,
            CompanionEvent::CommandResult {
                ok: false,
                message: Some("Admin PIN is required on Living room TV.".into()),
                code: None,
                request_id: None,
            }
        );

        // Forget notifies host and removes local peer.
        client
            .forget_peer_and_notify(host_id.clone())
            .await
            .unwrap();
        assert!(client.paired_peer_ids().await.is_empty());

        client.shutdown().await.unwrap();
        host.shutdown().await.unwrap();
    }

    #[tokio::test]
    async fn suspend_notify_network_change_and_resume_restores_live_control_stream() {
        let host = LoopbackMockHostHandle::spawn(
            InstanceState {
                device_name: "Living room TV".into(),
                active_account: Some("Alex".into()),
                console_mode: true,
                running_game_id: None,
                running_game_title: None,
                running_session_id: None,
                wol_macs: Vec::new(),
                power_capabilities: PowerCapabilities::default(),
                can_request_install: false,
                stream_host_id: None,
                can_pair_stream: false,
            },
            Vec::new(),
        )
        .await
        .unwrap();
        let host_id = host.endpoint_id();

        let client = CompanionClientHandle::bind_loopback("Phone".into())
            .await
            .unwrap();
        client.pair_with_link(host.pairing_link()).await.unwrap();

        // Connect live Purpose::Control session and attach subscriber.
        let initial = client.connect_control(host_id.clone()).await.unwrap();
        assert_eq!(initial.device_name, "Living room TV");
        assert!(initial.running_game_id.is_none());

        let initial_session = client
            .control_sessions
            .lock()
            .await
            .get(&host_id)
            .cloned()
            .expect("active control session must be cached");
        assert!(!initial_session.is_closed());

        let mut push_rx = client.control_channel(&host_id).await.subscribe();

        // Suspend on mobile background: closes active QUIC stream and clears
        // cached handles while preserving paired peers and endpoint.
        client.suspend_control_sessions().await.unwrap();
        assert!(
            initial_session.is_closed(),
            "suspended control session must be closed"
        );
        assert!(
            client.control_sessions.lock().await.is_empty(),
            "no active control sessions may remain while backgrounded"
        );
        assert_eq!(client.paired_peer_ids().await, vec![host_id.clone()]);

        // Host updates state while the companion was locked / backgrounded.
        host.push_state(InstanceState {
            device_name: "Living room TV".into(),
            active_account: Some("Alex".into()),
            console_mode: true,
            running_game_id: Some("celeste".into()),
            running_game_title: Some("Celeste".into()),
            running_session_id: Some("sess-bg".into()),
            wol_macs: Vec::new(),
            power_capabilities: PowerCapabilities::default(),
            can_request_install: false,
            stream_host_id: None,
            can_pair_stream: false,
        })
        .await
        .unwrap();

        // Unlock / network transition: notify_network_change + resume_control_session
        // must restore live Purpose::Control well within 3 seconds on LAN.
        let started = tokio::time::Instant::now();
        client.notify_network_change().await.unwrap();
        let resumed = client
            .resume_control_session(host_id.clone())
            .await
            .unwrap();
        assert!(
            started.elapsed() < Duration::from_secs(3),
            "resume_control_session must restore LAN session within 3s, took {:?}",
            started.elapsed()
        );
        assert_eq!(resumed.running_game_id.as_deref(), Some("celeste"));
        assert_eq!(resumed.running_game_title.as_deref(), Some("Celeste"));

        // Verify a new live session is cached and receives unsolicited host pushes.
        let resumed_session = client
            .control_sessions
            .lock()
            .await
            .get(&host_id)
            .cloned()
            .expect("resumed control session must be cached");
        assert!(!resumed_session.is_closed());

        host.push_state(InstanceState {
            device_name: "Living room TV".into(),
            active_account: Some("Sam".into()),
            console_mode: false,
            running_game_id: Some("hades-ii".into()),
            running_game_title: Some("Hades II".into()),
            running_session_id: Some("sess-after-resume".into()),
            wol_macs: Vec::new(),
            power_capabilities: PowerCapabilities::default(),
            can_request_install: false,
            stream_host_id: None,
            can_pair_stream: false,
        })
        .await
        .unwrap();

        let pushed = tokio::time::timeout(Duration::from_millis(500), push_rx.recv())
            .await
            .expect("unsolicited push must arrive promptly after resume")
            .unwrap();
        match pushed {
            CompanionEvent::State(state) => {
                assert_eq!(state.active_account.as_deref(), Some("Sam"));
                assert_eq!(state.running_game_id.as_deref(), Some("hades-ii"));
                assert!(!state.console_mode);
            }
            other => panic!("expected pushed State after resume, got {other:?}"),
        }

        // Shutdown host and verify resume fails honestly within bounded budget.
        host.shutdown().await.unwrap();
        client.suspend_control_sessions().await.unwrap();
        let fail_started = tokio::time::Instant::now();
        let err = client
            .resume_control_session(host_id)
            .await
            .expect_err("offline host must fail resume cleanly");
        assert!(!err.is_empty());
        assert!(
            fail_started.elapsed() < Duration::from_secs(4),
            "offline resume must fail promptly instead of stalling, took {:?}",
            fail_started.elapsed()
        );

        client.shutdown().await.unwrap();
    }

    #[tokio::test(flavor = "multi_thread")]
    async fn power_actions_and_automatic_wol_mac_discovery_over_loopback_quic() {
        let vault_dir = TempApiVault::new("power_and_wol");
        let master_key = vec![0x71u8; 32];
        let companion_info = DeviceInfo {
            name: "Companion Phone".to_owned(),
            kind: DeviceKind::Handheld,
            os: DeviceOs::Linux,
        };

        let host = LoopbackMockHostHandle::spawn(
            InstanceState {
                device_name: "Living room TV".into(),
                active_account: Some("Alex".into()),
                console_mode: true,
                running_game_id: Some("hades-ii".into()),
                running_game_title: Some("Hades II".into()),
                running_session_id: Some("sess-1".into()),
                wol_macs: vec![
                    "A4-BB-6D-12-34-56".into(),
                    "00:00:00:00:00:00".into(),
                    "7c:5a:1c:90:22:04".into(),
                ],
                power_capabilities: PowerCapabilities {
                    sleep: true,
                    reboot: true,
                    shutdown: false,
                },
                can_request_install: false,
                stream_host_id: None,
                can_pair_stream: false,
            },
            Vec::new(),
        )
        .await
        .unwrap();
        let host_id = host.endpoint_id();

        let client = CompanionClientHandle::bind_loopback_with_keystore(
            vault_dir.path_string(),
            master_key.clone(),
            companion_info.clone(),
            true,
            false,
        )
        .await
        .unwrap();
        client.pair_with_link(host.pairing_link()).await.unwrap();

        let state = client.connect_control(host_id.clone()).await.unwrap();
        assert_eq!(
            state.power_capabilities,
            PowerCapabilities {
                sleep: true,
                reboot: true,
                shutdown: false,
            }
        );
        assert_eq!(state.wol_macs.len(), 3);

        // Discovered MACs are persisted automatically in PeerMetadataStore.
        let peers = client.paired_peers().await;
        assert_eq!(peers.len(), 1);
        assert_eq!(
            peers[0].wake_macs,
            vec!["a4:bb:6d:12:34:56", "7c:5a:1c:90:22:04"]
        );
        assert!(!peers[0].wake_macs_user_edited);

        // Supported power actions succeed and emit exact camelCase JSON wire frames.
        let sleep_reply = client
            .power_action(host_id.clone(), PowerAction::Sleep)
            .await
            .unwrap();
        assert_eq!(
            sleep_reply,
            CompanionEvent::CommandResult {
                ok: true,
                message: None,
                code: None,
                request_id: None,
            }
        );

        let reboot_reply = client
            .power_action(host_id.clone(), PowerAction::Reboot)
            .await
            .unwrap();
        assert_eq!(
            reboot_reply,
            CompanionEvent::CommandResult {
                ok: true,
                message: None,
                code: None,
                request_id: None,
            }
        );

        // Unsupported action receives host refusal verbatim.
        let shutdown_reply = client
            .power_action(host_id.clone(), PowerAction::Shutdown)
            .await
            .unwrap();
        assert!(matches!(
            shutdown_reply,
            CompanionEvent::CommandResult {
                ok: false,
                message: Some(_),
                code: None,
                request_id: None,
            }
        ));

        // Forced refusal message surfaces verbatim.
        host.set_next_refusal(Some(
            "Power actions are blocked while a recording is active.".into(),
        ))
        .await
        .unwrap();
        let forced_reply = client
            .power_action(host_id.clone(), PowerAction::Sleep)
            .await
            .unwrap();
        assert_eq!(
            forced_reply,
            CompanionEvent::CommandResult {
                ok: false,
                message: Some("Power actions are blocked while a recording is active.".into()),
                code: None,
                request_id: None,
            }
        );

        let recorded = host.recorded_commands().await;
        assert!(recorded.contains(&r#"{"type":"powerAction","action":"sleep"}"#.to_owned()));
        assert!(recorded.contains(&r#"{"type":"powerAction","action":"reboot"}"#.to_owned()));
        assert!(recorded.contains(&r#"{"type":"powerAction","action":"shutdown"}"#.to_owned()));

        // User-edited manual MAC override persists across restarts and is NOT
        // clobbered by subsequent InstanceState.wol_macs updates.
        let saved = client
            .set_peer_wake_macs(host_id.clone(), vec!["DE:AD:BE:EF:00:01".into()], true)
            .await
            .unwrap();
        assert_eq!(saved, vec!["de:ad:be:ef:00:01"]);

        client.shutdown().await.unwrap();

        let restarted = CompanionClientHandle::bind_loopback_with_keystore(
            vault_dir.path_string(),
            master_key,
            companion_info,
            false,
            false,
        )
        .await
        .unwrap();
        let reloaded_peers = restarted.paired_peers().await;
        assert_eq!(reloaded_peers[0].wake_macs, vec!["de:ad:be:ef:00:01"]);
        assert!(reloaded_peers[0].wake_macs_user_edited);

        // Reconnect and verify host wol_macs does not clobber user override.
        let _ = restarted.connect_control(host_id.clone()).await.unwrap();
        let after_connect = restarted.paired_peers().await;
        assert_eq!(after_connect[0].wake_macs, vec!["de:ad:be:ef:00:01"]);
        assert!(after_connect[0].wake_macs_user_edited);

        restarted.shutdown().await.unwrap();
        host.shutdown().await.unwrap();
    }

    #[tokio::test(flavor = "multi_thread")]
    async fn request_install_validates_unwraps_and_reports_host_results_over_loopback_quic() {
        let vault_dir = TempApiVault::new("request_install");
        let mut state = empty_state("Living room TV".into());
        state.can_request_install = true;
        let host = LoopbackMockHostHandle::spawn(state.clone(), Vec::new())
            .await
            .unwrap();
        let host_id = host.endpoint_id();
        let client = CompanionClientHandle::bind_loopback_with_keystore(
            vault_dir.path_string(),
            vec![0x72u8; 32],
            DeviceInfo {
                name: "Companion Phone".to_owned(),
                kind: DeviceKind::Handheld,
                os: DeviceOs::Linux,
            },
            true,
            false,
        )
        .await
        .unwrap();
        client.pair_with_link(host.pairing_link()).await.unwrap();
        let connected = client.connect_control(host_id.clone()).await.unwrap();
        assert!(connected.can_request_install);

        // A caskade://install link is unwrapped before it is sent.
        let reply = client
            .request_install(
                host_id.clone(),
                "caskade://install?url=https%3A%2F%2Fexample.invalid%2Fgame.zip%3Ft%3Dsecret"
                    .into(),
            )
            .await
            .unwrap();
        match reply {
            CompanionEvent::CommandResult {
                ok: true,
                request_id: Some(request_id),
                code: None,
                ..
            } => assert!(request_id.starts_with("mock-install-")),
            other => panic!("expected a queued install, got {other:?}"),
        }

        // Local paths and file URLs never reach the host.
        for bad in [
            "file:///etc/passwd",
            "caskade://install?path=%2Fhome%2Fme%2Fgame.exe",
            "/tmp/game.zip",
        ] {
            assert!(
                client
                    .request_install(host_id.clone(), bad.into())
                    .await
                    .is_err(),
                "{bad}"
            );
        }
        let installs: Vec<String> = host
            .recorded_commands()
            .await
            .into_iter()
            .filter(|line| line.contains("requestInstall"))
            .collect();
        assert_eq!(
            installs,
            vec![
                r#"{"type":"requestInstall","url":"https://example.invalid/game.zip?t=secret"}"#
                    .to_owned()
            ]
        );

        // A host that turned install requests off refuses with a code.
        state.can_request_install = false;
        host.push_state(state).await.unwrap();
        let refused = client
            .request_install(host_id.clone(), "magnet:?xt=urn:btih:00&dn=Game".into())
            .await
            .unwrap();
        assert!(matches!(
            refused,
            CompanionEvent::CommandResult {
                ok: false,
                code: Some(ref code),
                request_id: None,
                ..
            } if code == result_code::DISABLED
        ));

        client.shutdown().await.unwrap();
        host.shutdown().await.unwrap();
    }

    #[tokio::test(flavor = "multi_thread")]
    async fn pair_stream_checks_the_code_and_reports_host_results_over_loopback_quic() {
        let vault_dir = TempApiVault::new("pair_stream");
        let mut state = empty_state("Living room TV".into());
        state.stream_host_id = Some("HOST-UNIQUE-ID".into());
        state.can_pair_stream = true;
        let host = LoopbackMockHostHandle::spawn(state.clone(), Vec::new())
            .await
            .unwrap();
        let host_id = host.endpoint_id();
        let client = CompanionClientHandle::bind_loopback_with_keystore(
            vault_dir.path_string(),
            vec![0x73u8; 32],
            DeviceInfo {
                name: "Companion Phone".to_owned(),
                kind: DeviceKind::Handheld,
                os: DeviceOs::Linux,
            },
            true,
            false,
        )
        .await
        .unwrap();
        client.pair_with_link(host.pairing_link()).await.unwrap();
        let connected = client.connect_control(host_id.clone()).await.unwrap();
        assert_eq!(connected.stream_host_id.as_deref(), Some("HOST-UNIQUE-ID"));
        assert!(connected.can_pair_stream);

        let reply = client
            .pair_stream(host_id.clone(), " 4821 ".into())
            .await
            .unwrap();
        assert!(matches!(
            reply,
            CompanionEvent::CommandResult { ok: true, .. }
        ));
        let refused = client
            .pair_stream(host_id.clone(), "0000".into())
            .await
            .unwrap();
        assert!(matches!(
            refused,
            CompanionEvent::CommandResult {
                ok: false,
                code: Some(ref code),
                ..
            } if code == result_code::NO_PAIR_REQUEST
        ));

        // Codes that aren't four digits never reach the host.
        for bad in ["", "123", "12345", "12a4"] {
            assert!(
                client
                    .pair_stream(host_id.clone(), bad.into())
                    .await
                    .is_err(),
                "{bad:?}"
            );
        }
        let sent: Vec<String> = host
            .recorded_commands()
            .await
            .into_iter()
            .filter(|line| line.contains("pairStream"))
            .collect();
        assert_eq!(
            sent,
            vec![
                r#"{"type":"pairStream","code":"4821"}"#.to_owned(),
                r#"{"type":"pairStream","code":"0000"}"#.to_owned(),
            ]
        );

        client.shutdown().await.unwrap();
        host.shutdown().await.unwrap();
    }
}
