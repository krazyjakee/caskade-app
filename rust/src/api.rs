//! FFI entrypoint functions designed for `flutter_rust_bridge_codegen`.
//!
//! All functions accept and return plain owned Rust types that map cleanly to
//! Dart classes. Secret keys and grants are held inside Rust or the OS
//! keychain; only redacted identifiers and status summaries cross into Dart.

use crate::protocol::{CompanionCommand, InstanceState};
use crate::ticket::PairingLink;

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
