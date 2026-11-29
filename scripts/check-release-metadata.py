#!/usr/bin/env python3
"""Verify release metadata consistency for caskade-app.

Checks bundle identity, URL scheme, and version alignment across pubspec.yaml,
rust/Cargo.toml, AndroidManifest.xml, android/app/build.gradle.kts, and
ios/Runner/Info.plist, plus the iOS privacy manifest and Xcode project
integrity. Pass an optional expected version (e.g. `0.1.0`) to
verify a release tag matches.
"""

from pathlib import Path
import plistlib
import re
import sys
import tomllib
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[1]
EXPECTED_APP_ID = "dev.caskade.app"
EXPECTED_SCHEME = "caskade"
EXPECTED_DISPLAY_NAME = "Caskade"


def fail(msg: str) -> None:
    print(f"::error::{msg}", file=sys.stderr)
    sys.exit(1)


def read_pubspec_version() -> tuple[str, str]:
    text = (ROOT / "pubspec.yaml").read_text(encoding="utf-8")
    match = re.search(r"^version:\s*([0-9]+\.[0-9]+\.[0-9]+(?:-[0-9A-Za-z.-]+)?)\+([0-9]+)\s*$", text, re.M)
    if not match:
        fail("pubspec.yaml must declare `version: X.Y.Z+BUILD`")
    return match.group(1), match.group(2)


def read_rust_version() -> str:
    data = tomllib.loads((ROOT / "rust/Cargo.toml").read_text(encoding="utf-8"))
    version = data.get("package", {}).get("version")
    if not isinstance(version, str):
        fail("rust/Cargo.toml is missing package.version")
    return version


def check_frb_versions() -> None:
    pubspec_text = (ROOT / "pubspec.yaml").read_text(encoding="utf-8")
    pub_match = re.search(
        r"^\s*flutter_rust_bridge:\s*([0-9]+\.[0-9]+\.[0-9]+(?:-[0-9A-Za-z.-]+)?)\s*$",
        pubspec_text,
        re.M,
    )
    if not pub_match:
        fail("pubspec.yaml must pin an exact flutter_rust_bridge version (e.g. `2.13.0`)")
    dart_frb = pub_match.group(1)

    cargo_data = tomllib.loads((ROOT / "rust/Cargo.toml").read_text(encoding="utf-8"))
    rust_frb_raw = cargo_data.get("dependencies", {}).get("flutter_rust_bridge")
    if isinstance(rust_frb_raw, dict):
        rust_frb_raw = rust_frb_raw.get("version")
    if not isinstance(rust_frb_raw, str):
        fail("rust/Cargo.toml must declare dependencies.flutter_rust_bridge")
    rust_frb = rust_frb_raw.lstrip("=")
    if rust_frb != dart_frb:
        fail(
            f"flutter_rust_bridge version mismatch: pubspec.yaml has {dart_frb}, "
            f"rust/Cargo.toml has {rust_frb_raw}"
        )

    generated_dart = ROOT / "lib/bridge_generated/frb_generated.dart"
    if not generated_dart.exists():
        fail("lib/bridge_generated/frb_generated.dart is missing; run scripts/generate-bridge.sh")
    gen_match = re.search(r"String get codegenVersion => '([^']+)';", generated_dart.read_text(encoding="utf-8"))
    if not gen_match or gen_match.group(1) != dart_frb:
        found = gen_match.group(1) if gen_match else "missing"
        fail(
            f"Generated Dart bindings codegenVersion ({found}) does not match "
            f"flutter_rust_bridge {dart_frb}; run scripts/generate-bridge.sh"
        )


def check_android() -> None:
    gradle = (ROOT / "android/app/build.gradle.kts").read_text(encoding="utf-8")
    if f'applicationId = "{EXPECTED_APP_ID}"' not in gradle:
        fail(f"android/app/build.gradle.kts must keep applicationId = \"{EXPECTED_APP_ID}\"")

    manifest = ET.parse(ROOT / "android/app/src/main/AndroidManifest.xml").getroot()
    ns = {"android": "http://schemas.android.com/apk/res/android"}
    app = manifest.find("application")
    if app is None:
        fail("AndroidManifest.xml is missing <application>")
    label = app.attrib.get(f"{{{ns['android']}}}label")
    if label != EXPECTED_DISPLAY_NAME:
        fail(f"AndroidManifest.xml android:label is {label!r}, expected {EXPECTED_DISPLAY_NAME!r}")

    schemes = [
        el.attrib.get(f"{{{ns['android']}}}scheme")
        for el in manifest.findall(".//intent-filter/data")
    ]
    if EXPECTED_SCHEME not in schemes:
        fail(f"AndroidManifest.xml must register deep-link scheme {EXPECTED_SCHEME!r}")


