#!/usr/bin/env bash
# Regenerates Dart/Rust FFI bindings via flutter_rust_bridge_codegen and
# formats the generated files to match the repository's Rust 2024 and Dart
# style rules.
#
# Usage:
#   scripts/generate-bridge.sh          # regenerate in place
#   scripts/generate-bridge.sh --check  # regenerate and fail if git diff is non-empty

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

CHECK_MODE=0
for arg in "$@"; do
  case "$arg" in
    --check)
      CHECK_MODE=1
      ;;
    -h|--help)
      sed -n '2,8p' "$0" | sed 's/^# \{0,1\}//'
      exit 0
      ;;
    *)
      echo "Unknown argument: $arg" >&2
      exit 2
      ;;
  esac
done

EXPECTED_VERSION="$(python3 -c '
import re, pathlib
text = pathlib.Path("pubspec.yaml").read_text(encoding="utf-8")
m = re.search(r"^\s*flutter_rust_bridge:\s*([0-9]+\.[0-9]+\.[0-9]+(?:-[0-9A-Za-z.-]+)?)\s*$", text, re.M)
if not m:
    raise SystemExit("flutter_rust_bridge must be pinned to an exact version in pubspec.yaml")
print(m.group(1))
')"

if ! command -v flutter_rust_bridge_codegen >/dev/null 2>&1; then
  echo "error: flutter_rust_bridge_codegen is not on PATH." >&2
  echo "Install v${EXPECTED_VERSION} with: cargo install flutter_rust_bridge_codegen --version ${EXPECTED_VERSION} --locked" >&2
  exit 1
fi

INSTALLED_VERSION="$(flutter_rust_bridge_codegen --version | awk '{print $NF}')"
if [ "$INSTALLED_VERSION" != "$EXPECTED_VERSION" ]; then
  echo "error: flutter_rust_bridge_codegen version mismatch: installed ${INSTALLED_VERSION}, expected ${EXPECTED_VERSION}." >&2
  exit 1
fi

flutter_rust_bridge_codegen generate
cargo fmt --manifest-path rust/Cargo.toml
dart format lib/bridge_generated

if [ "$CHECK_MODE" -eq 1 ]; then
  if ! git diff --exit-code -- lib/bridge_generated rust/src/frb_generated.rs; then
    echo "::error::Generated FFI bindings are out of date. Run scripts/generate-bridge.sh and commit the result." >&2
    exit 1
  fi
  UNTRACKED="$(git ls-files --others --exclude-standard -- lib/bridge_generated rust/src/frb_generated.rs)"
  if [ -n "$UNTRACKED" ]; then
    echo "::error::Untracked generated FFI files detected:" >&2
    printf '%s\n' "$UNTRACKED" >&2
    exit 1
  fi
  echo "Generated FFI bindings are up to date (flutter_rust_bridge ${EXPECTED_VERSION})."
fi
