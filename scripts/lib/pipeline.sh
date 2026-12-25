#!/usr/bin/env bash
# Shared helpers for iOS release pipeline scripts.
set -euo pipefail
# fastlane needs Ruby 3.2+; prefer Homebrew Ruby over the macOS system Ruby 2.6.
if [ -x /opt/homebrew/opt/ruby/bin/ruby ]; then export PATH="/opt/homebrew/opt/ruby/bin:$PATH"; fi
# Apple's Python, not Homebrew's: macOS asks once per binary before a background job may read
# the external SSD, and every Homebrew upgrade is a new binary. Its unanswered dialog hung
# auto-ship for hours on 2026-12-19. These scripts use only the standard library.
PYTHON="$( [ -x /usr/bin/python3 ] && echo /usr/bin/python3 || echo python3 )"
# Non-interactive SSH sets no locale, and fastlane's deliver then dies on UTF-8 metadata
# ("invalid byte sequence in US-ASCII").
[[ "${LC_ALL:-${LANG:-}}" == *UTF-8* ]] || export LANG=en_US.UTF-8 LC_ALL=en_US.UTF-8
# asc 7 sends usage telemetry unless told not to. Nothing here may leave this Mac except
# the App Store Connect calls themselves.
export DO_NOT_TRACK=1

find_repo_root() {
  local dir="$1"
  while [[ "$dir" != "/" ]]; do
    if [[ -f "$dir/ios-app.config.sh" || -f "$dir/ios-app.config.sh.example" ]]; then
      echo "$dir"
      return 0
    fi
    dir="$(dirname "$dir")"
  done
  return 1
}

pipeline_root() {
  local start="${1:-$(dirname "${BASH_SOURCE[1]}")}"
  find_repo_root "$(cd "$start" && pwd)"
}

load_app_config() {
  local root
  root="${ROOT:-$(pipeline_root "$(dirname "${BASH_SOURCE[1]}")")}"
  if [[ -z "$root" || ! -f "$root/ios-app.config.sh" ]]; then
    echo "Missing ios-app.config.sh — copy from ios-app.config.sh.example in repo root"
    exit 1
  fi
  ROOT="$root"
  # shellcheck disable=SC1090
  source "$ROOT/ios-app.config.sh"
}

load_asc_env() {
  local root="${ROOT:-$(pipeline_root "$(dirname "${BASH_SOURCE[1]}")")}"
  if [[ -f "$root/fastlane/.env" ]]; then
    # shellcheck disable=SC1091
    source "$root/fastlane/.env"
  fi
  export ASC_KEY_ID ASC_ISSUER_ID ASC_APP_APPLE_ID
  # asc 7 refuses to open a symlinked key file, so hand it the real path.
  if [[ -n "${ASC_KEY_PATH:-}" && -e "${ASC_KEY_PATH}" ]]; then
    ASC_PRIVATE_KEY_PATH="$(realpath "$ASC_KEY_PATH")"
    export ASC_PRIVATE_KEY_PATH
  fi
}

require_cmd() {
  local name="$1"
  if ! command -v "$name" >/dev/null 2>&1; then
    echo "Missing command: $name"
    return 1
  fi
}

asc_env_ready() {
  load_asc_env
  [[ -n "${ASC_KEY_ID:-}" && -n "${ASC_ISSUER_ID:-}" && -n "${ASC_KEY_PATH:-}" && -f "${ASC_KEY_PATH:-/dev/null}" ]]
}

# A dedicated keychain holds an Apple Development identity made via the API (see
# scripts/autoship/setup-ci-keychain.sh). Its password lives outside the repo, so signing
# never waits for a person to type the login password. Distribution signing is cloud
# managed through the API key at export.
CI_DIR="${CALARM_CI_DIR:-$HOME/.config/calarm-ios-ci}"
CI_KEYCHAIN="$HOME/Library/Keychains/calarm-ci.keychain-db"

ci_keychain_ready() {
  [[ -f "$CI_DIR/keychain-password" && -f "$CI_KEYCHAIN" ]]
}

