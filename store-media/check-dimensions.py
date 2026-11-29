#!/usr/bin/env python3
"""Check store-media/ against App Store and Google Play requirements.

- Every required screenshot and graphic exists, and every image under
  store-media/ is one of them, at its exact pixel size.
- Images are opaque (PNG colour type 0 or 2, no tRNS chunk), Play screenshots
  are 16:9 or 9:16 within Play's side limits, and Play file size limits hold.
- Listing copy in store-media/listing/<locale>.json exists for en-GB, en-US
  and sv, stays within each store's length limits, uses the expected support
  and privacy URLs, and has release notes for every listed version.
- Store copy, the shared game seed and the iOS device seed (the strings behind
  the iOS screenshots) name no other platforms.

Zero external dependencies. Run from anywhere:
  python3 store-media/check-dimensions.py
"""

from __future__ import annotations

import json
from pathlib import Path
import re
import struct
import sys

MEDIA = Path(__file__).resolve().parent

# Keep in step with _devices in capture_test.dart.
REQUIRED_SCREENSHOTS: dict[tuple[str, str], tuple[int, int]] = {
    ("ios", "iphone-6.7"): (1290, 2796),  # App Store 6.7"/6.9" iPhone
    ("ios", "ipad-13"): (2048, 2732),  # App Store 13" iPad
    ("android", "phone"): (1080, 1920),  # Play phone, 9:16
    ("android", "tablet-7"): (1206, 2144),  # Play 7" tablet, 9:16
    ("android", "tablet-10"): (2880, 1620),  # Play 10" tablet, 16:9
}
LANGUAGES = ("en", "sv")
SHOTS = (
    "01-home",
    "02-library",
    "03-game-detail",
    "04-remote",
    "05-devices",
    "06-pairing",
)
REQUIRED_GRAPHICS: dict[str, tuple[int, int]] = {
    "graphics/android/feature-graphic.png": (1024, 500),
    "graphics/android/icon-512.png": (512, 512),
}

# Google Play limits: screenshot sides 320-3840 px (10" tablets up to 7680),
# 8 MB per screenshot, hi-res icon 1 MB, feature graphic 15 MB.
PLAY_MAX_SIDE = {"phone": 3840, "tablet-7": 3840, "tablet-10": 7680}
PLAY_MIN_SIDE = 1080  # Play's minimum for screenshots eligible for promotion
PLAY_SCREENSHOT_MAX_BYTES = 8 * 1024 * 1024
PLAY_GRAPHIC_MAX_BYTES = {
    "graphics/android/feature-graphic.png": 15 * 1024 * 1024,
    "graphics/android/icon-512.png": 1024 * 1024,
}

LOCALES = ("en-GB", "en-US", "sv")
SUPPORT_URL = "https://github.com/krazyjakee/caskade-app/issues"
PRIVACY_URL = "https://github.com/krazyjakee/caskade-app/blob/main/docs/PRIVACY.md"
RELEASE_VERSIONS = ("0.0.1", "1.0.0")

# (field, limit, unit) per store. Keywords are measured in UTF-8 bytes.
APP_STORE_LIMITS = (
    ("name", 30, "chars"),
    ("subtitle", 30, "chars"),
    ("promotional_text", 170, "chars"),
    ("description", 4000, "chars"),
    ("keywords", 100, "bytes"),
)
APP_STORE_RELEASE_NOTES_LIMIT = 4000
PLAY_LIMITS = (
    ("title", 30, "chars"),
    ("short_description", 80, "chars"),
    ("full_description", 4000, "chars"),
)
PLAY_RELEASE_NOTES_LIMIT = 500

# Store copy stays platform-neutral; iOS screenshots must not name other
# platforms (App Review Guideline 2.3.10).
THIRD_PARTY_TERMS = (
    r"android",
    r"google",
    r"play store",
    r"windows",
    r"microsoft",
    r"linux",
    r"ubuntu",
    r"steam\w*",
    r"chrome\w*",
    r"xbox",
    r"playstation",
    r"nintendo",
    r"sega",
    r"samsung",
    r"huawei",
    r"epic games",
    r"gog",
    r"itch\.io",
    r"blackberry",
)
APPLE_TERMS = (
    r"iphone",
    r"ipad\w*",
    r"ios",
    r"macos",
    r"mac",
    r"apple",
    r"app store",
    r"live activit\w*",
)


def _pattern(terms: tuple[str, ...]) -> re.Pattern[str]:
    return re.compile(
        r"(?<![a-z0-9])(" + "|".join(terms) + r")(?![a-z0-9])", re.IGNORECASE
    )


