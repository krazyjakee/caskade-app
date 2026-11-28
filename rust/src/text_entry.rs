//! Safe bounded mobile keyboard text-entry command (`CompanionCommand::TypeText`).
//!
//! Standalone wire type and validation module designed to match
//! `CompanionCommand`'s `#[serde(tag = "type", rename_all = "camelCase")]`
//! JSON-line format byte for byte:
//!
//! ```json
//! {"type":"typeText","text":"Hades II","submit":false}
//! ```
//!
//! Safety guarantees:
//! - Strips ASCII C0/C1 control characters and Unicode line/paragraph
//!   separators while preserving normal spaces (`' '`) and printable Unicode.
//! - Enforces a strict UTF-8 byte cap ([`MAX_TYPE_TEXT_BYTES`] = 512 bytes) on
//!   both construction and deserialisation so oversized payloads are rejected
//!   cleanly.

#![forbid(unsafe_code)]

use serde::{Deserialize, Deserializer, Serialize, Serializer};
use thiserror::Error;

use crate::protocol::MAX_COMMAND_BYTES;

/// Maximum UTF-8 byte length accepted for a single `TypeText` payload.
pub const MAX_TYPE_TEXT_BYTES: usize = 512;

/// Validation and framing errors for [`TypeTextCommand`].
#[derive(Debug, Error, PartialEq, Eq)]
pub enum TypeTextError {
    #[error("text input exceeds limit: {actual} bytes > {max} bytes")]
    TooLong { actual: usize, max: usize },
    #[error("typeText frame exceeds limit: {actual} bytes > {max} bytes")]
    FrameTooLarge { actual: usize, max: usize },
    #[error("invalid typeText JSON frame: {0}")]
    InvalidJson(String),
}

/// Returns `true` when `ch` is safe to forward into desktop search or
/// console-mode text inputs (printable characters and normal spaces).
///
/// Control characters (including `\0`, `\t`, `\r`, `\n`, ESC, DEL, and C1
/// controls) as well as Unicode line/paragraph separators (`U+2028`, `U+2029`)
/// are stripped.
pub const fn is_allowed_text_char(ch: char) -> bool {
    !ch.is_control() && ch != '\u{2028}' && ch != '\u{2029}'
}

/// Strips unsafe control characters from `raw` while preserving normal spaces
/// and printable Unicode text.
pub fn sanitise_type_text(raw: &str) -> String {
    raw.chars().filter(|&ch| is_allowed_text_char(ch)).collect()
}

/// Mobile keyboard text-entry command wire payload.
///
/// Serialises identically to `CompanionCommand::TypeText { text, submit }` with
/// `#[serde(tag = "type", rename_all = "camelCase", rename_all_fields = "camelCase")]`:
/// `{"type":"typeText","text":...,"submit":...}`.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct TypeTextCommand {
    /// Sanitised UTF-8 text bounded to at most [`MAX_TYPE_TEXT_BYTES`] bytes.
    /// An empty string clears the host's active search field.
    pub text: String,
    /// When `true`, submits the desktop search or console-mode input after
    /// applying [`text`](Self::text).
    pub submit: bool,
}

impl TypeTextCommand {
    /// Sanitises `raw_text`, enforces the [`MAX_TYPE_TEXT_BYTES`] UTF-8 byte
    /// limit, and constructs a validated [`TypeTextCommand`].
    pub fn new(raw_text: &str, submit: bool) -> Result<Self, TypeTextError> {
        let sanitised = sanitise_type_text(raw_text);
        if sanitised.len() > MAX_TYPE_TEXT_BYTES {
            return Err(TypeTextError::TooLong {
                actual: sanitised.len(),
                max: MAX_TYPE_TEXT_BYTES,
            });
        }
        Ok(Self {
            text: sanitised,
            submit,
        })
    }

    /// Validates that [`text`](Self::text) obeys the [`MAX_TYPE_TEXT_BYTES`]
    /// UTF-8 byte cap.
    pub fn validate(&self) -> Result<(), TypeTextError> {
        if self.text.len() > MAX_TYPE_TEXT_BYTES {
            return Err(TypeTextError::TooLong {
                actual: self.text.len(),
                max: MAX_TYPE_TEXT_BYTES,
            });
        }
        Ok(())
    }