unlock_ci_keychain() {
  security unlock-keychain -p "$(cat "$CI_DIR/keychain-password")" "$CI_KEYCHAIN"
  # Keep it on the search list so xcodebuild sees the identity.
  if ! security list-keychains -d user | grep -q calarm-ci.keychain-db; then
    # shellcheck disable=SC2046
    security list-keychains -d user -s "$CI_KEYCHAIN" $(security list-keychains -d user | tr -d '"')
  fi
}

# App Store profiles for the CI distribution identity, made fresh through the API on every
# ship so a capability change on an App ID is always picked up. Xcode 27's xcodebuild
# rejects the API key for automatic signing ("Authentication failed: ... bearer token"),
# so CI signs manually with these and uploads with asc.
CI_PROFILE_PREFIX="CALarm CI AppStore"
ci_signing_prepare() {
  load_asc_env
  local cert_id dir pair bundle name file uuid groups
  cert_id="$(jq -r .data.id "$CI_DIR/dist-cert.json")"
  for dir in "$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles" \
             "$HOME/Library/MobileDevice/Provisioning Profiles"; do mkdir -p "$dir"; done
  for pair in "$BUNDLE_ID:Calarm" "$WIDGET_BUNDLE_ID:CalarmWidgetExtension"; do
    bundle="${pair%%:*}"; name="$CI_PROFILE_PREFIX $bundle"
    local bundle_rid
    bundle_rid="$(asc bundle-ids list --output json | jq -r --arg b "$bundle" '.data[] | select(.attributes.identifier == $b) | .id')"
    asc profiles list --profile-type IOS_APP_STORE --output json --paginate 2>/dev/null \
      | jq -r --arg n "$name" '.data[] | select(.attributes.name == $n) | .id' \
      | while read -r old; do asc profiles delete --id "$old" --confirm >/dev/null; done
    file="$CI_DIR/profiles/${pair##*:}.mobileprovision"
    mkdir -p "$CI_DIR/profiles"
    asc profiles create --name "$name" --profile-type IOS_APP_STORE --bundle "$bundle_rid" \
      --certificate "$cert_id" --output json | jq -r .data.attributes.profileContent | base64 -d > "$file"
    uuid="$(security cms -D -i "$file" | plutil -extract UUID raw -o - -)"
    for dir in "$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles" \
               "$HOME/Library/MobileDevice/Provisioning Profiles"; do cp "$file" "$dir/$uuid.mobileprovision"; done
    groups="$(security cms -D -i "$file" | plutil -extract 'Entitlements.com\.apple\.security\.application-groups' json -o - - 2>/dev/null || echo '[]')"
    if [[ "$groups" != *group.com.calarmapp.calarm* ]]; then
      echo "ERROR: the $bundle App ID has no App Group group.com.calarmapp.calarm assigned."
      echo "       Assign it at developer.apple.com > Identifiers (the API cannot)."
      return 1
    fi
    echo "    profile '$name' ($uuid) installed"
  done
}

# Lets xcodebuild fetch signing assets with the API key, so signing needs no Apple ID
# signed in to Xcode (a reinstalled Xcode has none).
set_xcode_auth() {
  xcode_auth=()
  if asc_env_ready; then
    xcode_auth=(-authenticationKeyPath "$(realpath "$ASC_KEY_PATH")" -authenticationKeyID "$ASC_KEY_ID"
      -authenticationKeyIssuerID "$ASC_ISSUER_ID")
  fi
}

asc_export_env() {
  load_asc_env
  export ASC_KEY_ID ASC_ISSUER_ID ASC_KEY_PATH ASC_APP_APPLE_ID FASTLANE_TEAM_ID
}

# A Homebrew Ruby upgrade leaves the bundle's gems behind and fastlane then fails to load.
ensure_gems() {
  bundle check >/dev/null 2>&1 || bundle install --quiet
}

# Compiles the app and its tests for the Simulator without booting one, for Macs that
# cannot spare a Simulator run (SKIP_SIM_TESTS=1).
compile_unit_tests() {
  xcodebuild build-for-testing -project "$XCODE_PROJECT" -scheme "$XCODE_SCHEME" \
    -destination "generic/platform=iOS Simulator" CODE_SIGNING_ALLOWED=NO -quiet
}

