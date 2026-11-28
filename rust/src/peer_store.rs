//! Non-secret local persistence for paired Caskade instance metadata and
//! queued `Purpose::Forget` retry records.
//!
//! Security contract:
//! - `peers.json` stores ONLY non-secret device metadata (endpoint ID, display
//!   name, kind, OS, last known direct/relay addresses, Wake-on-LAN MACs, last
//!   sync time, pairing timestamp) and non-secret pending-forget metadata
//!   (endpoint ID, addresses, queue timestamp, attempt count).
//! - Capability grants (`grant_in`, `grant_out`, and temporary pending-forget
//!   `grant_out` credentials) live exclusively in [`crate::keystore::KeystoreVault`]
//!   and NEVER appear in `peers.json`.
//! - Every mutation commits atomically via temp file + `sync_all()` + rename.

#![forbid(unsafe_code)]

use std::collections::{BTreeMap, BTreeSet};
use std::fs::{self, File, OpenOptions};
use std::io::{ErrorKind, Write};
use std::net::SocketAddr;
use std::path::{Path, PathBuf};
use std::sync::Mutex;
use std::time::{SystemTime, UNIX_EPOCH};

use iroh::{EndpointAddr, EndpointId, TransportAddr};
use rand::Rng as _;
use serde::{Deserialize, Serialize};
use thiserror::Error;

use crate::client::PairedPeer;
use crate::protocol::{DeviceKind, DeviceOs};
use crate::wol::format_mac_list_preserving_order;

/// Default filename for the non-secret paired instance metadata store.
pub const PEERS_FILE_NAME: &str = "peers.json";

const STORE_VERSION: u32 = 1;

/// Errors returned by [`PeerMetadataStore`].
#[derive(Debug, Error, Clone, PartialEq, Eq)]
pub enum PeerStoreError {
    #[error("peer metadata store path is invalid: {0}")]
    InvalidInput(String),
    #[error("peer metadata store is corrupted: {0}")]
    Corrupted(String),
    #[error("peer metadata store I/O error: {0}")]
    Io(String),
}

/// Non-secret metadata for a paired Caskade instance persisted in `peers.json`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct StoredPeerMetadata {
    pub endpoint_id: String,
    pub name: String,
    pub kind: DeviceKind,
    pub os: DeviceOs,
    #[serde(default)]
    pub direct_addrs: Vec<String>,
    #[serde(default)]
    pub wake_macs: Vec<String>,
    /// True when the user explicitly saved a manual Wake-on-LAN MAC override
    /// so automatic `InstanceState.wol_macs` discovery must not overwrite it.
    #[serde(default)]
    pub wake_macs_user_edited: bool,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub last_sync_ms: Option<i64>,
    pub paired_at_ms: i64,
}

impl StoredPeerMetadata {
    /// Builds non-secret metadata from a completed [`PairedPeer`], discarding
    /// `grant_in` and `grant_out`.
    pub fn from_paired_peer(peer: &PairedPeer, paired_at_ms: i64) -> Self {
        Self {
            endpoint_id: normalise_endpoint_id(&peer.endpoint_id),
            name: peer.info.name.clone(),
            kind: peer.info.kind,
            os: peer.info.os,
            direct_addrs: extract_direct_addrs(&peer.addr),
            wake_macs: Vec::new(),
            wake_macs_user_edited: false,
            last_sync_ms: None,
            paired_at_ms,
        }
    }

    /// Reconstructs an iroh [`EndpointAddr`] from this record's `endpoint_id`
    /// and stored transport addresses.
    pub fn endpoint_addr(&self) -> Option<EndpointAddr> {
        build_endpoint_addr(&self.endpoint_id, &self.direct_addrs)
    }
}

/// Non-secret retry record for a locally forgotten peer that was offline when
/// `Purpose::Forget` was first attempted.
///
/// The one-purpose outbound `grant_out` needed to authenticate `Purpose::Forget`
/// is NEVER stored here — it lives encrypted inside [`crate::keystore::KeystoreVault`].
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct PendingForget {
    pub endpoint_id: String,
    #[serde(default)]
    pub direct_addrs: Vec<String>,
    pub queued_at_ms: i64,
    #[serde(default)]
    pub attempts: u32,
}

