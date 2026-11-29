//! Validation and redaction of the install links a companion sends with
//! `CompanionCommand::RequestInstall` (#34).
//!
//! Mirrors what desktop Caskade accepts from a companion
//! (`companion_install_input` in krazyjakee/caskade#199): an HTTP(S) URL with
//! a host and no credentials, a magnet link naming a BitTorrent info hash, or
//! a `caskade://install?url=…` link wrapping one of those. `file:` URLs,
//! `?path=` links and local paths are refused: a phone mustn't name files on
//! the desktop. Download URLs can carry signed tokens, so they are never
//! logged; [`redact_install_url`] gives the part that is safe to show.

#![forbid(unsafe_code)]

use url::Url;

/// Longest install URL accepted, so the `RequestInstall` frame stays within
/// [`crate::protocol::MAX_COMMAND_BYTES`].
pub const MAX_INSTALL_URL_BYTES: usize = 3800;

/// Longest magnet display name shown by [`redact_install_url`].
const MAX_LABEL_CHARS: usize = 80;

/// Why an install link was refused before anything was sent.
#[derive(Debug, Clone, Copy, PartialEq, Eq, thiserror::Error)]
pub enum InstallUrlError {
    #[error("Enter a link to install from.")]
    Empty,
    #[error("That link is too long to send.")]
    TooLong,
    #[error("That doesn't look like a link.")]
    Malformed,
    #[error("Caskade can't install from a file path. Use a web or magnet link.")]
    LocalPath,
    #[error("That web link needs a host and mustn't include a user name or password.")]
    InvalidWebUrl,
    #[error("A magnet link needs a BitTorrent info hash (xt=urn:btih:…).")]
    MagnetWithoutHash,
    #[error("A caskade://install link needs one ?url= with a web or magnet link.")]
    InvalidDeepLink,
    #[error("Caskade can install from https, http and magnet links only.")]
    UnsupportedScheme,
}

/// Validates `raw` and returns the web or magnet URL to send, unwrapping a
/// `caskade://install?url=…` link.
pub fn normalise_install_url(raw: &str) -> Result<String, InstallUrlError> {
    let value = raw.trim();
    if value.is_empty() {
        return Err(InstallUrlError::Empty);
    }
    if value.len() > MAX_INSTALL_URL_BYTES {
        return Err(InstallUrlError::TooLong);
    }
    if value.chars().any(char::is_control) {
        return Err(InstallUrlError::Malformed);
    }
    if looks_like_local_path(value) {
        return Err(InstallUrlError::LocalPath);
    }
    let url = Url::parse(value).map_err(|_| InstallUrlError::Malformed)?;
    if url.scheme() == "caskade" {
        return unwrap_deep_link(&url);
    }
    web_or_magnet(url)
}

/// The part of an install link that is safe to log or show: the host of a
/// web URL, the display name (`dn`) of a magnet link, or a placeholder.
pub fn redact_install_url(raw: &str) -> String {
    let Ok(url) = normalise_install_url(raw) else {
        return "<invalid install link>".to_owned();
    };
    let Ok(parsed) = Url::parse(&url) else {
        return "<invalid install link>".to_owned();
    };
    if parsed.scheme() == "magnet" {
        let name = parsed
            .query_pairs()
            .find(|(key, _)| key == "dn")
            .map(|(_, value)| {
                value
                    .chars()
                    .filter(|c| !c.is_control())
                    .take(MAX_LABEL_CHARS)
                    .collect::<String>()
                    .trim()
                    .to_owned()
            })
            .filter(|name| !name.is_empty());
        return name.unwrap_or_else(|| "magnet link".to_owned());
    }
    parsed
        .host_str()
        .unwrap_or("<invalid install link>")
        .to_owned()
}