marketing_version() {
  grep -m1 'MARKETING_VERSION = ' "$(pbxproj)" | sed -E 's/.*= ([^;]+);.*/\1/'
}

set_marketing_version() {
  sed -i '' -E "s/MARKETING_VERSION = [^;]+;/MARKETING_VERSION = $1;/" "$(pbxproj)"
}

# The last build ship.sh verified on TestFlight, as recorded in STATUS.md.
latest_shipped_build() {
  grep -m1 '\*\*Latest build\*\*' STATUS.md | grep -oE '[0-9]{8}\.[0-9]{3,4}' | head -n1
}

asc_version_json() {
  asc versions list --app "$ASC_APP_APPLE_ID" --version "$1" --platform IOS --output json 2>/dev/null
}

asc_version_id() {
  asc_version_json "$1" | jq -r '.data[0].id // empty'
}

asc_version_state() {
  asc_version_json "$1" | jq -r '.data[0].attributes.appVersionState // .data[0].attributes.appStoreState // empty'
}

# The version Apple is reviewing now, whatever main says; empty when none is.
asc_version_in_review() {
  asc versions list --app "$ASC_APP_APPLE_ID" --platform IOS --output json 2>/dev/null \
    | jq -r '[.data[].attributes | select((.appVersionState // .appStoreState) | IN("WAITING_FOR_REVIEW", "IN_REVIEW")) | .versionString][0] // empty'
}

log_step() {
  echo ""
  echo "==> $*"
  echo "----"
}

run_calarm_unit_tests() {
  local destination="${1:-platform=iOS Simulator,name=iPhone 17}"
  if ! xcodebuild -showdestinations -project "$XCODE_PROJECT" -scheme "$XCODE_SCHEME" 2>/dev/null \
    | grep -q 'name:iPhone 17[^a-zA-Z]'; then
    warn "iPhone 17 simulator not found; using generic iOS Simulator"
    destination="generic/platform=iOS Simulator"
  fi
  # Decide on the formatter up front. The old `| xcbeautify || xcodebuild test` fallback
  # re-ran the whole suite whenever xcbeautify was missing -- or whenever a test failed.
  local cmd=(xcodebuild test -project "$XCODE_PROJECT" -scheme "$XCODE_SCHEME" \
    -destination "$destination" -only-testing:CalarmTests)
  if command -v xcbeautify >/dev/null 2>&1; then
    "${cmd[@]}" | xcbeautify
  else
    "${cmd[@]}"
  fi
}

warn() {
  echo "!! $*"
}

ok() {
  echo "ok $*"
}

fail() {
  echo "FAIL $*"
  return 1
}

ensure_path_local_bin() {
  export PATH="$HOME/.local/bin:$PATH"
}

# ---------------------------------------------------------------------------------------
# Release steps. `scripts/ship.sh` is the only caller; each step is one function so a ship
# that fails late can resume from that step (`ship.sh finish <build>`).
# ---------------------------------------------------------------------------------------

pbxproj() { echo "$XCODE_PROJECT/project.pbxproj"; }

stamped_build() {
  sed -n 's/.*CURRENT_PROJECT_VERSION = \([^;]*\);.*/\1/p' "$(pbxproj)" | head -n1
}

# CFBundleVersion must be one to three dot-separated integers, increasing for every upload.
# YYYYMMDD.HHmm is unique per minute, sorts, and reads as a date in Settings.
stamp_build_number() {
  local stamp
  stamp="$(date +%Y%m%d.%H%M)"
  sed -i.bak "s/CURRENT_PROJECT_VERSION = [^;]*;/CURRENT_PROJECT_VERSION = ${stamp};/g" "$(pbxproj)"
  rm -f "$(pbxproj).bak"
  echo "Stamped CURRENT_PROJECT_VERSION=${stamp}"
}

