//! Rust FFI bridge crate for the Caskade companion app.
//!
//! Designed to be compiled for iOS (`aarch64-apple-ios`,
//! `aarch64-apple-ios-sim`) and Android (`aarch64-linux-android`,
//! `armv7-linux-androideabi`, `x86_64-linux-android`) and exposed to Flutter
//! via `flutter_rust_bridge`.
//!
//! Ownership boundary:
//! - This crate owns the `iroh` endpoint (`ALPN = "caskade/sync/1"`), the
//!   ed25519 device key in the OS keychain (iOS Keychain / Android Keystore),
//!   mDNS discovery, pairing grants, and the line-framed JSON control session.
//! - Dart receives only safe, redacted view models (`DeviceSummary`,
//!   `GameSummary`, `PairingCodeView`, `ControlEvent`). Grants and private keys
//!   never cross the FFI boundary.

#![forbid(unsafe_code)]

pub mod protocol;
