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

/// System power action a paired companion can request on a desktop host.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub enum PowerAction {
    Sleep,
    Reboot,
    Shutdown,
}

/// Which remote power actions a desktop host supports and permits for paired
/// companions right now.
#[derive(Debug, Clone, Copy, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase", default)]
pub struct PowerCapabilities {
    pub sleep: bool,
    pub reboot: bool,
    pub shutdown: bool,
}

impl PowerCapabilities {
    /// Returns `true` when no remote power action is currently available.
    pub const fn is_empty(&self) -> bool {
        !self.sleep && !self.reboot && !self.shutdown
    }

    /// Returns `true` when `action` is currently available.
    pub const fn supports(&self, action: PowerAction) -> bool {
        match action {
            PowerAction::Sleep => self.sleep,
            PowerAction::Reboot => self.reboot,
            PowerAction::Shutdown => self.shutdown,
        }
    }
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
    PowerAction {
        action: PowerAction,
    },
    /// Asks the host to queue an install of the game at `url` (an HTTP(S) URL,
    /// a magnet link, or a `caskade://install?url=…` link) for its user to
    /// confirm. Validate it with [`crate::install_url::normalise_install_url`]
    /// first, and never log it: download URLs can carry signed tokens.
    RequestInstall {
        url: String,
    },
    /// Relays the four-digit code the phone's own stream client (Moonlight)
    /// shows while it pairs with the host's streaming host; the host enters
    /// it for the one device waiting to pair.
    PairStream {
        code: String,
    },
}

/// Why a [`CompanionEvent::CommandResult`] refused a command (`code`), for the
/// companion to act on; `message` stays the text for people.
pub mod result_code {
    /// Remote control is off on the host, or it can't take that request.
    pub const DISABLED: &str = "disabled";
    /// Nobody is signed in on the host, or the account may not do that.
    pub const FORBIDDEN: &str = "forbidden";
    /// The URL isn't one the host accepts from a companion.
    pub const INVALID_URL: &str = "invalidUrl";
    /// The host couldn't queue the request.
    pub const UNAVAILABLE: &str = "unavailable";
    /// `PairStream`: the host isn't hosting streams.
    pub const NOT_HOSTING: &str = "notHosting";
    /// `PairStream`: no device is waiting to pair with the streaming host.
    pub const NO_PAIR_REQUEST: &str = "noPairRequest";
    /// `PairStream`: several devices are waiting to pair, so the code must be
    /// entered on the host itself.
    pub const SEVERAL_PAIR_REQUESTS: &str = "severalPairRequests";
    /// `PairStream`: the code isn't four digits.
    pub const INVALID_CODE: &str = "invalidCode";
}

const fn is_false(value: &bool) -> bool {
    !*value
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
    /// Host wired/wireless MAC addresses for Wake-on-LAN.
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub wol_macs: Vec<String>,
    /// Remote power actions the host currently allows from companions.
    #[serde(default, skip_serializing_if = "PowerCapabilities::is_empty")]
    pub power_capabilities: PowerCapabilities,
    /// Whether the host accepts [`CompanionCommand::RequestInstall`] right
    /// now: remote control is on and the active account may install.
    #[serde(default, skip_serializing_if = "is_false")]
    pub can_request_install: bool,
    /// The id stream clients (Moonlight) know the host's streaming host by
    /// (its `/serverinfo` `uniqueid`), while it hosts and answers.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub stream_host_id: Option<String>,
    /// Whether the host accepts [`CompanionCommand::PairStream`] right now:
    /// it hosts streams, remote control is on and an admin is signed in.
    #[serde(default, skip_serializing_if = "is_false")]
    pub can_pair_stream: bool,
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
    /// The game's app name on the host's streaming host, for the phone's
    /// stream client to start it by, while the host offers it.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub stream_app: Option<String>,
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
        /// Why the command was refused (one of [`result_code`]), when the
        /// host says.
        #[serde(default, skip_serializing_if = "Option::is_none")]
        code: Option<String>,
        /// The host's install request a `RequestInstall` queued.
        #[serde(default, skip_serializing_if = "Option::is_none")]
        request_id: Option<String>,
    },
}

impl CompanionEvent {
    /// A command that succeeded.
    pub fn done() -> Self {
        Self::CommandResult {
            ok: true,
            message: None,
            code: None,
            request_id: None,
        }
    }