    /// Sanitises [`text`](Self::text) and validates the UTF-8 byte cap,
    /// returning a safe [`TypeTextCommand`].
    pub fn into_sanitised(self) -> Result<Self, TypeTextError> {
        Self::new(&self.text, self.submit)
    }

    /// Serialises this command to a compact single-line JSON wire frame after
    /// validating bounds and sanitising any control characters.
    pub fn to_json_line(&self) -> Result<String, TypeTextError> {
        let safe = Self::new(&self.text, self.submit)?;
        let line = serde_json::to_string(&safe)
            .map_err(|err| TypeTextError::InvalidJson(err.to_string()))?;
        if line.len() > MAX_COMMAND_BYTES {
            return Err(TypeTextError::FrameTooLarge {
                actual: line.len(),
                max: MAX_COMMAND_BYTES,
            });
        }
        Ok(line)
    }

    /// Parses and validates a single JSON wire frame into a [`TypeTextCommand`].
    pub fn from_json_line(line: &str) -> Result<Self, TypeTextError> {
        if line.len() > MAX_COMMAND_BYTES {
            return Err(TypeTextError::FrameTooLarge {
                actual: line.len(),
                max: MAX_COMMAND_BYTES,
            });
        }
        let wire: TypeTextWireOwned = serde_json::from_str(line)
            .map_err(|err| TypeTextError::InvalidJson(err.to_string()))?;
        let TypeTextWireOwned::TypeText { text, submit } = wire;
        Self::new(&text, submit)
    }
}

#[derive(Serialize)]
#[serde(
    tag = "type",
    rename_all = "camelCase",
    rename_all_fields = "camelCase"
)]
enum TypeTextWireRef<'a> {
    TypeText { text: &'a str, submit: bool },
}

#[derive(Deserialize)]
#[serde(
    tag = "type",
    rename_all = "camelCase",
    rename_all_fields = "camelCase"
)]
enum TypeTextWireOwned {
    TypeText {
        text: String,
        #[serde(default)]
        submit: bool,
    },
}

impl Serialize for TypeTextCommand {
    fn serialize<S: Serializer>(&self, serializer: S) -> Result<S::Ok, S::Error> {
        let wire = TypeTextWireRef::TypeText {
            text: &self.text,
            submit: self.submit,
        };
        wire.serialize(serializer)
    }
}

impl<'de> Deserialize<'de> for TypeTextCommand {
    fn deserialize<D: Deserializer<'de>>(deserializer: D) -> Result<Self, D::Error> {
        let wire = TypeTextWireOwned::deserialize(deserializer)?;
        let TypeTextWireOwned::TypeText { text, submit } = wire;
        Self::new(&text, submit).map_err(serde::de::Error::custom)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn wire_json_matches_companion_command_tag_and_fields() {
        let live = TypeTextCommand::new("Hades II", false).expect("valid live search");
        let live_json = live.to_json_line().expect("serialise live search");
        assert_eq!(
            live_json,
            r#"{"type":"typeText","text":"Hades II","submit":false}"#
        );
        assert!(!live_json.contains('\n'));
        assert!(live_json.len() < MAX_COMMAND_BYTES);

        let parsed_live = TypeTextCommand::from_json_line(&live_json).expect("deserialise live");
        assert_eq!(parsed_live, live);

        let submitted = TypeTextCommand::new("Chrono Trigger", true).expect("valid submit");
        let submitted_json = serde_json::to_string(&submitted).expect("serialise submit");
        assert_eq!(
            submitted_json,
            r#"{"type":"typeText","text":"Chrono Trigger","submit":true}"#
        );

        let parsed_submitted: TypeTextCommand =
            serde_json::from_str(&submitted_json).expect("deserialise submit");
        assert_eq!(parsed_submitted, submitted);

        let cleared = TypeTextCommand::new("", false).expect("empty clears search");
        let cleared_json = cleared.to_json_line().expect("serialise clear");
        assert_eq!(
            cleared_json,
            r#"{"type":"typeText","text":"","submit":false}"#
        );
    }

