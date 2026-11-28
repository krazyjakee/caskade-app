#!/usr/bin/env bash
# Compiles rust/ (caskade-companion-bridge) for iOS device and Simulator and
# packages caskade_companion_bridge.framework into
# ios/Frameworks/CaskadeCompanionBridge.xcframework (or embeds the active slice
# directly during an Xcode build phase).
#
# Usage:
#   scripts/build-rust-ios.sh [--profile debug|release] [--targets aarch64-apple-ios,aarch64-apple-ios-sim]
#   scripts/build-rust-ios.sh --xcode
#
# Environment variables:
#   CASKADE_SKIP_RUST_BUILD=1             Skip compilation/embedding completely.
#   CASKADE_USE_PREBUILT_XCFRAMEWORK=1    In --xcode mode, reuse the matching slice from
#                                         ios/Frameworks/CaskadeCompanionBridge.xcframework.

set -euo pipefail

if [ "${CASKADE_SKIP_RUST_BUILD:-0}" = "1" ]; then
  echo "Skipping Rust iOS build (CASKADE_SKIP_RUST_BUILD=1)."
  exit 0
fi

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export PATH="${HOME}/.cargo/bin:/opt/homebrew/bin:/usr/local/bin:${PATH}"

FRAMEWORK_NAME="caskade_companion_bridge"
XCFRAMEWORK_OUT="${ROOT_DIR}/ios/Frameworks/CaskadeCompanionBridge.xcframework"
BUNDLE_ID="dev.caskade.app.bridge"
MIN_IOS_VERSION="${IPHONEOS_DEPLOYMENT_TARGET:-15.0}"

# Capture Xcode build-phase variables before sanitizing the environment for Cargo.
XCODE_MODE=0
XCODE_PLATFORM_NAME="${PLATFORM_NAME:-}"
XCODE_ARCHS="${ARCHS:-}"
XCODE_CONFIGURATION="${CONFIGURATION:-Release}"
XCODE_TARGET_BUILD_DIR="${TARGET_BUILD_DIR:-}"
XCODE_FRAMEWORKS_FOLDER_PATH="${FRAMEWORKS_FOLDER_PATH:-}"
XCODE_CODE_SIGNING_ALLOWED="${CODE_SIGNING_ALLOWED:-NO}"
XCODE_EXPANDED_CODE_SIGN_IDENTITY="${EXPANDED_CODE_SIGN_IDENTITY:-}"

PROFILE="release"
TARGETS_CSV="aarch64-apple-ios,aarch64-apple-ios-sim"

while [ $# -gt 0 ]; do
  case "$1" in
    --xcode)
      XCODE_MODE=1
      shift
      ;;
    --profile)
      PROFILE="$2"
      shift 2
      ;;
    --targets)
      TARGETS_CSV="$2"
      shift 2
      ;;
    -h|--help)
      sed -n '2,15p' "$0" | sed 's/^# \{0,1\}//'
      exit 0
      ;;
    *)
      echo "Unknown argument: $1" >&2
      exit 2
      ;;
  esac
done

read -r SHORT_VERSION BUILD_VERSION <<< "$(python3 - "${ROOT_DIR}/pubspec.yaml" <<'PY'
import pathlib, re, sys
text = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
m = re.search(r"^version:\s*([0-9]+\.[0-9]+\.[0-9]+(?:-[0-9A-Za-z.-]+)?)\+([0-9]+)\s*$", text, re.M)
if m:
    print(f"{m.group(1)} {m.group(2)}")
else:
    print("0.1.0 1")
PY
)"

# Sanitize Xcode environment variables so Cargo compiles host proc-macros
# against the macOS host SDK rather than the target iOS SDK.
sanitize_env_for_cargo() {
  unset SDKROOT PLATFORM_NAME ARCHS CC CXX CFLAGS CXXFLAGS LDFLAGS \
    MACOSX_DEPLOYMENT_TARGET TVOS_DEPLOYMENT_TARGET WATCHOS_DEPLOYMENT_TARGET \
    ZERO_AR_DATE || true
  export IPHONEOS_DEPLOYMENT_TARGET="${MIN_IOS_VERSION}"
}

build_target_dylib() {
  local target="$1"
  local profile="$2"
  local cargo_args=(--manifest-path "${ROOT_DIR}/rust/Cargo.toml" --lib --target "$target")
  if [ "$profile" = "release" ]; then
    cargo_args+=(--release)
  fi
  echo "Building ${FRAMEWORK_NAME} for ${target} (${profile})..."
  (
    sanitize_env_for_cargo
    cargo build "${cargo_args[@]}"
  )
}

