//! Standalone `Purpose::Control` wire DTOs for `GetGameDetails` requests and
//! `GameDetailsPayload` responses.
//!
//! Kept isolated from `protocol.rs` / `api.rs` until Batch 5 integration wires
//! the variants into `CompanionCommand`, `CompanionEvent`, and the FRB surface.
//! Every field follows Caskade's camelCase JSON line-framing conventions and
//! enforces strict payload size and collection bounds.

#![forbid(unsafe_code)]

use serde::{Deserialize, Deserializer, Serialize, Serializer};
use thiserror::Error;

use crate::protocol::{CompanionGameStatus, MAX_COMMAND_BYTES, MAX_EVENT_BYTES};

/// Maximum number of install/store releases accepted in one `GameDetailsPayload`.
pub const MAX_RELEASES: usize = 32;

/// Maximum number of playtime breakdown sources accepted in one payload.
pub const MAX_PLAYTIME_SOURCES: usize = 16;

/// Maximum number of tags accepted in one payload.
pub const MAX_TAGS: usize = 64;

/// Maximum number of recent play sessions accepted in one payload.
pub const MAX_RECENT_SESSIONS: usize = 50;

/// Maximum number of recently unlocked achievement titles accepted in one payload.
pub const MAX_RECENT_ACHIEVEMENTS: usize = 20;

/// Maximum UTF-8 byte length accepted for short metadata strings (IDs, labels,
/// tags, device names, achievement titles).
pub const MAX_TEXT_FIELD_BYTES: usize = 256;

/// Maximum byte length accepted for a single `GameDetailsPayload` wire frame.
pub const MAX_GAME_DETAILS_BYTES: usize = MAX_EVENT_BYTES;

/// Validation and serialisation errors for `GetGameDetails` wire messages.
#[derive(Debug, Error)]
pub enum GameDetailsError {
    #[error("gameId must not be empty")]
    EmptyGameId,
    #[error("release id must not be empty")]
    EmptyReleaseId,
    #[error("wire frame exceeds {max} bytes (got {bytes})")]
    FrameTooLarge { bytes: usize, max: usize },
    #[error("releases count {count} exceeds maximum {max}")]
    TooManyReleases { count: usize, max: usize },
    #[error("playtimeSources count {count} exceeds maximum {max}")]
    TooManyPlaytimeSources { count: usize, max: usize },
    #[error("tags count {count} exceeds maximum {max}")]
    TooManyTags { count: usize, max: usize },
    #[error("recentSessions count {count} exceeds maximum {max}")]
    TooManyRecentSessions { count: usize, max: usize },
    #[error("recentUnlocked count {count} exceeds maximum {max}")]
    TooManyRecentAchievements { count: usize, max: usize },
    #[error("achievement unlocked count ({unlocked}) exceeds total ({total})")]
    InvalidAchievementCounts { unlocked: u32, total: u32 },
    #[error("field `{field}` exceeds {max} bytes (got {bytes})")]
    FieldTooLong {
        field: &'static str,
        bytes: usize,
        max: usize,
    },
    #[error("invalid JSON wire payload: {0}")]
    Json(#[from] serde_json::Error),
}

/// Companion command requesting full details for a single library game.
///
/// Serialises on the wire as `{"type":"getGameDetails","gameId":"..."}` to
/// match `CompanionCommand`'s internally tagged camelCase schema.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct GetGameDetailsCommand {
    pub game_id: String,
}

#[derive(Serialize)]
#[serde(
    tag = "type",
    rename_all = "camelCase",
    rename_all_fields = "camelCase"
)]
enum GetGameDetailsCommandRef<'a> {
    GetGameDetails { game_id: &'a str },
}

#[derive(Deserialize)]
#[serde(
    tag = "type",
    rename_all = "camelCase",
    rename_all_fields = "camelCase"
)]
enum GetGameDetailsCommandOwned {
    GetGameDetails { game_id: String },
}

impl Serialize for GetGameDetailsCommand {
    fn serialize<S: Serializer>(&self, serializer: S) -> Result<S::Ok, S::Error> {
        GetGameDetailsCommandRef::GetGameDetails {
            game_id: &self.game_id,
        }
        .serialize(serializer)
    }
}

impl<'de> Deserialize<'de> for GetGameDetailsCommand {
    fn deserialize<D: Deserializer<'de>>(deserializer: D) -> Result<Self, D::Error> {
        let wire = GetGameDetailsCommandOwned::deserialize(deserializer)?;
        let GetGameDetailsCommandOwned::GetGameDetails { game_id } = wire;
        Ok(Self { game_id })
    }
}

