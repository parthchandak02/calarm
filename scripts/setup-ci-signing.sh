#!/usr/bin/env bash
# One-time setup of the hands-off release on the release Mac (`ship.sh auto`).
#
#   ./scripts/setup-ci-signing.sh             keychain, certificates, LaunchAgent
#   ./scripts/setup-ci-signing.sh --no-agent  keychain and certificates only
#
# Signing never waits for a person: a dedicated keychain (password in ~/.config, never in this
# public repo) holds an Apple Development and an iOS Distribution identity, both created with
# the App Store Connect API key from fastlane/.env. Idempotent: existing pieces are kept.
# A LaunchAgent runs `ship.sh auto` once a day at 12:00 (the Mac's local time; a run missed while
# asleep happens on wake); its log is ~/Library/Logs/calarm-autoship.log. Run it now with
#   launchctl kickstart gui/$(id -u)/com.calarmapp.autoship
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
# shellcheck disable=SC1091
source scripts/lib/pipeline.sh
load_app_config
load_asc_env
asc_env_ready || { echo "ERROR: App Store Connect key missing (fastlane/.env)"; exit 1; }

mkdir -p "$CI_DIR"; chmod 700 "$CI_DIR"
[[ -f "$CI_DIR/keychain-password" ]] || { openssl rand -base64 24 > "$CI_DIR/keychain-password"; chmod 600 "$CI_DIR/keychain-password"; }
PW="$(cat "$CI_DIR/keychain-password")"
[[ -f "$CI_KEYCHAIN" ]] || security create-keychain -p "$PW" "$CI_KEYCHAIN"
security set-keychain-settings "$CI_KEYCHAIN"   # never auto-locks
unlock_ci_keychain

# <name> <certificate type>: key + CSR, certificate via the API, both into the keychain.
make_identity() {
  local name="$1" type="$2"
  [[ -f "$CI_DIR/$name-cert.json" ]] && return 0
  openssl genrsa -out "$CI_DIR/$name.key" 2048 2>/dev/null; chmod 600 "$CI_DIR/$name.key"
  openssl req -new -key "$CI_DIR/$name.key" -out "$CI_DIR/$name.csr" -subj "/CN=CALarm CI $name/C=US"
  asc certificates create --certificate-type "$type" --csr "$CI_DIR/$name.csr" --output json > "$CI_DIR/$name-cert.json"
  jq -r .data.attributes.certificateContent "$CI_DIR/$name-cert.json" | base64 -d > "$CI_DIR/$name.cer"
  security import "$CI_DIR/$name.key" -k "$CI_KEYCHAIN" -T /usr/bin/codesign -T /usr/bin/security >/dev/null
  security import "$CI_DIR/$name.cer" -k "$CI_KEYCHAIN" >/dev/null
}
make_identity dev DEVELOPMENT
make_identity dist IOS_DISTRIBUTION
curl -fsS -o "$CI_DIR/AppleWWDRCAG3.cer" https://www.apple.com/certificateauthority/AppleWWDRCAG3.cer
security import "$CI_DIR/AppleWWDRCAG3.cer" -k "$CI_KEYCHAIN" >/dev/null 2>&1 || true
security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$PW" "$CI_KEYCHAIN" >/dev/null
security find-identity -v -p codesigning "$CI_KEYCHAIN"

[[ "${1:-}" == --no-agent ]] && exit 0
label=com.calarmapp.autoship
plist="$HOME/Library/LaunchAgents/$label.plist"
cat > "$plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>$label</string>
  <key>ProgramArguments</key><array>
    <string>/bin/bash</string><string>-lc</string>
    <string>cd "$ROOT" &amp;&amp; ./scripts/ship.sh auto</string>
  </array>
  <key>EnvironmentVariables</key><dict>
    <key>PATH</key><string>$HOME/.local/bin:/opt/homebrew/bin:/opt/homebrew/opt/ruby/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin</string>
  </dict>
  <key>StartCalendarInterval</key><dict>
    <key>Hour</key><integer>12</integer><key>Minute</key><integer>0</integer>
  </dict>
  <key>RunAtLoad</key><false/>
  <key>StandardOutPath</key><string>$HOME/Library/Logs/calarm-autoship.log</string>
  <key>StandardErrorPath</key><string>$HOME/Library/Logs/calarm-autoship.log</string>
</dict></plist>
PLIST
launchctl bootout "gui/$(id -u)/$label" 2>/dev/null || true
launchctl bootstrap "gui/$(id -u)" "$plist"
echo "LaunchAgent $label loaded: ship.sh auto daily at 12:00 (now: launchctl kickstart gui/$(id -u)/$label; pause: touch $CI_DIR/hold)"
