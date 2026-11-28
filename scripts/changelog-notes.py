#!/usr/bin/env python3
"""Extract release notes for a version from CHANGELOG.md."""

from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[1]


def extract(version: str) -> str:
    changelog = (ROOT / "CHANGELOG.md").read_text(encoding="utf-8")
    pattern = re.compile(
        rf"^##\s+\[?v?{re.escape(version)}\]?[^\n]*\n(.*?)(?=^##\s+|\Z)",
        re.M | re.S,
    )
    match = pattern.search(changelog)
    if not match:
        return f"Caskade Companion {version}"
    notes = match.group(1).strip()
    return notes or f"Caskade Companion {version}"


def main() -> None:
    if len(sys.argv) != 2:
        print("usage: changelog-notes.py <version>", file=sys.stderr)
        sys.exit(2)
    print(extract(sys.argv[1]))


if __name__ == "__main__":
    main()
