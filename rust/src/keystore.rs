//! Encrypted device identity and per-peer grant persistence for the Caskade
//! companion app.
//!
//! Security contract:
//! - The 32-byte ed25519 `SecretKey` and per-peer `grant_in` / `grant_out`
//!   credentials live exclusively inside Rust and OS-protected secure storage
//!   (iOS Keychain with `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly` or
//!   Android Keystore-wrapped master key + `noBackupFilesDir` encrypted vault).
//! - Secret bytes never appear in Dart models, `Debug` output, logs, error
//!   messages, or OS backups.
//! - Corrupted or unreadable keystore data is surfaced explicitly and never
//!   silently regenerated without user confirmation (mirroring desktop
//!   `Devices::create_identity`).

#![forbid(unsafe_code)]

use std::collections::{BTreeMap, BTreeSet};
use std::fmt;
use std::fs::{self, File, OpenOptions};
use std::io::{ErrorKind, Write};
use std::path::{Path, PathBuf};
use std::sync::{Arc, Mutex};

use aes_gcm::aead::{Aead, KeyInit, Payload};
use aes_gcm::{Aes256Gcm, Nonce};
use iroh::{EndpointAddr, EndpointId, SecretKey, TransportAddr};
use rand::Rng as _;
use serde::{Deserialize, Serialize};
use thiserror::Error;
use zeroize::{Zeroize, ZeroizeOnDrop};

use crate::client::PairedPeer;
use crate::protocol::DeviceInfo;
use crate::ticket::{GRANT_BYTES, Grant};

/// Byte length of the AES-256-GCM master key held in iOS Keychain / Android Keystore.
pub const MASTER_KEY_BYTES: usize = 32;

/// Byte length of an iroh ed25519 `SecretKey`.
pub const SECRET_KEY_BYTES: usize = 32;

const NONCE_BYTES: usize = 12;
const AEAD_TAG_BYTES: usize = 16;
const VAULT_MAGIC: &[u8; 8] = b"CSKVLT01";
const VAULT_FILE_NAME: &str = "vault.enc";
const IDENTITY_KEY: &str = "identity/ed25519";
const PEER_PREFIX: &str = "peer/";
const PENDING_FORGET_PREFIX: &str = "pending_forget/";

/// Errors returned by the companion keystore engine.
///
/// Messages never include key material, ciphertext, or grant bytes.
#[derive(Debug, Error, Clone, PartialEq, Eq)]
pub enum KeystoreError {
    #[error("master key must be exactly 32 bytes")]
    InvalidMasterKey,
    #[error("keystore data could not be read: {0}")]
    Corrupted(String),
    #[error("keystore storage error: {0}")]
    Io(String),
    #[error("keystore entry is invalid: {0}")]
    InvalidEntry(String),
}

/// 32-byte AES-256-GCM master key managed by iOS Keychain or Android Keystore.
///
/// Zeroized on drop and always redacted in `Debug` output.
#[derive(Clone, Zeroize, ZeroizeOnDrop)]
pub struct MasterKey([u8; MASTER_KEY_BYTES]);

impl MasterKey {
    /// Wraps a 32-byte master key array.
    pub fn from_bytes(bytes: [u8; MASTER_KEY_BYTES]) -> Self {
        Self(bytes)
    }

    /// Copies a 32-byte slice into a [`MasterKey`].
    pub fn from_slice(slice: &[u8]) -> Result<Self, KeystoreError> {
        let array: [u8; MASTER_KEY_BYTES] = slice
            .try_into()
            .map_err(|_| KeystoreError::InvalidMasterKey)?;
        Ok(Self(array))
    }

    /// Consumes a `Vec<u8>` (such as an FFI byte buffer), copying into a
    /// [`MasterKey`] and unconditionally zeroizing the input vector before
    /// returning.
    pub fn from_vec(mut bytes: Vec<u8>) -> Result<Self, KeystoreError> {
        let result = Self::from_slice(&bytes);
        bytes.zeroize();
        result
    }

    /// Generates a fresh cryptographically random 32-byte master key.
    pub fn generate() -> Self {
        let mut bytes = [0u8; MASTER_KEY_BYTES];
        rand::rng().fill_bytes(&mut bytes);
        Self(bytes)
    }

    pub(crate) fn as_bytes(&self) -> &[u8; MASTER_KEY_BYTES] {
        &self.0
    }
}

impl fmt::Debug for MasterKey {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str("MasterKey(<redacted>)")
    }
}

/// Low-level key-value secret store abstraction implemented by
/// [`EncryptedFileSecretStore`] (production) and [`MemorySecretStore`] (tests).
pub trait SecretStore: Send + Sync {
    /// Reads a secret entry by key, returning `Ok(None)` if absent.
    fn get_secret(&self, key: &str) -> Result<Option<Vec<u8>>, KeystoreError>;

    /// Atomically persists a secret entry under `key`.
    fn put_secret(&self, key: &str, value: &[u8]) -> Result<(), KeystoreError>;

    /// Deletes a secret entry by key, returning whether an entry existed.
    fn delete_secret(&self, key: &str) -> Result<bool, KeystoreError>;

