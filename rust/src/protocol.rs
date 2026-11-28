//! Companion remote-control wire types layered over `caskade/sync/1`.
//!
//! Each message is serialised as one JSON line, matching `caskade-sync`'s
//! `FrameReader` / `FrameWriter` framing with a strict byte bound.

use serde::{Deserialize, Serialize};

/// The ALPN spoken by Caskade's device sync and companion control sessions.
pub const ALPN: &[u8] = b"caskade/sync/1";

/// Maximum byte length accepted for a single companion control command frame.
pub const MAX_COMMAND_BYTES: usize = 4096;

/// Commands sent from the companion app to a paired Caskade desktop instance
/// on a session opened for `Purpose::Control`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(tag = "type", rename_all = "camelCase")]
pub enum CompanionCommand {
    /// Request the current instance state snapshot (account, console mode,
    /// running game, library revision).
    GetState,
    /// Start a library game through Caskade's normal launch pipeline (honouring
    /// age limits, admin PINs, and save checks).
    LaunchGame { game_id: String },
    /// Stop the currently running game on the connected instance.
    StopGame { game_id: Option<String> },
    /// Switch the connected Caskade window between desktop and console modes.
    SetConsoleMode { enabled: bool },
    /// Deliver a normalised `caskade-input` action (`nav.up`, `confirm`,
    /// `back`, `guide`, …) to the connected window.
    PadAction { action: String },
    /// Navigate the connected Caskade window to a top-level route (`/home`,
    /// `/library`, `/collections`, `/store`, `/settings`).
    OpenView { route: String },
    /// Trigger an immediate library sync round.
    SyncNow,
}

/// Events pushed from a connected Caskade desktop instance back to the
/// companion app on the same bidirectional `Purpose::Control` stream.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(tag = "type", rename_all = "camelCase")]
pub enum CompanionEvent {
    /// Full state snapshot sent after the session opens and on major changes.
    State {
        device_name: String,
        active_account: String,
        console_mode: bool,
        running_game_id: Option<String>,
        running_game_title: Option<String>,
    },
    /// Acknowledgement or refusal for a specific command.
    CommandResult { ok: bool, message: Option<String> },
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn companion_commands_round_trip_as_compact_json_lines() {
        let cases = [
            CompanionCommand::GetState,
            CompanionCommand::LaunchGame {
                game_id: "hades-ii".into(),
            },
            CompanionCommand::StopGame { game_id: None },
            CompanionCommand::SetConsoleMode { enabled: true },
            CompanionCommand::PadAction {
                action: "nav.up".into(),
            },
            CompanionCommand::OpenView {
                route: "/library".into(),
            },
            CompanionCommand::SyncNow,
        ];

        for command in cases {
            let line = serde_json::to_string(&command).expect("serialise command");
            assert!(!line.contains('\n'));
            assert!(line.len() < MAX_COMMAND_BYTES);
            let parsed: CompanionCommand =
                serde_json::from_str(&line).expect("deserialise command");
            assert_eq!(parsed, command);
        }
    }

    #[test]
    fn companion_events_round_trip() {
        let event = CompanionEvent::State {
            device_name: "Living room TV".into(),
            active_account: "Alex".into(),
            console_mode: true,
            running_game_id: Some("hades-ii".into()),
            running_game_title: Some("Hades II".into()),
        };
        let encoded = serde_json::to_string(&event).expect("serialise event");
        let decoded: CompanionEvent = serde_json::from_str(&encoded).expect("deserialise event");
        assert_eq!(decoded, event);
    }
}