# Archives Release and exports with ExportOptions.plist, whose destination=upload sends the
# build straight to App Store Connect and writes no IPA. The API key is passed to xcodebuild
# so signing works headless; fastlane's gym never had it, which is why its lane was removed.
ci_archive_and_upload() {
  local archive="build/$ARCHIVE_NAME"
  rm -rf "$archive" build/export
  ci_signing_prepare
  xcodebuild -project "$XCODE_PROJECT" -scheme "$XCODE_SCHEME" -configuration Release \
    -destination 'generic/platform=iOS' -archivePath "$archive" \
    CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY="iPhone Distribution" DEVELOPMENT_TEAM="$TEAM_ID" \
    OTHER_CODE_SIGN_FLAGS="--keychain $CI_KEYCHAIN" \
    'PROVISIONING_PROFILE_SPECIFIER=$(CI_PROFILE_$(TARGET_NAME))' \
    CI_PROFILE_Calarm="$CI_PROFILE_PREFIX $BUNDLE_ID" \
    CI_PROFILE_CalarmWidgetExtension="$CI_PROFILE_PREFIX $WIDGET_BUNDLE_ID" archive
  local opts=build/ExportOptions.ci.plist
  cat > "$opts" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>method</key><string>app-store-connect</string>
  <key>teamID</key><string>$TEAM_ID</string>
  <key>destination</key><string>export</string>
  <key>uploadSymbols</key><true/>
  <key>signingStyle</key><string>manual</string>
  <key>signingCertificate</key><string>iPhone Distribution</string>
  <key>provisioningProfiles</key><dict>
    <key>$BUNDLE_ID</key><string>$CI_PROFILE_PREFIX $BUNDLE_ID</string>
    <key>$WIDGET_BUNDLE_ID</key><string>$CI_PROFILE_PREFIX $WIDGET_BUNDLE_ID</string>
  </dict>
</dict></plist>
PLIST
  PATH="/usr/bin:$PATH" xcodebuild -exportArchive -archivePath "$archive" -exportPath build/export \
    -exportOptionsPlist "$opts"
  asc builds upload --app "$ASC_APP_APPLE_ID" --ipa "build/export/$IPA_NAME" --output table
}

archive_and_upload() {
  if ci_keychain_ready; then ci_archive_and_upload; return; fi
  set_xcode_auth
  local archive="build/$ARCHIVE_NAME"
  local sign_flags=()
  ci_keychain_ready && sign_flags=(OTHER_CODE_SIGN_FLAGS="--keychain $CI_KEYCHAIN")
  rm -rf "$archive" build/export
  xcodebuild -project "$XCODE_PROJECT" -scheme "$XCODE_SCHEME" -configuration Release \
    -destination 'generic/platform=iOS' -archivePath "$archive" -allowProvisioningUpdates \
    ${xcode_auth[@]+"${xcode_auth[@]}"} ${sign_flags[@]+"${sign_flags[@]}"} archive
  # Export runs /usr/bin/rsync, which spawns its server side from PATH; Homebrew's rsync 3.x
  # rejects Apple's --extended-attributes and the export fails with "Copy failed".
  PATH="/usr/bin:$PATH" xcodebuild -exportArchive -archivePath "$archive" -exportPath build/export \
    -exportOptionsPlist ExportOptions.plist -allowProvisioningUpdates ${xcode_auth[@]+"${xcode_auth[@]}"}
}

# App Store Connect ID of a build Apple has finished processing (VALID); empty if not yet.
# ASC strips leading zeros per dotted part (20260926.0204 is listed as 20260926.204), so the
# parts are compared as numbers: a string match never finds a build stamped before 10:00.
asc_build_id() {
  asc builds list --app "$ASC_APP_APPLE_ID" --processing-state VALID --sort -uploadedDate \
    --limit 20 --output json 2>/dev/null \
    | jq -r --arg v "$1" '
        ($v | split(".") | map(tonumber)) as $want
        | [.data[] | select((.attributes.version | split(".") | map(tonumber)) == $want)][0].id
        // empty' 2>/dev/null || true
}

