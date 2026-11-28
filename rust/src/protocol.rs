//! Companion remote-control wire types layered over `caskade/sync/1`.
//!
//! Mirrors `crates/caskade-sync/src/control.rs` byte for byte on the wire.

#![forbid(unsafe_code)]

use serde::{Deserialize, Serialize};

use crate::game_details::GameDetailsPayload;

/// The ALPN spoken by Caskade's device sync and companion control sessions.
pub const ALPN: &[u8] = b"caskade/sync/1";

/// Maximum byte length accepted for a single opening line.
pub const MAX_OPENING_BYTES: usize = 256;

/// Maximum byte length accepted for a single companion control command frame.
pub const MAX_COMMAND_BYTES: usize = 4096;

/// Maximum byte length accepted for a single event or library page from host.
pub const MAX_EVENT_BYTES: usize = 256 * 1024;

/// Maximum games requested per `ListGames` page.
pub const MAX_GAMES_PAGE: u32 = 200;

/// Purpose announced in the `caskade/sync/1` opening frame.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum Purpose {
    Pair,
    Forget,
    Control,
}

/// Device kind wire values compatible with desktop Caskade 0.2.x.
#[derive(Debug, Clone, Copy, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub enum DeviceKind {
    Desktop,
    Laptop,
    #[default]
    Handheld,
    Tv,
}

/// Device OS wire values compatible with desktop Caskade 0.2.x.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub enum DeviceOs {
    Linux,
    Windows,
    Mac,
}

/// Device announcement payload exchanged during pairing.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct DeviceInfo {
    pub name: String,
    pub kind: DeviceKind,
    pub os: DeviceOs,
}

/// Commands sent from the companion app to a paired Caskade desktop instance
/// on a session opened for `Purpose::Control`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(
    tag = "type",
    rename_all = "camelCase",
    rename_all_fields = "camelCase"
)]
pub enum CompanionCommand {
    GetState,
    ListGames {
        #[serde(default)]
        offset: u32,
        #[serde(default)]
        limit: u32,
    },
    GetGameDetails {
        game_id: String,
    },
    ToggleFavourite {
        game_id: String,
    },
    LaunchGame {
        game_id: String,
        #[serde(default, skip_serializing_if = "Option::is_none")]
        release_id: Option<String>,
    },
    StopGame {
        #[serde(default, skip_serializing_if = "Option::is_none")]
        game_id: Option<String>,
    },
    SetConsoleMode {
        enabled: bool,
    },
    PadAction {
        action: String,
    },
    TypeText {
        text: String,
        #[serde(default)]
        submit: bool,
    },
    OpenView {
        route: String,
    },
    SyncNow,
}

/// Live state snapshot pushed by a connected Caskade host.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct InstanceState {
    pub device_name: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub active_account: Option<String>,
    pub console_mode: bool,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub running_game_id: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub running_game_title: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub running_session_id: Option<String>,
}

/// Availability status of a game on the host instance.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub enum CompanionGameStatus {
    Installed,
    Available,
    Emulated,
    Missing,
}

/// Compact library summary returned by `ListGames`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct CompanionGame {
    pub id: String,
    pub title: String,
    pub platform: String,
    pub source: String,
    pub status: CompanionGameStatus,
    pub playtime_ms: u64,
    pub favorite: bool,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub last_played_at_ms: Option<i64>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub release_date: Option<String>,
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub genres: Vec<String>,
    #[serde(default, skip_serializing_if = "String::is_empty")]
    pub description: String,
}

/// Events and replies sent from a connected Caskade desktop instance back to
/// the companion app on the same bidirectional `Purpose::Control` stream.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(
    tag = "type",
    rename_all = "camelCase",
    rename_all_fields = "camelCase"
)]
pub enum CompanionEvent {
    State(InstanceState),
    Games {
        games: Vec<CompanionGame>,
        total: u64,
    },
    GameDetails(GameDetailsPayload),
    CommandResult {
        ok: bool,
        #[serde(default, skip_serializing_if = "Option::is_none")]
        message: Option<String>,
    },
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn companion_commands_round_trip_as_compact_json_lines() {
        let cases = [
            CompanionCommand::GetState,
            CompanionCommand::ListGames {
                offset: 0,
                limit: 50,
            },
            CompanionCommand::GetGameDetails {
                game_id: "hades-ii".into(),
            },
            CompanionCommand::ToggleFavourite {
                game_id: "hades-ii".into(),
            },
            CompanionCommand::LaunchGame {
                game_id: "hades-ii".into(),
                release_id: None,
            },
            CompanionCommand::LaunchGame {
                game_id: "hades-ii".into(),
                release_id: Some("steam-1".into()),
            },
            CompanionCommand::StopGame { game_id: None },
            CompanionCommand::SetConsoleMode { enabled: true },
            CompanionCommand::PadAction {
                action: "details".into(),
            },
            CompanionCommand::TypeText {
                text: "Hades".into(),
                submit: true,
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
        let event = CompanionEvent::State(InstanceState {
            device_name: "Living room TV".into(),
            active_account: Some("Alex".into()),
            console_mode: true,
            running_game_id: Some("hades-ii".into()),
            running_game_title: Some("Hades II".into()),
            running_session_id: Some("sess-1".into()),
        });
        let encoded = serde_json::to_string(&event).expect("serialise event");
        assert!(encoded.contains(r#""type":"state""#));
        assert!(encoded.contains(r#""deviceName":"Living room TV""#));
        let decoded: CompanionEvent = serde_json::from_str(&encoded).expect("deserialise event");
        assert_eq!(decoded, event);
    }
}