    /// Lists keys beginning with `prefix` in sorted order.
    fn list_keys(&self, prefix: &str) -> Result<Vec<String>, KeystoreError>;

    /// Wipes all entries (including any corrupted on-disk state) so a fresh
    /// identity can be created after explicit user confirmation.
    fn reset(&self) -> Result<(), KeystoreError>;
}

/// In-memory [`SecretStore`] for unit and offline loopback tests.
pub struct MemorySecretStore {
    entries: Mutex<BTreeMap<String, Vec<u8>>>,
}

impl MemorySecretStore {
    pub fn new() -> Self {
        Self {
            entries: Mutex::new(BTreeMap::new()),
        }
    }
}

impl Default for MemorySecretStore {
    fn default() -> Self {
        Self::new()
    }
}

impl Drop for MemorySecretStore {
    fn drop(&mut self) {
        if let Ok(mut guard) = self.entries.lock() {
            for value in guard.values_mut() {
                value.zeroize();
            }
            guard.clear();
        }
    }
}

impl fmt::Debug for MemorySecretStore {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        let count = self.entries.lock().map(|g| g.len()).unwrap_or(0);
        f.debug_struct("MemorySecretStore")
            .field("entry_count", &count)
            .field("values", &"<redacted>")
            .finish()
    }
}

impl SecretStore for MemorySecretStore {
    fn get_secret(&self, key: &str) -> Result<Option<Vec<u8>>, KeystoreError> {
        let guard = self
            .entries
            .lock()
            .map_err(|_| KeystoreError::Io("in-memory keystore lock poisoned".to_owned()))?;
        Ok(guard.get(key).cloned())
    }

    fn put_secret(&self, key: &str, value: &[u8]) -> Result<(), KeystoreError> {
        let mut guard = self
            .entries
            .lock()
            .map_err(|_| KeystoreError::Io("in-memory keystore lock poisoned".to_owned()))?;
        if let Some(mut old) = guard.insert(key.to_owned(), value.to_vec()) {
            old.zeroize();
        }
        Ok(())
    }

    fn delete_secret(&self, key: &str) -> Result<bool, KeystoreError> {
        let mut guard = self
            .entries
            .lock()
            .map_err(|_| KeystoreError::Io("in-memory keystore lock poisoned".to_owned()))?;
        if let Some(mut old) = guard.remove(key) {
            old.zeroize();
            Ok(true)
        } else {
            Ok(false)
        }
    }

    fn list_keys(&self, prefix: &str) -> Result<Vec<String>, KeystoreError> {
        let guard = self
            .entries
            .lock()
            .map_err(|_| KeystoreError::Io("in-memory keystore lock poisoned".to_owned()))?;
        Ok(guard
            .keys()
            .filter(|k| k.starts_with(prefix))
            .cloned()
            .collect())
    }

    fn reset(&self) -> Result<(), KeystoreError> {
        let mut guard = self
            .entries
            .lock()
            .map_err(|_| KeystoreError::Io("in-memory keystore lock poisoned".to_owned()))?;
        for value in guard.values_mut() {
            value.zeroize();
        }
        guard.clear();
        Ok(())
    }
}

/// Atomic AES-256-GCM encrypted file [`SecretStore`].
///
/// Persists a `postcard`-encoded secret map to `<vault_dir>/vault.enc`
/// encrypted with a 32-byte [`MasterKey`] held in iOS Keychain or Android
/// Keystore. Every mutation uses a fresh random 96-bit nonce and commits via
/// temp-file + `sync_all()` + atomic rename.
pub struct EncryptedFileSecretStore {
    vault_dir: PathBuf,
    vault_path: PathBuf,
    master_key: MasterKey,
    io_lock: Mutex<()>,
}

impl EncryptedFileSecretStore {
    /// Opens (or prepares) an encrypted vault file in `vault_dir`.
    pub fn new(
        vault_dir: impl Into<PathBuf>,
        master_key: MasterKey,
    ) -> Result<Self, KeystoreError> {
        let vault_dir = vault_dir.into();
        if vault_dir.as_os_str().is_empty() {
            return Err(KeystoreError::Io(
                "vault directory path cannot be empty".to_owned(),
            ));
        }
        let vault_path = vault_dir.join(VAULT_FILE_NAME);
        Ok(Self {
            vault_dir,
            vault_path,
            master_key,
            io_lock: Mutex::new(()),
        })
    }

    /// Path to the encrypted vault file on disk.
    pub fn vault_path(&self) -> &Path {
        &self.vault_path
    }

    fn cipher(&self) -> Result<Aes256Gcm, KeystoreError> {
        Aes256Gcm::new_from_slice(self.master_key.as_bytes())
            .map_err(|_| KeystoreError::InvalidMasterKey)
    }