# Waits for Apple to process <build>, then adds exactly that build to the Internal Testing
# group. Never `--latest`: until processing ends, "latest" is the previous build. Processing
# has taken hours, so give up after 30 minutes and say how to resume.
assign_testers() {
  local build="$1" id=""
  echo "    waiting for Apple to process $build (up to 30 min)"
  for _ in $(seq 1 120); do
    id="$(asc_build_id "$build")"
    [[ -n "$id" ]] && break
    sleep 15
  done
  if [[ -z "$id" ]]; then
    echo "ERROR: build $build is not processed yet. Nothing was assigned."
    echo "       Check: asc builds uploads list --app $ASC_APP_APPLE_ID"
    echo "       Resume when it is: ./scripts/ship.sh finish $build"
    return 1
  fi
  echo "    $build is $id; adding it to the Internal Testing group"
  # Right after processing the build can be VALID in the list yet unknown to add-groups
  # ("no resource of type 'builds'"), so retry for up to 15 minutes (it took about 10 on 2026-12-14).
  for _ in $(seq 1 30); do
    asc builds add-groups --build-id "$id" --group "$ASC_INTERNAL_TESTING_GROUP_ID" --output table && return 0
    sleep 30
  done
  return 1
}

# The pipeline has printed success for a build that reached nobody, so a ship is not done
# until App Store Connect reports this exact build as IN_BETA_TESTING.
verify_in_beta() {
  local build="$1" id state=""
  for _ in $(seq 1 20); do
    id="$(asc_build_id "$build")"
    if [[ -n "$id" ]]; then
      state="$(asc builds build-beta-detail view --build-id "$id" --output json 2>/dev/null \
        | jq -r '.. | .internalBuildState? // empty' | head -n1)"
      echo "    build $build ($id): ${state:-unknown}"
      [[ "$state" == IN_BETA_TESTING ]] && return 0
    fi
    sleep 15
  done
  echo "ERROR: build $build is '${state:-missing}', not IN_BETA_TESTING. Not recording it."
  return 1
}

# STATUS.md "Latest build" and "Last updated"; the top "## Unreleased" CHANGELOG heading
# becomes "## Build <n>" (or an empty entry is added if nothing was pending).
# STATUS.md "App Store" row: what was last sent to App Review and its state.
record_release() {
  "$PYTHON" - "$1" "$2" "$3" <<'PY'
import re, sys, datetime
version, build, state = sys.argv[1:4]
today = datetime.date.today().isoformat()
row = f"| **App Store** | {version} (build `{build}`) `{state}`, submitted {today} by `ship.sh release` |"
status = open("STATUS.md").read()
status = re.sub(r"\*\*Last updated: [0-9-]+\*\*", f"**Last updated: {today}**", status, count=1)
if re.search(r"^\| \*\*App Store\*\* \|", status, flags=re.M):
    status = re.sub(r"^\| \*\*App Store\*\* \|.*$", row, status, count=1, flags=re.M)
else:
    status = re.sub(r"^(\| \*\*Latest build\*\* \|.*)$", r"\1\n" + row, status, count=1, flags=re.M)
open("STATUS.md", "w").write(status)
PY
  git add STATUS.md
  git commit -q -m "Record App Store submission of $1 (build $2)"
  # The submission takes minutes. Rejected here, the commit left this clone diverged from main
  # and every later run failed on its fast-forward pull.
  git pull -q --rebase origin main
  git push -q origin main
}

record_build() {
  "$PYTHON" - "$1" <<'PY'
import re, sys, datetime
build = sys.argv[1]
today = datetime.date.today().isoformat()

status = open("STATUS.md").read()
status = re.sub(r"\*\*Last updated: [0-9-]+\*\*", f"**Last updated: {today}**", status, count=1)
status = re.sub(r"^\| \*\*Latest build\*\* \|.*$",
                f"| **Latest build** | `{build}` — `VALID`, `IN_BETA_TESTING` (verified by `ship.sh`) |",
                status, count=1, flags=re.M)
open("STATUS.md", "w").write(status)

changelog = open("CHANGELOG.md").read()
changelog, n = re.subn(r"^## Unreleased — ([0-9-]+)[^\n]*$", f"## Build {build} — \\1",
                       changelog, count=1, flags=re.M)
if n == 0:
    changelog = changelog.replace("\n---\n", f"\n---\n\n## Build {build} — {today}\n\nNo user-facing changes recorded.\n", 1)
open("CHANGELOG.md", "w").write(changelog)
print(f"    STATUS.md and CHANGELOG.md now name build {build}")
PY
}

