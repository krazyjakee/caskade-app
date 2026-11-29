# Privacy Policy — Caskade Companion

**Effective date:** 2026-11-28  
**Application:** Caskade Companion (`dev.caskade.app`)  
**Source code:** [github.com/krazyjakee/caskade-app](https://github.com/krazyjakee/caskade-app)

## Summary

**Caskade Companion collects no personal data.** There are no user accounts, no cloud servers, no analytics, no advertising SDKs, and no crash telemetry. The app communicates solely with the Caskade computers that you choose to pair.

## 1. Zero telemetry and zero cloud

Caskade Companion does not collect, process, sell, or share:

- Personal details (name, email address, phone number, or account identifiers)
- Analytics, usage metrics, or behavioural profiles
- Advertising identifiers (IDFA / AAID)
- Location data
- Automated crash reports or diagnostics

We operate no backend servers that receive data from Caskade Companion.

## 2. Information stored locally on your device

To pair with and control your Caskade desktop or living-room computers, Caskade Companion stores the following information strictly on your device:

- **Device identity and pairing grants:** An ed25519 cryptographic key pair and per-device pairing grants generated locally and stored inside your operating system's secure keychain (**iOS Keychain** or **Android Keystore**).
- **Paired device details:** The display name, device kind, and connection metadata of the Caskade computers you pair.
- **Library snapshots:** Temporary game library summaries fetched directly from your connected Caskade computer so you can browse and launch games.

None of this information is ever sent to us or to any third party.

## 3. How Caskade Companion communicates

- **Local network discovery:** Caskade Companion uses multicast DNS (mDNS, `_caskade._udp`) on your local Wi-Fi network to discover nearby Caskade computers that you may wish to pair with.
- **End-to-end encrypted peer connections:** All pairing and remote-control traffic between Caskade Companion and your paired Caskade computers uses `iroh` over QUIC and TLS 1.3 (`caskade/sync/1`) authenticated with each device's ed25519 key.
- **Optional relay routing:** If your paired host computer has relay routing enabled for connections outside your home network, connection traffic is end-to-end encrypted before leaving your device; relays cannot read library contents or commands.

## 4. Device permissions

Caskade Companion requests only the permissions required for local pairing and control:

- **Local network (iOS) / Wi-Fi multicast (Android):** Used solely to find and connect to your Caskade computers on the same local network.
- **Camera (optional, when scanning a QR code):** Used solely to read a single-use `caskade://pair` QR code shown by your own Caskade computer, or a game install link (`caskade://install?url=…`, `https://…` or `magnet:…`). Camera frames are processed exclusively on-device in real time and are never saved, uploaded, or shared. An install link you choose to send goes only to your own paired Caskade computer, which asks you to confirm before anything downloads; links waiting for an offline computer are kept only on this device until sent or removed.

## 5. Third-party services

Caskade Companion embeds no third-party analytics, attribution, or advertising SDKs. Open-source libraries included in the app are listed offline inside **Devices → About Caskade Companion → Third-party licences**.

## 6. Children's privacy

Because Caskade Companion collects no personal data from anyone, it does not knowingly collect personal information from children under 13 (or the applicable age of digital consent in your jurisdiction).

## 7. Deleting your data

- To revoke access for a single computer, tap **Forget…** next to that computer in **Devices**.
- To erase all locally stored data, device keys, and pairing grants, uninstall Caskade Companion from your device.

## 8. Changes and contact

Caskade Companion is open-source software released under the MIT licence. Any update to this Privacy Policy will be published alongside the source code in [krazyjakee/caskade-app](https://github.com/krazyjakee/caskade-app).

If you have questions about this policy or Caskade's privacy design, please open an issue at [github.com/krazyjakee/caskade-app/issues](https://github.com/krazyjakee/caskade-app/issues).
