#!/usr/bin/env bash
#
# Bootstrap Apple (iOS / App Store Connect) and Android (upload keystore /
# Play Console) signing secrets for krazyjakee/caskade-app (`dev.caskade.app`).
#
# Modeled on DaccordProject/daccord's scripts/bootstrap-signing.sh so you can
# reuse the same Apple Developer team, App Store Connect API key (.p8), Apple
# Distribution certificate, and Google Play service account while keeping
# dev.caskade.app's provisioning profile and Android upload keystore per-app.
#
# Usage:
#   # iOS (run on macOS with fastlane, gh, openssl, python3, and security):
#   ASC_ISSUER_ID=<uuid> IOS_TEAM_ID=<10char> \
#     scripts/bootstrap-signing.sh ios /path/to/AuthKey_XXXXXXXXXX.p8
#
#   # Android (run on Linux/macOS with keytool, gh, and base64):
#   scripts/bootstrap-signing.sh android /path/to/caskade-upload.jks \
#     [--generate] [--alias upload] [--play-sa /path/to/play-service-account.json]
#
# Notes:
#   - `ASC_KEY_ID` defaults to the ID parsed from `AuthKey_<id>.p8`.
#   - `APPLE_TEAM_ID` is accepted as an alias for `IOS_TEAM_ID`.
#   - Existing Apple Distribution certificates on your team are reused by
#     fastlane (`generate_apple_certs:true`) rather than hitting Apple's cap.
#   - Never prints keystores, passwords, .p12/.p8 contents, or service accounts.
set -euo pipefail

REPO="${GH_REPO:-krazyjakee/caskade-app}"
BUNDLE_ID="${APP_BUNDLE_ID:-dev.caskade.app}"
IOS_PROFILE_NAME="${IOS_PROVISIONING_PROFILE_NAME:-Caskade iOS App Store}"

usage() {
  cat <<'EOF' >&2
Usage:
  ASC_ISSUER_ID=<uuid> IOS_TEAM_ID=<10char> \
    scripts/bootstrap-signing.sh ios /path/to/AuthKey_XXXXXXXXXX.p8 [--require-associated-domains]

  scripts/bootstrap-signing.sh android /path/to/caskade-upload.jks \
    [--generate] [--alias upload] [--play-sa /path/to/play-service-account.json]
EOF
  exit 2
}

b64_file() {
  base64 < "$1" | tr -d '\r\n'
}

set_secret() {
  local name="$1"
  local value="$2"
  echo "    - $name"
  gh secret set "$name" --repo "$REPO" --body "$value" >/dev/null
}

require_cmd() {
  if ! command -v "$1" >/dev/null 2>&1; then
    echo "error: required command not found: $1" >&2
    exit 1
  fi
}

bootstrap_ios() {
  local p8=""
  local require_assoc="false"
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --require-associated-domains)
        require_assoc="true"
        shift
        ;;
      -h|--help)
        usage
        ;;
      *)
        if [[ -z "$p8" ]]; then
          p8="$1"
          shift
        else
          echo "error: unexpected argument: $1" >&2
          usage
        fi
        ;;
    esac
  done

  [[ -n "$p8" && -f "$p8" ]] || { echo "error: .p8 key file not found: ${p8:-<missing>}" >&2; usage; }

  require_cmd fastlane
  require_cmd gh
  require_cmd openssl
  require_cmd python3
  require_cmd security

  local team_id="${IOS_TEAM_ID:-${APPLE_TEAM_ID:-}}"
  : "${ASC_ISSUER_ID:?set ASC_ISSUER_ID (App Store Connect -> Users and Access -> Integrations)}"
  : "${team_id:?set IOS_TEAM_ID (or APPLE_TEAM_ID, 10-char Apple Developer Team ID)}"

  local asc_key_id="${ASC_KEY_ID:-$(basename "$p8" | sed -E 's/^AuthKey_([A-Za-z0-9]+)\.p8$/\1/')}"
  if [[ -z "$asc_key_id" || "$asc_key_id" == "$(basename "$p8")" ]]; then
    echo "error: could not parse ASC_KEY_ID from $(basename "$p8"); set ASC_KEY_ID explicitly." >&2
    exit 1
  fi

  local work
  work="$(mktemp -d)"
  trap 'rm -rf "$work"' EXIT

  local cert_pw
  cert_pw="$(openssl rand -base64 18)"

  local key_json="$work/asc_key.json"
  python3 - "$p8" "$asc_key_id" "$ASC_ISSUER_ID" > "$key_json" <<'PY'
