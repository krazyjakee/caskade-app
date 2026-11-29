//! Live `iroh` QUIC client speaking `caskade/sync/1` for pairing and
//! `Purpose::Control` remote sessions.

#![forbid(unsafe_code)]

use std::collections::{BTreeSet, VecDeque};
use std::fmt;
use std::net::{Ipv4Addr, SocketAddrV4};
use std::sync::Arc;
use std::sync::atomic::{AtomicBool, AtomicU64, Ordering};
use std::time::{Duration, SystemTime};

use iroh::endpoint::{Connection, Incoming, PortmapperConfig, RecvStream, SendStream, presets};
use iroh::{Endpoint, EndpointAddr, RelayMode, SecretKey};
use serde::de::DeserializeOwned;
use serde::{Deserialize, Serialize};
use thiserror::Error;
use tokio::sync::{Mutex as AsyncMutex, Notify, broadcast, oneshot};

use crate::keystore::KeystoreVault;
use crate::lan::{LanDiscovery, NearbyDevice, SERVICE as MDNS_SERVICE};
use crate::pairing::{CodePairing, MAX_PAIR_MESSAGE_BYTES, PairMessage, clean_device_info};
use crate::peer_store::{
    PeerMetadataStore, build_endpoint_addr, extract_direct_addrs, normalise_endpoint_id,
};
use crate::protocol::{
    ALPN, CompanionCommand, CompanionEvent, DeviceInfo, InstanceState, MAX_EVENT_BYTES,
    MAX_OPENING_BYTES, Purpose,
};
use crate::ticket::{Grant, PairingLink};

const OPENING_TIMEOUT: Duration = Duration::from_secs(15);
const COMMAND_TIMEOUT: Duration = Duration::from_secs(30);
const END_WAIT: Duration = Duration::from_secs(2);
const REFUSAL_FLUSH: Duration = Duration::from_secs(2);
const FRAME_CHUNK_BYTES: usize = 1024;
const DRAIN_LIMIT_BYTES: usize = 1024 * 1024;

/// Exact wire bytes written for an admitted `caskade/sync/1` opening,
/// matching `crates/caskade-sync/src/opening.rs::ACCEPTED`.
pub const ACCEPTED_LINE: &[u8] = b"{\"answer\":\"accepted\"}\n";

/// Exact wire bytes written for every refused `caskade/sync/1` opening,
/// matching `crates/caskade-sync/src/opening.rs::REFUSAL`.
pub const REFUSAL_LINE: &[u8] = b"{\"answer\":\"refused\"}\n";

const CLOSE_DONE: u32 = 0;
const CLOSE_REFUSED: u32 = 1;
const CLOSE_DONE_REASON: &[u8] = b"done";
const CLOSE_REFUSED_REASON: &[u8] = b"refused";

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
    #[error("local storage error: {0}")]
    Storage(String),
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

/// Event emitted when a paired desktop instance opens an authenticated
/// `Purpose::Forget` session to end pairing with this companion device.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct PeerForgottenEvent {
    pub endpoint_id: String,
}