    fn read_map_locked(&self) -> Result<BTreeMap<String, Vec<u8>>, KeystoreError> {
        let raw = match fs::read(&self.vault_path) {
            Ok(bytes) => bytes,
            Err(err) if err.kind() == ErrorKind::NotFound => return Ok(BTreeMap::new()),
            Err(err) => {
                return Err(KeystoreError::Io(format!(
                    "failed to read encrypted vault: {err}"
                )));
            }
        };

        let min_len = VAULT_MAGIC.len() + NONCE_BYTES + AEAD_TAG_BYTES;
        if raw.len() < min_len {
            return Err(KeystoreError::Corrupted(
                "encrypted vault file is truncated".to_owned(),
            ));
        }

        let (magic, rest) = raw.split_at(VAULT_MAGIC.len());
        if magic != VAULT_MAGIC {
            return Err(KeystoreError::Corrupted(
                "encrypted vault header does not match expected format".to_owned(),
            ));
        }

        let (nonce_bytes, ciphertext) = rest.split_at(NONCE_BYTES);
        let cipher = self.cipher()?;
        let nonce = Nonce::from_slice(nonce_bytes);
        let mut plaintext = cipher
            .decrypt(
                nonce,
                Payload {
                    msg: ciphertext,
                    aad: VAULT_MAGIC,
                },
            )
            .map_err(|_| {
                KeystoreError::Corrupted(
                    "encrypted vault authentication failed (wrong key or tampered file)".to_owned(),
                )
            })?;

        let decoded: Result<BTreeMap<String, Vec<u8>>, _> = postcard::from_bytes(&plaintext);
        plaintext.zeroize();
        decoded.map_err(|_| {
            KeystoreError::Corrupted("encrypted vault payload is malformed".to_owned())
        })
    }

    fn write_map_locked(&self, entries: &BTreeMap<String, Vec<u8>>) -> Result<(), KeystoreError> {
        ensure_private_dir(&self.vault_dir)?;

        let mut plaintext = postcard::to_stdvec(entries).map_err(|_| {
            KeystoreError::Io("failed to serialise encrypted vault entries".to_owned())
        })?;

        let mut nonce_bytes = [0u8; NONCE_BYTES];
        rand::rng().fill_bytes(&mut nonce_bytes);
        let cipher = self.cipher()?;
        let nonce = Nonce::from_slice(&nonce_bytes);
        let ciphertext_result = cipher.encrypt(
            nonce,
            Payload {
                msg: &plaintext,
                aad: VAULT_MAGIC,
            },
        );
        plaintext.zeroize();
        let ciphertext = ciphertext_result
            .map_err(|_| KeystoreError::Io("failed to encrypt vault payload".to_owned()))?;

        let mut blob = Vec::with_capacity(VAULT_MAGIC.len() + NONCE_BYTES + ciphertext.len());
        blob.extend_from_slice(VAULT_MAGIC);
        blob.extend_from_slice(&nonce_bytes);
        blob.extend_from_slice(&ciphertext);

        atomic_write_private_file(&self.vault_dir, &self.vault_path, &blob)
    }
}

impl fmt::Debug for EncryptedFileSecretStore {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.debug_struct("EncryptedFileSecretStore")
            .field("vault_path", &self.vault_path)
            .field("master_key", &"<redacted>")
            .finish()
    }
}

impl SecretStore for EncryptedFileSecretStore {
    fn get_secret(&self, key: &str) -> Result<Option<Vec<u8>>, KeystoreError> {
        let _guard = self
            .io_lock
            .lock()
            .map_err(|_| KeystoreError::Io("keystore lock poisoned".to_owned()))?;
        let mut map = self.read_map_locked()?;
        let value = map.remove(key);
        zeroize_map(&mut map);
        Ok(value)
    }

    fn put_secret(&self, key: &str, value: &[u8]) -> Result<(), KeystoreError> {
        let _guard = self
            .io_lock
            .lock()
            .map_err(|_| KeystoreError::Io("keystore lock poisoned".to_owned()))?;
        let mut map = self.read_map_locked()?;
        if let Some(mut old) = map.insert(key.to_owned(), value.to_vec()) {
            old.zeroize();
        }
        let result = self.write_map_locked(&map);
        zeroize_map(&mut map);
        result
    }

    fn delete_secret(&self, key: &str) -> Result<bool, KeystoreError> {
        let _guard = self
            .io_lock
            .lock()
            .map_err(|_| KeystoreError::Io("keystore lock poisoned".to_owned()))?;
        let mut map = self.read_map_locked()?;
        let removed = if let Some(mut old) = map.remove(key) {
            old.zeroize();
            true
        } else {
            false
        };
        let result = if removed {
            self.write_map_locked(&map)
        } else {
            Ok(())
        };
        zeroize_map(&mut map);
        result.map(|()| removed)
    }

    fn list_keys(&self, prefix: &str) -> Result<Vec<String>, KeystoreError> {
        let _guard = self
            .io_lock
            .lock()
            .map_err(|_| KeystoreError::Io("keystore lock poisoned".to_owned()))?;
        let mut map = self.read_map_locked()?;
        let keys: Vec<String> = map
            .keys()
            .filter(|k| k.starts_with(prefix))
            .cloned()
            .collect();
        zeroize_map(&mut map);
        Ok(keys)
    }