fn unwrap_deep_link(link: &Url) -> Result<String, InstallUrlError> {
    // `caskade://install?…`, or `caskade:install?…` from strict handlers.
    let action = format!("{}{}", link.host_str().unwrap_or_default(), link.path());
    if !action.trim_matches('/').eq_ignore_ascii_case("install") {
        return Err(InstallUrlError::InvalidDeepLink);
    }
    let mut inner = None;
    for (key, value) in link.query_pairs() {
        match key.as_ref() {
            "path" => return Err(InstallUrlError::LocalPath),
            "url" if inner.is_some() => return Err(InstallUrlError::InvalidDeepLink),
            "url" => inner = Some(value.into_owned()),
            _ => {}
        }
    }
    let inner = inner.ok_or(InstallUrlError::InvalidDeepLink)?;
    let inner = inner.trim();
    if inner.chars().any(char::is_control) {
        return Err(InstallUrlError::InvalidDeepLink);
    }
    if looks_like_local_path(inner) {
        return Err(InstallUrlError::LocalPath);
    }
    let url = Url::parse(inner).map_err(|_| InstallUrlError::InvalidDeepLink)?;
    if url.scheme() == "caskade" {
        return Err(InstallUrlError::InvalidDeepLink);
    }
    web_or_magnet(url)
}

fn web_or_magnet(url: Url) -> Result<String, InstallUrlError> {
    match url.scheme() {
        "http" | "https" => {
            if url.host_str().is_none_or(str::is_empty)
                || !url.username().is_empty()
                || url.password().is_some()
            {
                return Err(InstallUrlError::InvalidWebUrl);
            }
            Ok(url.to_string())
        }
        "magnet" => {
            if url
                .query_pairs()
                .any(|(key, value)| key == "xt" && value.starts_with("urn:btih:"))
            {
                Ok(url.to_string())
            } else {
                Err(InstallUrlError::MagnetWithoutHash)
            }
        }
        "file" => Err(InstallUrlError::LocalPath),
        _ => Err(InstallUrlError::UnsupportedScheme),
    }
}

