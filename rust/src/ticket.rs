//! `caskade://pair?t=caskadepair…` ticket decoding and 32-byte grants.
//!
//! Wire-compatible with `crates/caskade-sync/src/link_ticket.rs` and
//! `crates/caskade-sync/src/grant.rs`.

#![forbid(unsafe_code)]

use std::collections::BTreeSet;
use std::fmt;
use std::time::{Duration, SystemTime, UNIX_EPOCH};

use iroh::{EndpointAddr, EndpointId, TransportAddr};
use iroh_tickets::{ParseError, Ticket};
use rand::Rng as _;
use serde::{Deserialize, Deserializer, Serialize, Serializer};

pub const LINK_PREFIX: &str = "caskade://pair?t=";
pub const GRANT_BYTES: usize = 32;

/// 32-byte capability grant; never shown in `Debug` output and compared in
/// constant time.
#[derive(Clone, Copy, Eq)]
pub struct Grant([u8; GRANT_BYTES]);

impl Grant {
    pub fn generate() -> Self {
        let mut bytes = [0u8; GRANT_BYTES];
        rand::rng().fill_bytes(&mut bytes);
        Self(bytes)
    }

    pub fn from_bytes(bytes: [u8; GRANT_BYTES]) -> Self {
        Self(bytes)
    }

    pub fn as_bytes(&self) -> &[u8; GRANT_BYTES] {
        &self.0
    }

    /// Constant-time equality comparison so early-returning compares cannot
    /// leak grant bytes.
    pub fn ct_eq(&self, other: &Self) -> bool {
        let mut diff = 0u8;
        for (&a, &b) in self.0.iter().zip(other.0.iter()) {
            diff |= a ^ b;
        }
        std::hint::black_box(diff) == 0
    }

    pub fn to_hex(&self) -> String {
        const DIGITS: &[u8; 16] = b"0123456789abcdef";
        let mut out = String::with_capacity(GRANT_BYTES * 2);
        for byte in self.0 {
            out.push(DIGITS[usize::from(byte >> 4)] as char);
            out.push(DIGITS[usize::from(byte & 0x0f)] as char);
        }
        out
    }

    pub fn parse_hex(text: &str) -> Option<Self> {
        let raw = text.as_bytes();
        if raw.len() != GRANT_BYTES * 2 {
            return None;
        }
        let mut out = [0u8; GRANT_BYTES];
        let (pairs, _) = raw.as_chunks::<2>();
        for (idx, chunk) in pairs.iter().enumerate() {
            let hi = nibble(chunk[0])?;
            let lo = nibble(chunk[1])?;
            out[idx] = (hi << 4) | lo;
        }
        Some(Self(out))
    }
}

fn nibble(byte: u8) -> Option<u8> {
    match byte {
        b'0'..=b'9' => Some(byte - b'0'),
        b'a'..=b'f' => Some(byte - b'a' + 10),
        b'A'..=b'F' => Some(byte - b'A' + 10),
        _ => None,
    }
}

impl PartialEq for Grant {
    fn eq(&self, other: &Self) -> bool {
        self.ct_eq(other)
    }
}

impl fmt::Debug for Grant {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str("Grant(..)")
    }
}

impl Serialize for Grant {
    fn serialize<S: Serializer>(&self, serializer: S) -> Result<S::Ok, S::Error> {
        serializer.serialize_str(&self.to_hex())
    }
}

impl<'de> Deserialize<'de> for Grant {
    fn deserialize<D: Deserializer<'de>>(deserializer: D) -> Result<Self, D::Error> {
        let text = String::deserialize(deserializer)?;
        Self::parse_hex(&text).ok_or_else(|| serde::de::Error::custom("invalid grant"))
    }
}

#[derive(Serialize, Deserialize)]
enum Wire {
    V1 {
        id: EndpointId,
        addrs: BTreeSet<TransportAddr>,
        grant: [u8; GRANT_BYTES],
        expires_at: u64,
    },
}

/// Decoded `caskade://pair?t=caskadepair…` pairing ticket.
#[derive(Clone, PartialEq, Eq)]
pub struct PairingLink {
    pub addr: EndpointAddr,
    pub grant: Grant,
    pub expires_at_secs: u64,
}

impl PairingLink {
    pub fn new(addr: EndpointAddr, grant: Grant, expires_at: SystemTime) -> Self {
        let expires_at_secs = expires_at
            .duration_since(UNIX_EPOCH)
            .map_or(0, |elapsed| elapsed.as_secs());
        Self {
            addr,
            grant,
            expires_at_secs,
        }
    }

    pub fn expired(&self, now: SystemTime) -> bool {
        now >= UNIX_EPOCH + Duration::from_secs(self.expires_at_secs)
    }

    pub fn to_url(&self) -> String {
        format!("{LINK_PREFIX}{}", self.encode_string())
    }

    pub fn parse(raw: &str) -> Result<Self, ParseError> {
        let trimmed = raw.trim();
        let stripped = strip_prefix_ignore_case(trimmed, LINK_PREFIX).unwrap_or(trimmed);
        let token = stripped.split(['&', '#']).next().unwrap_or_default();
        Self::decode_string(&token.to_ascii_lowercase())
    }
}

fn strip_prefix_ignore_case<'a>(text: &'a str, prefix: &str) -> Option<&'a str> {
    let head = text.get(..prefix.len())?;
    head.eq_ignore_ascii_case(prefix)
        .then(|| &text[prefix.len()..])
}

impl Ticket for PairingLink {
    const KIND: &'static str = "caskadepair";

    fn encode_bytes(&self) -> Vec<u8> {
        postcard::to_stdvec(&Wire::V1 {
            id: self.addr.id,
            addrs: self.addr.addrs.clone(),
            grant: *self.grant.as_bytes(),
            expires_at: self.expires_at_secs,
        })
        .expect("pairing link serialises")
    }

    fn decode_bytes(bytes: &[u8]) -> Result<Self, ParseError> {
        let Wire::V1 {
            id,
            addrs,
            grant,
            expires_at,
        } = postcard::from_bytes(bytes)?;
        Ok(Self {
            addr: EndpointAddr { id, addrs },
            grant: Grant::from_bytes(grant),
            expires_at_secs: expires_at,
        })
    }
}

impl fmt::Debug for PairingLink {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.debug_struct("PairingLink")
            .field("peer", &self.addr.id)
            .field("addrs", &self.addr.addrs.len())
            .field("expires_at_secs", &self.expires_at_secs)
            .finish_non_exhaustive()
    }
}

#[cfg(test)]
mod tests {
    use std::net::SocketAddr;

    use super::*;

    #[test]
    fn pairing_link_round_trips_and_hides_grant_in_debug() {
        let id = iroh::SecretKey::generate().public();
        let addr = EndpointAddr::from_parts(
            id,
            [TransportAddr::Ip(
                "127.0.0.1:4100".parse::<SocketAddr>().unwrap(),
            )],
        );
        let grant = Grant::generate();
        let link = PairingLink::new(addr, grant, SystemTime::now() + Duration::from_secs(600));
        let url = link.to_url();
        assert!(url.starts_with("caskade://pair?t=caskadepair"));
        assert_eq!(PairingLink::parse(&url).unwrap(), link);
        let bare = url.strip_prefix(LINK_PREFIX).unwrap();
        assert_eq!(PairingLink::parse(&bare.to_uppercase()).unwrap(), link);
        assert!(!format!("{link:?}").contains(&grant.to_hex()));
    }
}