/// Outcome of forgetting a paired instance locally and notifying the peer.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum ForgetOutcome {
    /// Local grants and metadata were removed immediately and the peer
    /// accepted `Purpose::Forget` (or refused it, confirming it had already
    /// forgotten this device).
    Delivered,
    /// Local grants and metadata were removed immediately, but the peer was
    /// offline or unreachable; notification is queued for retry with the
    /// one-purpose forget grant encrypted inside [`KeystoreVault`].
    QueuedForRetry,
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

    /// Notifies the underlying `iroh` endpoint of a network interface change
    /// (for example Wi-Fi <-> cellular handoff or OS resume) so it immediately
    /// re-probes UDP sockets and direct/relay paths.
    pub async fn network_change(&self) {
        self.endpoint.network_change().await;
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
        self.open_control_with_timeout(addr, grant_out, OPENING_TIMEOUT)
            .await
    }

    /// Opens a live bidirectional `Purpose::Control` session with a custom
    /// opening timeout (used for Wake-on-LAN reachability probes).
    pub async fn open_control_with_timeout(
        &self,
        addr: EndpointAddr,
        grant_out: Grant,
        timeout: Duration,
    ) -> Result<ControlSession, ClientError> {
        let (conn, writer, reader) = self
            .open_purpose_with_timeout(addr, Purpose::Control, Some(grant_out), timeout)
            .await?;
        Ok(ControlSession {
            conn,
            writer,
            reader,
        })
    }

    /// Sends a `Purpose::Forget` notification to a peer presenting `grant_out`.
    ///
    /// Matches desktop Caskade (`crates/caskade-core/src/devices/mod.rs::tell_forgotten`):
    /// - `Accepted`: ends the session cleanly and returns `Ok(())`.
    /// - `Refused`: the peer already forgot this device; returns `Ok(())`.
    /// - Any other error (unreachable, offline, timed out): returns `Err(...)`
    ///   so the caller can queue a retry.
    pub async fn send_forget(
        &self,
        addr: EndpointAddr,
        grant_out: Grant,
    ) -> Result<(), ClientError> {
        self.send_forget_with_timeout(addr, grant_out, OPENING_TIMEOUT)
            .await
    }

    /// Same as [`CompanionClient::send_forget`] with a custom dial/opening
    /// timeout.
    pub async fn send_forget_with_timeout(
        &self,
        addr: EndpointAddr,
        grant_out: Grant,
        timeout: Duration,
    ) -> Result<(), ClientError> {
        match self
            .open_purpose_with_timeout(addr, Purpose::Forget, Some(grant_out), timeout)
            .await
        {
            Ok((conn, writer, reader)) => {
                end_session(conn, writer, reader).await;
                Ok(())
            }
            Err(ClientError::Refused) => Ok(()),
            Err(error) => Err(error),
        }
    }

    /// Accepts the next incoming QUIC connection on this companion endpoint.
    /// Returns `None` once the endpoint has been closed.
    pub async fn accept_incoming(&self) -> Option<Incoming> {
        self.endpoint.accept().await
    }

    /// Handles an incoming `caskade/sync/1` connection on this companion
    /// endpoint.
    ///
    /// Admits ONLY an authenticated `Purpose::Forget` from a paired peer
    /// presenting its exact `grant_in` (compared in constant time). Every
    /// unknown peer, revoked grant, missing grant, malformed opening, slow
    /// peer, or disallowed purpose receives the exact byte-identical refusal
    /// (`REFUSAL_LINE`) followed by QUIC close `(1, b"refused")`.
    ///
    /// On a valid `Purpose::Forget`, responds with `ACCEPTED_LINE`, deletes
    /// the peer's grants from `vault` and metadata from `peer_store`, emits
    /// [`PeerForgottenEvent`] on `forgotten_tx`, and ends the session cleanly.
    /// Returns `true` when a valid `Purpose::Forget` was processed.
    pub async fn handle_incoming_connection(
        &self,
        conn: Connection,
        vault: &KeystoreVault,
        peer_store: &PeerMetadataStore,
        forgotten_tx: &broadcast::Sender<PeerForgottenEvent>,
    ) -> bool {
        self.handle_incoming_connection_with_knock(conn, vault, peer_store, forgotten_tx, None)
            .await
    }

    pub(crate) async fn handle_incoming_connection_with_knock(
        &self,
        conn: Connection,
        vault: &KeystoreVault,
        peer_store: &PeerMetadataStore,
        forgotten_tx: &broadcast::Sender<PeerForgottenEvent>,
        knocked: Option<&Notify>,
    ) -> bool {
        let peer_id = conn.remote_id().to_string();
        let Ok(Ok((send, recv))) = tokio::time::timeout(OPENING_TIMEOUT, conn.accept_bi()).await
        else {
            conn.close(CLOSE_REFUSED.into(), CLOSE_REFUSED_REASON);
            return false;
        };

        let mut writer = FrameWriter::new(send);
        let mut reader = FrameReader::new(recv);
        let offer =
            tokio::time::timeout(OPENING_TIMEOUT, reader.read::<Offer>(MAX_OPENING_BYTES)).await;

        // Asked once; everything after this line sees only the bool so every
        // refusal takes the exact same path (mirroring caskade-sync::opening).
        let admitted = match &offer {
            Ok(Ok(offer)) if offer.purpose == Purpose::Forget => match offer.grant {
                Some(presented) => match vault.load_peer_grants(&peer_id) {
                    Ok(Some(record)) => record.grant_in.ct_eq(&presented),
                    _ => false,
                },
                None => false,
            },
            _ => false,
        };

        if !admitted {
            refuse_connection(conn, writer, reader).await;
            if let Some(notify) = knocked
                && peer_store.is_pending_forget(&peer_id).unwrap_or(false)
            {
                notify.notify_one();
            }
            return false;
        }

        if tokio::time::timeout(OPENING_TIMEOUT, writer.write_raw(ACCEPTED_LINE))
            .await
            .is_err()
        {
            conn.close(CLOSE_REFUSED.into(), CLOSE_REFUSED_REASON);
            return false;
        }

        // Revoke local credentials and remove non-secret metadata immediately
        // before ending the stream so subsequent dials are refused with zero
        // race window.
        let _ = vault.delete_peer_grants(&peer_id);
        let _ = vault.delete_pending_forget_grant(&peer_id);
        let _ = peer_store.remove_peer(&peer_id);
        let _ = peer_store.mark_forget_delivered(&peer_id);
        let _ = forgotten_tx.send(PeerForgottenEvent {
            endpoint_id: peer_id,
        });

        end_session(conn, writer, reader).await;
        true
    }

    pub(crate) async fn open_purpose(
        &self,
        addr: EndpointAddr,
        purpose: Purpose,
        grant: Option<Grant>,
    ) -> Result<(Connection, FrameWriter, FrameReader), ClientError> {
        self.open_purpose_with_timeout(addr, purpose, grant, OPENING_TIMEOUT)
            .await
    }

    pub(crate) async fn open_purpose_with_timeout(
        &self,
        addr: EndpointAddr,
        purpose: Purpose,
        grant: Option<Grant>,
        timeout: Duration,
    ) -> Result<(Connection, FrameWriter, FrameReader), ClientError> {
        let conn = tokio::time::timeout(timeout, self.endpoint.connect(addr, ALPN))
            .await
            .map_err(|_| ClientError::TimedOut)?
            .map_err(|error| ClientError::Transport(error.to_string()))?;

        let (send, recv) = match tokio::time::timeout(timeout, conn.open_bi()).await {
            Ok(Ok(streams)) => streams,
            Ok(Err(error)) => {
                conn.close(CLOSE_REFUSED.into(), CLOSE_REFUSED_REASON);
                return Err(ClientError::Transport(error.to_string()));
            }
            Err(_) => {
                conn.close(CLOSE_REFUSED.into(), CLOSE_REFUSED_REASON);
                return Err(ClientError::TimedOut);
            }
        };

        let mut writer = FrameWriter::new(send);
        let mut reader = FrameReader::new(recv);

        if let Err(error) = tokio::time::timeout(timeout, writer.write(&Offer { purpose, grant }))
            .await
            .map_err(|_| ClientError::TimedOut)
            .and_then(|res| res)
        {
            conn.close(CLOSE_REFUSED.into(), CLOSE_REFUSED_REASON);
            return Err(error);
        }

        let answer: AnswerLine =
            match tokio::time::timeout(timeout, reader.read(MAX_OPENING_BYTES)).await {
                Ok(Ok(line)) => line,
                Ok(Err(error)) => {
                    conn.close(CLOSE_REFUSED.into(), CLOSE_REFUSED_REASON);
                    return Err(error);
                }
                Err(_) => {
                    conn.close(CLOSE_REFUSED.into(), CLOSE_REFUSED_REASON);
                    return Err(ClientError::TimedOut);
                }
            };

        match answer.answer {
            Answer::Accepted => Ok((conn, writer, reader)),
            Answer::Refused => {
                conn.close(CLOSE_REFUSED.into(), CLOSE_REFUSED_REASON);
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

/// Coordinates local revocation, outgoing `Purpose::Forget` delivery (with
/// offline retry), and incoming `Purpose::Forget` acceptance across
/// [`CompanionClient`], [`KeystoreVault`], and [`PeerMetadataStore`].
#[derive(Clone)]
pub struct ForgetCoordinator {
    client: Arc<CompanionClient>,
    vault: Arc<KeystoreVault>,
    peer_store: Arc<PeerMetadataStore>,
    forgotten_tx: broadcast::Sender<PeerForgottenEvent>,
    knocked: Arc<Notify>,
    dial_timeout: Duration,
}

impl ForgetCoordinator {
    /// Creates a coordinator backed by `client`, encrypted `vault`, and
    /// non-secret `peer_store`.
    pub fn new(
        client: Arc<CompanionClient>,
        vault: Arc<KeystoreVault>,
        peer_store: Arc<PeerMetadataStore>,
    ) -> Self {
        let (forgotten_tx, _) = broadcast::channel(32);
        Self {
            client,
            vault,
            peer_store,
            forgotten_tx,
            knocked: Arc::new(Notify::new()),
            dial_timeout: OPENING_TIMEOUT,
        }
    }

    /// Overrides the dial/opening timeout used for outgoing `Purpose::Forget`
    /// attempts (useful in offline loopback tests).
    pub fn with_dial_timeout(mut self, timeout: Duration) -> Self {
        self.dial_timeout = timeout;
        self
    }

    /// Subscribes to incoming remote-forget notifications so the UI can remove
    /// the peer cleanly without deleting library data.
    pub fn subscribe_forgotten(&self) -> broadcast::Receiver<PeerForgottenEvent> {
        self.forgotten_tx.subscribe()
    }

    /// Notified whenever a previously-offline forgotten peer attempts to
    /// connect and is refused, signalling that [`Self::retry_pending_forgets`]
    /// can be attempted immediately.
    pub fn knocked_notify(&self) -> Arc<Notify> {
        Arc::clone(&self.knocked)
    }

    /// Immediately revokes local credentials and metadata for `endpoint_id`,
    /// then notifies the peer with `Purpose::Forget`.
    ///
    /// If the peer is currently offline or unreachable, the one-purpose
    /// `grant_out` is stored encrypted inside [`KeystoreVault`] (NEVER in
    /// `peers.json`) and non-secret retry metadata is queued in
    /// [`PeerMetadataStore`] for [`Self::retry_pending_forgets`].
    pub async fn forget_local_and_notify(
        &self,
        endpoint_id: &str,
    ) -> Result<ForgetOutcome, ClientError> {
        let id = normalise_endpoint_id(endpoint_id);
        let peer_record = self
            .vault
            .load_peer_grants(&id)
            .map_err(|error| ClientError::Storage(error.to_string()))?;
        let stored_meta = self
            .peer_store
            .get_peer(&id)
            .map_err(|error| ClientError::Storage(error.to_string()))?;

        // Step 1: Revoke active local grants and metadata immediately so any
        // subsequent incoming connection from this peer is refused at once.
        let _ = self
            .vault
            .delete_peer_grants(&id)
            .map_err(|error| ClientError::Storage(error.to_string()))?;
        let _ = self
            .peer_store
            .remove_peer(&id)
            .map_err(|error| ClientError::Storage(error.to_string()))?;

        let Some(record) = peer_record else {
            let _ = self.vault.delete_pending_forget_grant(&id);
            let _ = self.peer_store.mark_forget_delivered(&id);
            return Ok(ForgetOutcome::Delivered);
        };

        let mut addrs = Vec::new();
        let mut seen = BTreeSet::new();
        if let Some(meta) = stored_meta {
            for addr in meta.direct_addrs {
                if seen.insert(addr.clone()) {
                    addrs.push(addr);
                }
            }
        }
        for addr in extract_direct_addrs(&record.addr) {
            if seen.insert(addr.clone()) {
                addrs.push(addr);
            }
        }

        let target_addr = build_endpoint_addr(&id, &addrs).unwrap_or(record.addr);

        // Step 2: Attempt immediate Purpose::Forget delivery.
        match self
            .client
            .send_forget_with_timeout(target_addr, record.grant_out, self.dial_timeout)
            .await
        {
            Ok(()) => {
                let _ = self.vault.delete_pending_forget_grant(&id);
                let _ = self.peer_store.mark_forget_delivered(&id);
                Ok(ForgetOutcome::Delivered)
            }
            Err(_) => {
                // Step 3: Peer is offline/unreachable. Encrypt forget grant in
                // KeystoreVault and persist ONLY non-secret retry metadata in
                // peers.json.
                self.vault
                    .save_pending_forget_grant(&id, record.grant_out)
                    .map_err(|error| ClientError::Storage(error.to_string()))?;
                self.peer_store
                    .queue_pending_forget(&id, addrs)
                    .map_err(|error| ClientError::Storage(error.to_string()))?;
                let _ = self
                    .peer_store
                    .record_forget_attempt(&id)
                    .map_err(|error| ClientError::Storage(error.to_string()))?;
                Ok(ForgetOutcome::QueuedForRetry)
            }
        }
    }

    /// Retries all queued `Purpose::Forget` notifications. Returns the endpoint
    /// IDs that were successfully delivered (or confirmed forgotten via refusal)
    /// and cleaned up.
    pub async fn retry_pending_forgets(&self) -> Result<Vec<String>, ClientError> {
        let pending = self
            .peer_store
            .list_pending_forgets()
            .map_err(|error| ClientError::Storage(error.to_string()))?;
        let mut delivered = Vec::new();

        for item in pending {
            let grant = match self.vault.load_pending_forget_grant(&item.endpoint_id) {
                Ok(Some(grant)) => grant,
                Ok(None) | Err(_) => {
                    let _ = self.vault.delete_pending_forget_grant(&item.endpoint_id);
                    let _ = self.peer_store.mark_forget_delivered(&item.endpoint_id);
                    continue;
                }
            };
            let Some(addr) = item.endpoint_addr() else {
                let _ = self.vault.delete_pending_forget_grant(&item.endpoint_id);
                let _ = self.peer_store.mark_forget_delivered(&item.endpoint_id);
                continue;
            };

            match self
                .client
                .send_forget_with_timeout(addr, grant, self.dial_timeout)
                .await
            {
                Ok(()) => {
                    let _ = self.vault.delete_pending_forget_grant(&item.endpoint_id);
                    let _ = self.peer_store.mark_forget_delivered(&item.endpoint_id);
                    delivered.push(item.endpoint_id);
                }
                Err(_) => {
                    let _ = self.peer_store.record_forget_attempt(&item.endpoint_id);
                }
            }
        }

        Ok(delivered)
    }

    /// Spawns a background task accepting incoming `caskade/sync/1` connections
    /// on the companion endpoint and handling authenticated `Purpose::Forget`
    /// notifications until the endpoint closes.
    pub fn spawn_accept_loop(&self) -> tokio::task::JoinHandle<()> {
        let coordinator = self.clone();
        tokio::spawn(async move {
            while let Some(incoming) = coordinator.client.accept_incoming().await {
                let handler = coordinator.clone();
                tokio::spawn(async move {
                    let Ok(conn) = incoming.await else {
                        return;
                    };
                    handler
                        .client
                        .handle_incoming_connection_with_knock(
                            conn,
                            &handler.vault,
                            &handler.peer_store,
                            &handler.forgotten_tx,
                            Some(&handler.knocked),
                        )
                        .await;
                });
            }
        })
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
        self.next_event_with_timeout(COMMAND_TIMEOUT).await
    }

    /// Reads the next event or command reply from the connected instance up to
    /// `timeout`.
    pub async fn next_event_with_timeout(
        &mut self,
        timeout: Duration,
    ) -> Result<CompanionEvent, ClientError> {
        tokio::time::timeout(timeout, self.reader.read(MAX_EVENT_BYTES))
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

    /// Converts this control session into a multiplexed [`LiveControlSession`]
    /// that continuously reads asynchronous [`CompanionEvent::State`] pushes
    /// in the background while reconciling in-flight command replies cleanly.
    pub fn into_live(
        self,
        initial_state: Option<InstanceState>,
        event_tx: broadcast::Sender<CompanionEvent>,
    ) -> LiveControlSession {
        LiveControlSession::from_session(self, initial_state, event_tx)
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
enum ExpectedReply {
    State,
    GamesOrError,
    GameDetailsOrError,
    CommandResult,
}

impl ExpectedReply {
    fn for_command(command: &CompanionCommand) -> Self {
        match command {
            CompanionCommand::GetState => Self::State,
            CompanionCommand::ListGames { .. } => Self::GamesOrError,
            CompanionCommand::GetGameDetails { .. } => Self::GameDetailsOrError,
            CompanionCommand::ToggleFavourite { .. }
            | CompanionCommand::LaunchGame { .. }
            | CompanionCommand::StopGame { .. }
            | CompanionCommand::SetConsoleMode { .. }
            | CompanionCommand::PadAction { .. }
            | CompanionCommand::TypeText { .. }
            | CompanionCommand::OpenView { .. }
            | CompanionCommand::SyncNow
            | CompanionCommand::PowerAction { .. }
            | CompanionCommand::RequestInstall { .. }
            | CompanionCommand::PairStream { .. } => Self::CommandResult,
        }
    }
}

struct PendingWaiter {
    id: u64,
    expected: ExpectedReply,
    tx: oneshot::Sender<Result<CompanionEvent, ClientError>>,
}

/// Multiplexed `Purpose::Control` session with a serialised command writer and
/// a continuous background reader task.
///
/// The background reader never applies an idle read timeout so the session
/// stays open indefinitely waiting for host pushes (`GameStarted`,
/// `GameExited`, `AccountChanged`, `core.console`). Every
/// [`CompanionEvent::State`] push is broadcast immediately to all subscribers
/// without stealing in-flight `ListGames` or `CommandResult` replies.
pub struct LiveControlSession {
    conn: Connection,
    writer: Arc<AsyncMutex<FrameWriter>>,
    waiters: Arc<std::sync::Mutex<VecDeque<PendingWaiter>>>,
    latest_state: Arc<std::sync::Mutex<Option<InstanceState>>>,
    push_seq: Arc<AtomicU64>,
    closed: Arc<AtomicBool>,
    next_waiter_id: AtomicU64,
    event_tx: broadcast::Sender<CompanionEvent>,
    reader_task: tokio::task::JoinHandle<()>,
}

impl LiveControlSession {
    /// Starts the continuous background reader loop over `session`.
    pub fn from_session(
        session: ControlSession,
        initial_state: Option<InstanceState>,
        event_tx: broadcast::Sender<CompanionEvent>,
    ) -> Self {
        let ControlSession {
            conn,
            writer,
            mut reader,
        } = session;
        let writer = Arc::new(AsyncMutex::new(writer));
        let waiters = Arc::new(std::sync::Mutex::new(VecDeque::<PendingWaiter>::new()));
        let latest_state = Arc::new(std::sync::Mutex::new(initial_state));
        let push_seq = Arc::new(AtomicU64::new(0));
        let closed = Arc::new(AtomicBool::new(false));

        let reader_waiters = Arc::clone(&waiters);
        let reader_latest = Arc::clone(&latest_state);
        let reader_seq = Arc::clone(&push_seq);
        let reader_closed = Arc::clone(&closed);
        let reader_tx = event_tx.clone();

        let reader_task = tokio::spawn(async move {
            loop {
                match reader.read::<CompanionEvent>(MAX_EVENT_BYTES).await {
                    Ok(CompanionEvent::State(state)) => {
                        if let Ok(mut guard) = reader_latest.lock() {
                            *guard = Some(state.clone());
                        }
                        let event = CompanionEvent::State(state);
                        // Route explicit GetState replies directly to the
                        // waiting command without duplicating them onto the
                        // unsolicited push stream (prevents stale out-of-order
                        // replays racing against subsequent commands).
                        let waiter = reader_waiters.lock().ok().and_then(|mut queue| {
                            let pos = queue
                                .iter()
                                .position(|entry| entry.expected == ExpectedReply::State)?;
                            queue.remove(pos)
                        });
                        if let Some(waiter) = waiter {
                            let _ = waiter.tx.send(Ok(event));
                        } else {
                            reader_seq.fetch_add(1, Ordering::AcqRel);
                            let _ = reader_tx.send(event);
                        }
                    }
                    Ok(event @ CompanionEvent::Games { .. }) => {
                        let waiter = reader_waiters.lock().ok().and_then(|mut queue| {
                            let pos = queue
                                .iter()
                                .position(|entry| entry.expected == ExpectedReply::GamesOrError)?;
                            queue.remove(pos)
                        });
                        if let Some(waiter) = waiter {
                            let _ = waiter.tx.send(Ok(event));
                        }
                    }
                    Ok(event @ CompanionEvent::GameDetails(_)) => {
                        let waiter = reader_waiters.lock().ok().and_then(|mut queue| {
                            let pos = queue.iter().position(|entry| {
                                entry.expected == ExpectedReply::GameDetailsOrError
                            })?;
                            queue.remove(pos)
                        });
                        if let Some(waiter) = waiter {
                            let _ = waiter.tx.send(Ok(event));
                        }
                    }
                    Ok(event @ CompanionEvent::CommandResult { ok, .. }) => {
                        let waiter = reader_waiters.lock().ok().and_then(|mut queue| {
                            let pos = if ok {
                                queue.iter().position(|entry| {
                                    entry.expected == ExpectedReply::CommandResult
                                })?
                            } else {
                                // A host refusal/error applies to the earliest in-flight
                                // command (host processes commands in FIFO order).
                                if queue.is_empty() {
                                    return None;
                                }
                                0
                            };
                            queue.remove(pos)
                        });
                        if let Some(waiter) = waiter {
                            let _ = waiter.tx.send(Ok(event));
                        }
                    }
                    Err(error) => {
                        reader_closed.store(true, Ordering::Release);
                        let reason = match error {
                            ClientError::Malformed => "malformed event frame".to_owned(),
                            ClientError::Transport(msg) if !msg.is_empty() => msg,
                            _ => "connection closed".to_owned(),
                        };
                        drain_waiters_with_error(&reader_waiters, &reason);
                        break;
                    }
                }
            }
        });

        Self {
            conn,
            writer,
            waiters,
            latest_state,
            push_seq,
            closed,
            next_waiter_id: AtomicU64::new(1),
            event_tx,
            reader_task,
        }
    }

    /// Returns whether the underlying stream has closed.
    pub fn is_closed(&self) -> bool {
        self.closed.load(Ordering::Acquire)
    }

    /// Returns the number of live [`CompanionEvent::State`] frames received
    /// after session startup.
    pub fn push_seq(&self) -> u64 {
        self.push_seq.load(Ordering::Acquire)
    }

    /// Returns the most recently observed [`InstanceState`], if any.
    pub fn latest_state(&self) -> Option<InstanceState> {
        self.latest_state
            .lock()
            .ok()
            .and_then(|guard| guard.clone())
    }

    /// Subscribes to live [`CompanionEvent::State`] pushes emitted by the host.
    pub fn subscribe_events(&self) -> broadcast::Receiver<CompanionEvent> {
        self.event_tx.subscribe()
    }

    /// Sends `command` and waits for its matched reply with [`COMMAND_TIMEOUT`]
    /// while asynchronous [`CompanionEvent::State`] pushes continue flowing.
    pub async fn request(&self, command: &CompanionCommand) -> Result<CompanionEvent, ClientError> {
        self.request_with_timeout(command, COMMAND_TIMEOUT).await
    }

    /// Sends `command` and waits for its matched reply up to `timeout`.
    pub async fn request_with_timeout(
        &self,
        command: &CompanionCommand,
        timeout: Duration,
    ) -> Result<CompanionEvent, ClientError> {
        if self.is_closed() {
            return Err(ClientError::Transport("connection closed".into()));
        }

        let expected = ExpectedReply::for_command(command);
        let waiter_id = self.next_waiter_id.fetch_add(1, Ordering::Relaxed);
        let (tx, rx) = oneshot::channel();

        {
            let mut writer = self.writer.lock().await;
            if self.is_closed() {
                return Err(ClientError::Transport("connection closed".into()));
            }
            if let Ok(mut queue) = self.waiters.lock() {
                queue.push_back(PendingWaiter {
                    id: waiter_id,
                    expected,
                    tx,
                });
            }
            let write_res = tokio::time::timeout(timeout, writer.write(command)).await;
            match write_res {
                Ok(Ok(())) => {}
                Ok(Err(err)) => {
                    remove_waiter_by_id(&self.waiters, waiter_id);
                    self.closed.store(true, Ordering::Release);
                    drain_waiters_with_error(&self.waiters, "connection closed");
                    return Err(err);
                }
                Err(_) => {
                    remove_waiter_by_id(&self.waiters, waiter_id);
                    return Err(ClientError::TimedOut);
                }
            }
        }

        match tokio::time::timeout(timeout, rx).await {
            Ok(Ok(result)) => result,
            Ok(Err(_)) => Err(ClientError::Transport("connection closed".into())),
            Err(_) => {
                remove_waiter_by_id(&self.waiters, waiter_id);
                Err(ClientError::TimedOut)
            }
        }
    }

    /// Closes the live session and fails any pending waiters cleanly.
    pub fn close(&self) {
        self.closed.store(true, Ordering::Release);
        self.reader_task.abort();
        self.conn.close(CLOSE_DONE.into(), CLOSE_DONE_REASON);
        drain_waiters_with_error(&self.waiters, "connection closed");
    }
}

impl Drop for LiveControlSession {
    fn drop(&mut self) {
        self.close();
    }
}

fn remove_waiter_by_id(waiters: &std::sync::Mutex<VecDeque<PendingWaiter>>, id: u64) {
    if let Ok(mut queue) = waiters.lock()
        && let Some(pos) = queue.iter().position(|entry| entry.id == id)
    {
        queue.remove(pos);
    }
}

fn drain_waiters_with_error(waiters: &std::sync::Mutex<VecDeque<PendingWaiter>>, reason: &str) {
    if let Ok(mut queue) = waiters.lock() {
        while let Some(waiter) = queue.pop_front() {
            let _ = waiter
                .tx
                .send(Err(ClientError::Transport(reason.to_owned())));
        }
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
        self.write_raw(&bytes).await
    }

    pub(crate) async fn write_raw(&mut self, bytes: &[u8]) -> Result<(), ClientError> {
        self.send
            .write_all(bytes)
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
    let _ = tokio::time::timeout(END_WAIT, end_together(writer, &mut reader)).await;
    conn.close(CLOSE_DONE.into(), CLOSE_DONE_REASON);
}

/// Writes the exact byte-identical refusal line, flushes cooperatively so the
/// peer can read it, and closes the QUIC connection with `(1, b"refused")`,
/// mirroring `crates/caskade-sync/src/opening.rs::refuse` + `endpoint.rs`.
async fn refuse_connection(conn: Connection, mut writer: FrameWriter, mut reader: FrameReader) {
    let _ = tokio::time::timeout(REFUSAL_FLUSH, async {
        if writer.write_raw(REFUSAL_LINE).await.is_ok() {
            end_together(writer, &mut reader).await;
        }
    })
    .await;
    conn.close(CLOSE_REFUSED.into(), CLOSE_REFUSED_REASON);
}

async fn end_together(writer: FrameWriter, reader: &mut FrameReader) {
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
    use crate::protocol::{DeviceKind, DeviceOs, InstanceState, PowerCapabilities};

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
                    wol_macs: Vec::new(),
                    power_capabilities: PowerCapabilities::default(),
                    can_request_install: false,
                    stream_host_id: None,
                    can_pair_stream: false,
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
                    code: None,
                    request_id: None,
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
                message: None,
                code: None,
                request_id: None,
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

    struct TempTestDir(std::path::PathBuf);

    impl TempTestDir {
        fn new(label: &str) -> Self {
            use rand::Rng as _;
            let mut suffix = [0u8; 8];
            rand::rng().fill_bytes(&mut suffix);
            let dir = std::env::temp_dir().join(format!(
                "caskade_client_forget_{label}_{:016x}",
                u64::from_le_bytes(suffix)
            ));
            std::fs::create_dir_all(&dir).expect("create temp dir");
            Self(dir)
        }

        fn path(&self) -> &std::path::Path {
            &self.0
        }
    }

    impl Drop for TempTestDir {
        fn drop(&mut self) {
            let _ = std::fs::remove_dir_all(&self.0);
        }
    }

    /// Minimal loopback desktop peer speaking `caskade/sync/1` opening
    /// handshake (`Purpose::Forget` + `Purpose::Control`) with a mutable
    /// paired-peer grant map, mirroring `crates/caskade-core/src/devices`.
    struct MockDesktopPeer {
        endpoint: Endpoint,
        paired_grants: Arc<std::sync::Mutex<std::collections::HashMap<String, Grant>>>,
        forgotten_peers: Arc<std::sync::Mutex<Vec<String>>>,
        task: tokio::task::JoinHandle<()>,
    }

    impl MockDesktopPeer {
        async fn spawn(
            secret_key: SecretKey,
            port: u16,
            initial_grants: std::collections::HashMap<String, Grant>,
        ) -> Self {
            let endpoint = Endpoint::builder(presets::Minimal)
                .relay_mode(RelayMode::Disabled)
                .clear_address_lookup()
                .portmapper_config(PortmapperConfig::Disabled)
                .clear_ip_transports()
                .secret_key(secret_key)
                .alpns(vec![ALPN.to_vec()])
                .bind_addr(SocketAddrV4::new(Ipv4Addr::LOCALHOST, port))
                .expect("bind loopback")
                .bind()
                .await
                .expect("bind desktop endpoint");

            let paired_grants = Arc::new(std::sync::Mutex::new(initial_grants));
            let forgotten_peers = Arc::new(std::sync::Mutex::new(Vec::new()));

            let accept_ep = endpoint.clone();
            let grants_ref = Arc::clone(&paired_grants);
            let forgotten_ref = Arc::clone(&forgotten_peers);
            let task = tokio::spawn(async move {
                while let Some(incoming) = accept_ep.accept().await {
                    let grants_ref = Arc::clone(&grants_ref);
                    let forgotten_ref = Arc::clone(&forgotten_ref);
                    tokio::spawn(async move {
                        let Ok(conn) = incoming.await else {
                            return;
                        };
                        let peer_id = conn.remote_id().to_string();
                        let Ok((send, recv)) = conn.accept_bi().await else {
                            conn.close(CLOSE_REFUSED.into(), CLOSE_REFUSED_REASON);
                            return;
                        };
                        let mut writer = FrameWriter::new(send);
                        let mut reader = FrameReader::new(recv);
                        let offer = reader.read::<Offer>(MAX_OPENING_BYTES).await;
                        let admitted = match &offer {
                            Ok(offer)
                                if matches!(offer.purpose, Purpose::Forget | Purpose::Control) =>
                            {
                                match offer.grant {
                                    Some(presented) => grants_ref
                                        .lock()
                                        .unwrap()
                                        .get(&peer_id)
                                        .is_some_and(|expected| expected.ct_eq(&presented)),
                                    None => false,
                                }
                            }
                            _ => false,
                        };
                        if !admitted {
                            refuse_connection(conn, writer, reader).await;
                            return;
                        }
                        if writer.write_raw(ACCEPTED_LINE).await.is_err() {
                            conn.close(CLOSE_REFUSED.into(), CLOSE_REFUSED_REASON);
                            return;
                        }
                        if let Ok(offer) = offer
                            && offer.purpose == Purpose::Forget
                        {
                            grants_ref.lock().unwrap().remove(&peer_id);
                            forgotten_ref.lock().unwrap().push(peer_id);
                        }
                        end_session(conn, writer, reader).await;
                    });
                }
            });

            Self {
                endpoint,
                paired_grants,
                forgotten_peers,
                task,
            }
        }

        fn addr(&self) -> EndpointAddr {
            self.endpoint.addr()
        }

        fn bound_port(&self) -> u16 {
            self.endpoint
                .addr()
                .ip_addrs()
                .next()
                .expect("loopback ip addr")
                .port()
        }

        fn is_paired(&self, peer_id: &str) -> bool {
            self.paired_grants.lock().unwrap().contains_key(peer_id)
        }

        fn forgotten_peers(&self) -> Vec<String> {
            self.forgotten_peers.lock().unwrap().clone()
        }

        async fn shutdown(self) {
            self.endpoint.close().await;
            let _ = self.task.await;
        }
    }

    async fn send_raw_offer_and_read_answer(
        dialer: &Endpoint,
        target: EndpointAddr,
        offer: &Offer,
    ) -> Vec<u8> {
        let conn = dialer.connect(target, ALPN).await.expect("connect");
        let (send, recv) = conn.open_bi().await.expect("open_bi");
        let mut writer = FrameWriter::new(send);
        let mut reader = FrameReader::new(recv);
        writer.write(offer).await.expect("write offer");
        // Keep the send stream open until the answer line is read (matching
        // desktop caskade-sync::opening::offer + end_together semantics).
        let mut line = reader.read_line(MAX_OPENING_BYTES).await.expect("read");
        line.push(b'\n');
        writer.finish();
        conn.close(CLOSE_DONE.into(), CLOSE_DONE_REASON);
        line
    }

    #[test]
    fn opening_answer_lines_match_desktop_caskade_byte_for_byte() {
        let mut accepted = serde_json::to_vec(&AnswerLine {
            answer: Answer::Accepted,
        })
        .unwrap();
        accepted.push(b'\n');
        assert_eq!(accepted, ACCEPTED_LINE);

        let mut refused = serde_json::to_vec(&AnswerLine {
            answer: Answer::Refused,
        })
        .unwrap();
        refused.push(b'\n');
        assert_eq!(refused, REFUSAL_LINE);
    }

    #[tokio::test]
    async fn outgoing_forget_removes_grants_immediately_and_both_sides_refuse_subsequently() {
        use crate::keystore::MasterKey;
        use crate::peer_store::StoredPeerMetadata;

        let dir = TempTestDir::new("outgoing");
        let phone_secret = SecretKey::generate();
        let desktop_secret = SecretKey::generate();
        let phone_id = phone_secret.public().to_string();
        let desktop_id = desktop_secret.public().to_string();

        // grant_in: desktop presents to phone; grant_out: phone presents to desktop.
        let grant_in = Grant::generate();
        let grant_out = Grant::generate();

        let desktop = MockDesktopPeer::spawn(
            desktop_secret,
            0,
            std::collections::HashMap::from([(phone_id.clone(), grant_out)]),
        )
        .await;
        let desktop_addr = desktop.addr();

        let client = Arc::new(
            CompanionClient::bind_loopback(
                phone_secret,
                DeviceInfo {
                    name: "Phone".into(),
                    kind: DeviceKind::Handheld,
                    os: DeviceOs::Linux,
                },
            )
            .await
            .unwrap(),
        );
        let vault = Arc::new(
            KeystoreVault::open_encrypted_file(dir.path(), MasterKey::generate()).unwrap(),
        );
        let peer_store = Arc::new(PeerMetadataStore::open_in_dir(dir.path()).unwrap());

        let paired = PairedPeer {
            endpoint_id: desktop_id.clone(),
            info: DeviceInfo {
                name: "Living room TV".into(),
                kind: DeviceKind::Tv,
                os: DeviceOs::Linux,
            },
            addr: desktop_addr.clone(),
            grant_in,
            grant_out,
        };
        vault.save_peer_grants(&paired).unwrap();
        peer_store
            .upsert_peer(StoredPeerMetadata::from_paired_peer(
                &paired,
                1_700_000_000_000,
            ))
            .unwrap();

        let coordinator = ForgetCoordinator::new(
            Arc::clone(&client),
            Arc::clone(&vault),
            Arc::clone(&peer_store),
        );
        let accept_task = coordinator.spawn_accept_loop();

        // Phone forgets desktop.
        let outcome = coordinator
            .forget_local_and_notify(&desktop_id)
            .await
            .unwrap();
        assert_eq!(outcome, ForgetOutcome::Delivered);

        // Phone immediately removed local grants, metadata, and has no pending forget.
        assert!(vault.load_peer_grants(&desktop_id).unwrap().is_none());
        assert!(
            vault
                .load_pending_forget_grant(&desktop_id)
                .unwrap()
                .is_none()
        );
        assert!(peer_store.get_peer(&desktop_id).unwrap().is_none());
        assert!(peer_store.list_pending_forgets().unwrap().is_empty());

        // Desktop received Purpose::Forget and removed phone cleanly.
        assert!(!desktop.is_paired(&phone_id));
        assert_eq!(desktop.forgotten_peers(), vec![phone_id.clone()]);

        // Both sides now refuse any subsequent connection with byte-identical Refused.
        let phone_retry = client.open_control(desktop_addr.clone(), grant_out).await;
        assert!(matches!(phone_retry, Err(ClientError::Refused)));

        let desktop_retry_wire = send_raw_offer_and_read_answer(
            &desktop.endpoint,
            client.addr(),
            &Offer {
                purpose: Purpose::Forget,
                grant: Some(grant_in),
            },
        )
        .await;
        assert_eq!(desktop_retry_wire, REFUSAL_LINE);

        client.close().await;
        let _ = accept_task.await;
        desktop.shutdown().await;
    }

    #[tokio::test]
    async fn offline_forget_queues_pending_with_encrypted_grant_and_retries_when_online() {
        use crate::keystore::MasterKey;
        use crate::peer_store::StoredPeerMetadata;

        let dir = TempTestDir::new("offline_retry");
        let phone_secret = SecretKey::generate();
        let desktop_secret = SecretKey::generate();
        let phone_id = phone_secret.public().to_string();
        let desktop_id = desktop_secret.public().to_string();

        let grant_in = Grant::generate();
        let grant_out = Grant::generate();
        let grant_in_hex = grant_in.to_hex();
        let grant_out_hex = grant_out.to_hex();

        // Start desktop to claim a loopback port, then shut it down so it is offline.
        let initial_desktop = MockDesktopPeer::spawn(
            desktop_secret.clone(),
            0,
            std::collections::HashMap::from([(phone_id.clone(), grant_out)]),
        )
        .await;
        let desktop_addr = initial_desktop.addr();
        let desktop_port = initial_desktop.bound_port();
        initial_desktop.shutdown().await;

        let client = Arc::new(
            CompanionClient::bind_loopback(
                phone_secret,
                DeviceInfo {
                    name: "Phone".into(),
                    kind: DeviceKind::Handheld,
                    os: DeviceOs::Linux,
                },
            )
            .await
            .unwrap(),
        );
        let vault = Arc::new(
            KeystoreVault::open_encrypted_file(dir.path(), MasterKey::generate()).unwrap(),
        );
        let peer_store = Arc::new(PeerMetadataStore::open_in_dir(dir.path()).unwrap());

        let paired = PairedPeer {
            endpoint_id: desktop_id.clone(),
            info: DeviceInfo {
                name: "Den PC".into(),
                kind: DeviceKind::Desktop,
                os: DeviceOs::Windows,
            },
            addr: desktop_addr.clone(),
            grant_in,
            grant_out,
        };
        vault.save_peer_grants(&paired).unwrap();
        peer_store
            .upsert_peer(StoredPeerMetadata::from_paired_peer(
                &paired,
                1_700_000_000_000,
            ))
            .unwrap();

        let coordinator = ForgetCoordinator::new(
            Arc::clone(&client),
            Arc::clone(&vault),
            Arc::clone(&peer_store),
        )
        .with_dial_timeout(Duration::from_millis(350));

        // Desktop is offline: forget removes local state immediately and queues retry.
        let outcome = coordinator
            .forget_local_and_notify(&desktop_id)
            .await
            .unwrap();
        assert_eq!(outcome, ForgetOutcome::QueuedForRetry);

        // Local active grants & metadata are gone immediately.
        assert!(vault.load_peer_grants(&desktop_id).unwrap().is_none());
        assert!(peer_store.get_peer(&desktop_id).unwrap().is_none());

        // Encrypted pending forget grant is in KeystoreVault, NEVER in peers.json.
        assert_eq!(
            vault.load_pending_forget_grant(&desktop_id).unwrap(),
            Some(grant_out)
        );
        let pending = peer_store.list_pending_forgets().unwrap();
        assert_eq!(pending.len(), 1);
        assert_eq!(pending[0].endpoint_id, desktop_id);
        assert_eq!(pending[0].attempts, 1);

        let raw_peers_json = std::fs::read_to_string(peer_store.path()).unwrap();
        assert!(!raw_peers_json.contains(&grant_in_hex));
        assert!(!raw_peers_json.contains(&grant_out_hex));
        assert!(!raw_peers_json.to_ascii_lowercase().contains("grant"));

        // Desktop comes back online at its known loopback port with the same identity.
        let desktop_back = MockDesktopPeer::spawn(
            desktop_secret,
            desktop_port,
            std::collections::HashMap::from([(phone_id.clone(), grant_out)]),
        )
        .await;

        let delivered = coordinator.retry_pending_forgets().await.unwrap();
        assert_eq!(delivered, vec![desktop_id.clone()]);

        // Pending forget metadata AND encrypted pending forget grant are scrubbed.
        assert!(peer_store.list_pending_forgets().unwrap().is_empty());
        assert!(
            vault
                .load_pending_forget_grant(&desktop_id)
                .unwrap()
                .is_none()
        );
        // Desktop received Purpose::Forget and removed phone cleanly.
        assert!(!desktop_back.is_paired(&phone_id));
        assert_eq!(desktop_back.forgotten_peers(), vec![phone_id]);

        client.close().await;
        desktop_back.shutdown().await;
    }

    #[tokio::test]
    async fn incoming_forget_from_paired_desktop_removes_peer_and_emits_event() {
        use crate::keystore::MasterKey;
        use crate::peer_store::StoredPeerMetadata;

        let dir = TempTestDir::new("incoming_forget");
        let phone_secret = SecretKey::generate();
        let desktop_secret = SecretKey::generate();
        let desktop_id = desktop_secret.public().to_string();

        let grant_in = Grant::generate();
        let grant_out = Grant::generate();

        let client = Arc::new(
            CompanionClient::bind_loopback(
                phone_secret,
                DeviceInfo {
                    name: "Phone".into(),
                    kind: DeviceKind::Handheld,
                    os: DeviceOs::Linux,
                },
            )
            .await
            .unwrap(),
        );
        let vault = Arc::new(
            KeystoreVault::open_encrypted_file(dir.path(), MasterKey::generate()).unwrap(),
        );
        let peer_store = Arc::new(PeerMetadataStore::open_in_dir(dir.path()).unwrap());

        let desktop_client = CompanionClient::bind_loopback(
            desktop_secret,
            DeviceInfo {
                name: "Living room TV".into(),
                kind: DeviceKind::Tv,
                os: DeviceOs::Linux,
            },
        )
        .await
        .unwrap();

        let paired = PairedPeer {
            endpoint_id: desktop_id.clone(),
            info: DeviceInfo {
                name: "Living room TV".into(),
                kind: DeviceKind::Tv,
                os: DeviceOs::Linux,
            },
            addr: desktop_client.addr(),
            grant_in,
            grant_out,
        };
        vault.save_peer_grants(&paired).unwrap();
        peer_store
            .upsert_peer(StoredPeerMetadata::from_paired_peer(
                &paired,
                1_700_000_000_000,
            ))
            .unwrap();

        let coordinator = ForgetCoordinator::new(
            Arc::clone(&client),
            Arc::clone(&vault),
            Arc::clone(&peer_store),
        );
        let mut forgotten_rx = coordinator.subscribe_forgotten();
        let accept_task = coordinator.spawn_accept_loop();

        // Desktop opens Purpose::Forget presenting grant_in (the grant phone gave it).
        let wire_reply = send_raw_offer_and_read_answer(
            &desktop_client.endpoint,
            client.addr(),
            &Offer {
                purpose: Purpose::Forget,
                grant: Some(grant_in),
            },
        )
        .await;
        assert_eq!(wire_reply, ACCEPTED_LINE);

        // Broadcast event emitted for Dart UI.
        let event = tokio::time::timeout(Duration::from_secs(2), forgotten_rx.recv())
            .await
            .expect("receive event")
            .expect("broadcast ok");
        assert_eq!(
            event,
            PeerForgottenEvent {
                endpoint_id: desktop_id.clone(),
            }
        );

        // Peer grants and metadata were cleanly removed.
        assert!(vault.load_peer_grants(&desktop_id).unwrap().is_none());
        assert!(peer_store.get_peer(&desktop_id).unwrap().is_none());

        // Subsequent connection from the same desktop receives byte-identical Refused.
        let second_reply = send_raw_offer_and_read_answer(
            &desktop_client.endpoint,
            client.addr(),
            &Offer {
                purpose: Purpose::Forget,
                grant: Some(grant_in),
            },
        )
        .await;
        assert_eq!(second_reply, REFUSAL_LINE);

        client.close().await;
        let _ = accept_task.await;
        desktop_client.shutdown().await;
    }

    #[tokio::test]
    async fn incoming_unknown_wrong_grant_and_disallowed_purpose_receive_byte_identical_refusal() {
        use crate::keystore::MasterKey;
        use crate::peer_store::StoredPeerMetadata;

        let dir = TempTestDir::new("refusal_cases");
        let phone_secret = SecretKey::generate();
        let paired_secret = SecretKey::generate();
        let stranger_secret = SecretKey::generate();
        let paired_id = paired_secret.public().to_string();

        let grant_in = Grant::generate();
        let grant_out = Grant::generate();

        let client = Arc::new(
            CompanionClient::bind_loopback(
                phone_secret,
                DeviceInfo {
                    name: "Phone".into(),
                    kind: DeviceKind::Handheld,
                    os: DeviceOs::Linux,
                },
            )
            .await
            .unwrap(),
        );
        let vault = Arc::new(
            KeystoreVault::open_encrypted_file(dir.path(), MasterKey::generate()).unwrap(),
        );
        let peer_store = Arc::new(PeerMetadataStore::open_in_dir(dir.path()).unwrap());

        let paired_peer_ep = CompanionClient::bind_loopback(
            paired_secret,
            DeviceInfo {
                name: "Living room TV".into(),
                kind: DeviceKind::Tv,
                os: DeviceOs::Linux,
            },
        )
        .await
        .unwrap();
        let stranger_ep = CompanionClient::bind_loopback(
            stranger_secret,
            DeviceInfo {
                name: "Stranger".into(),
                kind: DeviceKind::Desktop,
                os: DeviceOs::Linux,
            },
        )
        .await
        .unwrap();

        let paired = PairedPeer {
            endpoint_id: paired_id.clone(),
            info: DeviceInfo {
                name: "Living room TV".into(),
                kind: DeviceKind::Tv,
                os: DeviceOs::Linux,
            },
            addr: paired_peer_ep.addr(),
            grant_in,
            grant_out,
        };
        vault.save_peer_grants(&paired).unwrap();
        peer_store
            .upsert_peer(StoredPeerMetadata::from_paired_peer(
                &paired,
                1_700_000_000_000,
            ))
            .unwrap();

        let coordinator = ForgetCoordinator::new(
            Arc::clone(&client),
            Arc::clone(&vault),
            Arc::clone(&peer_store),
        );
        let mut forgotten_rx = coordinator.subscribe_forgotten();
        let accept_task = coordinator.spawn_accept_loop();

        // 1. Unknown peer with Purpose::Forget + grant.
        let r1 = send_raw_offer_and_read_answer(
            &stranger_ep.endpoint,
            client.addr(),
            &Offer {
                purpose: Purpose::Forget,
                grant: Some(grant_in),
            },
        )
        .await;
        assert_eq!(r1, REFUSAL_LINE);

        // 2. Paired peer with Purpose::Forget + wrong grant.
        let r2 = send_raw_offer_and_read_answer(
            &paired_peer_ep.endpoint,
            client.addr(),
            &Offer {
                purpose: Purpose::Forget,
                grant: Some(Grant::generate()),
            },
        )
        .await;
        assert_eq!(r2, REFUSAL_LINE);

        // 3. Paired peer with Purpose::Forget + missing grant.
        let r3 = send_raw_offer_and_read_answer(
            &paired_peer_ep.endpoint,
            client.addr(),
            &Offer {
                purpose: Purpose::Forget,
                grant: None,
            },
        )
        .await;
        assert_eq!(r3, REFUSAL_LINE);

        // 4. Paired peer with disallowed Purpose::Control + valid grant.
        let r4 = send_raw_offer_and_read_answer(
            &paired_peer_ep.endpoint,
            client.addr(),
            &Offer {
                purpose: Purpose::Control,
                grant: Some(grant_in),
            },
        )
        .await;
        assert_eq!(r4, REFUSAL_LINE);

        // Every refusal was byte-for-byte identical, and paired peer stayed intact.
        assert_eq!(r1, r2);
        assert_eq!(r2, r3);
        assert_eq!(r3, r4);
        assert!(vault.load_peer_grants(&paired_id).unwrap().is_some());
        assert!(peer_store.get_peer(&paired_id).unwrap().is_some());
        assert!(forgotten_rx.try_recv().is_err());

        client.close().await;
        let _ = accept_task.await;
        paired_peer_ep.shutdown().await;
        stranger_ep.shutdown().await;
    }

    #[tokio::test]
    async fn live_control_session_delivers_async_state_pushes_alongside_in_flight_commands() {
        use crate::protocol::{CompanionGame, CompanionGameStatus};

        let grant = Grant::generate();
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

        let host_task = tokio::spawn(async move {
            let incoming = host.accept().await.unwrap();
            let conn = incoming.await.unwrap();
            let (send, recv) = conn.accept_bi().await.unwrap();
            let mut writer = FrameWriter::new(send);
            let mut reader = FrameReader::new(recv);

            let offer: Offer = reader.read(MAX_OPENING_BYTES).await.unwrap();
            assert_eq!(offer.purpose, Purpose::Control);
            assert_eq!(offer.grant, Some(grant));
            writer.write_raw(ACCEPTED_LINE).await.unwrap();

            // 1. Send initial state.
            writer
                .write(&CompanionEvent::State(InstanceState {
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
                }))
                .await
                .unwrap();

            // 2. Receive ListGames, push an unsolicited State BEFORE replying with Games!
            let cmd1: CompanionCommand = reader.read(4096).await.unwrap();
            assert!(matches!(cmd1, CompanionCommand::ListGames { .. }));

            writer
                .write(&CompanionEvent::State(InstanceState {
                    device_name: "Living room TV".into(),
                    active_account: Some("Alex".into()),
                    console_mode: true,
                    running_game_id: Some("celeste".into()),
                    running_game_title: Some("Celeste".into()),
                    running_session_id: Some("sess-42".into()),
                    wol_macs: Vec::new(),
                    power_capabilities: PowerCapabilities::default(),
                    can_request_install: false,
                    stream_host_id: None,
                    can_pair_stream: false,
                }))
                .await
                .unwrap();

            writer
                .write(&CompanionEvent::Games {
                    games: vec![CompanionGame {
                        id: "celeste".into(),
                        title: "Celeste".into(),
                        platform: "PC".into(),
                        source: "GOG".into(),
                        status: CompanionGameStatus::Installed,
                        playtime_ms: 60_000,
                        favorite: true,
                        last_played_at_ms: None,
                        release_date: Some("2018-01-25".into()),
                        genres: vec!["Platformer".into()],
                        description: "Climb Celeste Mountain.".into(),
                        stream_app: None,
                    }],
                    total: 1,
                })
                .await
                .unwrap();

            // 3. Receive PadAction, push GameExited State BEFORE replying CommandResult!
            let cmd2: CompanionCommand = reader.read(4096).await.unwrap();
            assert_eq!(
                cmd2,
                CompanionCommand::PadAction {
                    action: "guide".into(),
                }
            );
            writer
                .write(&CompanionEvent::State(InstanceState {
                    device_name: "Living room TV".into(),
                    active_account: Some("Sam".into()),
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
            writer
                .write(&CompanionEvent::CommandResult {
                    ok: true,
                    message: None,
                    code: None,
                    request_id: None,
                })
                .await
                .unwrap();

            // 4. Receive GetState and reply with current State.
            let cmd3: CompanionCommand = reader.read(4096).await.unwrap();
            assert_eq!(cmd3, CompanionCommand::GetState);
            writer
                .write(&CompanionEvent::State(InstanceState {
                    device_name: "Living room TV".into(),
                    active_account: Some("Sam".into()),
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

            tokio::time::sleep(Duration::from_millis(50)).await;
            host.close().await;
        });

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

        let mut raw_session = client.open_control(host_addr, grant).await.unwrap();
        let initial = match raw_session.next_event().await.unwrap() {
            CompanionEvent::State(s) => s,
            other => panic!("expected initial state, got {other:?}"),
        };
        assert!(initial.running_game_id.is_none());

        let (event_tx, _) = broadcast::channel(32);
        let live = raw_session.into_live(Some(initial), event_tx);
        let mut push_rx = live.subscribe_events();

        // In-flight ListGames receives Games cleanly while async GameStarted push arrives on push_rx.
        let games_reply = live
            .request(&CompanionCommand::ListGames {
                offset: 0,
                limit: 50,
            })
            .await
            .unwrap();
        match games_reply {
            CompanionEvent::Games { games, total } => {
                assert_eq!(total, 1);
                assert_eq!(games[0].id, "celeste");
            }
            other => panic!("expected Games reply, got {other:?}"),
        }

        let push1 = tokio::time::timeout(Duration::from_millis(500), push_rx.recv())
            .await
            .unwrap()
            .unwrap();
        match push1 {
            CompanionEvent::State(state) => {
                assert_eq!(state.running_game_id.as_deref(), Some("celeste"));
                assert_eq!(state.running_game_title.as_deref(), Some("Celeste"));
            }
            other => panic!("expected State push, got {other:?}"),
        }

        // In-flight PadAction receives CommandResult cleanly while async GameExited + AccountChanged push arrives.
        let pad_reply = live
            .request(&CompanionCommand::PadAction {
                action: "guide".into(),
            })
            .await
            .unwrap();
        assert_eq!(
            pad_reply,
            CompanionEvent::CommandResult {
                ok: true,
                message: None,
                code: None,
                request_id: None,
            }
        );

        let push2 = tokio::time::timeout(Duration::from_millis(500), push_rx.recv())
            .await
            .unwrap()
            .unwrap();
        match push2 {
            CompanionEvent::State(state) => {
                assert!(state.running_game_id.is_none());
                assert_eq!(state.active_account.as_deref(), Some("Sam"));
                assert!(!state.console_mode);
            }
            other => panic!("expected State push, got {other:?}"),
        }

        // Explicit GetState satisfies its waiter cleanly without duplicating an unsolicited push.
        let state_reply = live.request(&CompanionCommand::GetState).await.unwrap();
        assert!(matches!(state_reply, CompanionEvent::State(_)));
        assert!(push_rx.try_recv().is_err());

        live.close();
        client.shutdown().await;
        host_task.await.unwrap();
    }

    #[tokio::test]
    async fn live_control_session_fails_pending_waiters_when_host_closes_stream() {
        let grant = Grant::generate();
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

        let host_task = tokio::spawn(async move {
            let incoming = host.accept().await.unwrap();
            let conn = incoming.await.unwrap();
            let (send, recv) = conn.accept_bi().await.unwrap();
            let mut writer = FrameWriter::new(send);
            let mut reader = FrameReader::new(recv);
            let _offer: Offer = reader.read(MAX_OPENING_BYTES).await.unwrap();
            writer.write_raw(ACCEPTED_LINE).await.unwrap();
            writer
                .write(&CompanionEvent::State(InstanceState {
                    device_name: "Den PC".into(),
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
                }))
                .await
                .unwrap();
            // Read command then drop connection without replying.
            let _cmd: CompanionCommand = reader.read(4096).await.unwrap();
            writer.finish();
            conn.close(CLOSE_DONE.into(), CLOSE_DONE_REASON);
            host.close().await;
        });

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

        let mut raw_session = client.open_control(host_addr, grant).await.unwrap();
        let initial = match raw_session.next_event().await.unwrap() {
            CompanionEvent::State(s) => s,
            other => panic!("expected initial state, got {other:?}"),
        };
        let (event_tx, _) = broadcast::channel(8);
        let live = raw_session.into_live(Some(initial), event_tx);

        let err = live
            .request(&CompanionCommand::SyncNow)
            .await
            .expect_err("closed stream must fail in-flight waiter");
        assert!(matches!(err, ClientError::Transport(_)));
        assert!(live.is_closed());

        live.close();
        client.shutdown().await;
        host_task.await.unwrap();
    }

    #[tokio::test]
    async fn network_change_preserves_endpoint_and_reopens_control_quickly() {
        let grant = Grant::generate();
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

        let host_task = tokio::spawn(async move {
            for session_index in 0..2u32 {
                let incoming = host.accept().await.unwrap();
                let conn = incoming.await.unwrap();
                let (send, recv) = conn.accept_bi().await.unwrap();
                let mut writer = FrameWriter::new(send);
                let mut reader = FrameReader::new(recv);
                let offer: Offer = reader.read(MAX_OPENING_BYTES).await.unwrap();
                assert_eq!(offer.purpose, Purpose::Control);
                assert_eq!(offer.grant, Some(grant));
                writer.write_raw(ACCEPTED_LINE).await.unwrap();
                writer
                    .write(&CompanionEvent::State(InstanceState {
                        device_name: format!("Living room TV #{session_index}"),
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
                    }))
                    .await
                    .unwrap();
                let _ = reader.read::<CompanionCommand>(4096).await;
            }
            host.close().await;
        });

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

        let mut first = client
            .open_control_with_timeout(host_addr.clone(), grant, Duration::from_secs(2))
            .await
            .unwrap();
        match first
            .next_event_with_timeout(Duration::from_secs(2))
            .await
            .unwrap()
        {
            CompanionEvent::State(state) => assert_eq!(state.device_name, "Living room TV #0"),
            other => panic!("expected State, got {other:?}"),
        }
        first.close();

        // Simulate mobile interface transition + resume reconnect within 3s.
        let started = tokio::time::Instant::now();
        client.network_change().await;
        let mut second = client
            .open_control_with_timeout(host_addr, grant, Duration::from_secs(2))
            .await
            .unwrap();
        match second
            .next_event_with_timeout(Duration::from_secs(2))
            .await
            .unwrap()
        {
            CompanionEvent::State(state) => assert_eq!(state.device_name, "Living room TV #1"),
            other => panic!("expected State, got {other:?}"),
        }
        assert!(
            started.elapsed() < Duration::from_secs(3),
            "reconnecting after network_change must complete well within 3s"
        );

        second.close();
        client.shutdown().await;
        host_task.await.unwrap();
    }
}
