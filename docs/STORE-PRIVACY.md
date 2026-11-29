# Store Privacy Declarations & App Review Notes

Ready-to-submit privacy declarations and review notes for **Caskade Companion** (`dev.caskade.app`) on the **Apple App Store** and **Google Play**.

Public Privacy Policy URL:
`https://github.com/krazyjakee/caskade-app/blob/main/docs/PRIVACY.md`

---

## 1. Apple App Store — App Privacy ("Data Not Collected")

In **App Store Connect → App Privacy**:

- **Privacy Policy URL:** `https://github.com/krazyjakee/caskade-app/blob/main/docs/PRIVACY.md`
- **Do you or your third-party partners collect data from this app?** → **No, we do not collect data from this app.**
- **Resulting App Store Nutrition Label:** **Data Not Collected**

### Category verification checklist

| Apple App Privacy category | Collected? | Linked to user? | Used for tracking? | Notes |
| --- | --- | --- | --- | --- |
| Contact Info | No | No | No | No accounts or registration. |
| Health & Fitness | No | No | No | Not accessed. |
| Financial Info | No | No | No | Free, open-source companion; no in-app purchases. |
| Location | No | No | No | No CoreLocation usage. |
| Sensitive Info | No | No | No | Not accessed. |
| User Content | No | No | No | Game lists stay strictly between user's paired devices. |
| Browsing History | No | No | No | Not accessed. |
| Search History | No | No | No | Library search runs locally in memory and is never sent off-device. |
| Identifiers | No | No | No | Local ed25519 device key stays in iOS Keychain; never sent to developer or third parties. |
| Purchases | No | No | No | Not accessed. |
| Usage Data | No | No | No | Zero analytics or telemetry. |
| Diagnostics | No | No | No | Zero crash or performance telemetry SDKs. |
| Other Data | No | No | No | None. |

### Apple Privacy Manifest (`PrivacyInfo.xcprivacy`) summary

- `NSPrivacyTracking`: `false`
- `NSPrivacyTrackingDomains`: `[]`
- `NSPrivacyCollectedDataTypes`: `[]`
- `NSPrivacyAccessedAPITypes`: file timestamps (`C617.1`, the library and thumbnail caches inside the app container) and system boot time (`35F9.1`, monotonic timeouts in the Rust transport).
- No third-party ad, analytics, or crash-reporting SDKs are linked.
- The manifest lives at `ios/Runner/PrivacyInfo.xcprivacy`, is bundled through the Runner target's Resources phase, and `ios/Runner/Info.plist` declares `ITSAppUsesNonExemptEncryption = false` so TestFlight builds skip the manual export-compliance prompt. `scripts/check-release-metadata.py` checks all three.

---

## 2. Google Play — Data Safety Form

In **Google Play Console → Policy and programmes → App content → Data safety**:

### Overview answers