impl PendingForget {
    /// Reconstructs an iroh [`EndpointAddr`] for retrying `Purpose::Forget`.
    pub fn endpoint_addr(&self) -> Option<EndpointAddr> {
        build_endpoint_addr(&self.endpoint_id, &self.direct_addrs)
    }
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
struct StoreFile {
    version: u32,
    #[serde(default)]
    peers: BTreeMap<String, StoredPeerMetadata>,
    #[serde(default)]
    pending_forgets: BTreeMap<String, PendingForget>,
}

impl Default for StoreFile {
    fn default() -> Self {
        Self {
            version: STORE_VERSION,
            peers: BTreeMap::new(),
            pending_forgets: BTreeMap::new(),
        }
    }
}

/// Persistent non-secret store for paired instance metadata and pending
/// `Purpose::Forget` notifications.
#[derive(Debug)]
pub struct PeerMetadataStore {
    path: PathBuf,
    state: Mutex<StoreFile>,
}

impl PeerMetadataStore {
    /// Opens (or initialises in memory until first write) a metadata store at
    /// `path` (for example `<data_dir>/peers.json`).
    pub fn open(path: impl Into<PathBuf>) -> Result<Self, PeerStoreError> {
        let path = path.into();
        if path.as_os_str().is_empty() {
            return Err(PeerStoreError::InvalidInput(
                "store path cannot be empty".to_owned(),
            ));
        }

        let state = match fs::read(&path) {
            Ok(bytes) => {
                let mut parsed: StoreFile = serde_json::from_slice(&bytes).map_err(|err| {
                    PeerStoreError::Corrupted(format!("failed to parse peer metadata JSON: {err}"))
                })?;
                if parsed.version != STORE_VERSION {
                    return Err(PeerStoreError::Corrupted(format!(
                        "unsupported peer metadata schema version {}",
                        parsed.version
                    )));
                }
                normalise_store_file(&mut parsed);
                parsed
            }
            Err(err) if err.kind() == ErrorKind::NotFound => StoreFile::default(),
            Err(err) => {
                return Err(PeerStoreError::Io(format!(
                    "failed to read peer metadata file: {err}"
                )));
            }
        };

        Ok(Self {
            path,
            state: Mutex::new(state),
        })
    }

    /// Convenience helper opening `<data_dir>/peers.json`.
    pub fn open_in_dir(data_dir: impl AsRef<Path>) -> Result<Self, PeerStoreError> {
        let dir = data_dir.as_ref();
        if dir.as_os_str().is_empty() {
            return Err(PeerStoreError::InvalidInput(
                "data directory path cannot be empty".to_owned(),
            ));
        }
        Self::open(dir.join(PEERS_FILE_NAME))
    }

    /// Returns the path to the backing `peers.json` file.
    pub fn path(&self) -> &Path {
        &self.path
    }

    /// Lists all paired instances in deterministic sorted order by endpoint ID.
    pub fn list_peers(&self) -> Result<Vec<StoredPeerMetadata>, PeerStoreError> {
        let guard = self.lock_state()?;
        Ok(guard.peers.values().cloned().collect())
    }

    /// Fetches metadata for a single paired instance by endpoint ID.
    pub fn get_peer(
        &self,
        endpoint_id: &str,
    ) -> Result<Option<StoredPeerMetadata>, PeerStoreError> {
        let id = normalise_endpoint_id(endpoint_id);
        let guard = self.lock_state()?;
        Ok(guard.peers.get(&id).cloned())
    }

    /// Inserts or updates a paired instance's non-secret metadata and clears
    /// any stale pending-forget entry for the same endpoint ID.
    pub fn upsert_peer(&self, mut meta: StoredPeerMetadata) -> Result<(), PeerStoreError> {
        let id = normalise_endpoint_id(&meta.endpoint_id);
        if id.is_empty() {
            return Err(PeerStoreError::InvalidInput(
                "peer endpoint ID cannot be empty".to_owned(),
            ));
        }
        meta.endpoint_id = id.clone();
        meta.direct_addrs = clean_strings(meta.direct_addrs);
        meta.wake_macs = clean_strings(meta.wake_macs);

        self.mutate(|store| {
            store.pending_forgets.remove(&id);
            store.peers.insert(id, meta);
        })
    }

