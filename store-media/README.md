# Store media

App Store and Google Play screenshots, graphics and listing copy for Caskade Companion (`dev.caskade.app`). Everything here is generated from the app and checked by a script, so regenerate rather than edit images by hand.

## Contents

| Path | What it is |
| --- | --- |
| `capture_test.dart` | Flutter test that renders the screenshots. It sits outside `test/`, so the normal `flutter test` run skips it. |
| `seed.json` | Capture-only demo household: fictional games and devices, in English and Swedish. |
| `generate-graphics.py` | Play hi-res icon and feature graphic, drawn with the samplers in `scripts/generate-branding.py`. |
| `check-dimensions.py` | Checks image sizes, opacity, Play aspect and file size limits, copy length limits, URLs and platform names. |
| `listing/<locale>.json` | Listing copy for `en-GB`, `en-US` and `sv` (Play: `sv-SE`). |
| `screenshots/<store>/<device>/<language>/NN-<screen>.png` | Generated screenshots. |
| `graphics/android/` | Generated `icon-512.png` (512x512) and `feature-graphic.png` (1024x500). |

## Regenerate and check

From the app root (`apps/caskade-app`):

```sh
flutter test store-media/capture_test.dart
python3 store-media/generate-graphics.py
python3 store-media/check-dimensions.py
```

The capture writes the PNGs itself; it doesn't need `--update-goldens`. Commit the images together with the seed or app change that produced them.

The capture:

- pumps `CaskadeApp` with a subclass of `DemoCompanionTransport` that serves `seed.json`. It never reaches a live host or the network, and it hides the "Demo" badge.
- loads the bundled Oxanium, Inter and JetBrainsMono fonts and the icon fonts from the test bundle's `FontManifest.json`, so text doesn't render as boxes.
- sets each device's safe-area insets but draws nothing in them, so there are no fake status bars. Every frame is a whole screen, with nothing clipped at the edges.
- writes 8-bit RGB PNGs with no alpha channel.

## Screens and sizes

Each device has six screens in `en` and `sv`: `01-home`, `02-library`, `03-game-detail`, `04-remote`, `05-devices` and `06-pairing` (the 6-digit code sheet). On iPad and the 10" tablet, the game detail screenshot shows the inline Quick Look panel. On phones and the 7" tablet it shows the full page.

| Store slot | Folder | Pixels | Logical size |
| --- | --- | --- | --- |
| App Store iPhone 6.7"/6.9" | `ios/iphone-6.7` | 1290x2796 | 430x932 @3x |
| App Store iPad 13" | `ios/ipad-13` | 2048x2732 | 1024x1366 @2x |
| Play phone | `android/phone` | 1080x1920 (9:16) | 432x768 @2.5x |
| Play 7" tablet | `android/tablet-7` | 1206x2144 (9:16) | 603x1072 @2x |
| Play 10" tablet | `android/tablet-10` | 2880x1620 (16:9) | 1440x810 @2x |
| Play feature graphic | `graphics/android/feature-graphic.png` | 1024x500 | |
| Play hi-res icon | `graphics/android/icon-512.png` | 512x512, opaque | |

Use the `en` screenshots for both `en-GB` and `en-US`, because the app's English is British for both. Each listing file names its screenshot language in `screenshots_language`.

## Platform names (App Review Guideline 2.3.10)

- The iOS shots use Apple hosts only. The game seed and the iOS device seed must not name another platform, and `check-dimensions.py` enforces that. The app always shows a host's OS label, and its only labels are Linux, Windows and macOS, so iOS shots show "macOS". That is Apple's own platform.
- The Android shots use the demo's Linux and Windows hosts, as on a real household.
- Listing copy in every locale stays platform-neutral ("phone or tablet", "computer or TV").
- The check covers seed and copy strings only. App strings that appear in a shot come from `lib/l10n`. Review new screens by eye.

## Listing copy

Each `listing/<locale>.json` holds:

- **App Store:** name, subtitle, promotional text, keywords and description.
- **Google Play:** title, short description and full description.
- **Both:** release notes for `0.0.1` and `1.0.0`, the support URL and the privacy policy URL.

Descriptions are arrays of lines. Join them with newlines when you paste them in.

`check-dimensions.py` enforces these limits:

| Store | Field | Limit |
| --- | --- | --- |
| App Store | Name | 30 characters |
| App Store | Subtitle | 30 characters |
| App Store | Promotional text | 170 characters |
| App Store | Description | 4,000 characters |
| App Store | Keywords | 100 UTF-8 bytes, comma-separated, no spaces around commas, no repeats of the app name |
| App Store | Release notes | 4,000 characters |
| Google Play | Title | 30 characters |
| Google Play | Short description | 80 characters |
| Google Play | Full description | 4,000 characters |
| Google Play | Release notes | 500 characters |

The copy describes only what the app does (see the README's "What it does" and the changelog). Only the Play copy mentions the active-session notification, because iOS defers it to 1.1 (#31). Follow the design guidelines: British English in `en-GB`, sentence case, no hype. Privacy answers and review notes are in [docs/STORE-PRIVACY.md](../docs/STORE-PRIVACY.md).
