#!/usr/bin/env python3
"""Generate the third-party legal notices bundle shown offline in About.

Inventories what Caskade Companion ships and writes one deterministic JSON file
bundled as a Flutter asset (`assets/notices.generated.json`):

- App identity & MIT licence: `pubspec.yaml` (`version: X.Y.Z+BUILD`) and
  `LICENSE`.
- Flutter / Dart packages: runtime (`dependencies:`, excluding dev-only)
  packages locked in `pubspec.lock`, inspected via `.dart_tool/package_config.json`
  (or `$PUB_CACHE` / `$FLUTTER_ROOT`).
- Rust crates: normal (non-dev, non-build) dependency graph of
  `caskade-companion-bridge` from `rust/Cargo.lock` via `cargo metadata --locked`.
- Android libraries: the Maven artifacts `android/app/build.gradle.kts`
  declares (CameraX and ZXing for the QR scanner), with versions read from it.
- Bundled fonts: any `assets/fonts/LICENSE-*` or `assets/fonts/OFL.txt` files
  (for example Oxanium, Inter, and JetBrains Mono under SIL OFL 1.1) when present.

Each package keeps its SPDX licence expression, repository, and copyright lines
found in its licence files (or its authors otherwise); each licence's text is
stored once (falling back to verbatim SPDX texts in `scripts/licenses/<ID>.txt`).

Run `python3 scripts/legal-notices.py` after updating dependencies, fonts, or
the app version. Pass `--check` in CI to verify `assets/notices.generated.json`
is up to date.
"""

from __future__ import annotations

import argparse
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tomllib
from urllib.parse import unquote, urlparse

ROOT = Path(__file__).resolve().parent.parent
OUTPUT = ROOT / "assets/notices.generated.json"
FALLBACK_LICENSES = ROOT / "scripts/licenses"
APP_FONTS = ROOT / "assets/fonts"
RUST_MANIFEST = ROOT / "rust/Cargo.toml"
RUST_LOCK = ROOT / "rust/Cargo.lock"
RUST_APP_CRATES = ("caskade-companion-bridge",)

APP_DISPLAY_NAME = "Caskade Companion"
APP_REPOSITORY = "https://github.com/krazyjakee/caskade-app"
APP_PRIVACY_POLICY_URL = "https://github.com/krazyjakee/caskade-app/blob/main/docs/PRIVACY.md"
OFL = "SIL Open Font License, Version 1.1"

LICENSE_FILE = re.compile(r"^(licen[cs]e|copying|unlicense|notice)", re.IGNORECASE)
COPYRIGHT = re.compile(r"^\s*(copyright\b|\(c\)|©).*\d{4}", re.IGNORECASE)
FONT_EXTENSIONS = (".ttf", ".otf", ".woff2")

# Licence id -> filename hints (LICENSE-MIT, LICENSE.APACHE2, ...).
FILE_HINTS: dict[str, list[str]] = {
    "MIT": ["MIT"],
    "MIT-0": ["MIT-0", "MIT0", "MIT"],
    "Apache-2.0": ["APACHE"],
    "BSD-1-Clause": ["BSD"],
    "BSD-2-Clause": ["BSD"],
    "BSD-3-Clause": ["BSD"],
    "ISC": ["ISC"],
    "Zlib": ["ZLIB"],
    "Unicode-3.0": ["UNICODE"],
    "Unicode-DFS-2016": ["UNICODE"],
    "MPL-2.0": ["MPL"],
    "BSL-1.0": ["BOOST", "BSL"],
    "Unlicense": ["UNLICENSE"],
    "CC0-1.0": ["CC0"],
    "0BSD": ["0BSD"],
    "OFL-1.1": ["OFL"],
    "CDLA-Permissive-2.0": ["CDLA"],
    "LGPL-2.1-or-later": ["LGPL"],
}

# Known Flutter SDK package metadata where package-level LICENSE files are absent
# or aggregate the entire engine third-party archive.
FLUTTER_SDK_DEFAULTS: dict[str, dict[str, object]] = {
    "flutter": {
        "license": "BSD-3-Clause",
        "repository": "https://flutter.dev",
        "copyright": ["Copyright 2014 The Flutter Authors. All rights reserved."],
    },
    "flutter_localizations": {
        "license": "BSD-3-Clause",
        "repository": "https://flutter.dev",
        "copyright": ["Copyright 2014 The Flutter Authors. All rights reserved."],
    },
    "sky_engine": {
        "license": "BSD-3-Clause",
        "repository": "https://github.com/flutter/flutter",
        "copyright": ["Copyright 2014 The Flutter Authors. All rights reserved."],
        "notice": (
            "Flutter Engine and its bundled third-party components. "
            "Full upstream engine notices ship with the Flutter SDK."
        ),
    },
}