THIRD_PARTY_RE = _pattern(THIRD_PARTY_TERMS)
ANY_PLATFORM_RE = _pattern(THIRD_PARTY_TERMS + APPLE_TERMS)


class Report:
    def __init__(self) -> None:
        self.errors: list[str] = []
        self.notes: list[str] = []
        self.checked = 0

    def error(self, message: str) -> None:
        self.errors.append(message)


def read_png_header(path: Path) -> tuple[int, int, int, bool]:
    """Return (width, height, colour_type, has_trns) from a PNG file."""
    data = path.read_bytes()
    if data[:8] != b"\x89PNG\r\n\x1a\n":
        raise ValueError("not a PNG file")
    width, height, _depth, colour_type = struct.unpack(">IIBB", data[16:26])
    has_trns = False
    offset = 8
    while offset + 8 <= len(data):
        (length,) = struct.unpack(">I", data[offset : offset + 4])
        chunk_type = data[offset + 4 : offset + 8]
        if chunk_type == b"tRNS":
            has_trns = True
        if chunk_type in (b"IDAT", b"IEND"):
            break
        offset += 12 + length
    return width, height, colour_type, has_trns


def check_image(
    report: Report,
    rel: str,
    expected: tuple[int, int],
    max_bytes: int | None,
) -> tuple[int, int] | None:
    path = MEDIA / rel
    if not path.is_file():
        report.error(f"{rel}: missing")
        return None
    report.checked += 1
    try:
        width, height, colour_type, has_trns = read_png_header(path)
    except (ValueError, struct.error) as exc:
        report.error(f"{rel}: unreadable PNG ({exc})")
        return None
    if (width, height) != expected:
        report.error(f"{rel}: {width}x{height}, expected {expected[0]}x{expected[1]}")
    if colour_type not in (0, 2) or has_trns:
        report.error(
            f"{rel}: not opaque (colour type {colour_type}"
            f"{', tRNS' if has_trns else ''}); store images need RGB with no alpha"
        )
    if max_bytes is not None and path.stat().st_size > max_bytes:
        report.error(
            f"{rel}: {path.stat().st_size} bytes, over the {max_bytes}-byte limit"
        )
    return width, height


def check_images(report: Report) -> None:
    expected: set[str] = set()
    for (store, device), size in REQUIRED_SCREENSHOTS.items():
        for lang in LANGUAGES:
            for shot in SHOTS:
                rel = f"screenshots/{store}/{device}/{lang}/{shot}.png"
                expected.add(rel)
                max_bytes = PLAY_SCREENSHOT_MAX_BYTES if store == "android" else None
                got = check_image(report, rel, size, max_bytes)
                if got is None or store != "android":
                    continue
                short, long = sorted(got)
                if long * 9 != short * 16:
                    report.error(f"{rel}: Play screenshots must be 16:9 or 9:16")
                if short < PLAY_MIN_SIDE or long > PLAY_MAX_SIDE[device]:
                    report.error(
                        f"{rel}: sides must be {PLAY_MIN_SIDE}-{PLAY_MAX_SIDE[device]} px"
                    )
    for rel, size in REQUIRED_GRAPHICS.items():
        expected.add(rel)
        check_image(report, rel, size, PLAY_GRAPHIC_MAX_BYTES[rel])

    for path in sorted(MEDIA.rglob("*")):
        if path.suffix.lower() not in (".png", ".jpg", ".jpeg", ".webp"):
            continue
        rel = path.relative_to(MEDIA).as_posix()
        if rel not in expected:
            report.error(f"{rel}: not in the required image list")


def _text(value: object) -> str:
    if isinstance(value, list):
        return "\n".join(str(line) for line in value)
    return str(value)


def _length(text: str, unit: str) -> int:
    return len(text.encode("utf-8")) if unit == "bytes" else len(text)


def _check_platform_names(
    report: Report, where: str, text: str, pattern: re.Pattern[str]
) -> None:
    for match in sorted({m.group(0) for m in pattern.finditer(text)}):
        report.error(f"{where}: names another platform ({match!r})")