# Commits the stamp and the build record. The build takes minutes; if main moved meanwhile,
# replay the commit on top rather than leave this checkout diverged.
publish_build_record() {
  git commit -qm "Ship build $1 to TestFlight" "$(pbxproj)" STATUS.md CHANGELOG.md
  git pull -q --rebase origin main
  git push -q origin main
}

# Tools, credentials, signing and App Store Connect access. Exits non-zero on a blocker.
run_doctor() {
  load_asc_env
  ensure_path_local_bin
  local red='\033[0;31m' green='\033[0;32m' yellow='\033[1;33m' nc='\033[0m'
  local fails=0 warns=0
  check() {
    if eval "$2" >/dev/null 2>&1; then echo -e "${green}✓${nc} $1"
    else echo -e "${red}✗${nc} $1"; fails=$((fails + 1)); fi
  }
  note() { echo -e "${yellow}!${nc} $1"; warns=$((warns + 1)); }

  echo "iOS release pipeline — doctor"
  echo "App: ${APP_DISPLAY_NAME} (${BUNDLE_ID})"
  echo "=============================="
  check "ios-app.config.sh" "test -f ios-app.config.sh"
  # Each check below is a failure that has actually stopped a ship; the fix is printed with it.
  if [[ "$(pwd -P)" == *\\* ]]; then
    echo -e "${red}✗${nc} Repo path $(pwd -P) contains a backslash; Xcode drops it and finds no sources."
    echo '    Fix: rename the volume back, e.g. diskutil rename <mount point> ExternalSSD'
    fails=$((fails + 1))
  else
    echo -e "${green}✓${nc} Repo path $(pwd -P)"
  fi
  if xcodebuild -version >/dev/null 2>&1; then
    echo -e "${green}✓${nc} Xcode: $(xcodebuild -version | head -n1) at $(xcode-select -p)"
  else
    echo -e "${red}✗${nc} Xcode missing or not selected ($(xcode-select -p 2>/dev/null))"
    echo "    Fix: xcodes install <version> --select  (Simulator runtimes are not needed to ship)"
    fails=$((fails + 1))
  fi
  check "Bundler" "bundle --version"
  ensure_gems >/dev/null 2>&1 || true
  check "fastlane (bundle)" "bundle exec fastlane --version"
  check "asc CLI" "command -v asc"
  check "jq" "command -v jq"
  check "ExportOptions.plist" "test -f ExportOptions.plist"
  check "Privacy manifest" "test -f Calarm/PrivacyInfo.xcprivacy"
  check "ITSAppUsesNonExemptEncryption in Info.plist" "grep -q ITSAppUsesNonExemptEncryption Calarm/Info.plist"
  check "fastlane/.env exists" "test -f fastlane/.env"
  if [[ -f Calarm/GoogleService-Info.plist && -f Config/Google.local.xcconfig ]]; then
    echo -e "${green}✓${nc} Google sign-in configured"
  else
    note "Google sign-in not configured — this build ships with it off. Run ./scripts/setup-google-oauth.sh <client plist>"
  fi

  if [[ -f fastlane/.env ]]; then
    check "ASC_KEY_ID" "test -n \"${ASC_KEY_ID:-}\""
    check "ASC_ISSUER_ID" "test -n \"${ASC_ISSUER_ID:-}\""
    check "ASC_KEY_PATH file" "test -f \"${ASC_KEY_PATH:-/missing}\""
    check "ASC_APP_APPLE_ID" "test -n \"${ASC_APP_APPLE_ID:-}\""
    check "ASC_INTERNAL_TESTING_GROUP_ID" "test -n \"${ASC_INTERNAL_TESTING_GROUP_ID:-}\""
  else
    note "Copy fastlane/.env.example → fastlane/.env"
  fi

  if asc_env_ready && command -v asc >/dev/null; then
    asc_export_env
    if asc auth doctor >/dev/null 2>&1 || asc apps list --limit 1 >/dev/null 2>&1; then
      echo -e "${green}✓${nc} asc API authentication"
    else
      note "asc not authenticated — run ./scripts/setup-asc-cli.sh"
    fi
  fi

  local url
  for url in privacy_url support_url; do
    if grep -q example.com "fastlane/metadata/en-US/$url.txt" 2>/dev/null; then
      note "$url.txt still uses example.com"
    fi
  done

  echo ""
  echo "Signing / build probe (Release)..."
  set_xcode_auth
  if xcodebuild -project "$XCODE_PROJECT" -scheme "$XCODE_SCHEME" -configuration Release \
    -destination 'generic/platform=iOS' -allowProvisioningUpdates \
    ${xcode_auth[@]+"${xcode_auth[@]}"} build 2>&1 \
    | tee /tmp/ios-doctor-build.log | tail -3 | grep -q "BUILD SUCCEEDED"; then
    echo -e "${green}✓${nc} Release build succeeds"
  elif grep -q "Siri capability" /tmp/ios-doctor-build.log 2>/dev/null; then
    echo -e "${red}✗${nc} Release build — Siri capability missing on App ID. Fix: ./scripts/bootstrap-portal.sh"
    fails=$((fails + 1))
  else
    echo -e "${red}✗${nc} Release build failed — see /tmp/ios-doctor-build.log"
    fails=$((fails + 1))
  fi

  if ./scripts/check-site.sh >/tmp/ios-doctor-site.log 2>&1; then
    echo -e "${green}✓${nc} Website matches the app"
  else
    note "Website out of step with the app (ship.sh release will refuse): ./scripts/check-site.sh"
  fi

  local shots
  shots=$(find fastlane/screenshots/en-US -name '*.png' 2>/dev/null | wc -l | tr -d ' ')
  if [[ "$shots" -ge 1 ]]; then
    echo -e "${green}✓${nc} $shots screenshot(s) in fastlane/screenshots/en-US/"
  else
    note "No screenshots — ./scripts/ship.sh screenshots (needed for App Store, not TestFlight)"
  fi

  echo ""
  if [[ $fails -eq 0 ]]; then
    echo -e "${green}Doctor: ready to ship${nc} (warnings: $warns)"
  else
    echo -e "${red}Doctor: $fails blocker(s), $warns warning(s)${nc}"
    return 1
  fi
}