def run(command: list[str], cwd: Path = ROOT) -> str:
    return subprocess.run(
        command,
        cwd=cwd,
        check=True,
        capture_output=True,
        text=True,
    ).stdout


def read(path: Path) -> str:
    try:
        return path.read_text(encoding="utf-8", errors="replace").replace("\r\n", "\n").strip()
    except OSError:
        return ""


def terms(expression: str) -> list[str]:
    """Split an SPDX expression into its licence terms."""
    cleaned = expression.replace("(", " ").replace(")", " ").replace("/", " OR ")
    parts = re.split(r"\s+(?:OR|AND)\s+", cleaned.strip())
    return [" ".join(part.split()) for part in parts if part.strip()]


def normalized(expression: str) -> str:
    """Canonicalise simple OR expressions so equivalent licences group together."""
    expression = " ".join(expression.replace(" / ", " OR ").replace("/", " OR ").split())
    if "(" in expression or " AND " in expression:
        return expression
    return " OR ".join(sorted(set(expression.split(" OR ")), key=str.lower))


def license_files(directory: Path) -> list[Path]:
    if not directory.is_dir():
        return []
    return sorted(
        p for p in directory.iterdir() if p.is_file() and LICENSE_FILE.match(p.name)
    )


def copyright_lines(files: list[Path], fallback: list[str]) -> list[str]:
    found: list[str] = []
    for path in files:
        for line in read(path).splitlines():
            cleaned = " ".join(line.strip().strip("#*/").split())
            if COPYRIGHT.match(cleaned) and "[yyyy]" not in cleaned and cleaned not in found:
                found.append(cleaned)
    if found:
        return found[:4]
    return [f"Copyright: {', '.join(fallback)}"] if fallback else []


def text_for(term: str, files: list[Path]) -> str | None:
    """Find the licence text for `term` from a package's bundled files."""
    base = term.split(" WITH ")[0]
    hints = FILE_HINTS.get(base, [base.split("-")[0].upper()])
    licences = [p for p in files if not p.name.upper().startswith("NOTICE")]
    exception = " WITH " in term
    dedicated = [
        p
        for p in licences
        if any(h in p.name.upper() for h in hints)
        and ("EXCEPTION" in p.name.upper()) == exception
    ]
    if dedicated:
        return read(dedicated[0])
    if len(licences) == 1:
        return read(licences[0])
    return None


def body(text: str) -> str:
    """Strip package-specific copyright lines from a shared licence template."""
    return "\n".join(line for line in text.splitlines() if not COPYRIGHT.match(line)).strip()


def detect_spdx_from_text(text: str) -> str:
    lower = text.lower()
    if "sil open font license" in lower:
        return "OFL-1.1"
    if "apache license" in lower and "version 2.0" in lower:
        return "Apache-2.0"
    if "permission is hereby granted, free of charge" in lower:
        return "MIT"
    if "redistribution and use in source and binary forms" in lower:
        if (
            "neither the name of" in lower
            or "names of its contributors" in lower
            or "name of google" in lower
        ):
            return "BSD-3-Clause"
        return "BSD-2-Clause"
    if "permission to use, copy, modify, and/or distribute" in lower:
        return "ISC"
    if "mozilla public license" in lower and "2.0" in lower:
        return "MPL-2.0"
    return "Unknown"


def read_app_metadata() -> dict[str, str]:
    pubspec = read(ROOT / "pubspec.yaml")
    name_match = re.search(r"^name:\s*([^\s#]+)", pubspec, re.M)
    version_match = re.search(
        r"^version:\s*([0-9]+\.[0-9]+\.[0-9]+(?:-[0-9A-Za-z.-]+)?)\+([0-9]+)\s*$",
        pubspec,
        re.M,
    )
    if not name_match or not version_match:
        raise RuntimeError("pubspec.yaml must declare `name:` and `version: X.Y.Z+BUILD`")

    licence_text = read(ROOT / "LICENSE")
    if not licence_text:
        raise RuntimeError("LICENSE file is missing or empty")

    return {
        "name": APP_DISPLAY_NAME,
        "packageName": name_match.group(1).strip("'\""),
        "version": version_match.group(1),
        "buildNumber": version_match.group(2),
        "license": "MIT",
        "licenseText": licence_text,
        "repository": APP_REPOSITORY,
        "privacyPolicyUrl": APP_PRIVACY_POLICY_URL,
    }