create_framework_bundle() {
  local dylib_path="$1"
  local platform="$2" # iPhoneOS or iPhoneSimulator
  local dest_framework="$3"

  rm -rf "$dest_framework"
  mkdir -p "$dest_framework"

  cp "$dylib_path" "${dest_framework}/${FRAMEWORK_NAME}"
  install_name_tool -id "@rpath/${FRAMEWORK_NAME}.framework/${FRAMEWORK_NAME}" \
    "${dest_framework}/${FRAMEWORK_NAME}"

  cat > "${dest_framework}/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key>
  <string>en</string>
  <key>CFBundleExecutable</key>
  <string>${FRAMEWORK_NAME}</string>
  <key>CFBundleIdentifier</key>
  <string>${BUNDLE_ID}</string>
  <key>CFBundleInfoDictionaryVersion</key>
  <string>6.0</string>
  <key>CFBundleName</key>
  <string>${FRAMEWORK_NAME}</string>
  <key>CFBundlePackageType</key>
  <string>FMWK</string>
  <key>CFBundleShortVersionString</key>
  <string>${SHORT_VERSION}</string>
  <key>CFBundleSupportedPlatforms</key>
  <array>
    <string>${platform}</string>
  </array>
  <key>CFBundleVersion</key>
  <string>${BUILD_VERSION}</string>
  <key>MinimumOSVersion</key>
  <string>${MIN_IOS_VERSION}</string>
</dict>
</plist>
EOF
}

embed_and_sign_for_xcode() {
  local src_framework="$1"
  local dest_dir="${XCODE_TARGET_BUILD_DIR}/${XCODE_FRAMEWORKS_FOLDER_PATH}"
  local dest_framework="${dest_dir}/${FRAMEWORK_NAME}.framework"

  mkdir -p "$dest_dir"
  rm -rf "$dest_framework"
  cp -R "$src_framework" "$dest_framework"

  if [ "$XCODE_CODE_SIGNING_ALLOWED" = "YES" ] && [ -n "$XCODE_EXPANDED_CODE_SIGN_IDENTITY" ]; then
    echo "Signing ${dest_framework} with identity ${XCODE_EXPANDED_CODE_SIGN_IDENTITY}..."
    /usr/bin/codesign --force --sign "${XCODE_EXPANDED_CODE_SIGN_IDENTITY}" \
      --preserve-metadata=identifier,entitlements \
      "$dest_framework"
  fi
}