import json, sys
p8, key_id, issuer = sys.argv[1], sys.argv[2], sys.argv[3]
with open(p8, "r", encoding="utf-8") as fh:
    key_data = fh.read()
print(json.dumps({
    "key_id": key_id,
    "issuer_id": issuer,
    "key": key_data,
    "duration": 1200,
    "in_house": False,
}))
PY

  echo "==> Fetching or generating Apple Distribution certificate (team $team_id)"
  fastlane run cert \
    api_key_path:"$key_json" \
    type:distribution \
    platform:ios \
    team_id:"$team_id" \
    output_path:"$work" \
    generate_apple_certs:true >/dev/null

  local raw_p12
  raw_p12="$(ls -t "$work"/*.p12 | head -1)"
  openssl pkcs12 -in "$raw_p12" -nodes -passin pass: -out "$work/apple_dist.pem" 2>/dev/null
  openssl pkcs12 -export -in "$work/apple_dist.pem" -out "$work/apple_dist.p12" \
    -passout pass:"$cert_pw" -name "caskade_ios_distribution"
  rm -f "$raw_p12" "$work/apple_dist.pem"

  echo "==> Fetching iOS App Store provisioning profile ($IOS_PROFILE_NAME for $BUNDLE_ID)"
  fastlane run get_provisioning_profile \
    api_key_path:"$key_json" \
    app_identifier:"$BUNDLE_ID" \
    platform:ios \
    team_id:"$team_id" \
    provisioning_name:"$IOS_PROFILE_NAME" \
    force:true \
    filename:"caskade_ios.mobileprovision" \
    output_path:"$work" >/dev/null

  local profile_path="$work/caskade_ios.mobileprovision"
  security cms -D -i "$profile_path" 2>/dev/null \
    | python3 - "$BUNDLE_ID" "$team_id" "$require_assoc" <<'PY'
import plistlib, sys
bundle_id, team_id, require_assoc = sys.argv[1], sys.argv[2], sys.argv[3] == "true"
profile = plistlib.loads(sys.stdin.buffer.read())
entitlements = profile.get("Entitlements", {})
app_id = entitlements.get("application-identifier", "")
expected_suffix = f".{bundle_id}"
if not isinstance(app_id, str) or not app_id.endswith(expected_suffix):
    sys.stderr.write(
        f"error: profile application-identifier '{app_id}' does not match '{expected_suffix}'\n"
    )
    sys.exit(1)
teams = profile.get("TeamIdentifier", [])
if team_id not in teams:
    sys.stderr.write(f"error: profile TeamIdentifier {teams!r} does not contain '{team_id}'\n")
    sys.exit(1)
if require_assoc:
    domains = entitlements.get("com.apple.developer.associated-domains", [])
    if not isinstance(domains, list) or not domains:
        sys.stderr.write(
            f"error: profile for {bundle_id} does not authorize Associated Domains\n"
        )
        sys.exit(1)
print(f"    verified profile Name={profile.get('Name')!r} AppID={app_id!r}")
PY

  echo "==> Uploading iOS & App Store Connect secrets to $REPO"
  set_secret IOS_TEAM_ID                   "$team_id"
  set_secret IOS_CERTIFICATE_P12_B64       "$(b64_file "$work/apple_dist.p12")"
  set_secret IOS_CERTIFICATE_PASSWORD      "$cert_pw"
  set_secret IOS_PROVISIONING_PROFILE_B64  "$(b64_file "$profile_path")"
  set_secret IOS_PROVISIONING_PROFILE_NAME "$IOS_PROFILE_NAME"
  set_secret ASC_KEY_ID                    "$asc_key_id"
  set_secret ASC_ISSUER_ID                 "$ASC_ISSUER_ID"
  set_secret ASC_API_KEY_B64               "$(b64_file "$p8")"

  echo "==> Done. All iOS signing & ASC secrets set on $REPO."
}

