# Architecture

How the Caskade companion app connects to and controls a Caskade desktop or console instance.

## Goals

- **No cloud, no account.** The companion pairs directly with your household's Caskade devices on the local network (and optionally via direct hole-punched connections or relays when allowed), following the same local-first principles as [Caskade's mission](https://github.com/krazyjakee/caskade/blob/master/docs/MISSION.md).
- **One protocol.** Reuse `caskade-sync`'s `iroh` QUIC + TLS 1.3 transport (`ALPN = "caskade/sync/1"`), mDNS discovery, 6-digit nonce-committed code pairing, and single-use `caskade://pair?t=…` links instead of inventing a separate HTTP server or secondary credential store.
- **Secrets stay in Rust and the OS keychain.** The ed25519 device key and per-peer grants live in the iOS Keychain / Android Keystore and are read only by the Rust bridge. Dart never sees raw grants or private keys.

## Layering

```text
Flutter UI (lib/screens, lib/widgets)
  │  Nexus tokens (lib/theme/caskade_tokens.dart)
  ▼
CompanionController (lib/state/companion_controller.dart)
  │
  ▼
CompanionTransport (lib/transport/companion_transport.dart)
  ├── DemoCompanionTransport   (offline fixture household for UI dev & tests)
  └── FfiCompanionTransport    (flutter_rust_bridge → rust/)
        │
        ▼
caskade-companion-bridge (rust/)
  ├── iroh endpoint (ALPN: caskade/sync/1)
  ├── mDNS nearby discovery & link tracking (LAN / Direct / Relay / Offline)
  ├── Pairing (6-digit commitment code & caskade://pair links)
  └── Companion control stream (Purpose::Control)
```

## Pairing and authentication

1. **Nearby pairing (LAN):** Both Caskade desktop and the companion advertise via mDNS (`_caskade._udp`). Tapping **Pair…** opens a `Purpose::Pair` stream and runs the commit/nonce/reveal exchange from `caskade-sync::pairing::CodePairing`, showing the same 6-digit code on both screens. Both users must confirm before grants are stored.
2. **Pairing link:** Opening a `caskade://pair?t=caskadepair…` deep link (registered in `AndroidManifest.xml` and `ios/Runner/Info.plist`) or pasting it in **Devices → Pair with link…** spends the single-use 10-minute pairing grant over `Purpose::Pair`.
3. **Unauthorised peers:** Every unknown peer, revoked grant, or disallowed purpose receives the same byte-identical refusal (`{"answer":"refused"}\n`).

## Remote control protocol (`Purpose::Control`)

Desktop Caskade already implements `Purpose::Play` for starting a game on another paired device. To support full companion control, desktop Caskade adds `Purpose::Control` on `caskade/sync/1` using the same line-framed JSON (`FrameReader` / `FrameWriter`) with strict per-frame byte limits (`rust/src/protocol.rs`):

| Direction | Message | Effect |
| --- | --- | --- |
| Companion → Host | `getState` | Returns active account, console mode, and running game. |
| Companion → Host | `listGames` | Returns a bounded page (up to 200) of library game summaries visible to the active account. |
| Companion → Host | `toggleFavourite` | Toggles favourite state for a library game (requires signed-in account). |
| Companion → Host | `launchGame` | Runs through desktop Caskade's normal launch pipeline (honouring age limits and admin PINs). |
| Companion → Host | `stopGame` | Stops the running game on the connected instance. |
| Companion → Host | `setConsoleMode` | Toggles desktop vs fullscreen console mode. |
| Companion → Host | `padAction` | Injects a normalised `caskade-input` action (`nav.*`, `confirm`, `back`, `details`, `search`, `menu`, `view`, `tab.*`, `page.*`, `guide`). |
| Companion → Host | `openView` | Navigates the window to `/`, `/library`, `/collections`, `/store`, `/settings`, or `/activity`. |
| Companion → Host | `syncNow` | Requests an immediate library sync round. |
| Host → Companion | `state` | Live state snapshot pushed on connect and on state changes. |
| Host → Companion | `games` | Bounded page of library summaries answering `listGames`. |
| Host → Companion | `commandResult` | Confirmation or human-readable refusal for a command. |

## Design tokens and writing

- Colours, surfaces, radii, and motion timings in `lib/theme/caskade_tokens.dart` mirror `@caskade/tokens` (`--cs-*`, Nexus dark theme).
- Copy follows Caskade's design guidelines: British English (`favourite`, `colour`, `licence`), sentence case for controls, Title Case for library filter/shelf names, consistent verbs (`Forget` vs `Stop`), ellipses only on actions that open a dialog or sheet, and status always shown with both icon and label.