    fn reset(&self) -> Result<(), KeystoreError> {
        let _guard = self
            .io_lock
            .lock()
            .map_err(|_| KeystoreError::Io("keystore lock poisoned".to_owned()))?;
        match fs::remove_file(&self.vault_path) {
            Ok(()) => Ok(()),
            Err(err) if err.kind() == ErrorKind::NotFound => Ok(()),
            Err(err) => Err(KeystoreError::Io(format!(
                "failed to remove corrupted vault file: {err}"
            ))),
        }
    }
}

fn zeroize_map(map: &mut BTreeMap<String, Vec<u8>>) {
    for value in map.values_mut() {
        value.zeroize();
    }
    map.clear();
}

fn ensure_private_dir(dir: &Path) -> Result<(), KeystoreError> {
    fs::create_dir_all(dir)
        .map_err(|err| KeystoreError::Io(format!("failed to create vault directory: {err}")))?;
    #[cfg(unix)]
    {
        use std::os::unix::fs::PermissionsExt as _;
        let _ = fs::set_permissions(dir, fs::Permissions::from_mode(0o700));
    }
    Ok(())
}

fn atomic_write_private_file(
    dir: &Path,
    dest: &Path,
    contents: &[u8],
) -> Result<(), KeystoreError> {
    let mut suffix = [0u8; 8];
    rand::rng().fill_bytes(&mut suffix);
    let tmp_name = format!("{VAULT_FILE_NAME}.tmp.{:016x}", u64::from_le_bytes(suffix));
    let tmp_path = dir.join(tmp_name);

    let write_result = (|| -> Result<(), KeystoreError> {
        let mut file = create_private_file(&tmp_path)?;
        file.write_all(contents)
            .map_err(|err| KeystoreError::Io(format!("failed to write encrypted vault: {err}")))?;
        file.sync_all()
            .map_err(|err| KeystoreError::Io(format!("failed to flush encrypted vault: {err}")))?;
        drop(file);
        fs::rename(&tmp_path, dest)
            .map_err(|err| KeystoreError::Io(format!("failed to commit encrypted vault: {err}")))?;
        Ok(())
    })();

    if write_result.is_err() {
        let _ = fs::remove_file(&tmp_path);
    }
    write_result
}

fn create_private_file(path: &Path) -> Result<File, KeystoreError> {
    let mut options = OpenOptions::new();
    options.write(true).create_new(true);
    #[cfg(unix)]
    {
        use std::os::unix::fs::OpenOptionsExt as _;
        options.mode(0o600);
    }
    options
        .open(path)
        .map_err(|err| KeystoreError::Io(format!("failed to open temp vault file: {err}")))
}

/// Outcome of inspecting the stored ed25519 device identity.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum IdentityLoadResult {
    /// A valid 32-byte ed25519 `SecretKey` is present and matches `endpoint_id`.
    Loaded { endpoint_id: String },
    /// No identity has been stored yet (clean first run).
    Missing,
    /// The vault or stored identity entry is corrupted and requires explicit
    /// user confirmation before regenerating.
    Corrupted { reason: String },
}

/// Per-peer pairing grants and metadata stored inside [`KeystoreVault`].
///
/// `grant_in` and `grant_out` are always redacted in `Debug` output.
#[derive(Clone, PartialEq, Eq)]
pub struct PeerGrantRecord {
    pub endpoint_id: String,
    pub info: DeviceInfo,
    pub addr: EndpointAddr,
    pub grant_in: Grant,
    pub grant_out: Grant,
}

impl From<&PairedPeer> for PeerGrantRecord {
    fn from(peer: &PairedPeer) -> Self {
        Self {
            endpoint_id: peer.endpoint_id.clone(),
            info: peer.info.clone(),
            addr: peer.addr.clone(),
            grant_in: peer.grant_in,
            grant_out: peer.grant_out,
        }
    }
}

impl From<PeerGrantRecord> for PairedPeer {
    fn from(record: PeerGrantRecord) -> Self {
        Self {
            endpoint_id: record.endpoint_id,
            info: record.info,
            addr: record.addr,
            grant_in: record.grant_in,
            grant_out: record.grant_out,
        }
    }
}

impl fmt::Debug for PeerGrantRecord {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.debug_struct("PeerGrantRecord")
            .field("endpoint_id", &self.endpoint_id)
            .field("info", &self.info)
            .field("addr_count", &self.addr.addrs.len())
            .field("grant_in", &"<redacted>")
            .field("grant_out", &"<redacted>")
            .finish()
    }
}

#[derive(Serialize, Deserialize)]
enum StoredPeerWire {
    V1 {
        id: EndpointId,
        info: DeviceInfo,
        addrs: BTreeSet<TransportAddr>,
        grant_in: [u8; GRANT_BYTES],
        grant_out: [u8; GRANT_BYTES],
    },
}

/// High-level encrypted keystore managing the companion's ed25519 `SecretKey`
/// and per-peer pairing grants.
pub struct KeystoreVault {
    store: Arc<dyn SecretStore>,
}

