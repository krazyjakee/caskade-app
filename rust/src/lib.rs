//! Rust FFI bridge crate for the Caskade companion app.
//!
//! Speaks Caskade's `caskade/sync/1` protocol over `iroh` (QUIC + TLS 1.3),
//! reusing the exact same opening handshake, `caskade://pair` tickets, and
//! line-framed JSON `Purpose::Control` messages as desktop Caskade.
//!
//! Ownership boundary:
//! - This crate owns the `iroh` endpoint (`ALPN = "caskade/sync/1"`), pairing
//!   handshakes, per-peer grants, and live `Purpose::Control` streams.
//! - Dart receives only safe, redacted view models (`InstanceState`,
//!   `CompanionGame`, `CompanionEvent`). Grants and private keys never cross
//!   the FFI boundary into Dart UI state.

#![deny(unsafe_code)]

pub mod api;
pub mod client;
#[allow(unsafe_code)]
mod frb_generated;
pub mod game_details;
pub mod install_url;
pub mod keystore;
pub mod lan;
pub mod pairing;
pub mod peer_store;
pub mod protocol;
pub mod text_entry;
pub mod thumbnails;
pub mod ticket;
pub mod wol;
