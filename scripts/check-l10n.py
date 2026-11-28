#!/usr/bin/env python3
"""Verify Caskade Companion localization ARB files and copy guidelines.

Checks performed:
- Valid JSON objects in `lib/l10n/app_en.arb` and every `lib/l10n/app_*.arb`.
- Matching `@@locale` header for each ARB filename.
- 100% key parity (no missing/untranslated or empty keys, no orphan keys).
- Every message key in `app_en.arb` has an `@<key>` entry with a non-empty
  translator `"description"`.
- Balanced ICU braces `{}` in all messages.
- Exact ICU placeholder parity between `app_en.arb` and every translation ARB,
  plus verification that every placeholder is declared in `@<key>.placeholders`
  and that `plural` / `select` constructs match across locales.
- British English spelling check on `app_en.arb` values (rejects US spellings
  such as `favorite`, `color`, `license`, `center`, `customize`, `serialize`).
"""

from __future__ import annotations

import json
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parent.parent
L10N_DIR = ROOT / "lib/l10n"
TEMPLATE_FILE = L10N_DIR / "app_en.arb"

US_SPELLING_PATTERNS: list[tuple[re.Pattern[str], str]] = [
    (re.compile(r"\bfavorit(?:e|es|ed|ing)\b", re.IGNORECASE), "favourite"),
    (re.compile(r"\bcolor(?:s|ed|ing|ful)?\b", re.IGNORECASE), "colour"),
    (re.compile(r"\blicense(?:s|d)?\b", re.IGNORECASE), "licence"),
    (re.compile(r"\bcenter(?:s|ed|ing)?\b", re.IGNORECASE), "centre"),
    (re.compile(r"\bcustomiz(?:e|es|ed|ing|ation)\b", re.IGNORECASE), "customise"),
    (re.compile(r"\bserializ(?:e|es|ed|ing|ation)\b", re.IGNORECASE), "serialise"),
    (re.compile(r"\binitializ(?:e|es|ed|ing|ation)\b", re.IGNORECASE), "initialise"),
    (re.compile(r"\borganiz(?:e|es|ed|ing|ation)\b", re.IGNORECASE), "organise"),
]

IDENT_RE = re.compile(r"^[A-Za-z_][A-Za-z0-9_]*$")


def parse_icu_placeholders(message: str) -> tuple[set[str], dict[str, tuple[str, set[str]]], list[str]]:
    """Parse ICU message braces and extract placeholder names and plural/select metadata.

    Returns `(placeholders, icu_constructs, errors)` where `icu_constructs` maps
    `arg_name -> (kind, branch_keys)`.
    """
    placeholders: set[str] = set()
    constructs: dict[str, tuple[str, set[str]]] = {}
    errors: list[str] = []

    def parse_segment(text: str, start: int, stop_at_close: bool) -> int:
        i = start
        n = len(text)
        while i < n:
            ch = text[i]
            if ch == "{":
                i = parse_arg(text, i + 1)
            elif ch == "}":
                if stop_at_close:
                    return i + 1
                errors.append(f"unmatched '}}' at index {i}")
                i += 1
            else:
                i += 1
        if stop_at_close:
            errors.append("unclosed '{' brace")
        return i

    def parse_arg(text: str, start: int) -> int:
        n = len(text)
        i = start
        while i < n and text[i].isspace():
            i += 1
        name_start = i
        while i < n and text[i] not in ",}":
            i += 1
        arg_name = text[name_start:i].strip()
        if not arg_name or not IDENT_RE.match(arg_name):
            errors.append(f"invalid placeholder name {arg_name!r}")
        else:
            placeholders.add(arg_name)

        if i >= n:
            errors.append(f"unclosed placeholder '{{{arg_name}'")
            return n
        if text[i] == "}":
            return i + 1

        # Comma: complex ICU argument ({arg, plural, ...} or {arg, select, ...})
        i += 1
        while i < n and text[i].isspace():
            i += 1
        kind_start = i
        while i < n and text[i] not in ",}":
            i += 1
        kind = text[kind_start:i].strip()
        if i >= n:
            errors.append(f"unclosed ICU argument '{{{arg_name}, {kind}'")
            return n
        if text[i] == "}":
            return i + 1

        # Skip comma before branches or format style
        i += 1
        if kind in ("plural", "select"):
            branches: set[str] = set()
            while i < n:
                while i < n and text[i].isspace():
                    i += 1
                if i >= n:
                    errors.append(f"unclosed {kind} block for '{arg_name}'")
                    return n
                if text[i] == "}":
                    constructs[arg_name] = (kind, branches)
                    return i + 1
                key_start = i
                while i < n and not text[i].isspace() and text[i] not in "{}":
                    i += 1
                branch_key = text[key_start:i].strip()
                while i < n and text[i].isspace():
                    i += 1
                if i >= n or text[i] != "{":
                    errors.append(
                        f"expected '{{' after {kind} branch {branch_key!r} for '{arg_name}'"
                    )
                    return n
                if branch_key:
                    branches.add(branch_key)
                i = parse_segment(text, i + 1, stop_at_close=True)
            errors.append(f"unclosed {kind} block for '{arg_name}'")
            return n

        # Other ICU format types (e.g. number/date): consume until matching '}'
        depth = 1
        while i < n and depth > 0:
            if text[i] == "{":
                depth += 1
            elif text[i] == "}":
                depth -= 1
            i += 1
        if depth != 0:
            errors.append(f"unclosed ICU argument for '{arg_name}'")
        return i

    parse_segment(message, 0, stop_at_close=False)
    return placeholders, constructs, errors