| Question | Answer |
| --- | --- |
| Does your app collect or share any of the required user data types? | **No** |
| Does your app handle any user data off-device? | **No** (peer-to-peer traffic flows only between the user's own paired devices over end-to-end encrypted TLS 1.3 / QUIC) |
| Privacy Policy URL | `https://github.com/krazyjakee/caskade-app/blob/main/docs/PRIVACY.md` |

### Category verification checklist (all 14 Google Play categories)

| Google Play Data Safety category | Collected? | Shared? | Notes |
| --- | --- | --- | --- |
| Location | No | No | Not requested or accessed. |
| Personal info | No | No | No accounts or sign-in. |
| Financial info | No | No | No payments or billing. |
| Health and fitness | No | No | Not accessed. |
| Messages | No | No | Not accessed. |
| Photos and videos | No | No | Camera QR frames (when scanning a pairing code or game install link) are processed ephemerally on-device and never saved or transmitted. |
| Audio files | No | No | Not accessed. |
| Files and docs | No | No | Not accessed. |
| Calendar | No | No | Not accessed. |
| Contacts | No | No | Not accessed. |
| App activity | No | No | Zero analytics or event tracking. |
| Web browsing | No | No | Not accessed. |
| App info and performance | No | No | Zero crash reporting or diagnostics SDKs. |
| Device or other IDs | No | No | No advertising ID; ed25519 device key stays in Android Keystore. |

---

## 3. Permission Strings

### iOS (`ios/Runner/Info.plist`)

| Key | Value | Purpose |
| --- | --- | --- |
| `NSLocalNetworkUsageDescription` | `Caskade looks for your paired computers on the local network to sync your library and control your games.` | Present in `ios/Runner/Info.plist`. Required by iOS 14+ for mDNS discovery (`_caskade._udp`) and LAN peer connections to the user's Caskade desktop/console instance. |
| `NSBonjourServices` | `_caskade._udp`, `_caskade._tcp` | Present in `ios/Runner/Info.plist`. Declares the Bonjour service types advertised by Caskade desktop/console instances on the local network. |
| `NSCameraUsageDescription` | `Caskade uses the camera only to scan QR codes: a pairing code shown by your Caskade computer, or a game link to install on it. Images are processed on-device and never stored or sent anywhere.` | Required for the QR scanner (`ios/Runner/Info.plist`; AVFoundation on iOS, CameraX with on-device ZXing decoding on Android, no ML Kit or Play services). Camera input is used exclusively on-device to decode `caskade://pair?t=…` and install links and is never stored or transmitted. |

### Android (`android/app/src/main/AndroidManifest.xml`)

| Permission | Purpose |
| --- | --- |
| `android.permission.INTERNET` | Connect directly to the user's paired Caskade desktop/console instance over `iroh` QUIC/TLS 1.3. |
| `android.permission.ACCESS_NETWORK_STATE` | Observe local network connectivity changes to update device reachability (`LAN`, `Direct`, `Relay`, `Offline`). |
| `android.permission.CHANGE_WIFI_MULTICAST_STATE` | Receive mDNS (`_caskade._udp`) advertisements from Caskade instances on the local Wi-Fi network. |
| `android.permission.CAMERA` | Optional runtime permission requested only when the user taps Scan QR code; processed exclusively on-device to decode a `caskade://pair` or install link. |

---

## 4. App Store Review Notes (Ready to Paste)

Copy the block below into **App Store Connect → App Review Information → Notes**:

> **Caskade Companion** is a local-first remote control and library browser for the open-source **Caskade** desktop/living-room game launcher (`https://github.com/krazyjakee/caskade`).
>
> **No account or sign-in required:**  
> Caskade Companion has no cloud service, no user accounts, and no telemetry. You do not need test credentials to review the app.
>
> **Permissions explained:**  
> - **Local Network (`NSLocalNetworkUsageDescription` & `NSBonjourServices`: `_caskade._udp`, `_caskade._tcp`):** Used exclusively to discover nearby Caskade desktop/TV instances on the same local Wi-Fi network and establish encrypted peer-to-peer connections (`iroh` QUIC + TLS 1.3).  
> - **Camera (`NSCameraUsageDescription`):** Used exclusively on-device when the user chooses to scan a single-use `caskade://pair` QR code displayed on their own Caskade computer, or a game install link to send to it. Camera frames are never saved, logged, or uploaded.
>
> **How pairing works:**  
> 1. On the same Wi-Fi network, open **Devices** to see nearby Caskade computers discovered over mDNS and tap **Pair…** to verify a matching 6-digit confirmation code on both screens; or  
> 2. Tap **Pair with link…** (or open a `caskade://pair?t=…` deep link / QR code) generated on a Caskade desktop instance.
>
> **Reviewing without a desktop instance:**  
> Every tab (**Home**, **Library**, **Remote**, **Devices**) and **Devices → About Caskade Companion** (version, offline Privacy Policy, MIT licence, and third-party licences) can be explored directly.
>
> **Export compliance (encryption):**  
> Caskade Companion uses only standard, publicly available open-source encryption (TLS 1.3 / QUIC via `iroh` and ed25519 peer authentication) strictly for authenticating and securing peer-to-peer control between the user's own devices.