    /// Removes a paired instance's metadata, returning the removed record if
    /// it existed.
    pub fn remove_peer(
        &self,
        endpoint_id: &str,
    ) -> Result<Option<StoredPeerMetadata>, PeerStoreError> {
        let id = normalise_endpoint_id(endpoint_id);
        self.mutate_if(|store| {
            let removed = store.peers.remove(&id);
            let changed = removed.is_some();
            (changed, removed)
        })
    }

    /// Updates `last_sync_ms` for an existing paired instance. Returns `true`
    /// if the peer existed and was updated.
    pub fn update_last_sync(
        &self,
        endpoint_id: &str,
        last_sync_ms: i64,
    ) -> Result<bool, PeerStoreError> {
        let id = normalise_endpoint_id(endpoint_id);
        self.mutate_if(|store| match store.peers.get_mut(&id) {
            Some(peer) => {
                peer.last_sync_ms = Some(last_sync_ms);
                (true, true)
            }
            None => (false, false),
        })
    }

    /// Updates the Wake-on-LAN MAC address list for an existing paired
    /// instance. Returns `true` if the peer existed and was updated.
    pub fn update_wake_macs(
        &self,
        endpoint_id: &str,
        wake_macs: Vec<String>,
    ) -> Result<bool, PeerStoreError> {
        let id = normalise_endpoint_id(endpoint_id);
        let cleaned = clean_strings(wake_macs);
        self.mutate_if(|store| match store.peers.get_mut(&id) {
            Some(peer) => {
                peer.wake_macs = cleaned;
                (true, true)
            }
            None => (false, false),
        })
    }

    /// Persists Wake-on-LAN MAC addresses automatically advertised by a
    /// connected host (`InstanceState.wol_macs`).
    ///
    /// Invalid, broadcast, all-zero, or multicast entries are discarded. If
    /// the user has explicitly saved a manual MAC override
    /// (`wake_macs_user_edited == true`), existing MACs are left untouched.
    /// Returns `true` when the persisted record changed.
    pub fn update_discovered_wake_macs(
        &self,
        endpoint_id: &str,
        raw_wol_macs: &[String],
    ) -> Result<bool, PeerStoreError> {
        let cleaned = format_mac_list_preserving_order(raw_wol_macs);
        if cleaned.is_empty() {
            return Ok(false);
        }
        let id = normalise_endpoint_id(endpoint_id);
        self.mutate_if(|store| match store.peers.get_mut(&id) {
            Some(peer) if !peer.wake_macs_user_edited && peer.wake_macs != cleaned => {
                peer.wake_macs = cleaned;
                (true, true)
            }
            _ => (false, false),
        })
    }

    /// Sets or clears a user-edited Wake-on-LAN MAC override for an existing
    /// paired instance.
    ///
    /// When `user_edited` is `true` and `cleaned` is non-empty, the MAC list
    /// is marked user-edited so automatic `InstanceState.wol_macs` updates
    /// will not overwrite it. Passing an empty list (or `user_edited == false`)
    /// clears the manual-override flag so automatic discovery can resume.
    pub fn set_peer_wake_macs(
        &self,
        endpoint_id: &str,
        raw_macs: &[String],
        user_edited: bool,
    ) -> Result<Vec<String>, PeerStoreError> {
        let cleaned = format_mac_list_preserving_order(raw_macs);
        let effective_user_edited = user_edited && !cleaned.is_empty();
        let id = normalise_endpoint_id(endpoint_id);
        let result = cleaned.clone();
        self.mutate_if(|store| match store.peers.get_mut(&id) {
            Some(peer)
                if peer.wake_macs != cleaned
                    || peer.wake_macs_user_edited != effective_user_edited =>
            {
                peer.wake_macs = cleaned;
                peer.wake_macs_user_edited = effective_user_edited;
                (true, ())
            }
            _ => (false, ()),
        })?;
        Ok(result)
    }