/// Unix, home-relative, UNC and Windows drive paths, which [`Url::parse`]
/// would otherwise misread (`C:\…` as a `c:` URL).
fn looks_like_local_path(value: &str) -> bool {
    if value.starts_with('/') || value.starts_with('\\') || value.starts_with('~') {
        return true;
    }
    let bytes = value.as_bytes();
    bytes.len() >= 2
        && bytes[0].is_ascii_alphabetic()
        && bytes[1] == b':'
        && (bytes.len() == 2 || matches!(bytes[2], b'\\' | b'/'))
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::protocol::{CompanionCommand, MAX_COMMAND_BYTES};

    const MAGNET: &str = "magnet:?xt=urn:btih:0123456789abcdef0123456789abcdef01234567";

    #[test]
    fn web_and_magnet_links_pass_and_install_links_unwrap() {
        for (raw, expected) in [
            (
                "https://example.invalid/game.zip?t=1",
                "https://example.invalid/game.zip?t=1",
            ),
            (
                "  http://example.invalid/game.zip  ",
                "http://example.invalid/game.zip",
            ),
            (MAGNET, MAGNET),
            (
                "caskade://install?url=https%3A%2F%2Fexample.invalid%2Fgame.zip",
                "https://example.invalid/game.zip",
            ),
            (
                "caskade:install?url=https%3A%2F%2Fexample.invalid%2Fgame.zip",
                "https://example.invalid/game.zip",
            ),
            (
                "caskade://install?url=magnet%3A%3Fxt%3Durn%3Abtih%3A0123456789abcdef0123456789abcdef01234567",
                MAGNET,
            ),
        ] {
            assert_eq!(normalise_install_url(raw).as_deref(), Ok(expected), "{raw}");
        }
    }

    #[test]
    fn local_paths_files_and_other_schemes_are_refused() {
        for (raw, expected) in [
            ("", InstallUrlError::Empty),
            ("   ", InstallUrlError::Empty),
            ("file:///etc/passwd", InstallUrlError::LocalPath),
            (
                "caskade://install?path=%2Fhome%2Fme%2Fgame.exe",
                InstallUrlError::LocalPath,
            ),
            ("caskade:install?path=/tmp/game", InstallUrlError::LocalPath),
            (
                "caskade://install?url=file%3A%2F%2F%2Fetc%2Fpasswd",
                InstallUrlError::LocalPath,
            ),
            (
                "caskade://install?url=%2Ftmp%2Fgame.zip",
                InstallUrlError::LocalPath,
            ),
            ("/tmp/game.zip", InstallUrlError::LocalPath),
            ("~/game.zip", InstallUrlError::LocalPath),
            (r"C:\games\game.zip", InstallUrlError::LocalPath),
            (r"\\host\share\game.exe", InstallUrlError::LocalPath),
            ("javascript:alert(1)", InstallUrlError::UnsupportedScheme),
            (
                "ftp://example.invalid/game.zip",
                InstallUrlError::UnsupportedScheme,
            ),
            ("caskade://share?x=1", InstallUrlError::InvalidDeepLink),
            (
                "caskade://pair?t=caskadepairabcdefghijklmnop",
                InstallUrlError::InvalidDeepLink,
            ),
            ("caskade://install", InstallUrlError::InvalidDeepLink),
            (
                "caskade://install?url=https%3A%2F%2Fa.invalid&url=https%3A%2F%2Fb.invalid",
                InstallUrlError::InvalidDeepLink,
            ),
            (
                "caskade://install?url=caskade%3A%2F%2Finstall%3Furl%3Dx",
                InstallUrlError::InvalidDeepLink,
            ),
            (
                "https://user:secret@example.invalid/game.zip",
                InstallUrlError::InvalidWebUrl,
            ),
            ("magnet:?dn=Game", InstallUrlError::MagnetWithoutHash),
            ("not a link", InstallUrlError::Malformed),
            ("https://example.invalid/\u{7}", InstallUrlError::Malformed),
        ] {
            assert_eq!(normalise_install_url(raw), Err(expected), "{raw}");
        }
        let long = format!(
            "https://example.invalid/{}",
            "a".repeat(MAX_INSTALL_URL_BYTES)
        );
        assert_eq!(normalise_install_url(&long), Err(InstallUrlError::TooLong));
    }

    #[test]
    fn the_longest_accepted_url_fits_one_command_frame() {
        let path = "a".repeat(MAX_INSTALL_URL_BYTES - "https://example.invalid/".len());
        let url = normalise_install_url(&format!("https://example.invalid/{path}")).unwrap();
        let line = serde_json::to_string(&CompanionCommand::RequestInstall { url }).unwrap();
        assert!(line.len() < MAX_COMMAND_BYTES, "{}", line.len());
    }

    #[test]
    fn redaction_keeps_only_the_host_or_magnet_name() {
        assert_eq!(
            redact_install_url("https://cdn.example.invalid/game.zip?token=s3cr3t"),
            "cdn.example.invalid"
        );
        assert_eq!(
            redact_install_url(
                "caskade://install?url=https%3A%2F%2Fcdn.example.invalid%2Fg.zip%3Fsig%3Dabc"
            ),
            "cdn.example.invalid"
        );
        assert_eq!(
            redact_install_url(&format!("{MAGNET}&dn=Celeste+Deluxe&tr=udp%3A%2F%2Ft")),
            "Celeste Deluxe"
        );
        assert_eq!(redact_install_url(MAGNET), "magnet link");
        assert_eq!(
            redact_install_url("file:///etc/passwd"),
            "<invalid install link>"
        );
        for raw in [
            "https://cdn.example.invalid/game.zip?token=s3cr3t",
            "caskade://install?path=%2Fhome%2Fme%2Fsecret.exe",
        ] {
            let redacted = redact_install_url(raw);
            assert!(!redacted.contains("s3cr3t") && !redacted.contains("secret"));
        }
        // Errors never repeat the link either.
        let message = normalise_install_url("ftp://example.invalid/s3cr3t")
            .unwrap_err()
            .to_string();
        assert!(!message.contains("s3cr3t"));
    }
}