def load_arb(path: Path, errors: list[str]) -> dict[str, object] | None:
    try:
        raw = path.read_text(encoding="utf-8")
        data = json.loads(raw)
    except (OSError, json.JSONDecodeError) as exc:
        errors.append(f"{path.relative_to(ROOT)}: failed to parse JSON: {exc}")
        return None
    if not isinstance(data, dict):
        errors.append(f"{path.relative_to(ROOT)}: root JSON value must be an object")
        return None
    return data


def message_keys(arb: dict[str, object]) -> dict[str, object]:
    return {k: v for k, v in arb.items() if not k.startswith("@")}


def main() -> int:
    errors: list[str] = []

    if not TEMPLATE_FILE.is_file():
        print(f"ERROR: Missing template ARB file: {TEMPLATE_FILE.relative_to(ROOT)}", file=sys.stderr)
        return 1

    arb_files = sorted(L10N_DIR.glob("app_*.arb"))
    if len(arb_files) < 2:
        errors.append("Expected at least English (`app_en.arb`) and Swedish (`app_sv.arb`) ARB files.")

    template_data = load_arb(TEMPLATE_FILE, errors)
    if template_data is None:
        for err in errors:
            print(f"ERROR: {err}", file=sys.stderr)
        return 1

    if template_data.get("@@locale") != "en":
        errors.append("lib/l10n/app_en.arb: @@locale must be 'en'")

    template_messages = message_keys(template_data)
    if not template_messages:
        errors.append("lib/l10n/app_en.arb: contains no translation keys")

    template_placeholders: dict[str, set[str]] = {}
    template_constructs: dict[str, dict[str, tuple[str, set[str]]]] = {}

    for key, value in sorted(template_messages.items()):
        if not isinstance(value, str) or not value.strip():
            errors.append(f"lib/l10n/app_en.arb:{key}: value must be a non-empty string")
            continue

        # Verify @key metadata and translator description
        meta = template_data.get(f"@{key}")
        if not isinstance(meta, dict):
            errors.append(f"lib/l10n/app_en.arb:{key}: missing '@{key}' metadata object")
            meta = {}
        description = meta.get("description")
        if not isinstance(description, str) or not description.strip():
            errors.append(
                f"lib/l10n/app_en.arb:@{key}: missing non-empty translator 'description'"
            )

        # Verify ICU syntax and placeholder declarations
        placeholders, constructs, icu_errors = parse_icu_placeholders(value)
        for icu_err in icu_errors:
            errors.append(f"lib/l10n/app_en.arb:{key}: {icu_err}")
        template_placeholders[key] = placeholders
        template_constructs[key] = constructs

        declared_raw = meta.get("placeholders")
        if placeholders:
            if not isinstance(declared_raw, dict):
                errors.append(
                    f"lib/l10n/app_en.arb:@{key}: uses placeholders {sorted(placeholders)} "
                    "but '@key.placeholders' is missing"
                )
            else:
                declared = set(declared_raw.keys())
                missing_decl = placeholders - declared
                extra_decl = declared - placeholders
                if missing_decl:
                    errors.append(
                        f"lib/l10n/app_en.arb:@{key}: undeclared placeholder(s): {sorted(missing_decl)}"
                    )
                if extra_decl:
                    errors.append(
                        f"lib/l10n/app_en.arb:@{key}: unused placeholder metadata: {sorted(extra_decl)}"
                    )
        elif isinstance(declared_raw, dict) and declared_raw:
            errors.append(
                f"lib/l10n/app_en.arb:@{key}: declares placeholders {sorted(declared_raw.keys())} "
                "but message uses none"
            )

        # British English check on app_en.arb values (skip code-like URI hints)
        if "caskade://" not in value:
            for pattern, british in US_SPELLING_PATTERNS:
                match = pattern.search(value)
                if match:
                    errors.append(
                        f"lib/l10n/app_en.arb:{key}: US spelling {match.group(0)!r} found; "
                        f"use British English ('{british}')"
                    )

    # Check every translation ARB against app_en.arb
    for path in arb_files:
        if path == TEMPLATE_FILE:
            continue
        rel = path.relative_to(ROOT)
        expected_locale = path.stem.removeprefix("app_")
        data = load_arb(path, errors)
        if data is None:
            continue

        if data.get("@@locale") != expected_locale:
            errors.append(f"{rel}: @@locale must be {expected_locale!r}")

        msgs = message_keys(data)
        missing_keys = sorted(set(template_messages.keys()) - set(msgs.keys()))
        orphan_keys = sorted(set(msgs.keys()) - set(template_messages.keys()))

        for key in missing_keys:
            errors.append(f"{rel}: missing translation for key '{key}'")
        for key in orphan_keys:
            errors.append(f"{rel}: orphan key '{key}' does not exist in app_en.arb")

        for key, value in sorted(msgs.items()):
            if key not in template_messages:
                continue
            if not isinstance(value, str) or not value.strip():
                errors.append(f"{rel}:{key}: translation must be a non-empty string")
                continue

            placeholders, constructs, icu_errors = parse_icu_placeholders(value)
            for icu_err in icu_errors:
                errors.append(f"{rel}:{key}: {icu_err}")

            expected_placeholders = template_placeholders.get(key, set())
            if placeholders != expected_placeholders:
                errors.append(
                    f"{rel}:{key}: placeholder mismatch: expected {sorted(expected_placeholders)}, "
                    f"got {sorted(placeholders)}"
                )

            expected_constructs = template_constructs.get(key, {})
            for arg_name, (expected_kind, expected_branches) in expected_constructs.items():
                actual = constructs.get(arg_name)
                if actual is None or actual[0] != expected_kind:
                    errors.append(
                        f"{rel}:{key}: expected ICU '{expected_kind}' construct for placeholder '{arg_name}'"
                    )
                    continue
                actual_branches = actual[1]
                if expected_kind == "plural" and "other" not in actual_branches:
                    errors.append(
                        f"{rel}:{key}: plural construct for '{arg_name}' must include an 'other' branch"
                    )
                if expected_kind == "select" and actual_branches != expected_branches:
                    errors.append(
                        f"{rel}:{key}: select branches for '{arg_name}' mismatch: "
                        f"expected {sorted(expected_branches)}, got {sorted(actual_branches)}"
                    )

    if errors:
        print(f"Localization check failed with {len(errors)} error(s):", file=sys.stderr)
        for err in errors:
            print(f"  - {err}", file=sys.stderr)
        return 1

    locales = ", ".join(p.stem.removeprefix("app_") for p in arb_files)
    print(
        f"Localization check OK: {len(template_messages)} keys verified across locales [{locales}]."
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