def check_ios() -> None:
    with (ROOT / "ios/Runner/Info.plist").open("rb") as fh:
        plist = plistlib.load(fh)
    if plist.get("CFBundleDisplayName") != EXPECTED_DISPLAY_NAME:
        fail(
            f"ios/Runner/Info.plist CFBundleDisplayName is {plist.get('CFBundleDisplayName')!r}, "
            f"expected {EXPECTED_DISPLAY_NAME!r}"
        )
    url_types = plist.get("CFBundleURLTypes") or []
    schemes = [
        scheme
        for entry in url_types
        for scheme in (entry.get("CFBundleURLSchemes") or [])
    ]
    if EXPECTED_SCHEME not in schemes:
        fail(f"ios/Runner/Info.plist must register CFBundleURLSchemes {EXPECTED_SCHEME!r}")
    if not plist.get("NSLocalNetworkUsageDescription"):
        fail("ios/Runner/Info.plist must declare NSLocalNetworkUsageDescription for LAN discovery")
    if plist.get("ITSAppUsesNonExemptEncryption") is not False:
        fail(
            "ios/Runner/Info.plist must declare ITSAppUsesNonExemptEncryption = false "
            "(exempt TLS/QUIC only; see docs/STORE-PRIVACY.md)"
        )

    pbxproj = (ROOT / "ios/Runner.xcodeproj/project.pbxproj").read_text(encoding="utf-8")
    check_pbxproj_unique_ids(pbxproj)
    check_privacy_manifest(pbxproj)
    # Live Activities need a signed WidgetKit extension target; declaring them
    # without one gets the build rejected in App Review (#31).
    has_extension = "com.apple.product-type.app-extension" in pbxproj
    if plist.get("NSSupportsLiveActivities") and not has_extension:
        fail(
            "ios/Runner/Info.plist declares NSSupportsLiveActivities but Runner.xcodeproj "
            "has no app extension target; remove the key or add the CaskadeLiveActivity target"
        )


def check_pbxproj_unique_ids(pbxproj: str) -> None:
    ids = re.findall(r"^\t\t([0-9A-F]{24}) /\*.*?\*/ = \{", pbxproj, re.M)
    seen: set[str] = set()
    for object_id in ids:
        if object_id in seen:
            fail(f"ios/Runner.xcodeproj/project.pbxproj defines object {object_id} more than once")
        seen.add(object_id)


def check_privacy_manifest(pbxproj: str) -> None:
    path = ROOT / "ios/Runner/PrivacyInfo.xcprivacy"
    if not path.exists():
        fail("ios/Runner/PrivacyInfo.xcprivacy is missing")
    try:
        with path.open("rb") as fh:
            manifest = plistlib.load(fh)
    except Exception as err:  # noqa: BLE001 - report any parse failure
        fail(f"ios/Runner/PrivacyInfo.xcprivacy is not a valid plist: {err}")
    if manifest.get("NSPrivacyTracking") is not False:
        fail("PrivacyInfo.xcprivacy must set NSPrivacyTracking = false")
    for key in ("NSPrivacyTrackingDomains", "NSPrivacyCollectedDataTypes"):
        if manifest.get(key) != []:
            fail(f"PrivacyInfo.xcprivacy must declare an empty {key} (docs/STORE-PRIVACY.md)")
    for entry in manifest.get("NSPrivacyAccessedAPITypes") or []:
        if not entry.get("NSPrivacyAccessedAPIType") or not entry.get("NSPrivacyAccessedAPITypeReasons"):
            fail("PrivacyInfo.xcprivacy accessed-API entries need a type and at least one reason")
    if "PrivacyInfo.xcprivacy in Resources" not in pbxproj:
        fail("PrivacyInfo.xcprivacy must be in the Runner target's Resources build phase")


def main() -> None:
    expected_version = sys.argv[1] if len(sys.argv) > 1 else None
    pubspec_version, build_number = read_pubspec_version()
    rust_version = read_rust_version()

    if rust_version != pubspec_version:
        fail(
            f"Version mismatch: pubspec.yaml has {pubspec_version}, "
            f"rust/Cargo.toml has {rust_version}"
        )
    if expected_version is not None and pubspec_version != expected_version:
        fail(
            f"Tag version {expected_version} does not match pubspec.yaml version {pubspec_version}"
        )

    check_android()
    check_ios()
    check_frb_versions()
    print(
        f"Release metadata OK: {EXPECTED_DISPLAY_NAME} ({EXPECTED_APP_ID}) "
        f"v{pubspec_version}+{build_number}"
    )


if __name__ == "__main__":
    main()