    /// Updates the last known direct/relay transport addresses for an existing
    /// paired instance. Returns `true` if the peer existed and was updated.
    pub fn update_direct_addrs(
        &self,
        endpoint_id: &str,
        direct_addrs: Vec<String>,
    ) -> Result<bool, PeerStoreError> {
        let id = normalise_endpoint_id(endpoint_id);
        let cleaned = clean_strings(direct_addrs);
        self.mutate_if(|store| match store.peers.get_mut(&id) {
            Some(peer) => {
                peer.direct_addrs = cleaned;
                (true, true)
            }
            None => (false, false),
        })
    }

    /// Queues a non-secret pending-forget record so an offline peer will be
    /// notified via `Purpose::Forget` once reachable again.
    pub fn queue_pending_forget(
        &self,
        endpoint_id: &str,
        direct_addrs: Vec<String>,
    ) -> Result<PendingForget, PeerStoreError> {
        let id = normalise_endpoint_id(endpoint_id);
        if id.is_empty() {
            return Err(PeerStoreError::InvalidInput(
                "pending forget endpoint ID cannot be empty".to_owned(),
            ));
        }
        let cleaned = clean_strings(direct_addrs);
        let now = now_ms();

        self.mutate(|store| {
            let entry = store
                .pending_forgets
                .entry(id.clone())
                .and_modify(|existing| {
                    if !cleaned.is_empty() {
                        existing.direct_addrs = cleaned.clone();
                    }
                })
                .or_insert_with(|| PendingForget {
                    endpoint_id: id,
                    direct_addrs: cleaned,
                    queued_at_ms: now,
                    attempts: 0,
                });
            entry.clone()
        })
    }

    /// Lists all pending forget notifications in deterministic sorted order.
    pub fn list_pending_forgets(&self) -> Result<Vec<PendingForget>, PeerStoreError> {
        let guard = self.lock_state()?;
        Ok(guard.pending_forgets.values().cloned().collect())
    }

    /// Returns whether `endpoint_id` has an undelivered pending forget entry.
    pub fn is_pending_forget(&self, endpoint_id: &str) -> Result<bool, PeerStoreError> {
        let id = normalise_endpoint_id(endpoint_id);
        let guard = self.lock_state()?;
        Ok(guard.pending_forgets.contains_key(&id))
    }

    /// Removes a pending forget entry after delivery (or peer refusal).
    pub fn mark_forget_delivered(&self, endpoint_id: &str) -> Result<bool, PeerStoreError> {
        let id = normalise_endpoint_id(endpoint_id);
        self.mutate_if(|store| {
            let removed = store.pending_forgets.remove(&id).is_some();
            (removed, removed)
        })
    }

    /// Increments the attempt counter for a pending forget record and persists
    /// it. Returns the updated attempt count, or `None` if not queued.
    pub fn record_forget_attempt(&self, endpoint_id: &str) -> Result<Option<u32>, PeerStoreError> {
        let id = normalise_endpoint_id(endpoint_id);
        self.mutate_if(|store| match store.pending_forgets.get_mut(&id) {
            Some(entry) => {
                entry.attempts = entry.attempts.saturating_add(1);
                (true, Some(entry.attempts))
            }
            None => (false, None),
        })
    }

    fn lock_state(&self) -> Result<std::sync::MutexGuard<'_, StoreFile>, PeerStoreError> {
        self.state
            .lock()
            .map_err(|_| PeerStoreError::Io("peer metadata store lock poisoned".to_owned()))
    }

    fn mutate<R>(&self, f: impl FnOnce(&mut StoreFile) -> R) -> Result<R, PeerStoreError> {
        self.mutate_if(|store| (true, f(store)))
    }

    fn mutate_if<R>(
        &self,
        f: impl FnOnce(&mut StoreFile) -> (bool, R),
    ) -> Result<R, PeerStoreError> {
        let mut guard = self.lock_state()?;
        let mut next = guard.clone();
        let (changed, output) = f(&mut next);
        if changed {
            write_store_atomic(&self.path, &next)?;
            *guard = next;
        }
        Ok(output)
    }
}

/// Normalises an endpoint ID string to canonical lowercase form.
pub fn normalise_endpoint_id(endpoint_id: &str) -> String {
    endpoint_id.trim().to_ascii_lowercase()
}

