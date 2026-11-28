# Changelog

All notable changes to the Caskade Companion app (`caskade-app`) are documented here.

## [Unreleased]

### Added

- Initial Flutter iOS and Android companion app scaffold (`dev.caskade.app`) with Caskade's Nexus dark theme tokens.
- Four-tab companion UI: Home / Now Playing, Library, Couch Remote, and Devices (nearby 6-digit code pairing and `caskade://pair` link pairing) backed by an offline demo household.
- Standalone Rust FFI bridge crate (`rust/`) speaking `caskade/sync/1` over `iroh` (`1.0.3`), wire-compatible `caskade://pair` ticket parsing, and `Purpose::Control` remote sessions.
- Release CI (`.github/workflows/release.yml`, `.github/workflows/bundles.yml`) and release metadata validation (`scripts/check-release-metadata.py`).