impl GetGameDetailsCommand {
    /// Creates a new `GetGameDetails` command for `game_id`.
    pub fn new(game_id: impl Into<String>) -> Self {
        Self {
            game_id: game_id.into(),
        }
    }

    /// Validates command fields against wire protocol bounds.
    pub fn validate(&self) -> Result<(), GameDetailsError> {
        if self.game_id.trim().is_empty() {
            return Err(GameDetailsError::EmptyGameId);
        }
        check_field_len("gameId", &self.game_id, MAX_TEXT_FIELD_BYTES)?;
        Ok(())
    }

    /// Serialises to a bounded single-line JSON wire frame.
    pub fn to_wire_json(&self) -> Result<String, GameDetailsError> {
        self.validate()?;
        let line = serde_json::to_string(self)?;
        if line.len() > MAX_COMMAND_BYTES {
            return Err(GameDetailsError::FrameTooLarge {
                bytes: line.len(),
                max: MAX_COMMAND_BYTES,
            });
        }
        Ok(line)
    }

    /// Parses and validates a single-line JSON wire frame.
    pub fn from_wire_json(line: &str) -> Result<Self, GameDetailsError> {
        if line.len() > MAX_COMMAND_BYTES {
            return Err(GameDetailsError::FrameTooLarge {
                bytes: line.len(),
                max: MAX_COMMAND_BYTES,
            });
        }
        let parsed: Self = serde_json::from_str(line)?;
        parsed.validate()?;
        Ok(parsed)
    }
}

/// A specific install/store/emulator release entry for a game.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct GameReleaseDto {
    pub id: String,
    pub label: String,
    pub store: String,
    pub platform: String,
    pub status: CompanionGameStatus,
    pub playtime_ms: u64,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub install_size_bytes: Option<u64>,
    #[serde(default)]
    pub is_preferred: bool,
}

/// Playtime contribution from a single source (e.g. Steam, Local, Emulated).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct PlaytimeSourceDto {
    pub source: String,
    pub playtime_ms: u64,
}

/// A recent play session recorded on a paired Caskade device.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct RecentSessionDto {
    pub started_at_ms: i64,
    pub duration_ms: u64,
    pub device_name: String,
}

/// Cached read-only achievement summary synced from the desktop host.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct AchievementSummaryDto {
    pub unlocked: u32,
    pub total: u32,
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub recent_unlocked: Vec<String>,
}

/// Read-only save sync summary synced from the desktop host.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct SaveSummaryDto {
    pub slot_count: u32,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub last_synced_at_ms: Option<i64>,
    pub location_label: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub read_only_note: Option<String>,
}

/// Full game detail payload returned by the desktop host in response to
/// `GetGameDetails`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct GameDetailsPayload {
    pub game_id: String,
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub releases: Vec<GameReleaseDto>,
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub playtime_sources: Vec<PlaytimeSourceDto>,
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub tags: Vec<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub age_rating: Option<String>,
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub recent_sessions: Vec<RecentSessionDto>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub achievements: Option<AchievementSummaryDto>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub saves: Option<SaveSummaryDto>,
}

/// Internally tagged wire event wrapper matching `CompanionEvent`'s JSON format
/// (`{"type":"gameDetails","gameId":...}`).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(
    tag = "type",
    rename_all = "camelCase",
    rename_all_fields = "camelCase"
)]
pub enum GameDetailsEvent {
    GameDetails(GameDetailsPayload),
}