# ---- Google Play ---------------------------------------------------------------------------
# Key: a Play service account with release rights on CALarm only, outside the repo.
PLAY_KEY="${PLAY_KEY:-$HOME/.config/calarm-android/play-service-account.json}"
PLAY_PACKAGE=com.calarmapp.calarm

android_version_code() {
  grep -m1 -E '^\s*versionCode = ' android/app/build.gradle.kts | grep -oE '[0-9]+'
}

# Builds, tests and uploads the release bundle to production when android/'s versionCode is
# newer than anything on Play. Google reviews it; with managed publishing off it goes live
# on approval. Uses the upload key in ~/.config/calarm-android (android/keystore.properties).
play_release() {
  local code live
  [[ -f "$PLAY_KEY" ]] || { echo "ERROR: no Play key at $PLAY_KEY"; return 1; }
  code="$(android_version_code)"
  live="$("$PYTHON" "$ROOT/scripts/lib/play_upload.py" --max-code "$PLAY_KEY" "$PLAY_PACKAGE")"
  if (( code <= live )); then
    echo "    Android versionCode $code is already on Play (highest $live); nothing to upload"
    return 0
  fi
  [[ -e android/keystore.properties ]] || ln -s "$HOME/.config/calarm-android/keystore.properties" android/keystore.properties
  (
    cd android
    export JAVA_HOME="${JAVA_HOME:-/opt/homebrew/opt/openjdk@21}"
    export GRADLE_USER_HOME="${GRADLE_USER_HOME:-/Volumes/ExternalSSD/gradle-home}"
    trap './gradlew --stop -q >/dev/null 2>&1 || true' EXIT
    ./gradlew -q testDebugUnitTest bundleRelease
  )
  "$PYTHON" "$ROOT/scripts/lib/play_upload.py" "$PLAY_KEY" "$PLAY_PACKAGE" \
    android/app/build/outputs/bundle/release/app-release.aab production \
    android/play/release-notes/en-US.txt
}
