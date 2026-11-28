# Caskade Companion (`caskade-app`)

Flutter companion app for **iOS** and **Android** to browse your [Caskade](https://github.com/krazyjakee/caskade) library and control a connected desktop or living-room instance.

## What it does

- **Now Playing & Home**: See what is running on your connected Caskade PC or TV, launch or stop games in one press, toggle console mode, wake sleeping machines, and trigger library sync.
- **Library**: Search, filter (`All Games`, `Installed`, `Recently Played`, `Emulated`, `Favourites`), sort, star favourites, inspect details, and start games remotely.
- **Couch Remote**: Drive Caskade's console mode and desktop shell from your phone with a tactile D-pad, `A`/`B`/`X`/`Y`, bumpers, `Guide`, and direct view shortcuts.
- **Devices & Pairing**: Discover nearby Caskade instances over mDNS, pair with a 6-digit verification code or a single-use `caskade://pair` link, switch between household machines, and forget devices cleanly.

## Architecture

The app is built around a clean transport boundary (`lib/transport/companion_transport.dart`):

- **`FfiCompanionTransport`** bridges into `rust/` (`caskade-companion-bridge`) via `flutter_rust_bridge`, reusing Caskade's `iroh` (`caskade/sync/1`) QUIC/TLS 1.3 transport, mDNS discovery, and OS keychain identity.
- **`DemoCompanionTransport`** provides an offline fixture household so the UI runs and tests deterministically with no network access.

See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) for the full design and `Purpose::Control` wire protocol.

## Development

Requirements:

- Flutter SDK (Dart 3.8+)
- Rust 1.94+ (for `rust/` protocol & FFI bridge checks)

```sh
flutter pub get
flutter analyze
flutter test
flutter run
```

To run the Rust bridge crate's unit tests:

```sh
cargo test --manifest-path rust/Cargo.toml
```

## Licence

MIT — see [LICENSE](LICENSE).