/// Formats an iroh [`TransportAddr`] into the string form persisted in
/// `peers.json`, matching desktop Caskade (`devices/endpoint.rs::addr_text`).
pub fn transport_addr_to_string(addr: &TransportAddr) -> Option<String> {
    match addr {
        TransportAddr::Ip(ip) => Some(ip.to_string()),
        TransportAddr::Relay(url) => Some(url.to_string()),
        _ => None,
    }
}

/// Parses a persisted transport address string back into an iroh
/// [`TransportAddr`], matching desktop Caskade (`devices/endpoint.rs::parse_addr`).
pub fn parse_transport_addr(text: &str) -> Option<TransportAddr> {
    let trimmed = text.trim();
    if trimmed.is_empty() {
        return None;
    }
    if let Ok(ip) = trimmed.parse::<SocketAddr>() {
        return Some(TransportAddr::Ip(ip));
    }
    trimmed.parse().ok().map(TransportAddr::Relay)
}

/// Extracts deduplicated persisted address strings from an [`EndpointAddr`].
pub fn extract_direct_addrs(addr: &EndpointAddr) -> Vec<String> {
    clean_strings(
        addr.addrs
            .iter()
            .filter_map(transport_addr_to_string)
            .collect(),
    )
}

/// Builds an [`EndpointAddr`] from a persisted endpoint ID and address list.
pub fn build_endpoint_addr(endpoint_id: &str, direct_addrs: &[String]) -> Option<EndpointAddr> {
    let peer: EndpointId = normalise_endpoint_id(endpoint_id).parse().ok()?;
    Some(EndpointAddr::from_parts(
        peer,
        direct_addrs
            .iter()
            .filter_map(|text| parse_transport_addr(text)),
    ))
}

/// Current Unix epoch time in milliseconds.
pub fn now_ms() -> i64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map_or(0, |elapsed| {
            i64::try_from(elapsed.as_millis()).unwrap_or(i64::MAX)
        })
}

fn clean_strings(items: Vec<String>) -> Vec<String> {
    let mut seen = BTreeSet::new();
    let mut out = Vec::with_capacity(items.len());
    for item in items {
        let trimmed = item.trim();
        if !trimmed.is_empty() && seen.insert(trimmed.to_owned()) {
            out.push(trimmed.to_owned());
        }
    }
    out
}

fn normalise_store_file(file: &mut StoreFile) {
    let peers = std::mem::take(&mut file.peers);
    for (_, mut meta) in peers {
        let id = normalise_endpoint_id(&meta.endpoint_id);
        if id.is_empty() {
            continue;
        }
        meta.endpoint_id = id.clone();
        meta.direct_addrs = clean_strings(meta.direct_addrs);
        meta.wake_macs = clean_strings(meta.wake_macs);
        file.peers.insert(id, meta);
    }

    let pending = std::mem::take(&mut file.pending_forgets);
    for (_, mut item) in pending {
        let id = normalise_endpoint_id(&item.endpoint_id);
        if id.is_empty() {
            continue;
        }
        item.endpoint_id = id.clone();
        item.direct_addrs = clean_strings(item.direct_addrs);
        file.pending_forgets.insert(id, item);
    }
}

fn write_store_atomic(path: &Path, store: &StoreFile) -> Result<(), PeerStoreError> {
    let parent = path
        .parent()
        .filter(|p| !p.as_os_str().is_empty())
        .unwrap_or_else(|| Path::new("."));
    ensure_private_dir(parent)?;

    let mut payload = serde_json::to_vec_pretty(store)
        .map_err(|err| PeerStoreError::Io(format!("failed to serialise peer metadata: {err}")))?;
    payload.push(b'\n');

    let mut suffix = [0u8; 8];
    rand::rng().fill_bytes(&mut suffix);
    let file_name = path
        .file_name()
        .and_then(|name| name.to_str())
        .unwrap_or(PEERS_FILE_NAME);
    let tmp_name = format!("{file_name}.tmp.{:016x}", u64::from_le_bytes(suffix));
    let tmp_path = parent.join(tmp_name);

    let write_result = (|| -> Result<(), PeerStoreError> {
        let mut file = create_private_file(&tmp_path)?;
        file.write_all(&payload)
            .map_err(|err| PeerStoreError::Io(format!("failed to write peer metadata: {err}")))?;
        file.sync_all()
            .map_err(|err| PeerStoreError::Io(format!("failed to sync peer metadata: {err}")))?;
        drop(file);
        fs::rename(&tmp_path, path)
            .map_err(|err| PeerStoreError::Io(format!("failed to commit peer metadata: {err}")))?;
        Ok(())
    })();

    if write_result.is_err() {
        let _ = fs::remove_file(&tmp_path);
    }
    write_result
}