impl fmt::Debug for KeystoreVault {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.debug_struct("KeystoreVault")
            .field("store", &"<redacted>")
            .finish()
    }
}

impl KeystoreVault {
    /// Creates a vault over an arbitrary [`SecretStore`] backend.
    pub fn new(store: Arc<dyn SecretStore>) -> Self {
        Self { store }
    }

    /// Opens an [`EncryptedFileSecretStore`]-backed vault in `vault_dir`.
    pub fn open_encrypted_file(
        vault_dir: impl Into<PathBuf>,
        master_key: MasterKey,
    ) -> Result<Self, KeystoreError> {
        let store = EncryptedFileSecretStore::new(vault_dir, master_key)?;
        Ok(Self::new(Arc::new(store)))
    }

    /// Creates an in-memory vault for unit and loopback tests.
    pub fn in_memory() -> Self {
        Self::new(Arc::new(MemorySecretStore::new()))
    }

    /// Inspects the stored ed25519 device identity without mutating the vault.
    pub fn inspect_identity(&self) -> Result<IdentityLoadResult, KeystoreError> {
        match self.load_identity_secret() {
            Ok(Some(secret)) => Ok(IdentityLoadResult::Loaded {
                endpoint_id: secret.public().to_string(),
            }),
            Ok(None) => Ok(IdentityLoadResult::Missing),
            Err(KeystoreError::Corrupted(reason)) => Ok(IdentityLoadResult::Corrupted { reason }),
            Err(other) => Err(other),
        }
    }

    /// Loads the 32-byte ed25519 [`SecretKey`] from the vault, returning
    /// `Ok(None)` if not yet created or `Err(KeystoreError::Corrupted(..))` if
    /// unreadable or malformed.
    pub fn load_identity_secret(&self) -> Result<Option<SecretKey>, KeystoreError> {
        let Some(mut raw) = self.store.get_secret(IDENTITY_KEY)? else {
            return Ok(None);
        };
        if raw.len() != SECRET_KEY_BYTES {
            raw.zeroize();
            return Err(KeystoreError::Corrupted(
                "stored device identity has unexpected length".to_owned(),
            ));
        }
        let mut key_bytes = [0u8; SECRET_KEY_BYTES];
        key_bytes.copy_from_slice(&raw);
        raw.zeroize();
        let secret = SecretKey::from_bytes(&key_bytes);
        key_bytes.zeroize();
        Ok(Some(secret))
    }

    /// Generates and persists a new ed25519 [`SecretKey`].
    pub fn create_identity(&self) -> Result<SecretKey, KeystoreError> {
        let secret = SecretKey::generate();
        let mut bytes = secret.to_bytes();
        let result = self.store.put_secret(IDENTITY_KEY, &bytes);
        bytes.zeroize();
        result?;
        Ok(secret)
    }

    /// Explicitly resets a corrupted or lost keystore and generates a fresh
    /// ed25519 identity, mirroring desktop `Devices::create_identity`.
    ///
    /// Any stale peer grants bound to the previous identity are cleared because
    /// paired desktop instances will require re-pairing with the new key.
    pub fn confirm_regenerate_identity(&self) -> Result<SecretKey, KeystoreError> {
        self.store.reset()?;
        self.create_identity()
    }

    /// Loads the existing device identity, or creates/regenerates it only when
    /// explicitly permitted by the caller's policy flags.
    pub fn load_or_create_identity(
        &self,
        create_if_missing: bool,
        allow_regenerate_if_corrupted: bool,
    ) -> Result<SecretKey, KeystoreError> {
        match self.load_identity_secret() {
            Ok(Some(secret)) => Ok(secret),
            Ok(None) => {
                if create_if_missing {
                    self.create_identity()
                } else {
                    Err(KeystoreError::Corrupted(
                        "device identity is missing; confirmation is required before creating a new identity".to_owned(),
                    ))
                }
            }
            Err(KeystoreError::Corrupted(reason)) => {
                if allow_regenerate_if_corrupted {
                    self.confirm_regenerate_identity()
                } else {
                    Err(KeystoreError::Corrupted(reason))
                }
            }
            Err(other) => Err(other),
        }
    }

    /// Persists `peer`'s `grant_in`, `grant_out`, device metadata, and known
    /// addresses inside the encrypted keystore.
    pub fn save_peer_grants(&self, peer: &PairedPeer) -> Result<(), KeystoreError> {
        let peer_id = peer.addr.id;
        let normalized_id = normalise_peer_key(&peer.endpoint_id);
        if normalized_id != peer_id.to_string() {
            return Err(KeystoreError::InvalidEntry(
                "peer endpoint ID does not match endpoint address".to_owned(),
            ));
        }
        let wire = StoredPeerWire::V1 {
            id: peer_id,
            info: peer.info.clone(),
            addrs: peer.addr.addrs.clone(),
            grant_in: *peer.grant_in.as_bytes(),
            grant_out: *peer.grant_out.as_bytes(),
        };
        let mut encoded = postcard::to_stdvec(&wire).map_err(|_| {
            KeystoreError::Io("failed to serialise paired peer credentials".to_owned())
        })?;
        let key = format!("{PEER_PREFIX}{normalized_id}");
        let result = self.store.put_secret(&key, &encoded);
        encoded.zeroize();
        result?;
        // Re-pairing supersedes any earlier queued forget notification.
        let pending_key = format!("{PENDING_FORGET_PREFIX}{normalized_id}");
        let _ = self.store.delete_secret(&pending_key)?;
        Ok(())
    }

