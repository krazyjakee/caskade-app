#!/usr/bin/env python3
"""Verify release metadata consistency for caskade-app.

Checks bundle identity, URL scheme, and version alignment across pubspec.yaml,
rust/Cargo.toml, AndroidManifest.xml, android/app/build.gradle.kts, and
ios/Runner/Info.plist. Pass an optional expected version (e.g. `0.1.0`) to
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
    print(
        f"Release metadata OK: {EXPECTED_DISPLAY_NAME} ({EXPECTED_APP_ID}) "
        f"v{pubspec_version}+{build_number}"
    )


if __name__ == "__main__":
    main()