def check_copy(report: Report) -> None:
    for locale in LOCALES:
        rel = f"listing/{locale}.json"
        path = MEDIA / rel
        if not path.is_file():
            report.error(f"{rel}: missing")
            continue
        try:
            listing = json.loads(path.read_text(encoding="utf-8"))
        except json.JSONDecodeError as exc:
            report.error(f"{rel}: invalid JSON ({exc})")
            continue
        report.checked += 1

        if listing.get("support_url") != SUPPORT_URL:
            report.error(f"{rel}: support_url must be {SUPPORT_URL}")
        if listing.get("privacy_policy_url") != PRIVACY_URL:
            report.error(f"{rel}: privacy_policy_url must be {PRIVACY_URL}")
        if listing.get("screenshots_language") not in LANGUAGES:
            report.error(f"{rel}: screenshots_language must be one of {LANGUAGES}")

        for store, limits, notes_limit in (
            ("app_store", APP_STORE_LIMITS, APP_STORE_RELEASE_NOTES_LIMIT),
            ("google_play", PLAY_LIMITS, PLAY_RELEASE_NOTES_LIMIT),
        ):
            section = listing.get(store)
            if not isinstance(section, dict):
                report.error(f"{rel}: missing {store} section")
                continue
            fields: list[tuple[str, str, int, str]] = []
            for field, limit, unit in limits:
                if field not in section:
                    report.error(f"{rel}: {store}.{field} missing")
                    continue
                fields.append((field, _text(section[field]), limit, unit))
            notes = section.get("release_notes")
            if not isinstance(notes, dict):
                report.error(f"{rel}: {store}.release_notes missing")
                notes = {}
            for version in RELEASE_VERSIONS:
                if version not in notes:
                    report.error(f"{rel}: {store}.release_notes.{version} missing")
            for version, text in notes.items():
                fields.append(
                    (f"release_notes.{version}", _text(text), notes_limit, "chars")
                )
            for field, text, limit, unit in fields:
                where = f"{rel}: {store}.{field}"
                if not text.strip():
                    report.error(f"{where} is empty")
                size = _length(text, unit)
                if size > limit:
                    report.error(f"{where} is {size} {unit}, limit {limit}")
                _check_platform_names(report, where, text, ANY_PLATFORM_RE)

            if store == "app_store" and "keywords" in section:
                keywords = str(section["keywords"])
                items = keywords.split(",")
                if any(item != item.strip() or not item for item in items):
                    report.error(
                        f"{rel}: app_store.keywords: no spaces around commas, no empty items"
                    )
                lowered = [item.strip().lower() for item in items]
                if len(set(lowered)) != len(lowered):
                    report.error(f"{rel}: app_store.keywords repeats a keyword")
                if any(re.search(r"caskade|companion", k) for k in lowered):
                    report.error(
                        f"{rel}: app_store.keywords repeats the app name (already indexed)"
                    )


def _strings(value: object, skip_keys: tuple[str, ...] = ()) -> list[str]:
    if isinstance(value, str):
        return [value]
    if isinstance(value, list):
        return [s for item in value for s in _strings(item, skip_keys)]
    if isinstance(value, dict):
        return [
            s
            for key, item in value.items()
            if key not in skip_keys
            for s in _strings(item, skip_keys)
        ]
    return []


def check_seed(report: Report) -> None:
    rel = "seed.json"
    path = MEDIA / rel
    if not path.is_file():
        report.error(f"{rel}: missing")
        return
    seed = json.loads(path.read_text(encoding="utf-8"))
    report.checked += 1
    ios = seed.get("hosts", {}).get("ios", {})
    # Device OS values are enum names rendered by the app as an OS label; the
    # only Apple one is "mac" (shown as "macOS"), so iOS hosts must use it.
    for group in ("paired", "nearby"):
        for host in ios.get(group, []):
            if host.get("os") != "mac":
                report.error(
                    f"{rel}: hosts.ios.{group} {host.get('id')}: os must be \"mac\""
                )
    iphone_safe = _strings(seed.get("games", [])) + _strings(ios, skip_keys=("os",))
    for text in iphone_safe:
        _check_platform_names(report, f"{rel} (iOS screenshots)", text, ANY_PLATFORM_RE)
    for text in _strings(seed.get("hosts", {}).get("android", {})):
        # Android shots may show Windows or Linux hosts, never Apple devices.
        for match in re.finditer(r"(?<![a-z])(iphone|ipad|apple)(?![a-z])", text, re.I):
            report.error(f"{rel} (Android screenshots): names {match.group(0)!r}")
    report.notes.append(
        "iOS screenshots show the host OS label \"macOS\" (Apple's own platform): "
        "the app always renders the host OS, and its only labels are Linux, "
        "Windows and macOS."
    )


def main() -> int:
    report = Report()
    check_images(report)
    check_copy(report)
    check_seed(report)
    for note in report.notes:
        print(f"note: {note}")
    for message in report.errors:
        print(f"error: {message}", file=sys.stderr)
    if report.errors:
        print(
            f"{len(report.errors)} problem(s) in store-media/ ({report.checked} files checked)",
            file=sys.stderr,
        )
        return 1
    print(f"store-media/ OK ({report.checked} files checked)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