bootstrap_android() {
  local keystore=""
  local generate="false"
  local alias="${ANDROID_KEY_ALIAS:-upload}"
  local play_sa=""

  while [[ $# -gt 0 ]]; do
    case "$1" in
      --generate)
        generate="true"
        shift
        ;;
      --alias)
        alias="${2:?--alias requires a value}"
        shift 2
        ;;
      --play-sa)
        play_sa="${2:?--play-sa requires a file path}"
        shift 2
        ;;
      -h|--help)
        usage
        ;;
      *)
        if [[ -z "$keystore" ]]; then
          keystore="$1"
          shift
        else
          echo "error: unexpected argument: $1" >&2
          usage
        fi
        ;;
    esac
  done

  [[ -n "$keystore" ]] || usage

  require_cmd keytool
  require_cmd gh
  require_cmd base64

  local store_pw="${ANDROID_KEYSTORE_PASSWORD:-}"
  local key_pw="${ANDROID_KEY_PASSWORD:-}"

  if [[ "$generate" == "true" ]]; then
    if [[ -e "$keystore" ]]; then
      echo "error: refusing to overwrite existing keystore: $keystore" >&2
      exit 1
    fi
    if [[ -z "$store_pw" ]]; then
      read -r -s -p "New Android keystore password: " store_pw
      echo
    fi
    if [[ -z "$key_pw" ]]; then
      key_pw="$store_pw"
    fi
    echo "==> Generating RSA-2048 Android upload keystore ($keystore, alias=$alias)"
    keytool -genkeypair -v \
      -storetype PKCS12 \
      -keystore "$keystore" \
      -alias "$alias" \
      -keyalg RSA \
      -keysize 2048 \
      -validity 10000 \
      -storepass "$store_pw" \
      -keypass "$key_pw" \
      -dname "CN=Caskade Companion Upload, OU=Release, O=Caskade, L=Unknown, ST=Unknown, C=GB"
    chmod 600 "$keystore"
    echo "==> IMPORTANT: Back up $keystore and its password in your password manager (never commit it)."
  else
    [[ -f "$keystore" ]] || { echo "error: keystore not found: $keystore (pass --generate to create one)" >&2; exit 1; }
    if [[ -z "$store_pw" ]]; then
      read -r -s -p "Android keystore password: " store_pw
      echo
    fi
    if [[ -z "$key_pw" ]]; then
      read -r -s -p "Android key password (leave blank to reuse keystore password): " key_pw
      echo
      [[ -n "$key_pw" ]] || key_pw="$store_pw"
    fi
  fi

  local fingerprint
  fingerprint="$(
    LC_ALL=C keytool -list -v -keystore "$keystore" -alias "$alias" -storepass "$store_pw" \
      | sed -n 's/^[[:space:]]*SHA256:[[:space:]]*//p' \
      | head -n1 \
      | tr '[:upper:]' '[:lower:]' \
      | tr -d ':[:space:]'
  )"
  if [[ ! "$fingerprint" =~ ^[0-9a-f]{64}$ ]]; then
    echo "error: failed to extract SHA-256 fingerprint for alias '$alias' from $keystore" >&2
    exit 1
  fi
  echo "==> Upload signing certificate SHA-256: $fingerprint"

  echo "==> Uploading Android signing secrets to $REPO"
  set_secret ANDROID_KEYSTORE_B64        "$(b64_file "$keystore")"
  set_secret ANDROID_KEYSTORE_PASSWORD   "$store_pw"
  set_secret ANDROID_KEY_ALIAS           "$alias"
  set_secret ANDROID_KEY_PASSWORD        "$key_pw"
  set_secret ANDROID_SIGNING_CERT_SHA256 "$fingerprint"

  if [[ -n "$play_sa" ]]; then
    [[ -f "$play_sa" ]] || { echo "error: Play service account JSON not found: $play_sa" >&2; exit 1; }
    echo "    - PLAY_SERVICE_ACCOUNT_JSON"
    gh secret set PLAY_SERVICE_ACCOUNT_JSON --repo "$REPO" < "$play_sa" >/dev/null
  fi

  echo "==> Done. All Android signing secrets set on $REPO."
}

cmd="${1:-}"
[[ -n "$cmd" ]] || usage
shift

case "$cmd" in
  ios)
    bootstrap_ios "$@"
    ;;
  android)
    bootstrap_android "$@"
    ;;
  *)
    usage
    ;;
esac
