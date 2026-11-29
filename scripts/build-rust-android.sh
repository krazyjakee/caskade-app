#!/usr/bin/env bash
# Compiles rust/ (caskade-companion-bridge) into Android JNI shared libraries
# under android/app/src/main/jniLibs/<abi>/libcaskade_companion_bridge.so.
#
# Usage:
#   scripts/build-rust-android.sh [--profile debug|release] [--abis arm64-v8a,armeabi-v7a,x86_64] [--min-sdk 24]
#
# Environment variables:
#   CASKADE_SKIP_RUST_BUILD=1   Skip compilation (for prebuilt CI stages or UI-only checks).
#   ANDROID_NDK_HOME            Path to Android NDK (auto-detected if unset).
#   CASKADE_ANDROID_MIN_SDK     Android API level (default: 24).

set -euo pipefail

if [ "${CASKADE_SKIP_RUST_BUILD:-0}" = "1" ]; then
  echo "Skipping Rust Android build (CASKADE_SKIP_RUST_BUILD=1)."
  exit 0
fi

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export PATH="${HOME}/.cargo/bin:${PATH}"

PROFILE="release"
ABIS_CSV="arm64-v8a,armeabi-v7a,x86_64"
MIN_SDK="${CASKADE_ANDROID_MIN_SDK:-24}"
OUT_DIR="${ROOT_DIR}/android/app/src/main/jniLibs"

while [ $# -gt 0 ]; do
  case "$1" in
    --profile)
      PROFILE="$2"
      shift 2
      ;;
    --abis)
      ABIS_CSV="$2"
      shift 2
      ;;
    --min-sdk)
      MIN_SDK="$2"
      shift 2
      ;;
    -h|--help)
      sed -n '2,12p' "$0" | sed 's/^# \{0,1\}//'
      exit 0
      ;;
    *)
      echo "Unknown argument: $1" >&2
      exit 2
      ;;
  esac
done

case "$PROFILE" in
  debug|release) ;;
  *)
    echo "error: --profile must be 'debug' or 'release' (got '$PROFILE')" >&2
    exit 2
    ;;
esac

if ! command -v cargo >/dev/null 2>&1; then
  echo "error: cargo not found on PATH. Install Rust and Android targets before building Android." >&2
  exit 1
fi

find_ndk() {
  for candidate in \
    "${ANDROID_NDK_HOME:-}" \
    "${ANDROID_NDK_ROOT:-}" \
    "${ANDROID_NDK_LATEST_HOME:-}"; do
    if [ -n "$candidate" ] && [ -d "$candidate/toolchains/llvm/prebuilt" ]; then
      printf '%s\n' "$candidate"
      return 0
    fi
  done

  for sdk_root in \
    "${ANDROID_HOME:-}" \
    "${ANDROID_SDK_ROOT:-}" \
    "${HOME}/Android/Sdk" \
    "${HOME}/Library/Android/sdk"; do
    if [ -n "$sdk_root" ] && [ -d "$sdk_root/ndk" ]; then
      local latest
      latest="$(find "$sdk_root/ndk" -mindepth 1 -maxdepth 1 -type d | sort -V | tail -n1 || true)"
      if [ -n "$latest" ] && [ -d "$latest/toolchains/llvm/prebuilt" ]; then
        printf '%s\n' "$latest"
        return 0
      fi
    fi
  done

  return 1
}

NDK_DIR="$(find_ndk || true)"
if [ -z "$NDK_DIR" ]; then
  echo "error: Android NDK not found. Set ANDROID_NDK_HOME or install an NDK via Android Studio / sdkmanager." >&2
  exit 1
fi
export ANDROID_NDK_HOME="$NDK_DIR"

IFS=',' read -r -a ABIS <<< "$ABIS_CSV"

abi_to_rust_target() {
  case "$1" in
    arm64-v8a) printf 'aarch64-linux-android' ;;
    armeabi-v7a) printf 'armv7-linux-androideabi' ;;
    x86_64) printf 'x86_64-linux-android' ;;
    *)
      echo "error: unsupported Android ABI '$1' (expected arm64-v8a, armeabi-v7a, or x86_64)" >&2
      exit 2
      ;;
  esac
}

