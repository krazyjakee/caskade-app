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
2. **Pairing link:** Opening a `caskade://pair?t=caskadepair…` deep link (registered, with `caskade://install`, in `AndroidManifest.xml` and `ios/Runner/Info.plist`) or pasting it in **Devices → Pair with link…** spends the single-use 10-minute pairing grant over `Purpose::Pair`.
3. **Unauthorised peers:** Every unknown peer, revoked grant, or disallowed purpose receives the same byte-identical refusal (`{"answer":"refused"}\n`).

## Connection recovery

On startup the live transport reads saved peers and uses the bridge’s bounded `resumeControlSession` to contact the active computer. An unreachable computer stays in the snapshot as offline. The controller allows eight seconds for the complete snapshot, including bridge initialisation. Home distinguishes a missing snapshot from a successful load with no pairings. Cached games remain available during startup and offline.

Home retries a missing snapshot through `initialize` and an offline computer through the same three-second reconnect path used after a network change. The controller ignores results from expired attempts.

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
| Companion → Host | `requestInstall` | `{"type":"requestInstall","url":"…"}`: asks the host to queue an install from an `https://`, `http://` or `magnet:` URL (a `caskade://install?url=…` link is unwrapped first) for its user to confirm. Local paths, `file:` URLs and `?path=` links are refused before sending, and again by the host. |
| Companion → Host | `pairStream` | `{"type":"pairStream","code":"4821"}`: relays the four-digit code the phone's Moonlight shows while pairing with the host's streaming host. Anything but four digits is refused before sending; the host enters it for the one device waiting to pair, for an admin with remote control on. |
| Host → Companion | `state` | Live state snapshot pushed on connect and on state changes; `canRequestInstall` says whether `requestInstall` is accepted right now, `streamHostId` is the id Moonlight knows the host's streaming host by while it hosts, and `canPairStream` says whether `pairStream` is accepted (each omitted on older hosts). |
| Host → Companion | `games` | Bounded page of library summaries answering `listGames`. |
| Host → Companion | `commandResult` | Confirmation or human-readable refusal for a command, with an optional `code` (`disabled`, `forbidden`, `invalidUrl`, `unavailable`, and for `pairStream` also `notHosting`, `noPairRequest`, `severalPairRequests`, `invalidCode`) and, for `requestInstall`, the host's `requestId`. Both are omitted when absent, so older replies still parse. |

## Install requests and the offline queue

Scanning a game's QR code (the unified scanner on **Install queue** routes `caskade://pair` codes to pairing and install links to installing; **Devices → Scan QR code…** also takes `caskade://install` codes), opening a `caskade://install?url=…` deep link, or **Add URL…** validates the link on the phone (`lib/models/install_request.dart`, mirrored by `rust/src/install_url.rs`) and shows a confirmation sheet with the link's host or magnet `dn` name and a target-device selector. Download URLs can carry signed tokens, so logs, `toString()` and the UI show only that host or name.

### Streaming to the phone

While the host hosts streams, `ListGames` gives each game it offers a `streamApp`, its app name on the host, cached with the game (`stream_app` in the library cache). The game page then shows **Stream to this phone**, which hands the game to the phone's own Moonlight (`MoonlightBridge`, channel `dev.caskade.app/moonlight`):

- **Android**: `MoonlightChannel.kt` opens Moonlight's exported `com.limelight.ShortcutTrampoline` with `UUID` (`streamHostId`) and `AppName` (`streamApp`). Moonlight must already be paired with the host; when it isn't installed, Stream shows the setup steps instead. The manifest's `<queries>` names `com.limelight` so the app can see it.
- **iOS**: Moonlight registers no URL scheme, so it can't be checked for or opened from another app (moonlight-stream/moonlight-ios#742). `MoonlightChannel.swift` only opens its App Store page, and the steps end with "choose the game in Moonlight".

The setup steps (`StreamSheet`) are: get Moonlight, open it and choose the computer, enter the four-digit code it shows (relayed with `pairStream` when `canPairStream`, otherwise entered on the computer in Settings → Streaming), then stream.

An online target that reports `canRequestInstall` gets `requestInstall` straight away; otherwise the request is saved to the **Install queue** (`InstallQueueController`, persisted in SQLite by `InstallQueueStore`: id, target, URL, label, created time, status `queued`/`sending`/`sent`/`failed`, last error). When a target with waiting requests comes back online, a banner offers to send them; each request is sent at most once at a time. The queue screen groups requests by device with **Send now**, **Change device…**, **Move to top**, **Remove**, **Send all**, **Clear completed** and **Clear all…**.

## Active-session quick controls

While the active paired instance is online and running a game (and the user has not opted out via **Active session controls**), `CompanionController` syncs an `ActiveSessionSnapshot` over the `dev.caskade.app/active_session` Flutter platform channel (`lib/platform/active_session_controls.dart`) and automatically clears it when the game stops, exits, or the instance goes offline:

- **Android (`ActiveSessionNotifier.kt`, `ActiveSessionActionReceiver.kt`, `MainActivity.kt`):** Posts a silent low-importance ongoing notification (`caskade_active_session` channel) with chronometer elapsed time and two quick actions: **Open remote** (brings `MainActivity` to the Remote tab) and **Stop** (broadcasts `stopGame` back over the platform channel). Checks `POST_NOTIFICATIONS` / system notification state before posting.
- **iOS (`ActiveSessionChannel.swift`, `ios/CaskadeLiveActivity/`):** Deferred to 1.1 (#31): iOS uses an unavailable bridge, so the **Active session controls** switch is hidden and `Info.plist` doesn't declare `NSSupportsLiveActivities` until the extension target is signed and embedded (`scripts/check-release-metadata.py` fails if the key returns without an app extension target). The channel starts, updates, and ends an ActivityKit Live Activity (iOS 16.2+, guarded with `#if canImport(ActivityKit)` and `@available(iOS 16.2, *)`) and routes `caskade://session/remote` and `caskade://session/stop` deep links back to Flutter. To enable Lock Screen and Dynamic Island rendering in a signed Xcode build, add a Widget Extension target (`CaskadeLiveActivity`) including `ios/CaskadeLiveActivity/CaskadeSessionAttributes.swift` and `ios/CaskadeLiveActivity/CaskadeLiveActivityWidget.swift` with `NSSupportsLiveActivities = YES`.

## Design tokens and writing

- Colours, surfaces, radii, and motion timings in `lib/theme/caskade_tokens.dart` mirror `@caskade/tokens` (`--cs-*`, Nexus dark theme).
- Copy follows Caskade's design guidelines: British English (`favourite`, `colour`, `licence`), sentence case for controls, Title Case for library filter/shelf names, consistent verbs (`Forget` vs `Stop`), ellipses only on actions that open a dialog or sheet, and status always shown with both icon and label.