    /// Loads a paired peer's persisted grants and address metadata by peer
    /// `EndpointId`.
    pub fn load_peer_grants(&self, endpoint_id: &str) -> Result<Option<PairedPeer>, KeystoreError> {
        let key = format!("{PEER_PREFIX}{}", normalise_peer_key(endpoint_id));
        let Some(mut encoded) = self.store.get_secret(&key)? else {
            return Ok(None);
        };
        let decoded: Result<StoredPeerWire, _> = postcard::from_bytes(&encoded);
        encoded.zeroize();
        let StoredPeerWire::V1 {
            id,
            info,
            addrs,
            mut grant_in,
            mut grant_out,
        } = decoded.map_err(|_| {
            KeystoreError::Corrupted("stored paired peer record is malformed".to_owned())
        })?;

        let peer = PairedPeer {
            endpoint_id: id.to_string(),
            info,
            addr: EndpointAddr { id, addrs },
            grant_in: Grant::from_bytes(grant_in),
            grant_out: Grant::from_bytes(grant_out),
        };
        grant_in.zeroize();
        grant_out.zeroize();
        Ok(Some(peer))
    }

    /// Deletes a paired peer's persisted grants from the encrypted keystore.
    pub fn delete_peer_grants(&self, endpoint_id: &str) -> Result<bool, KeystoreError> {
        let key = format!("{PEER_PREFIX}{}", normalise_peer_key(endpoint_id));
        self.store.delete_secret(&key)
    }

    /// Returns all paired peer endpoint IDs currently stored in the keystore in
    /// sorted order.
    pub fn list_paired_peer_ids(&self) -> Result<Vec<String>, KeystoreError> {
        let keys = self.store.list_keys(PEER_PREFIX)?;
        Ok(keys
            .into_iter()
            .filter_map(|key| key.strip_prefix(PEER_PREFIX).map(str::to_owned))
            .collect())
    }

    /// Loads all persisted paired peers from the encrypted keystore.
    pub fn load_all_paired_peers(&self) -> Result<Vec<PairedPeer>, KeystoreError> {
        let ids = self.list_paired_peer_ids()?;
        let mut peers = Vec::with_capacity(ids.len());
        for id in ids {
            if let Some(peer) = self.load_peer_grants(&id)? {
                peers.push(peer);
            }
        }
        Ok(peers)
    }

    /// Stores a one-purpose outbound `grant_out` inside the encrypted keystore
    /// so an offline forgotten peer can still be notified via `Purpose::Forget`
    /// once it comes back online.
    ///
    /// This key is stored under `pending_forget/<endpoint_id>`, completely
    /// separate from active `peer/<endpoint_id>` grants so incoming
    /// connections from the forgotten peer remain refused immediately.
    pub fn save_pending_forget_grant(
        &self,
        endpoint_id: &str,
        grant_out: Grant,
    ) -> Result<(), KeystoreError> {
        let normalized_id = normalise_peer_key(endpoint_id);
        if normalized_id.is_empty() {
            return Err(KeystoreError::InvalidEntry(
                "pending forget endpoint ID cannot be empty".to_owned(),
            ));
        }
        let mut bytes = *grant_out.as_bytes();
        let key = format!("{PENDING_FORGET_PREFIX}{normalized_id}");
        let result = self.store.put_secret(&key, &bytes);
        bytes.zeroize();
        result
    }

    /// Loads the encrypted one-purpose `grant_out` for a queued pending forget.
    pub fn load_pending_forget_grant(
        &self,
        endpoint_id: &str,
    ) -> Result<Option<Grant>, KeystoreError> {
        let key = format!("{PENDING_FORGET_PREFIX}{}", normalise_peer_key(endpoint_id));
        let Some(mut raw) = self.store.get_secret(&key)? else {
            return Ok(None);
        };
        if raw.len() != GRANT_BYTES {
            raw.zeroize();
            return Err(KeystoreError::Corrupted(
                "stored pending forget grant has unexpected length".to_owned(),
            ));
        }
        let mut bytes = [0u8; GRANT_BYTES];
        bytes.copy_from_slice(&raw);
        raw.zeroize();
        let grant = Grant::from_bytes(bytes);
        bytes.zeroize();
        Ok(Some(grant))
    }

    /// Scrubs the temporary outbound forget grant once `Purpose::Forget` has
    /// been delivered (or the peer refused, confirming it already forgot us).
    pub fn delete_pending_forget_grant(&self, endpoint_id: &str) -> Result<bool, KeystoreError> {
        let key = format!("{PENDING_FORGET_PREFIX}{}", normalise_peer_key(endpoint_id));
        self.store.delete_secret(&key)
    }

