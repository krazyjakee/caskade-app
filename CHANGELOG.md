# Changelog

All notable changes to the Caskade Companion app (`caskade-app`) are documented here.

## [Unreleased]

## [0.0.2] - 2026-11-29

### Added

- Stream to this phone: a game page offers to stream the game from a computer that hosts streams through the phone's own Moonlight app. Android opens the game in Moonlight directly; iOS shows the steps, since Moonlight can't be opened from another app there yet. The four-digit code Moonlight shows while pairing can be entered in the app and is relayed to the computer.
- Install games from a QR code, a `caskade://install?url=…` link or a pasted https/http/magnet link: the paired computer asks its user to confirm before anything downloads. Requests for an offline computer wait in an Install Queue (send now, change device, move to top, remove, send all, clear) that survives restarts and offers to send when the computer is back (#34).
- Live camera preview and on-device QR decoding (CameraX with ZXing on Android, AVFoundation on iOS); no ML Kit or Play services (#33).
- iOS privacy manifest (`PrivacyInfo.xcprivacy`) and `ITSAppUsesNonExemptEncryption = false` (#28).
- Store screenshots, Play graphics and English/Swedish listing copy under `store-media/`, generated from seeded demo data and size-checked (#30).

### Changed

- iOS Live Activities are deferred to 1.1: Info.plist no longer declares them and the toggle is hidden on iOS until the widget extension is signed (#31).
- Android release builds: 64-bit native libraries are linked and checked for 16 KB pages, R8 shrinking is on with explicit keep rules, and Gradle refuses a targetSdk below 35 (#29).

### Fixed

- The QR scanner no longer stays on "Checking camera access…" after camera permission is granted, and re-checks when you come back from Settings (#33).
- The iOS Xcode project no longer gives one object ID to two entries.

## [0.0.1] - 2026-11-28

### Added

- Full Flutter iOS and Android companion app (`dev.caskade.app`) with live `flutter_rust_bridge` + `iroh` (`caskade/sync/1`, `Purpose::Control`) Rust bridge, hardware-backed encrypted keystore, mDNS LAN discovery, 6-digit code & `caskade://pair` QR/deep-link pairing, offline SQLite FTS5 library cache, bounded thumbnails, Couch Remote with on-screen keyboard, Wake-on-LAN with automatic MAC discovery, opt-in remote host power controls, tablet split layout, English & Swedish localization, and full accessibility audit.
- Four built-in themes (Nexus, Cobalt, Emerald, Engage) with high-contrast and reduced-motion support, branded app icons and launch screens, About screen with generated legal notices, and release/bundle CI workflows.