if [ "$XCODE_MODE" -eq 1 ]; then
  if [ -z "$XCODE_TARGET_BUILD_DIR" ] || [ -z "$XCODE_FRAMEWORKS_FOLDER_PATH" ]; then
    echo "error: --xcode requires Xcode build environment variables (TARGET_BUILD_DIR, FRAMEWORKS_FOLDER_PATH)." >&2
    exit 1
  fi

  case "$XCODE_CONFIGURATION" in
    Debug*) PROFILE="debug" ;;
    *) PROFILE="release" ;;
  esac

  case "$XCODE_PLATFORM_NAME" in
    iphoneos)
      SLICE_NAME="ios-arm64"
      PLATFORM_LABEL="iPhoneOS"
      RUST_TARGETS=("aarch64-apple-ios")
      ;;
    iphonesimulator)
      SLICE_NAME="ios-arm64-simulator"
      PLATFORM_LABEL="iPhoneSimulator"
      RUST_TARGETS=()
      for arch in $XCODE_ARCHS; do
        case "$arch" in
          arm64) RUST_TARGETS+=("aarch64-apple-ios-sim") ;;
          x86_64) RUST_TARGETS+=("x86_64-apple-ios") ;;
        esac
      done
      if [ "${#RUST_TARGETS[@]}" -eq 0 ]; then
        RUST_TARGETS=("aarch64-apple-ios-sim")
      fi
      ;;
    *)
      echo "error: unsupported Xcode PLATFORM_NAME '${XCODE_PLATFORM_NAME}'" >&2
      exit 1
      ;;
  esac

  PREBUILT_SLICE="${XCFRAMEWORK_OUT}/${SLICE_NAME}/${FRAMEWORK_NAME}.framework"
  if [ "${CASKADE_USE_PREBUILT_XCFRAMEWORK:-0}" = "1" ] && [ -d "$PREBUILT_SLICE" ]; then
    echo "Embedding prebuilt ${PREBUILT_SLICE}..."
    embed_and_sign_for_xcode "$PREBUILT_SLICE"
    exit 0
  fi

  if ! command -v cargo >/dev/null 2>&1; then
    if [ -d "$PREBUILT_SLICE" ]; then
      echo "cargo not on PATH; embedding prebuilt ${PREBUILT_SLICE}..."
      embed_and_sign_for_xcode "$PREBUILT_SLICE"
      exit 0
    fi
    echo "error: cargo not found on PATH and no prebuilt XCFramework exists at ${PREBUILT_SLICE}." >&2
    exit 1
  fi

  STAGING_DIR="$(mktemp -d "${TMPDIR:-/tmp}/caskade-ios-bridge.XXXXXX")"
  trap 'rm -rf "$STAGING_DIR"' EXIT

  DYLIBS=()
  for target in "${RUST_TARGETS[@]}"; do
    build_target_dylib "$target" "$PROFILE"
    DYLIBS+=("${ROOT_DIR}/rust/target/${target}/${PROFILE}/lib${FRAMEWORK_NAME}.dylib")
  done

  if [ "${#DYLIBS[@]}" -eq 1 ]; then
    FINAL_DYLIB="${DYLIBS[0]}"
  else
    FINAL_DYLIB="${STAGING_DIR}/lib${FRAMEWORK_NAME}.dylib"
    lipo -create "${DYLIBS[@]}" -output "$FINAL_DYLIB"
  fi

  STAGE_FRAMEWORK="${STAGING_DIR}/${FRAMEWORK_NAME}.framework"
  create_framework_bundle "$FINAL_DYLIB" "$PLATFORM_LABEL" "$STAGE_FRAMEWORK"
  embed_and_sign_for_xcode "$STAGE_FRAMEWORK"
  exit 0
fi

# Standalone mode: build targets and assemble ios/Frameworks/CaskadeCompanionBridge.xcframework.
case "$PROFILE" in
  debug|release) ;;
  *)
    echo "error: --profile must be 'debug' or 'release' (got '$PROFILE')" >&2
    exit 2
    ;;
esac

if ! command -v cargo >/dev/null 2>&1; then
  echo "error: cargo not found on PATH." >&2
  exit 1
fi
if ! command -v xcodebuild >/dev/null 2>&1; then
  echo "error: xcodebuild not found (iOS XCFramework packaging requires macOS with Xcode)." >&2
  exit 1
fi

STAGING_DIR="$(mktemp -d "${TMPDIR:-/tmp}/caskade-ios-xcframework.XXXXXX")"
trap 'rm -rf "$STAGING_DIR"' EXIT

IFS=',' read -r -a TARGETS <<< "$TARGETS_CSV"
XCFRAMEWORK_ARGS=()

for target in "${TARGETS[@]}"; do
  case "$target" in
    aarch64-apple-ios)
      platform_label="iPhoneOS"
      slice_dir="${STAGING_DIR}/iphoneos"
      ;;
    aarch64-apple-ios-sim)
      platform_label="iPhoneSimulator"
      slice_dir="${STAGING_DIR}/iphonesimulator-arm64"
      ;;
    x86_64-apple-ios)
      platform_label="iPhoneSimulator"
      slice_dir="${STAGING_DIR}/iphonesimulator-x86_64"
      ;;
    *)
      echo "error: unsupported iOS Rust target '$target'" >&2
      exit 2
      ;;
  esac

  build_target_dylib "$target" "$PROFILE"
  dylib_path="${ROOT_DIR}/rust/target/${target}/${PROFILE}/lib${FRAMEWORK_NAME}.dylib"
  if [ ! -s "$dylib_path" ]; then
    echo "error: built dylib missing or empty: ${dylib_path}" >&2
    exit 1
  fi

  stage_framework="${slice_dir}/${FRAMEWORK_NAME}.framework"
  create_framework_bundle "$dylib_path" "$platform_label" "$stage_framework"
  XCFRAMEWORK_ARGS+=(-framework "$stage_framework")
done

mkdir -p "$(dirname "$XCFRAMEWORK_OUT")"
rm -rf "$XCFRAMEWORK_OUT"
xcodebuild -create-xcframework "${XCFRAMEWORK_ARGS[@]}" -output "$XCFRAMEWORK_OUT"
echo "Created ${XCFRAMEWORK_OUT}"