    /// Lists endpoint IDs with encrypted pending forget grants in sorted order.
    pub fn list_pending_forget_ids(&self) -> Result<Vec<String>, KeystoreError> {
        let keys = self.store.list_keys(PENDING_FORGET_PREFIX)?;
        Ok(keys
            .into_iter()
            .filter_map(|key| key.strip_prefix(PENDING_FORGET_PREFIX).map(str::to_owned))
            .collect())
    }
}

fn normalise_peer_key(endpoint_id: &str) -> String {
    endpoint_id.trim().to_ascii_lowercase()
}

#[cfg(test)]
mod tests {
    use std::net::SocketAddr;

    use super::*;
    use crate::protocol::{DeviceKind, DeviceOs};

    struct TempVaultDir(PathBuf);

    impl TempVaultDir {
        fn new(label: &str) -> Self {
            let mut suffix = [0u8; 8];
            rand::rng().fill_bytes(&mut suffix);
            let dir = std::env::temp_dir().join(format!(
                "caskade_keystore_{label}_{:016x}",
                u64::from_le_bytes(suffix)
            ));
            fs::create_dir_all(&dir).expect("create temp vault dir");
            Self(dir)
        }

        fn path(&self) -> &Path {
            &self.0
        }
    }

    impl Drop for TempVaultDir {
        fn drop(&mut self) {
            let _ = fs::remove_dir_all(&self.0);
        }
    }