def parse_pubspec_lock(path: Path) -> dict[str, dict[str, str]]:
    """Minimal, dependency-free parser for `pubspec.lock`'s `packages:` section."""
    packages: dict[str, dict[str, str]] = {}
    in_packages = False
    current: str | None = None
    in_description = False

    for line in read(path).splitlines():
        if re.match(r"^packages:\s*$", line):
            in_packages = True
            continue
        if in_packages and re.match(r"^[a-zA-Z0-9_]+:", line):
            break
        if not in_packages:
            continue

        pkg_match = re.match(r"^  ([a-zA-Z0-9_]+):\s*$", line)
        if pkg_match:
            current = pkg_match.group(1)
            packages[current] = {}
            in_description = False
            continue
        if current is None:
            continue

        if re.match(r"^    description:\s*$", line):
            in_description = True
            continue
        if re.match(r"^    [a-zA-Z0-9_]+:", line):
            in_description = False
            kv = re.match(r"^    ([a-zA-Z0-9_]+):\s*(.+?)\s*$", line)
            if kv:
                packages[current][kv.group(1)] = kv.group(2).strip("'\"")
            continue
        if in_description:
            kv = re.match(r"^      ([a-zA-Z0-9_]+):\s*(.+?)\s*$", line)
            if kv:
                packages[current][f"desc_{kv.group(1)}"] = kv.group(2).strip("'\"")

    return packages


def parse_pubspec_dependencies(pubspec_path: Path) -> list[str]:
    """Read direct runtime dependency names from a `pubspec.yaml`."""
    deps: list[str] = []
    in_deps = False
    for line in read(pubspec_path).splitlines():
        if re.match(r"^dependencies:\s*$", line):
            in_deps = True
            continue
        if in_deps and re.match(r"^[a-zA-Z0-9_]+:", line):
            in_deps = False
        if in_deps:
            match = re.match(r"^  ([a-zA-Z0-9_]+):", line)
            if match:
                deps.append(match.group(1))
    return deps


def resolve_dart_package_dirs(
    locked: dict[str, dict[str, str]],
) -> dict[str, Path]:
    """Locate each Dart/Flutter package directory from package_config or caches."""
    dirs: dict[str, Path] = {}
    config_path = ROOT / ".dart_tool/package_config.json"
    if config_path.is_file():
        config = json.loads(read(config_path))
        for entry in config.get("packages", []):
            uri = entry.get("rootUri", "")
            if uri.startswith("file://"):
                pkg_dir = Path(unquote(urlparse(uri).path))
            else:
                pkg_dir = (config_path.parent / uri).resolve()
            dirs[entry["name"]] = pkg_dir

    pub_cache = Path(os.environ.get("PUB_CACHE", Path.home() / ".pub-cache"))
    flutter_root = Path(os.environ["FLUTTER_ROOT"]) if os.environ.get("FLUTTER_ROOT") else None

    for name, info in locked.items():
        if name in dirs and dirs[name].is_dir():
            continue
        source = info.get("source", "")
        version = info.get("version", "")
        if source == "hosted" and version:
            host = urlparse(info.get("desc_url", "https://pub.dev")).netloc or "pub.dev"
            candidate = pub_cache / "hosted" / host / f"{name}-{version}"
            if candidate.is_dir():
                dirs[name] = candidate
        elif source == "sdk" and flutter_root is not None:
            for candidate in (
                flutter_root / "packages" / name,
                flutter_root / "bin/cache/pkg" / name,
            ):
                if candidate.is_dir():
                    dirs[name] = candidate
                    break

    return dirs