impl GameDetailsPayload {
    /// Validates collection counts, achievement invariants, and text field lengths.
    pub fn validate(&self) -> Result<(), GameDetailsError> {
        if self.game_id.trim().is_empty() {
            return Err(GameDetailsError::EmptyGameId);
        }
        check_field_len("gameId", &self.game_id, MAX_TEXT_FIELD_BYTES)?;

        if self.releases.len() > MAX_RELEASES {
            return Err(GameDetailsError::TooManyReleases {
                count: self.releases.len(),
                max: MAX_RELEASES,
            });
        }
        for release in &self.releases {
            if release.id.trim().is_empty() {
                return Err(GameDetailsError::EmptyReleaseId);
            }
            check_field_len("releases[].id", &release.id, MAX_TEXT_FIELD_BYTES)?;
            check_field_len("releases[].label", &release.label, MAX_TEXT_FIELD_BYTES)?;
            check_field_len("releases[].store", &release.store, MAX_TEXT_FIELD_BYTES)?;
            check_field_len(
                "releases[].platform",
                &release.platform,
                MAX_TEXT_FIELD_BYTES,
            )?;
        }

        if self.playtime_sources.len() > MAX_PLAYTIME_SOURCES {
            return Err(GameDetailsError::TooManyPlaytimeSources {
                count: self.playtime_sources.len(),
                max: MAX_PLAYTIME_SOURCES,
            });
        }
        for source in &self.playtime_sources {
            check_field_len(
                "playtimeSources[].source",
                &source.source,
                MAX_TEXT_FIELD_BYTES,
            )?;
        }

        if self.tags.len() > MAX_TAGS {
            return Err(GameDetailsError::TooManyTags {
                count: self.tags.len(),
                max: MAX_TAGS,
            });
        }
        for tag in &self.tags {
            check_field_len("tags[]", tag, MAX_TEXT_FIELD_BYTES)?;
        }

        if let Some(age_rating) = &self.age_rating {
            check_field_len("ageRating", age_rating, MAX_TEXT_FIELD_BYTES)?;
        }

        if self.recent_sessions.len() > MAX_RECENT_SESSIONS {
            return Err(GameDetailsError::TooManyRecentSessions {
                count: self.recent_sessions.len(),
                max: MAX_RECENT_SESSIONS,
            });
        }
        for session in &self.recent_sessions {
            check_field_len(
                "recentSessions[].deviceName",
                &session.device_name,
                MAX_TEXT_FIELD_BYTES,
            )?;
        }

        if let Some(achievements) = &self.achievements {
            if achievements.unlocked > achievements.total {
                return Err(GameDetailsError::InvalidAchievementCounts {
                    unlocked: achievements.unlocked,
                    total: achievements.total,
                });
            }
            if achievements.recent_unlocked.len() > MAX_RECENT_ACHIEVEMENTS {
                return Err(GameDetailsError::TooManyRecentAchievements {
                    count: achievements.recent_unlocked.len(),
                    max: MAX_RECENT_ACHIEVEMENTS,
                });
            }
            for title in &achievements.recent_unlocked {
                check_field_len("achievements.recentUnlocked[]", title, MAX_TEXT_FIELD_BYTES)?;
            }
        }

        if let Some(saves) = &self.saves {
            check_field_len(
                "saves.locationLabel",
                &saves.location_label,
                MAX_TEXT_FIELD_BYTES,
            )?;
            if let Some(note) = &saves.read_only_note {
                check_field_len("saves.readOnlyNote", note, MAX_TEXT_FIELD_BYTES)?;
            }
        }

        Ok(())
    }

    /// Serialises to a bounded single-line JSON payload.
    pub fn to_wire_json(&self) -> Result<String, GameDetailsError> {
        self.validate()?;
        let line = serde_json::to_string(self)?;
        if line.len() > MAX_GAME_DETAILS_BYTES {
            return Err(GameDetailsError::FrameTooLarge {
                bytes: line.len(),
                max: MAX_GAME_DETAILS_BYTES,
            });
        }
        Ok(line)
    }

    /// Parses and validates a single-line JSON payload.
    pub fn from_wire_json(line: &str) -> Result<Self, GameDetailsError> {
        if line.len() > MAX_GAME_DETAILS_BYTES {
            return Err(GameDetailsError::FrameTooLarge {
                bytes: line.len(),
                max: MAX_GAME_DETAILS_BYTES,
            });
        }
        let parsed: Self = serde_json::from_str(line)?;
        parsed.validate()?;
        Ok(parsed)
    }
}