    fn sample_peer() -> PairedPeer {
        let peer_secret = SecretKey::generate();
        let peer_id = peer_secret.public();
        let addr = EndpointAddr::from_parts(
            peer_id,
            [TransportAddr::Ip(
                "127.0.0.1:4100".parse::<SocketAddr>().unwrap(),
            )],
        );
        PairedPeer {
            endpoint_id: peer_id.to_string(),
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

    fn bytes_to_hex(bytes: &[u8]) -> String {
        const DIGITS: &[u8; 16] = b"0123456789abcdef";
        let mut out = String::with_capacity(bytes.len() * 2);
        for &byte in bytes {
            out.push(DIGITS[usize::from(byte >> 4)] as char);
            out.push(DIGITS[usize::from(byte & 0x0f)] as char);
        }
        out
    }

    #[test]
    fn encrypted_vault_persists_identity_and_peer_grants_across_reopen() {
        let dir = TempVaultDir::new("persist");
        let master = MasterKey::generate();
        let peer = sample_peer();

        let original_id = {
            let vault = KeystoreVault::open_encrypted_file(dir.path(), master.clone()).unwrap();
            assert_eq!(
                vault.inspect_identity().unwrap(),
                IdentityLoadResult::Missing
            );
            let secret = vault.load_or_create_identity(true, false).unwrap();
            let id = secret.public().to_string();
            vault.save_peer_grants(&peer).unwrap();

            // Verify raw secret key and grant bytes never appear verbatim on disk.
            let on_disk = fs::read(dir.path().join(VAULT_FILE_NAME)).unwrap();
            assert!(!on_disk.windows(32).any(|w| w == secret.to_bytes()));
            assert!(!on_disk.windows(32).any(|w| w == peer.grant_in.as_bytes()));
            assert!(!on_disk.windows(32).any(|w| w == peer.grant_out.as_bytes()));
            id
        };

        // Reopen with the same master key and confirm identity + grants survive intact.
        let reopened = KeystoreVault::open_encrypted_file(dir.path(), master).unwrap();
        assert_eq!(
            reopened.inspect_identity().unwrap(),
            IdentityLoadResult::Loaded {
                endpoint_id: original_id.clone()
            }
        );
        let reloaded_secret = reopened.load_or_create_identity(false, false).unwrap();
        assert_eq!(reloaded_secret.public().to_string(), original_id);

        assert_eq!(
            reopened.list_paired_peer_ids().unwrap(),
            vec![peer.endpoint_id.clone()]
        );
        let reloaded_peer = reopened
            .load_peer_grants(&peer.endpoint_id.to_uppercase())
            .unwrap()
            .expect("peer grants must survive restart");
        assert_eq!(reloaded_peer.endpoint_id, peer.endpoint_id);
        assert_eq!(reloaded_peer.info, peer.info);
        assert_eq!(reloaded_peer.addr, peer.addr);
        assert_eq!(reloaded_peer.grant_in, peer.grant_in);
        assert_eq!(reloaded_peer.grant_out, peer.grant_out);

        assert!(reopened.delete_peer_grants(&peer.endpoint_id).unwrap());
        assert!(reopened.list_paired_peer_ids().unwrap().is_empty());
    }

    #[test]
    fn missing_identity_refuses_silent_creation_when_create_if_missing_is_false() {
        let vault = KeystoreVault::in_memory();
        assert_eq!(
            vault.inspect_identity().unwrap(),
            IdentityLoadResult::Missing
        );
        let err = vault.load_or_create_identity(false, false).unwrap_err();
        assert!(matches!(err, KeystoreError::Corrupted(_)));
        assert_eq!(
            vault.inspect_identity().unwrap(),
            IdentityLoadResult::Missing
        );
    }

    #[test]
    fn corrupted_vault_refuses_silent_regeneration_until_explicitly_confirmed() {
        let dir = TempVaultDir::new("corrupted");
        let master = MasterKey::generate();
        let peer = sample_peer();

        let original_id = {
            let vault = KeystoreVault::open_encrypted_file(dir.path(), master.clone()).unwrap();
            let secret = vault.load_or_create_identity(true, false).unwrap();
            vault.save_peer_grants(&peer).unwrap();
            secret.public().to_string()
        };

        // Tamper with ciphertext byte in vault.enc.
        let vault_path = dir.path().join(VAULT_FILE_NAME);
        let mut tampered = fs::read(&vault_path).unwrap();
        let last = tampered.len() - 1;
        tampered[last] ^= 0xff;
        fs::write(&vault_path, &tampered).unwrap();

        let vault = KeystoreVault::open_encrypted_file(dir.path(), master.clone()).unwrap();
        assert!(matches!(
            vault.inspect_identity().unwrap(),
            IdentityLoadResult::Corrupted { .. }
        ));

        // Must refuse silent regeneration and preserve the tampered file intact.
        let refused = vault.load_or_create_identity(true, false).unwrap_err();
        assert!(matches!(refused, KeystoreError::Corrupted(_)));
        assert_eq!(fs::read(&vault_path).unwrap(), tampered);

        // Explicit confirmation regenerates a fresh identity and clears stale peer grants.
        let regenerated = vault.load_or_create_identity(true, true).unwrap();
        let new_id = regenerated.public().to_string();
        assert_ne!(new_id, original_id);
        assert_eq!(
            vault.inspect_identity().unwrap(),
            IdentityLoadResult::Loaded {
                endpoint_id: new_id
            }
        );
        assert!(vault.list_paired_peer_ids().unwrap().is_empty());
    }

    #[test]
    fn wrong_master_key_or_invalid_entry_length_reports_corrupted() {
        let dir = TempVaultDir::new("wrong_key");
        let master_a = MasterKey::generate();
        let master_b = MasterKey::generate();

        let vault_a = KeystoreVault::open_encrypted_file(dir.path(), master_a).unwrap();
        let _ = vault_a.create_identity().unwrap();

        let vault_b = KeystoreVault::open_encrypted_file(dir.path(), master_b).unwrap();
        assert!(matches!(
            vault_b.inspect_identity().unwrap(),
            IdentityLoadResult::Corrupted { .. }
        ));
        assert!(matches!(
            vault_b.load_or_create_identity(true, false),
            Err(KeystoreError::Corrupted(_))
        ));

        // Invalid identity length inside an otherwise decryptable store.
        let mem = Arc::new(MemorySecretStore::new());
        mem.put_secret(IDENTITY_KEY, &[1u8; 16]).unwrap();
        let mem_vault = KeystoreVault::new(mem);
        assert!(matches!(
            mem_vault.inspect_identity().unwrap(),
            IdentityLoadResult::Corrupted { .. }
        ));
    }

    #[test]
    fn debug_and_error_outputs_never_expose_secret_keys_or_grants() {
        let master_bytes = [0x42u8; MASTER_KEY_BYTES];
        let master = MasterKey::from_bytes(master_bytes);
        let master_hex = bytes_to_hex(&master_bytes);

        let dir = TempVaultDir::new("redaction");
        let file_store = EncryptedFileSecretStore::new(dir.path(), master.clone()).unwrap();
        let mem_store = Arc::new(MemorySecretStore::new());
        let vault = KeystoreVault::new(mem_store.clone());

        let secret = vault.create_identity().unwrap();
        let secret_hex = bytes_to_hex(&secret.to_bytes());
        let peer = sample_peer();
        let grant_in_hex = peer.grant_in.to_hex();
        let grant_out_hex = peer.grant_out.to_hex();
        vault.save_peer_grants(&peer).unwrap();

        let record = PeerGrantRecord::from(&peer);
        let debug_strings = [
            format!("{master:?}"),
            format!("{file_store:?}"),
            format!("{mem_store:?}"),
            format!("{vault:?}"),
            format!("{peer:?}"),
            format!("{record:?}"),
        ];

        for text in debug_strings {
            assert!(
                !text.contains(&master_hex),
                "debug output leaked master key: {text}"
            );
            assert!(
                !text.contains(&secret_hex),
                "debug output leaked secret key: {text}"
            );
            assert!(
                !text.contains(&grant_in_hex),
                "debug output leaked grant_in: {text}"
            );
            assert!(
                !text.contains(&grant_out_hex),
                "debug output leaked grant_out: {text}"
            );
            assert!(
                !text.contains("66, 66, 66"),
                "debug output leaked raw byte array: {text}"
            );
        }

        // Invalid master key error must also never leak key bytes.
        let err = MasterKey::from_vec(vec![0xab; 16]).unwrap_err();
        let err_text = format!("{err} / {err:?}");
        assert!(!err_text.contains("abab"));
        assert!(!err_text.contains("171"));
    }
}