    /// A command refused with `message` for people and no machine code.
    pub fn failed(message: impl Into<String>) -> Self {
        Self::CommandResult {
            ok: false,
            message: Some(message.into()),
            code: None,
            request_id: None,
        }
    }

    /// A command refused for `code` (one of [`result_code`]).
    pub fn refused(code: &str, message: impl Into<String>) -> Self {
        Self::CommandResult {
            ok: false,
            message: Some(message.into()),
            code: Some(code.to_owned()),
            request_id: None,
        }
    }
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
            CompanionCommand::PowerAction {
                action: PowerAction::Sleep,
            },
            CompanionCommand::PowerAction {
                action: PowerAction::Reboot,
            },
            CompanionCommand::PowerAction {
                action: PowerAction::Shutdown,
            },
            CompanionCommand::RequestInstall {
                url: "https://example.invalid/game.zip".into(),
            },
        ];

        for command in cases {
            let line = serde_json::to_string(&command).expect("serialise command");
            assert!(!line.contains('\n'));
            assert!(line.len() < MAX_COMMAND_BYTES);
            let parsed: CompanionCommand =
                serde_json::from_str(&line).expect("deserialise command");
            assert_eq!(parsed, command);
        }

        assert_eq!(
            serde_json::to_string(&CompanionCommand::PowerAction {
                action: PowerAction::Sleep,
            })
            .unwrap(),
            r#"{"type":"powerAction","action":"sleep"}"#
        );
        assert_eq!(
            serde_json::to_string(&CompanionCommand::PowerAction {
                action: PowerAction::Reboot,
            })
            .unwrap(),
            r#"{"type":"powerAction","action":"reboot"}"#
        );
        assert_eq!(
            serde_json::to_string(&CompanionCommand::PowerAction {
                action: PowerAction::Shutdown,
            })
            .unwrap(),
            r#"{"type":"powerAction","action":"shutdown"}"#
        );
    }

    #[test]
    fn companion_events_round_trip() {
        let caps = PowerCapabilities {
            sleep: true,
            reboot: true,
            shutdown: false,
        };
        assert!(!caps.is_empty());
        assert!(caps.supports(PowerAction::Sleep));
        assert!(caps.supports(PowerAction::Reboot));
        assert!(!caps.supports(PowerAction::Shutdown));
        assert!(PowerCapabilities::default().is_empty());

        let event = CompanionEvent::State(InstanceState {
            device_name: "Living room TV".into(),
            active_account: Some("Alex".into()),
            console_mode: true,
            running_game_id: Some("hades-ii".into()),
            running_game_title: Some("Hades II".into()),
            running_session_id: Some("sess-1".into()),
            wol_macs: vec!["a4:bb:6d:12:34:56".into()],
            power_capabilities: caps,
            can_request_install: true,
            stream_host_id: Some("HOST-UNIQUE-ID".into()),
            can_pair_stream: true,
        });
        let encoded = serde_json::to_string(&event).expect("serialise event");
        assert!(encoded.contains(r#""streamHostId":"HOST-UNIQUE-ID""#));
        assert!(encoded.contains(r#""canPairStream":true"#));
        assert!(encoded.contains(r#""type":"state""#));
        assert!(encoded.contains(r#""deviceName":"Living room TV""#));
        assert!(encoded.contains(r#""wolMacs":["a4:bb:6d:12:34:56"]"#));
        assert!(
            encoded
                .contains(r#""powerCapabilities":{"sleep":true,"reboot":true,"shutdown":false}"#)
        );
        assert!(encoded.contains(r#""canRequestInstall":true"#));
        let decoded: CompanionEvent = serde_json::from_str(&encoded).expect("deserialise event");
        assert_eq!(decoded, event);

        // Older hosts omitting wolMacs and powerCapabilities decode cleanly.
        let legacy = r#"{"type":"state","deviceName":"PC","consoleMode":false}"#;
        let parsed: CompanionEvent = serde_json::from_str(legacy).expect("deserialise legacy");
        assert_eq!(
            parsed,
            CompanionEvent::State(InstanceState {
                device_name: "PC".into(),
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
            })
        );
        // Empty wol_macs, empty power_capabilities and a false
        // can_request_install are omitted on serialisation.
        let legacy_reencoded = serde_json::to_string(&parsed).expect("serialise legacy");
        assert!(!legacy_reencoded.contains("wolMacs"));
        assert!(!legacy_reencoded.contains("powerCapabilities"));
        assert!(!legacy_reencoded.contains("canRequestInstall"));
        assert!(!legacy_reencoded.contains("streamHostId"));
        assert!(!legacy_reencoded.contains("canPairStream"));
    }

    #[test]
    fn pair_stream_and_stream_apps_keep_the_desktop_wire_contract() {
        let command = CompanionCommand::PairStream {
            code: "0420".into(),
        };
        let encoded = serde_json::to_string(&command).unwrap();
        assert_eq!(encoded, r#"{"type":"pairStream","code":"0420"}"#);
        assert_eq!(
            serde_json::from_str::<CompanionCommand>(&encoded).unwrap(),
            command
        );

        let game: CompanionGame = serde_json::from_str(
            r#"{"id":"g-1","title":"Hades II","platform":"PC","source":"","status":"installed","playtimeMs":0,"favorite":false,"streamApp":"Hades II"}"#,
        )
        .unwrap();
        assert_eq!(game.stream_app.as_deref(), Some("Hades II"));
        let older: CompanionGame = serde_json::from_str(
            r#"{"id":"g-1","title":"Hades II","platform":"PC","source":"","status":"installed","playtimeMs":0,"favorite":false}"#,
        )
        .unwrap();
        assert_eq!(older.stream_app, None);
        assert!(!serde_json::to_string(&older).unwrap().contains("streamApp"));

        for code in [
            result_code::NOT_HOSTING,
            result_code::NO_PAIR_REQUEST,
            result_code::SEVERAL_PAIR_REQUESTS,
            result_code::INVALID_CODE,
        ] {
            let refused = CompanionEvent::refused(code, "no");
            assert!(
                serde_json::to_string(&refused)
                    .unwrap()
                    .contains(&format!(r#""code":"{code}""#))
            );
        }
    }

    #[test]
    fn request_install_and_its_result_keep_the_wire_contract() {
        let command: CompanionCommand =
            serde_json::from_str(r#"{"type":"requestInstall","url":"magnet:?xt=urn:btih:00"}"#)
                .expect("deserialise requestInstall");
        assert_eq!(
            command,
            CompanionCommand::RequestInstall {
                url: "magnet:?xt=urn:btih:00".into()
            }
        );
        assert_eq!(
            serde_json::to_string(&command).unwrap(),
            r#"{"type":"requestInstall","url":"magnet:?xt=urn:btih:00"}"#
        );

        let queued = CompanionEvent::CommandResult {
            ok: true,
            message: None,
            code: None,
            request_id: Some("req-1".into()),
        };
        let encoded = serde_json::to_string(&queued).unwrap();
        assert_eq!(
            encoded,
            r#"{"type":"commandResult","ok":true,"requestId":"req-1"}"#
        );
        assert_eq!(
            serde_json::from_str::<CompanionEvent>(&encoded).unwrap(),
            queued
        );

        let refused = CompanionEvent::refused(result_code::INVALID_URL, "no");
        let encoded = serde_json::to_string(&refused).unwrap();
        assert_eq!(
            encoded,
            r#"{"type":"commandResult","ok":false,"message":"no","code":"invalidUrl"}"#
        );
        assert_eq!(
            serde_json::from_str::<CompanionEvent>(&encoded).unwrap(),
            refused
        );

        // Results from hosts that predate codes and request ids still parse.
        assert_eq!(
            serde_json::from_str::<CompanionEvent>(r#"{"type":"commandResult","ok":true}"#)
                .unwrap(),
            CompanionEvent::done()
        );
        assert_eq!(
            serde_json::from_str::<CompanionEvent>(
                r#"{"type":"commandResult","ok":false,"message":"Admin PIN required"}"#
            )
            .unwrap(),
            CompanionEvent::failed("Admin PIN required")
        );
        for code in [
            result_code::DISABLED,
            result_code::FORBIDDEN,
            result_code::INVALID_URL,
            result_code::UNAVAILABLE,
        ] {
            let line = serde_json::to_string(&CompanionEvent::refused(code, "x")).unwrap();
            assert!(line.contains(&format!(r#""code":"{code}""#)), "{line}");
        }
    }
}
