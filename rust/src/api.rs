//! FFI entrypoint functions designed for `flutter_rust_bridge_codegen`.
//!
//! All functions accept and return plain owned Rust types that map cleanly to
//! Dart classes. Secret keys and grants are held inside Rust or the OS
//! keychain; only redacted identifiers and status summaries cross into Dart.

#![forbid(unsafe_code)]

use std::sync::Arc;

use flutter_rust_bridge::frb;
use iroh::SecretKey;
use tokio::sync::Mutex;

use crate::client::CompanionClient;
use crate::protocol::{CompanionCommand, DeviceInfo, DeviceKind, DeviceOs, InstanceState};
use crate::ticket::PairingLink;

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

/// Opaque FFI handle wrapping a live [`crate::client::CompanionClient`].
///
/// The ed25519 secret key and `iroh` endpoint stay inside Rust; Dart holds only
/// an opaque reference and receives redacted identifiers and view models.
#[frb(opaque)]
pub struct CompanionClientHandle {
    inner: Arc<Mutex<Option<CompanionClient>>>,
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
        let endpoint_id = client.endpoint_id();
        Ok(Self {
            inner: Arc::new(Mutex::new(Some(client))),
            endpoint_id,
        })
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
        let endpoint_id = client.endpoint_id();
        Ok(Self {
            inner: Arc::new(Mutex::new(Some(client))),
            endpoint_id,
        })
    }

    /// Returns the public `iroh` endpoint ID for this companion client.
    #[frb(sync)]
    pub fn endpoint_id(&self) -> String {
        self.endpoint_id.clone()
    }

    /// Pairs with a desktop Caskade instance using a `caskade://pair?t=…` link
    /// without exposing the exchanged capability grants to Dart.
    pub async fn pair_with_link(&self, raw_link: String) -> Result<PairedPeerSummary, String> {
        let guard = self.inner.lock().await;
        let client = guard
            .as_ref()
            .ok_or_else(|| "Companion client has already been shut down.".to_owned())?;
        let paired = client
            .pair_with_link(&raw_link)
            .await
            .map_err(|error| error.to_string())?;
        Ok(PairedPeerSummary {
            endpoint_id: paired.endpoint_id,
            device_name: paired.info.name,
            kind: paired.info.kind,
            os: paired.info.os,
        })
    }

    /// Gracefully shuts down the underlying `iroh` endpoint.
    pub async fn shutdown(&self) -> Result<(), String> {
        let client = self.inner.lock().await.take();
        if let Some(client) = client {
            client.shutdown().await;
        }
        Ok(())
    }
}

/// Validates a `caskade://pair?t=caskadepair…` link using the real `postcard`
/// + `iroh-tickets` decoder without exposing the embedded grant to Dart.
pub fn inspect_pairing_link(raw_link: String) -> Result<String, String> {
    let link = PairingLink::parse(&raw_link)
        .map_err(|_| "That link does not look like a Caskade pairing link.".to_owned())?;
    if link.expired(std::time::SystemTime::now()) {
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
    use std::net::SocketAddr;
    use std::time::{Duration, UNIX_EPOCH};

    use iroh::{EndpointAddr, TransportAddr};

    use super::*;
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
        client.shutdown().await.unwrap();
        assert!(
            client
                .pair_with_link("not-a-link".to_owned())
                .await
                .unwrap_err()
                .contains("shut down")
        );
    }
}