abi_to_clang_triple() {
  case "$1" in
    arm64-v8a) printf 'aarch64-linux-android' ;;
    armeabi-v7a) printf 'armv7a-linux-androideabi' ;;
    x86_64) printf 'x86_64-linux-android' ;;
    *) exit 2 ;;
  esac
}

mkdir -p "$OUT_DIR"

# Google Play requires 16 KB ELF page alignment for 64-bit native libraries
# (#29). Applied per target so armeabi-v7a keeps the NDK defaults.
PAGE_SIZE_FLAGS="-C link-arg=-Wl,-z,max-page-size=16384 -C link-arg=-Wl,-z,common-page-size=16384"
for abi in "${ABIS[@]}"; do
  case "$abi" in
    arm64-v8a|x86_64)
      target_upper="$(abi_to_rust_target "$abi" | tr '[:lower:]-' '[:upper:]_')"
      flags_var="CARGO_TARGET_${target_upper}_RUSTFLAGS"
      export "${flags_var}=${!flags_var:+${!flags_var} }${PAGE_SIZE_FLAGS}"
      ;;
  esac
done

if command -v cargo-ndk >/dev/null 2>&1; then
  echo "Building caskade-companion-bridge for Android (${ABIS_CSV}, ${PROFILE}, API ${MIN_SDK}) via cargo-ndk..."
  NDK_ARGS=()
  for abi in "${ABIS[@]}"; do
    NDK_ARGS+=(-t "$abi")
  done
  CARGO_ARGS=(--manifest-path "${ROOT_DIR}/rust/Cargo.toml" --lib)
  if [ "$PROFILE" = "release" ]; then
    CARGO_ARGS+=(--release)
  fi
  cargo ndk "${NDK_ARGS[@]}" -p "$MIN_SDK" -o "$OUT_DIR" build "${CARGO_ARGS[@]}"
else
  HOST_TAG="$(find "${NDK_DIR}/toolchains/llvm/prebuilt" -mindepth 1 -maxdepth 1 -type d | head -n1)"
  TOOLCHAIN_BIN="${HOST_TAG}/bin"
  if [ ! -d "$TOOLCHAIN_BIN" ]; then
    echo "error: NDK LLVM toolchain bin directory not found under ${NDK_DIR}" >&2
    exit 1
  fi

  echo "Building caskade-companion-bridge for Android (${ABIS_CSV}, ${PROFILE}, API ${MIN_SDK}) via NDK clang..."
  for abi in "${ABIS[@]}"; do
    target="$(abi_to_rust_target "$abi")"
    clang_triple="$(abi_to_clang_triple "$abi")"
    linker="${TOOLCHAIN_BIN}/${clang_triple}${MIN_SDK}-clang"
    ar="${TOOLCHAIN_BIN}/llvm-ar"
    if [ ! -x "$linker" ]; then
      echo "error: NDK linker not found: ${linker}" >&2
      exit 1
    fi

    target_upper="$(printf '%s' "$target" | tr '[:lower:]-' '[:upper:]_')"
    target_under="$(printf '%s' "$target" | tr '-' '_')"

    CARGO_ARGS=(--manifest-path "${ROOT_DIR}/rust/Cargo.toml" --lib --target "$target")
    if [ "$PROFILE" = "release" ]; then
      CARGO_ARGS+=(--release)
    fi

    env \
      "CARGO_TARGET_${target_upper}_LINKER=${linker}" \
      "CC_${target_under}=${linker}" \
      "AR_${target_under}=${ar}" \
      cargo build "${CARGO_ARGS[@]}"

    built_so="${ROOT_DIR}/rust/target/${target}/${PROFILE}/libcaskade_companion_bridge.so"
    mkdir -p "${OUT_DIR}/${abi}"
    cp "$built_so" "${OUT_DIR}/${abi}/libcaskade_companion_bridge.so"
  done
fi

for abi in "${ABIS[@]}"; do
  so_path="${OUT_DIR}/${abi}/libcaskade_companion_bridge.so"
  if [ ! -s "$so_path" ]; then
    echo "error: expected Android library missing or empty: ${so_path}" >&2
    exit 1
  fi
  echo "  -> ${so_path}"
done