def dart_packages() -> list[dict[str, object]]:
    lock_path = ROOT / "pubspec.lock"
    if not lock_path.is_file():
        raise RuntimeError("pubspec.lock is missing")

    locked = parse_pubspec_lock(lock_path)
    pkg_dirs = resolve_dart_package_dirs(locked)

    # Walk runtime dependencies starting from this app's pubspec.yaml.
    root_deps = parse_pubspec_dependencies(ROOT / "pubspec.yaml")
    seen: set[str] = set()
    stack = list(root_deps)
    while stack:
        dep = stack.pop()
        if dep in seen or dep not in locked:
            continue
        seen.add(dep)
        pkg_dir = pkg_dirs.get(dep)
        if pkg_dir is not None and (pkg_dir / "pubspec.yaml").is_file():
            for child in parse_pubspec_dependencies(pkg_dir / "pubspec.yaml"):
                if child not in seen:
                    stack.append(child)

    results: list[dict[str, object]] = []
    for name in sorted(seen, key=str.lower):
        info = locked[name]
        raw_version = info.get("version", "")
        version = "" if raw_version == "0.0.0" else raw_version
        pkg_dir = pkg_dirs.get(name)

        repository = ""
        if pkg_dir is not None and (pkg_dir / "pubspec.yaml").is_file():
            ps_text = read(pkg_dir / "pubspec.yaml")
            repo_match = re.search(r"^(?:repository|homepage):\s*([^\s#]+)", ps_text, re.M)
            if repo_match:
                repository = repo_match.group(1).strip("'\"")

        sdk_default = FLUTTER_SDK_DEFAULTS.get(name)
        if name == "sky_engine" and sdk_default is not None:
            # Avoid embedding the 1.3 MB multi-project engine archive verbatim.
            results.append(
                {
                    "name": name,
                    "version": version,
                    "license": str(sdk_default["license"]),
                    "repository": repository or str(sdk_default["repository"]),
                    "authors": [],
                    "files": [],
                    "copyright_override": list(sdk_default["copyright"]),  # type: ignore[arg-type]
                    "notice_override": str(sdk_default["notice"]),
                    "ecosystem": "dart",
                },
            )
            continue

        files = license_files(pkg_dir) if pkg_dir is not None else []
        expression = "Unknown"
        for candidate in files:
            if not candidate.name.upper().startswith("NOTICE"):
                detected = detect_spdx_from_text(read(candidate))
                if detected != "Unknown":
                    expression = detected
                    break

        copyright_override: list[str] | None = None
        if expression == "Unknown" and sdk_default is not None:
            expression = str(sdk_default["license"])
        if not repository and sdk_default is not None:
            repository = str(sdk_default["repository"])
        if not files and sdk_default is not None and "copyright" in sdk_default:
            copyright_override = list(sdk_default["copyright"])  # type: ignore[arg-type]

        results.append(
            {
                "name": name,
                "version": version,
                "license": expression,
                "repository": repository,
                "authors": [],
                "files": files,
                "copyright_override": copyright_override,
                "notice_override": None,
                "ecosystem": "dart",
            },
        )

    return results


def rust_packages() -> list[dict[str, object]]:
    if not RUST_LOCK.is_file():
        raise RuntimeError("rust/Cargo.lock is missing")
    # Confirm Cargo.lock is valid TOML before querying Cargo metadata.
    tomllib.loads(read(RUST_LOCK))

    cargo = os.environ.get("CARGO", "cargo")
    metadata = json.loads(
        run(
            [
                cargo,
                "metadata",
                "--manifest-path",
                str(RUST_MANIFEST),
                "--format-version",
                "1",
                "--locked",
            ],
        ),
    )
    packages = {p["id"]: p for p in metadata["packages"]}
    members = set(metadata["workspace_members"])
    nodes = {n["id"]: n for n in metadata["resolve"]["nodes"]}
    apps = [p["id"] for p in metadata["packages"] if p["name"] in RUST_APP_CRATES]
    if len(apps) != len(RUST_APP_CRATES):
        raise RuntimeError(f"Missing expected Rust crate(s): {RUST_APP_CRATES}")

    seen: set[str] = set()
    stack = list(apps)
    while stack:
        node = nodes[stack.pop()]
        for dep in node["deps"]:
            if any(kind["kind"] is None for kind in dep["dep_kinds"]) and dep["pkg"] not in seen:
                seen.add(dep["pkg"])
                stack.append(dep["pkg"])

    results: list[dict[str, object]] = []
    for package_id in sorted(
        seen - members,
        key=lambda i: (packages[i]["name"].lower(), packages[i]["version"]),
    ):
        package = packages[package_id]
        directory = Path(package["manifest_path"]).parent
        expression = package.get("license")
        files = license_files(directory)
        if not expression and package.get("license_file"):
            expression = f"LicenseRef-{package['name']}"
            files = [directory / package["license_file"]]
        results.append(
            {
                "name": package["name"],
                "version": package["version"],
                "license": expression or "Unknown",
                "repository": package.get("repository") or package.get("homepage") or "",
                "authors": [re.sub(r"\s*<[^>]*>", "", a) for a in package.get("authors", [])],
                "files": files,
                "copyright_override": None,
                "notice_override": None,
                "ecosystem": "rust",
            },
        )
    return results