fn ensure_private_dir(dir: &Path) -> Result<(), PeerStoreError> {
    fs::create_dir_all(dir)
        .map_err(|err| PeerStoreError::Io(format!("failed to create data directory: {err}")))?;
    #[cfg(unix)]
    {
        use std::os::unix::fs::PermissionsExt as _;
        let _ = fs::set_permissions(dir, fs::Permissions::from_mode(0o700));
    }
    Ok(())
}

fn create_private_file(path: &Path) -> Result<File, PeerStoreError> {
    let mut options = OpenOptions::new();
    options.write(true).create_new(true);
    #[cfg(unix)]
    {
        use std::os::unix::fs::OpenOptionsExt as _;
        options.mode(0o600);
    }
    options
        .open(path)
        .map_err(|err| PeerStoreError::Io(format!("failed to open temp metadata file: {err}")))
}

#[cfg(test)]
mod tests {
    use iroh::SecretKey;

    use super::*;
    use crate::keystore::{KeystoreVault, MasterKey};
    use crate::protocol::DeviceInfo;
    use crate::ticket::Grant;

    struct TempDir(PathBuf);

    impl TempDir {
        fn new(label: &str) -> Self {
            let mut suffix = [0u8; 8];
            rand::rng().fill_bytes(&mut suffix);
            let dir = std::env::temp_dir().join(format!(
                "caskade_peer_store_{label}_{:016x}",
                u64::from_le_bytes(suffix)
            ));
            fs::create_dir_all(&dir).expect("create temp dir");
            Self(dir)
        }

        fn path(&self) -> &Path {
            &self.0
        }
    }

    impl Drop for TempDir {
        fn drop(&mut self) {
            let _ = fs::remove_dir_all(&self.0);
        }
    }

    fn sample_paired_peer() -> PairedPeer {
        let id = SecretKey::generate().public();
        let addr = EndpointAddr::from_parts(
            id,
            [
                TransportAddr::Ip("192.168.1.42:4100".parse::<SocketAddr>().unwrap()),
                TransportAddr::Ip("127.0.0.1:4100".parse::<SocketAddr>().unwrap()),
            ],
        );
        PairedPeer {
            endpoint_id: id.to_string(),
            info: DeviceInfo {
                name: "Living room TV".to_owned(),
                kind: DeviceKind::Tv,
                os: DeviceOs::Linux,
            },
            addr,
            grant_in: Grant::generate(),
            grant_out: Grant::generate(),
        }
    }