    #[test]
    fn strips_control_characters_while_preserving_spaces_and_unicode() {
        let raw = "Hades\tII\r\n\0\x07\x1b\x7f\u{0085}\u{2028}\u{2029} — 日本語 🎮";
        let cmd = TypeTextCommand::new(raw, false).expect("sanitised command");
        assert_eq!(cmd.text, "HadesII — 日本語 🎮");

        let with_spaces =
            TypeTextCommand::new("Hollow Knight: Silksong", true).expect("normal spaces preserved");
        assert_eq!(with_spaces.text, "Hollow Knight: Silksong");

        // Control characters arriving over the wire are also stripped cleanly.
        let wire = r#"{"type":"typeText","text":"Celeste\n\t\u0000Classic","submit":false}"#;
        let parsed: TypeTextCommand = serde_json::from_str(wire).expect("deserialise sanitised");
        assert_eq!(parsed.text, "CelesteClassic");
        assert!(!parsed.submit);
    }

    #[test]
    fn enforces_512_byte_utf8_boundary() {
        // Exact 512 ASCII bytes succeeds.
        let exact_ascii = "a".repeat(MAX_TYPE_TEXT_BYTES);
        let cmd = TypeTextCommand::new(&exact_ascii, false).expect("512 ASCII bytes allowed");
        assert_eq!(cmd.text.len(), MAX_TYPE_TEXT_BYTES);
        let json = cmd.to_json_line().expect("serialises cleanly");
        assert_eq!(
            TypeTextCommand::from_json_line(&json).expect("round-trips"),
            cmd
        );

        // 513 ASCII bytes is rejected cleanly.
        let over_ascii = "a".repeat(MAX_TYPE_TEXT_BYTES + 1);
        assert_eq!(
            TypeTextCommand::new(&over_ascii, false),
            Err(TypeTextError::TooLong {
                actual: MAX_TYPE_TEXT_BYTES + 1,
                max: MAX_TYPE_TEXT_BYTES,
            })
        );

        // Multi-byte UTF-8: 'あ' is 3 bytes. 170 * 3 = 510 bytes (allowed);
        // 171 * 3 = 513 bytes (rejected even though char count is 171 < 512).
        let exact_multibyte = "あ".repeat(170);
        assert_eq!(exact_multibyte.len(), 510);
        let multi_ok =
            TypeTextCommand::new(&exact_multibyte, true).expect("510 UTF-8 bytes allowed");
        assert_eq!(multi_ok.text.len(), 510);

        let over_multibyte = "あ".repeat(171);
        assert_eq!(over_multibyte.len(), 513);
        assert_eq!(
            TypeTextCommand::new(&over_multibyte, true),
            Err(TypeTextError::TooLong {
                actual: 513,
                max: MAX_TYPE_TEXT_BYTES,
            })
        );

        // Oversized wire JSON is rejected on deserialisation too.
        let oversized_wire = format!(
            r#"{{"type":"typeText","text":"{}","submit":false}}"#,
            "x".repeat(MAX_TYPE_TEXT_BYTES + 1)
        );
        assert!(serde_json::from_str::<TypeTextCommand>(&oversized_wire).is_err());
        assert_eq!(
            TypeTextCommand::from_json_line(&oversized_wire),
            Err(TypeTextError::TooLong {
                actual: MAX_TYPE_TEXT_BYTES + 1,
                max: MAX_TYPE_TEXT_BYTES,
            })
        );
    }

    #[test]
    fn rejects_wrong_command_tag_and_oversized_frame() {
        let wrong_tag = r#"{"type":"padAction","action":"search"}"#;
        assert!(TypeTextCommand::from_json_line(wrong_tag).is_err());

        let huge_frame = " ".repeat(MAX_COMMAND_BYTES + 1);
        assert_eq!(
            TypeTextCommand::from_json_line(&huge_frame),
            Err(TypeTextError::FrameTooLarge {
                actual: MAX_COMMAND_BYTES + 1,
                max: MAX_COMMAND_BYTES,
            })
        );
    }
}