fn check_field_len(field: &'static str, value: &str, max: usize) -> Result<(), GameDetailsError> {
    if value.len() > max {
        return Err(GameDetailsError::FieldTooLong {
            field,
            bytes: value.len(),
            max,
        });
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    fn sample_payload() -> GameDetailsPayload {
        GameDetailsPayload {
            game_id: "chrono-trigger".into(),
            releases: vec![
                GameReleaseDto {
                    id: "chrono-trigger:mesen".into(),
                    label: "Super Nintendo (Mesen)".into(),
                    store: "Mesen".into(),
                    platform: "Super Nintendo".into(),
                    status: CompanionGameStatus::Emulated,
                    playtime_ms: 66_000_000,
                    install_size_bytes: Some(4_194_304),
                    is_preferred: true,
                },
                GameReleaseDto {
                    id: "chrono-trigger:steam".into(),
                    label: "PC (Steam)".into(),
                    store: "Steam".into(),
                    platform: "PC".into(),
                    status: CompanionGameStatus::Installed,
                    playtime_ms: 20_700_000,
                    install_size_bytes: Some(2_040_109_465),
                    is_preferred: false,
                },
            ],
            playtime_sources: vec![
                PlaytimeSourceDto {
                    source: "Emulated".into(),
                    playtime_ms: 66_000_000,
                },
                PlaytimeSourceDto {
                    source: "Steam".into(),
                    playtime_ms: 20_700_000,
                },
            ],
            tags: vec!["RPG".into(), "Time travel".into(), "Classic".into()],
            age_rating: Some("PEGI 12".into()),
            recent_sessions: vec![RecentSessionDto {
                started_at_ms: 1_764_300_000_000,
                duration_ms: 5_400_000,
                device_name: "Living room TV".into(),
            }],
            achievements: Some(AchievementSummaryDto {
                unlocked: 14,
                total: 24,
                recent_unlocked: vec!["Beyond Time".into(), "The Millennial Fair".into()],
            }),
            saves: Some(SaveSummaryDto {
                slot_count: 4,
                last_synced_at_ms: Some(1_764_305_400_000),
                location_label: "Local + Caskade sync".into(),
                read_only_note: Some("Manage saves on desktop Caskade.".into()),
            }),
        }
    }

    #[test]
    fn get_game_details_command_round_trips_with_exact_camel_case_wire_format() {
        let cmd = GetGameDetailsCommand::new("hades-ii");
        let encoded = cmd.to_wire_json().expect("serialise GetGameDetails");
        assert_eq!(encoded, r#"{"type":"getGameDetails","gameId":"hades-ii"}"#);
        assert!(!encoded.contains('\n'));

        let decoded =
            GetGameDetailsCommand::from_wire_json(&encoded).expect("deserialise GetGameDetails");
        assert_eq!(decoded, cmd);
    }

    #[test]
    fn get_game_details_command_rejects_wrong_tag_and_empty_game_id() {
        let wrong_tag = r#"{"type":"listGames","gameId":"hades-ii"}"#;
        assert!(GetGameDetailsCommand::from_wire_json(wrong_tag).is_err());

        let empty = GetGameDetailsCommand::new("   ");
        assert!(matches!(
            empty.to_wire_json(),
            Err(GameDetailsError::EmptyGameId)
        ));

        let oversized_line = format!(
            r#"{{"type":"getGameDetails","gameId":"{}"}}"#,
            "a".repeat(MAX_COMMAND_BYTES)
        );
        assert!(matches!(
            GetGameDetailsCommand::from_wire_json(&oversized_line),
            Err(GameDetailsError::FrameTooLarge { .. })
        ));
    }

    #[test]
    fn game_details_payload_and_event_round_trip_with_camel_case_field_parity() {
        let payload = sample_payload();
        let encoded = payload.to_wire_json().expect("serialise payload");
        assert!(!encoded.contains('\n'));

        let value: serde_json::Value = serde_json::from_str(&encoded).expect("parse json value");
        assert_eq!(value["gameId"], "chrono-trigger");
        assert_eq!(value["ageRating"], "PEGI 12");
        assert_eq!(value["releases"][0]["playtimeMs"], 66_000_000);
        assert_eq!(value["releases"][0]["installSizeBytes"], 4_194_304);
        assert_eq!(value["releases"][0]["isPreferred"], true);
        assert_eq!(value["releases"][0]["status"], "emulated");
        assert_eq!(value["playtimeSources"][1]["source"], "Steam");
        assert_eq!(value["playtimeSources"][1]["playtimeMs"], 20_700_000);
        assert_eq!(
            value["recentSessions"][0]["startedAtMs"],
            1_764_300_000_000i64
        );
        assert_eq!(value["recentSessions"][0]["durationMs"], 5_400_000);
        assert_eq!(value["recentSessions"][0]["deviceName"], "Living room TV");
        assert_eq!(value["achievements"]["unlocked"], 14);
        assert_eq!(value["achievements"]["total"], 24);
        assert_eq!(value["achievements"]["recentUnlocked"][0], "Beyond Time");
        assert_eq!(value["saves"]["slotCount"], 4);
        assert_eq!(value["saves"]["lastSyncedAtMs"], 1_764_305_400_000i64);
        assert_eq!(value["saves"]["locationLabel"], "Local + Caskade sync");
        assert_eq!(
            value["saves"]["readOnlyNote"],
            "Manage saves on desktop Caskade."
        );

        let decoded = GameDetailsPayload::from_wire_json(&encoded).expect("deserialise payload");
        assert_eq!(decoded, payload);

        let event = GameDetailsEvent::GameDetails(payload.clone());
        let event_json = serde_json::to_string(&event).expect("serialise event");
        assert!(event_json.contains(r#""type":"gameDetails""#));
        assert!(event_json.contains(r#""gameId":"chrono-trigger""#));
        let decoded_event: GameDetailsEvent =
            serde_json::from_str(&event_json).expect("deserialise event");
        assert_eq!(decoded_event, event);
    }

    #[test]
    fn minimal_payload_omits_optional_fields_and_defaults_cleanly() {
        let minimal = GameDetailsPayload {
            game_id: "disco-elysium".into(),
            releases: vec![],
            playtime_sources: vec![],
            tags: vec![],
            age_rating: None,
            recent_sessions: vec![],
            achievements: None,
            saves: None,
        };
        let encoded = minimal.to_wire_json().expect("serialise minimal");
        assert_eq!(encoded, r#"{"gameId":"disco-elysium"}"#);
        let decoded = GameDetailsPayload::from_wire_json(&encoded).expect("deserialise minimal");
        assert_eq!(decoded, minimal);
    }

    #[test]
    fn payload_validation_enforces_bounds_and_invariants() {
        let mut too_many_releases = sample_payload();
        too_many_releases.releases = (0..=MAX_RELEASES)
            .map(|i| GameReleaseDto {
                id: format!("rel-{i}"),
                label: "PC".into(),
                store: "Steam".into(),
                platform: "PC".into(),
                status: CompanionGameStatus::Installed,
                playtime_ms: 0,
                install_size_bytes: None,
                is_preferred: false,
            })
            .collect();
        assert!(matches!(
            too_many_releases.validate(),
            Err(GameDetailsError::TooManyReleases { .. })
        ));

        let mut too_many_sources = sample_payload();
        too_many_sources.playtime_sources = (0..=MAX_PLAYTIME_SOURCES)
            .map(|i| PlaytimeSourceDto {
                source: format!("src-{i}"),
                playtime_ms: 1000,
            })
            .collect();
        assert!(matches!(
            too_many_sources.validate(),
            Err(GameDetailsError::TooManyPlaytimeSources { .. })
        ));

        let mut too_many_tags = sample_payload();
        too_many_tags.tags = (0..=MAX_TAGS).map(|i| format!("tag-{i}")).collect();
        assert!(matches!(
            too_many_tags.validate(),
            Err(GameDetailsError::TooManyTags { .. })
        ));

        let mut too_many_sessions = sample_payload();
        too_many_sessions.recent_sessions = (0..=MAX_RECENT_SESSIONS)
            .map(|i| RecentSessionDto {
                started_at_ms: i as i64,
                duration_ms: 60_000,
                device_name: "Den PC".into(),
            })
            .collect();
        assert!(matches!(
            too_many_sessions.validate(),
            Err(GameDetailsError::TooManyRecentSessions { .. })
        ));

        let mut bad_achievements = sample_payload();
        bad_achievements.achievements = Some(AchievementSummaryDto {
            unlocked: 30,
            total: 20,
            recent_unlocked: vec![],
        });
        assert!(matches!(
            bad_achievements.validate(),
            Err(GameDetailsError::InvalidAchievementCounts {
                unlocked: 30,
                total: 20
            })
        ));

        let mut too_many_recent_ach = sample_payload();
        too_many_recent_ach.achievements = Some(AchievementSummaryDto {
            unlocked: 21,
            total: 30,
            recent_unlocked: (0..=MAX_RECENT_ACHIEVEMENTS)
                .map(|i| format!("Achievement {i}"))
                .collect(),
        });
        assert!(matches!(
            too_many_recent_ach.validate(),
            Err(GameDetailsError::TooManyRecentAchievements { .. })
        ));

        let mut empty_release_id = sample_payload();
        empty_release_id.releases[0].id = "   ".into();
        assert!(matches!(
            empty_release_id.validate(),
            Err(GameDetailsError::EmptyReleaseId)
        ));

        let mut oversized_tag = sample_payload();
        oversized_tag.tags = vec!["x".repeat(MAX_TEXT_FIELD_BYTES + 1)];
        assert!(matches!(
            oversized_tag.validate(),
            Err(GameDetailsError::FieldTooLong {
                field: "tags[]",
                ..
            })
        ));
    }
}