    #[test]
    fn persists_and_reloads_metadata_across_restarts_with_zero_secrets() {
        let dir = TempDir::new("persist_reload");
        let peer = sample_paired_peer();
        let grant_in_hex = peer.grant_in.to_hex();
        let grant_out_hex = peer.grant_out.to_hex();

        // Store secrets exclusively in the encrypted keystore beside peers.json.
        let vault =
            KeystoreVault::open_encrypted_file(dir.path(), MasterKey::generate()).expect("vault");
        vault.save_peer_grants(&peer).expect("save grants");

        let meta_path = dir.path().join(PEERS_FILE_NAME);
        {
            let store = PeerMetadataStore::open(&meta_path).expect("open store");
            let mut meta = StoredPeerMetadata::from_paired_peer(&peer, 1_700_000_000_000);
            meta.wake_macs = vec![
                "a4:bb:6d:12:34:56".to_owned(),
                "a4:bb:6d:12:34:56".to_owned(),
            ];
            store.upsert_peer(meta).expect("upsert peer");
            assert!(
                store
                    .update_last_sync(&peer.endpoint_id, 1_700_000_060_000)
                    .expect("update last sync")
            );
            assert!(
                store
                    .update_wake_macs(
                        &peer.endpoint_id,
                        vec![
                            "a4:bb:6d:12:34:56".to_owned(),
                            "d8:bb:c1:42:10:aa".to_owned(),
                        ],
                    )
                    .expect("update wake macs")
            );
        }

        // Verify raw peers.json contains non-secret metadata and ZERO grants.
        let raw_json = fs::read_to_string(&meta_path).expect("read peers.json");
        assert!(raw_json.contains("Living room TV"));
        assert!(raw_json.contains("192.168.1.42:4100"));
        assert!(raw_json.contains("a4:bb:6d:12:34:56"));
        assert!(!raw_json.contains(&grant_in_hex));
        assert!(!raw_json.contains(&grant_out_hex));
        assert!(!raw_json.to_ascii_lowercase().contains("grant"));

        // Reopen store after simulated restart and verify every field matches.
        let reopened = PeerMetadataStore::open_in_dir(dir.path()).expect("reopen store");
        let peers = reopened.list_peers().expect("list peers");
        assert_eq!(peers.len(), 1);
        let loaded = reopened
            .get_peer(&peer.endpoint_id.to_uppercase())
            .expect("get peer")
            .expect("peer present");
        assert_eq!(loaded.endpoint_id, peer.endpoint_id);
        assert_eq!(loaded.name, "Living room TV");
        assert_eq!(loaded.kind, DeviceKind::Tv);
        assert_eq!(loaded.os, DeviceOs::Linux);
        assert_eq!(
            loaded.direct_addrs,
            vec!["127.0.0.1:4100", "192.168.1.42:4100"]
        );
        assert_eq!(
            loaded.wake_macs,
            vec!["a4:bb:6d:12:34:56", "d8:bb:c1:42:10:aa"]
        );
        assert_eq!(loaded.last_sync_ms, Some(1_700_000_060_000));
        assert_eq!(loaded.paired_at_ms, 1_700_000_000_000);
        assert_eq!(loaded.endpoint_addr().unwrap().id, peer.addr.id);
    }

    #[test]
    fn pending_forget_queue_tracks_attempts_and_never_writes_grants() {
        let dir = TempDir::new("pending_forget");
        let peer = sample_paired_peer();
        let grant_out_hex = peer.grant_out.to_hex();

        let vault =
            KeystoreVault::open_encrypted_file(dir.path(), MasterKey::generate()).expect("vault");
        vault
            .save_pending_forget_grant(&peer.endpoint_id, peer.grant_out)
            .expect("save forget grant");

        let store = PeerMetadataStore::open_in_dir(dir.path()).expect("open store");
        let queued = store
            .queue_pending_forget(&peer.endpoint_id, vec!["127.0.0.1:4100".to_owned()])
            .expect("queue pending forget");
        assert_eq!(queued.endpoint_id, peer.endpoint_id);
        assert_eq!(queued.attempts, 0);
        assert!(
            store
                .is_pending_forget(&peer.endpoint_id)
                .expect("is pending")
        );

        assert_eq!(
            store
                .record_forget_attempt(&peer.endpoint_id)
                .expect("attempt 1"),
            Some(1)
        );
        assert_eq!(
            store
                .record_forget_attempt(&peer.endpoint_id)
                .expect("attempt 2"),
            Some(2)
        );

        // Reload and verify pending forget persisted without leaking grant hex.
        let raw_json = fs::read_to_string(store.path()).expect("read peers.json");
        assert!(!raw_json.contains(&grant_out_hex));
        assert!(!raw_json.to_ascii_lowercase().contains("grant"));

        let reopened = PeerMetadataStore::open_in_dir(dir.path()).expect("reopen");
        let pending = reopened.list_pending_forgets().expect("list pending");
        assert_eq!(pending.len(), 1);
        assert_eq!(pending[0].attempts, 2);

        assert!(
            reopened
                .mark_forget_delivered(&peer.endpoint_id)
                .expect("mark delivered")
        );
        assert!(
            reopened
                .list_pending_forgets()
                .expect("list empty")
                .is_empty()
        );
    }