GRADLE_FILE = ROOT / "android/app/build.gradle.kts"
# Maven artifacts the app declares itself: (group:artifact, licence, repository,
# copyright). Versions come from build.gradle.kts so they can't drift.
ANDROID_LIBRARIES = (
    ("androidx.camera:camera-core", "Apache-2.0", "https://android.googlesource.com/platform/frameworks/support", "Copyright The Android Open Source Project"),
    ("androidx.camera:camera-camera2", "Apache-2.0", "https://android.googlesource.com/platform/frameworks/support", "Copyright The Android Open Source Project"),
    ("androidx.camera:camera-lifecycle", "Apache-2.0", "https://android.googlesource.com/platform/frameworks/support", "Copyright The Android Open Source Project"),
    ("androidx.camera:camera-view", "Apache-2.0", "https://android.googlesource.com/platform/frameworks/support", "Copyright The Android Open Source Project"),
    ("com.google.zxing:core", "Apache-2.0", "https://github.com/zxing/zxing", "Copyright ZXing authors"),
)


def android_packages() -> list[dict[str, object]]:
    gradle = read(GRADLE_FILE)
    variables = dict(re.findall(r'val\s+(\w+)\s*=\s*"([^"]+)"', gradle))
    packages = []
    for coordinate, licence, repository, copyright_line in ANDROID_LIBRARIES:
        match = re.search(
            rf'implementation\("{re.escape(coordinate)}:([^"]+)"\)',
            gradle,
        )
        if not match:
            raise RuntimeError(f"{coordinate} is no longer declared in {GRADLE_FILE.name}")
        version = match.group(1)
        if version.startswith("$"):
            version = variables.get(version[1:].strip("{}"), version)
        packages.append(
            {
                "name": coordinate,
                "version": version,
                "ecosystem": "android",
                "repository": repository,
                "license": licence,
                "files": [],
                "authors": [],
                "copyright_override": [copyright_line],
            },
        )
    return packages


def font_entry(licence: Path, font_files: list[Path]) -> dict[str, object]:
    text = read(licence)
    detected = "OFL-1.1" if OFL in text else detect_spdx_from_text(text)
    lines = copyright_lines([licence], [])
    project = re.search(r"The (.+?) Project Authors", lines[0]) if lines else None
    home = re.search(r"\((https?://[^)\s]+)\)", lines[0]) if lines else None
    stem = (
        re.sub(r"[-_](?:latin|regular|medium|semibold|bold|variable).*$", "", font_files[0].stem, flags=re.I)
        if font_files
        else licence.name.removeprefix("LICENSE-")
    )
    return {
        "name": project.group(1) if project else stem.replace("-", " ").title(),
        "version": "",
        "license": detected,
        "repository": home.group(1) if home else "",
        "authors": [],
        "files": [licence],
        "copyright_override": None,
        "notice_override": None,
        "ecosystem": "font",
    }


def bundled_fonts() -> list[dict[str, object]]:
    """Collect licences for any fonts bundled in `assets/fonts/`."""
    if not APP_FONTS.is_dir():
        return []

    results: list[dict[str, object]] = []
    licence_paths = sorted(APP_FONTS.glob("LICENSE-*"))
    for licence in licence_paths:
        family = licence.name.removeprefix("LICENSE-").lower()
        matching = sorted(
            p
            for p in APP_FONTS.iterdir()
            if p.is_file()
            and p.suffix.lower() in FONT_EXTENSIONS
            and p.name.lower().startswith(family)
        )
        results.append(font_entry(licence, matching))

    # Also support a single OFL.txt if no per-family LICENSE-* files exist.
    ofl_txt = APP_FONTS / "OFL.txt"
    if not licence_paths and ofl_txt.is_file():
        matching = sorted(
            p for p in APP_FONTS.iterdir() if p.is_file() and p.suffix.lower() in FONT_EXTENSIONS
        )
        results.append(font_entry(ofl_txt, matching))

    return results


