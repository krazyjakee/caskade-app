# Caskade Companion (`caskade-app`)

[![Discord](https://img.shields.io/discord/1089846386566111322?label=Discord&logo=discord&logoColor=white&color=5865F2)](https://discord.gg/3bRsXswsfv)

Flutter companion app for **iOS** and **Android** to browse your [Caskade](https://github.com/krazyjakee/caskade) library and control a connected desktop or living-room instance.

## What it does

- **Now Playing & Home**: See what is running on your connected Caskade PC or TV, launch or stop games in one press, toggle console mode, wake sleeping machines, and trigger library sync.
- **Library**: Search, filter (`All Games`, `Installed`, `Recently Played`, `Emulated`, `Favourites`), sort, star favourites, inspect details, and start games remotely.
- **Couch Remote**: Drive Caskade's console mode and desktop shell from your phone with a tactile D-pad, `A`/`B`/`X`/`Y`, bumpers, `Guide`, and direct view shortcuts.
- **Install from QR codes**: Scan a game's QR code, open a `caskade://install?url=…` link, or add a download URL to send it to a paired desktop for confirmation; requests for an offline desktop wait in the **Install queue** and are offered again when it comes back.
- **Stream to this phone**: Play a game from a computer that hosts streams on this phone through the free Moonlight app. On Android, Stream opens the game in Moonlight directly; on iPhone and iPad, Caskade walks you through choosing it there. The code Moonlight shows while pairing can be typed into Caskade instead of on the computer.
- **Devices & Pairing**: Discover nearby Caskade instances over mDNS, pair with a 6-digit verification code or a single-use `caskade://pair` link, switch between household machines, and forget devices cleanly.

## Architecture

The app is built around a clean transport boundary (`lib/transport/companion_transport.dart`):

- **`FfiCompanionTransport`** bridges into `rust/` (`caskade-companion-bridge`) via `flutter_rust_bridge`, reusing Caskade's `iroh` (`caskade/sync/1`) QUIC/TLS 1.3 transport, mDNS discovery, and OS keychain identity.
- **`DemoCompanionTransport`** provides an offline fixture household so the UI runs and tests deterministically with no network access.

See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) for the full design and `Purpose::Control` wire protocol.

## Development

Requirements:

- Flutter SDK (Dart 3.8+)
- Rust 1.100.0 (for `rust/` protocol & FFI bridge builds)

```sh
flutter pub get
flutter analyze --fatal-infos
cargo build --manifest-path rust/Cargo.toml
flutter test
flutter run
```

To regenerate the `flutter_rust_bridge` bindings (`lib/bridge_generated/` and `rust/src/frb_generated.rs`) after changing `rust/src/api.rs`:

```sh
./scripts/generate-bridge.sh
```

To build native mobile libraries manually (Gradle and Xcode invoke these automatically during `flutter run` and `flutter build`):

```sh
./scripts/build-rust-android.sh --profile release
./scripts/build-rust-ios.sh --profile release
```

To run the Rust bridge crate's unit tests:

```sh
cargo test --manifest-path rust/Cargo.toml
```

## Licence

MIT — see [LICENSE](LICENSE).
