# Releasing

Mobile releases for **Caskade Companion** (`dev.caskade.app`) are built on GitHub Actions by `.github/workflows/release.yml` when a `vX.Y.Z` tag is pushed to `krazyjakee/caskade-app` (or dispatched manually with a pushed tag).

Nothing reaches users until you publish the draft release (or explicitly opt in to store upload via `workflow_dispatch` with `upload_stores: true`).

## Workflow structure

1. **`prepare`** (`ubuntu-latest`, `contents: write`):
   - Checks the tag format (`vX.Y.Z` or `vX.Y.Z-suffix`), verifies required Android and iOS signing secrets are configured, and runs `scripts/check-release-metadata.py` to confirm `pubspec.yaml`, `rust/Cargo.toml`, bundle ID (`dev.caskade.app`), display name (`Caskade`), and `caskade://` URL scheme all match.
   - Creates a **draft** GitHub release with notes extracted from `CHANGELOG.md` (`scripts/changelog-notes.py`) and refuses to overwrite an already-published release.
2. **`build-android`** (`ubuntu-latest`, `contents: read`):
   - Runs `flutter analyze --fatal-infos` and `flutter test`, decodes the release keystore into `$RUNNER_TEMP`, builds a signed Google Play App Bundle (`.aab`) and a signed universal APK (`.apk`), then removes the temporary keystore.
3. **`build-ios`** (`macos-15`, `contents: read`):
   - Runs `flutter analyze --fatal-infos` and `flutter test`, imports the Apple Distribution certificate and provisioning profile into a temporary keychain, builds a signed `.ipa`, and deletes the temporary keychain in `if: always()`.
4. **`publish-draft`** (`ubuntu-latest`, `contents: write`):
   - Renames artifacts (`caskade-companion-<version>.apk`, `.aab`, `.ipa`), computes `SHA256SUMS`, and uploads everything to the draft release.
5. **`verify`** (`ubuntu-latest`, `contents: read`):
   - Reads the draft release back from the GitHub API and confirms every expected artifact and its `SHA256SUMS` entry are present.
6. **`upload-stores`** (optional, only when dispatched with `upload_stores: true`):
   - Uploads the signed `.ipa` to TestFlight (via App Store Connect API key) and the signed `.aab` to Google Play's Internal testing track.

To test builds on any commit without tags or signing secrets, run the **bundles** workflow (`Actions → bundles → Run workflow`, or `gh workflow run bundles.yml --repo krazyjakee/caskade-app --ref main`). It produces unsigned Android APK/AAB and iOS `--no-codesign` artifacts kept for 7 days.

## One-time secrets setup

Configure these repository secrets under **Settings → Secrets and variables → Actions** in `krazyjakee/caskade-app`:

### Android signing

| Secret | Description |
| --- | --- |
| `ANDROID_KEYSTORE_B64` | Base64-encoded PKCS12/JKS upload keystore (`base64 -w0 upload-keystore.jks`). |
| `ANDROID_KEYSTORE_PASSWORD` | Keystore password. |
| `ANDROID_KEY_ALIAS` | Upload key alias inside the keystore. |
| `ANDROID_KEY_PASSWORD` | Password for the upload key alias. |

### iOS signing

| Secret | Description |
| --- | --- |
| `IOS_CERTIFICATE_P12_B64` | Base64-encoded Apple Distribution `.p12` certificate. |
| `IOS_CERTIFICATE_PASSWORD` | Password for the `.p12` export. |
| `IOS_PROVISIONING_PROFILE_B64` | Base64-encoded App Store / TestFlight `.mobileprovision` for `dev.caskade.app`. |
| `IOS_PROVISIONING_PROFILE_NAME` | Exact `Name` string inside the provisioning profile. |
| `IOS_TEAM_ID` | 10-character Apple Developer Team ID. |

### Optional store upload (`upload_stores: true`)

| Secret | Description |
| --- | --- |
| `ASC_API_KEY_B64` | Base64-encoded App Store Connect `.p8` private key. |
| `ASC_KEY_ID` | App Store Connect API Key ID. |
| `ASC_ISSUER_ID` | App Store Connect Issuer UUID. |
| `PLAY_SERVICE_ACCOUNT_JSON` | Google Play Developer API service-account JSON with Release Manager access. |

## Cutting a release

1. Bump `version:` in `pubspec.yaml` (e.g. `0.2.0+2`) and `version` in `rust/Cargo.toml` (`0.2.0`).
2. Move entries in `CHANGELOG.md` under `## [0.2.0] - YYYY-MM-DD`.
3. Run `python3 scripts/check-release-metadata.py 0.2.0`.
4. Commit, tag, and push:
   ```sh
   git tag v0.2.0
   git push origin main v0.2.0
   ```
5. Review the draft release artifacts and `SHA256SUMS`, then publish when ready.