def build_notices() -> dict[str, object]:
    app = read_app_metadata()
    texts: dict[str, str] = {}
    groups: dict[str, list[dict[str, object]]] = {}

    all_packages = [*dart_packages(), *rust_packages(), *android_packages(), *bundled_fonts()]
    for package in all_packages:
        expression = str(package["license"])
        files: list[Path] = package["files"]  # type: ignore[assignment]
        for term in terms(expression):
            if term not in texts:
                text = text_for(term, files)
                if text:
                    texts[term] = body(text)

        notices = [read(p) for p in files if p.name.upper().startswith("NOTICE")]
        notice_override = package.get("notice_override")
        if isinstance(notice_override, str) and notice_override:
            notices.append(notice_override)

        copyright_override = package.get("copyright_override")
        if isinstance(copyright_override, list):
            pkg_copyright = [str(item) for item in copyright_override]
        else:
            authors: list[str] = package["authors"]  # type: ignore[assignment]
            pkg_copyright = copyright_lines(files, authors)

        entry: dict[str, object] = {
            "name": package["name"],
            "version": package["version"],
            "ecosystem": package["ecosystem"],
            "repository": package["repository"],
            "copyright": pkg_copyright,
        }
        if any(notices):
            entry["notice"] = "\n\n".join(n for n in notices if n)

        groups.setdefault(normalized(expression), []).append(entry)

    # Sort packages deterministically within each licence group.
    for pkg_list in groups.values():
        pkg_list.sort(
            key=lambda p: (
                str(p["ecosystem"]),
                str(p["name"]).lower(),
                str(p["version"]),
            ),
        )

    ordered = sorted(groups.items(), key=lambda item: (-len(item[1]), item[0]))
    used = {term for expression in groups for term in terms(expression)}
    for term in sorted(used):
        if term not in texts:
            fallback = FALLBACK_LICENSES / f"{term}.txt"
            if fallback.is_file():
                text = read(fallback)
                if text:
                    texts[term] = text

    return {
        "generatedBy": "scripts/legal-notices.py",
        "app": app,
        "groups": [
            {"license": expression, "packages": pkg_list}
            for expression, pkg_list in ordered
        ],
        "texts": {term: texts[term] for term in sorted(used) if term in texts},
        "missingTexts": sorted(term for term in used if term not in texts),
    }


def render_json(payload: dict[str, object]) -> str:
    return json.dumps(payload, ensure_ascii=False, indent=2) + "\n"


def main() -> None:
    parser = argparse.ArgumentParser(
        description=__doc__,
        formatter_class=argparse.RawDescriptionHelpFormatter,
    )
    parser.add_argument("--output", type=Path, default=OUTPUT)
    parser.add_argument(
        "--check",
        action="store_true",
        help="Verify the output file matches freshly generated notices without modifying it.",
    )
    args = parser.parse_args()

    result = build_notices()
    rendered = render_json(result)

    if args.check:
        if not args.output.is_file():
            print(
                f"ERROR: {args.output} is missing; run python3 scripts/legal-notices.py",
                file=sys.stderr,
            )
            sys.exit(1)
        existing = args.output.read_text(encoding="utf-8")
        if existing != rendered:
            print(
                f"ERROR: {args.output} is out of date; run python3 scripts/legal-notices.py",
                file=sys.stderr,
            )
            sys.exit(1)
        print(f"Legal notices OK: {args.output.relative_to(ROOT)}")
        return

    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(rendered, encoding="utf-8")
    groups: list[dict[str, object]] = result["groups"]  # type: ignore[assignment]
    total = sum(len(g["packages"]) for g in groups)  # type: ignore[arg-type]
    texts: dict[str, str] = result["texts"]  # type: ignore[assignment]
    missing: list[str] = result["missingTexts"]  # type: ignore[assignment]
    rel = args.output.relative_to(ROOT) if args.output.is_relative_to(ROOT) else args.output
    print(
        f"{rel}: {total} packages, {len(texts)} licence texts, missing {missing}",
    )


if __name__ == "__main__":
    main()