    #[test]
    fn upsert_clears_stale_pending_forget_and_corrupted_file_is_reported() {
        let dir = TempDir::new("upsert_and_corrupt");
        let peer = sample_paired_peer();

        let store = PeerMetadataStore::open_in_dir(dir.path()).expect("open store");
        store
            .queue_pending_forget(&peer.endpoint_id, vec!["127.0.0.1:4100".to_owned()])
            .expect("queue");
        assert_eq!(store.list_pending_forgets().unwrap().len(), 1);

        // Re-pairing supersedes an earlier pending forget.
        store
            .upsert_peer(StoredPeerMetadata::from_paired_peer(
                &peer,
                1_700_000_000_000,
            ))
            .expect("upsert");
        assert!(store.list_pending_forgets().unwrap().is_empty());

        let removed = store.remove_peer(&peer.endpoint_id).expect("remove");
        assert!(removed.is_some());
        assert!(store.get_peer(&peer.endpoint_id).unwrap().is_none());

        // Corrupted JSON surfaces explicitly instead of silently resetting.
        fs::write(store.path(), b"{not-valid-json").expect("corrupt file");
        let err = PeerMetadataStore::open(store.path()).unwrap_err();
        assert!(matches!(err, PeerStoreError::Corrupted(_)));
    }

    #[test]
    fn discovered_wol_macs_persist_without_overwriting_user_edited_override() {
        let dir = TempDir::new("wol_discovery");
        let peer = sample_paired_peer();
        let store = PeerMetadataStore::open_in_dir(dir.path()).expect("open store");
        store
            .upsert_peer(StoredPeerMetadata::from_paired_peer(
                &peer,
                1_700_000_000_000,
            ))
            .expect("upsert");

        // Auto-discovery filters invalid/broadcast MACs and preserves host order.
        let changed = store
            .update_discovered_wake_macs(
                &peer.endpoint_id,
                &[
                    "00:00:00:00:00:00".into(),
                    "A4-BB-6D-12-34-56".into(),
                    "ff:ff:ff:ff:ff:ff".into(),
                    "7c:5a:1c:90:22:04".into(),
                ],
            )
            .expect("update discovered");
        assert!(changed);
        let loaded = store.get_peer(&peer.endpoint_id).unwrap().unwrap();
        assert_eq!(
            loaded.wake_macs,
            vec!["a4:bb:6d:12:34:56", "7c:5a:1c:90:22:04"]
        );
        assert!(!loaded.wake_macs_user_edited);

        // Manual override replaces MACs and protects them from future discovery.
        let saved = store
            .set_peer_wake_macs(&peer.endpoint_id, &["DE:AD:BE:EF:00:01".into()], true)
            .expect("set manual");
        assert_eq!(saved, vec!["de:ad:be:ef:00:01"]);

        let overwritten = store
            .update_discovered_wake_macs(&peer.endpoint_id, &["12:34:56:78:9a:bc".into()])
            .expect("auto discovery ignored");
        assert!(!overwritten);

        // Reload from disk and verify override persisted.
        let reopened = PeerMetadataStore::open_in_dir(dir.path()).expect("reopen");
        let persisted = reopened.get_peer(&peer.endpoint_id).unwrap().unwrap();
        assert_eq!(persisted.wake_macs, vec!["de:ad:be:ef:00:01"]);
        assert!(persisted.wake_macs_user_edited);

        // Clearing manual override lets auto-discovery populate again.
        let cleared = reopened
            .set_peer_wake_macs(&peer.endpoint_id, &[], false)
            .expect("clear manual");
        assert!(cleared.is_empty());
        assert!(
            reopened
                .update_discovered_wake_macs(&peer.endpoint_id, &["12:34:56:78:9a:bc".into()])
                .expect("re-discover")
        );
        let updated = reopened.get_peer(&peer.endpoint_id).unwrap().unwrap();
        assert_eq!(updated.wake_macs, vec!["12:34:56:78:9a:bc"]);
        assert!(!updated.wake_macs_user_edited);
    }
}
