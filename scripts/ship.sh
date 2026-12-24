#!/usr/bin/env bash
# The iOS release pipeline: one entry point, steps in scripts/lib/pipeline.sh, per-app
# settings in ios-app.config.sh, credentials in fastlane/.env.
#
#   ./scripts/ship.sh beta            Ship to TestFlight. Run on the Mac that holds the
#                                     distribution identity and API key.
#                                     SKIP_SIM_TESTS=1 skips the Simulator test run.
#   ./scripts/ship.sh finish <build>  Resume after the upload: wait for Apple, add testers,
#                                     verify, record, push. Use when `beta` failed late.
#   ./scripts/ship.sh doctor          Tools, credentials, signing, App Store Connect.
#   ./scripts/ship.sh stamp           Stamp a fresh CFBundleVersion (deploy.sh uses this).
#   ./scripts/ship.sh metadata        Upload App Store metadata and screenshots, no binary.
#   ./scripts/ship.sh screenshots     Generate App Store screenshots (dev Mac: boots a Simulator).
#   ./scripts/ship.sh version <x.y.z> Start the next App Store version: set MARKETING_VERSION,
#                                     create it in App Store Connect, commit, push.
#   ./scripts/ship.sh release [build] Send the current version to App Review with [build]
#                                     (default: STATUS.md's latest TestFlight build): upload
#                                     metadata, attach, validate, confirm, submit, record.
#                                     RELEASE_SCREENSHOTS=1 also replaces the screenshots;
#                                     RELEASE_TYPE=MANUAL holds it after approval;
#                                     CONFIRM=1 skips the typed confirmation.
#   ./scripts/ship.sh status          App Store versions, recent builds, review state.
#   ./scripts/ship.sh auto            Hands-off release (launchd runs it daily at 12:00): when
#                                     main has new app code, test, ship a TestFlight build and
#                                     submit it for App Review, starting the next patch version
#                                     when the current one is live. Owner-approved 2026-12-14.
#                                     touch ~/.config/calarm-ios-ci/hold to pause it.
#   ./scripts/ship.sh play            Build, test and upload Android to Play production when
#                                     android/'s versionCode is newer than Play's (auto does this).
#   ./scripts/ship.sh site            Check the website and App Store text against the app
#                                     (scripts/check-site.sh). `release` refuses if it fails.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$ROOT"
# shellcheck disable=SC1091
source "$SCRIPT_DIR/lib/pipeline.sh"
load_app_config

started=$(date +%s)
step() { printf '\n==> [%s +%ss] %s\n' "$(date +%H:%M:%S)" "$(( $(date +%s) - started ))" "$*"; }

start_log() {
  mkdir -p build/logs
  local log
  log="build/logs/ship-$(date +%Y%m%d-%H%M%S).log"
  exec > >(tee -a "$log") 2>&1
  echo "$1 — log: $ROOT/$log"
}

# A ship always runs the pipeline that is on main. The only uncommitted change a ship leaves
# behind is the build stamp from a failed run; anything else is someone's work, so stop.
update_checkout() {
  local other
  other="$(git status --porcelain | grep -v " $(pbxproj)\$" || true)"
  if [[ -n "$other" ]]; then
    echo "ERROR: uncommitted changes besides the build stamp. Commit or stash them first:"
    echo "$other"
    exit 1
  fi
  git checkout -q -- "$(pbxproj)"
  git pull -q --ff-only origin main
}

# codesign over SSH needs the keychain unlocked inside that SSH session, so over SSH always
# unlock. Elsewhere (at the Mac, or an hc terminal with SSH_CONNECTION cleared) only if locked.
unlock_keychain() {
  if ci_keychain_ready; then
    step "Unlock the CI signing keychain"
    unlock_ci_keychain
    return
  fi
  local keychain=~/Library/Keychains/login.keychain-db
  if [[ -n "${SSH_CONNECTION:-}" ]] || ! security show-keychain-info "$keychain" >/dev/null 2>&1; then
    step "Unlock the login keychain (type this Mac's login password)"
    security unlock-keychain "$keychain"
  else
    step "Login keychain already unlocked"
  fi
}

finish() {
  local build="$1"
  load_asc_env
  export ASC_TIMEOUT="${ASC_TIMEOUT:-90s}"
  step "Add build $build to Internal Testing"
  assign_testers "$build"
  step "Verify build $build in App Store Connect"
  verify_in_beta "$build"
  step "Record build $build in STATUS.md and CHANGELOG.md, push"
  record_build "$build"
  publish_build_record "$build"
  step "Done: build $build is IN_BETA_TESTING and recorded on main ($(git log -1 --format=%h))"
}

# ---- Hands-off release -------------------------------------------------------------------
# Commits the pipeline itself pushes; they never trigger a ship.
PIPELINE_COMMITS=(--grep='^Ship build ' --grep='^Record App Store submission' --grep='^Start version '
  --grep='^Update release notes')
AUTO_STATE="$CI_DIR/autoship-last-commit"
PLAY_FAILED="$CI_DIR/autoship-play-failed"

auto_report_failure() {
  local log="$1" title="Auto-ship failed"
  osascript -e "display notification \"See GitHub issue\" with title \"CALarm $title\"" 2>/dev/null || true
  local body
  body="$(printf 'The hands-off release on the Mac mini stopped at %s.\n\nLast lines of %s:\n\n```\n%s\n```\n' \
    "$(date '+%Y-%m-%d %H:%M %Z')" "$log" "$(tail -n 40 "$log" | sed -E 's/[A-Za-z0-9+\/]{40,}/[redacted]/g')")"
  # -R keeps gh from reading .git: a Homebrew gh in a background job waits on a macOS
  # "removable volume" prompt before touching the external SSD.
  local repo open
  repo="$(/usr/bin/git remote get-url origin | sed -E 's#(git@github.com:|https://github.com/)##; s#\.git$##')"
  open="$(gh issue list -R "$repo" --state open --search "$title in:title" --json number -q '.[0].number' 2>/dev/null || true)"
  if [[ -n "$open" ]]; then gh issue comment "$open" -R "$repo" --body "$body" >/dev/null
  else gh issue create -R "$repo" --title "$title" --body "$body" --assignee @me >/dev/null; fi
}

AUTO_LOCK="$ROOT/build/autoship.lock"
run_auto() {
  local lock="$AUTO_LOCK"
  mkdir -p "$ROOT/build/logs"
  if ! mkdir "$lock" 2>/dev/null; then
    # A run that died hard leaves the lock; anything older than 3 hours is stale.
    if [[ -n "$(find "$lock" -maxdepth 0 -mmin +180)" ]]; then rm -rf "$lock"; mkdir "$lock"
    else exit 0; fi
  fi
  trap 'rm -rf "$AUTO_LOCK"' EXIT
  [[ -f "$CI_DIR/hold" ]] && { echo "auto: held ($CI_DIR/hold)"; exit 0; }
  git fetch -q origin main
  local target last
  target="$(git log -1 --format=%H --invert-grep "${PIPELINE_COMMITS[@]}" origin/main)"
  last="$(cat "$AUTO_STATE" 2>/dev/null || true)"
  [[ "$target" == "$last" && ! -f "$PLAY_FAILED" ]] && exit 0
  local log
  # Android ships whenever android/'s versionCode is newer than Play's.
  if [[ -f "$PLAY_KEY" ]]; then
    log="$ROOT/build/logs/play-$(date +%Y%m%d-%H%M%S).log"
    # Reported, but the iPhone release still runs: a Google outage must not hold it back. The
    # marker makes the next run try Play again.
    if ! "$SCRIPT_DIR/ship.sh" _play "$target" >"$log" 2>&1; then
      auto_report_failure "$log"
      touch "$PLAY_FAILED"
    else rm -f "$PLAY_FAILED"; fi
  fi
  [[ "$target" == "$last" ]] && exit 0
  # Only app code ships to the App Store. Docs, the website, Android and CI changes do not.
  # The list is captured first: piped into `grep -q`, a long one died of SIGPIPE, which
  # pipefail read as "no app code", and a large merge was marked shipped without shipping.
  local changed
  changed="$(git log --format= --name-only --invert-grep "${PIPELINE_COMMITS[@]}" "${last:+$last..}$target")"
  if [[ -n "$last" ]] && ! grep -qvE '^$|^(docs/|android/|scripts/|fastlane/|\.github/|\.claude/|[^/]+\.md$)' <<<"$changed"; then
    echo "$target" > "$AUTO_STATE"; exit 0
  fi

  log="$ROOT/build/logs/auto-$(date +%Y%m%d-%H%M%S).log"
  # A separate process, so `set -e` stops it at the first failure (inside `if`, bash ignores
  # -e: the first run carried on past a failed archive and tried to submit the old build).
  if ! "$SCRIPT_DIR/ship.sh" _auto_ship "$target" >"$log" 2>&1; then
    auto_report_failure "$log"
    exit 1
  fi
}

auto_ship() {
  local target="$1" version state next reviewing
  step "Auto-ship $(git log -1 --format='%h %s' "$target")"
  update_checkout
  load_asc_env
  version="$(marketing_version)"
  state="$(asc_version_state "$version")"
  echo "    App Store version $version is ${state:-not created}"
  # Apple takes no new version while another is in review.
  reviewing="$(asc_version_in_review)"
  if [[ -n "$reviewing" && "$reviewing" != "$version" ]]; then
    echo "    $reviewing is in review; retrying on a later run"
    return 0
  fi
  case "$state" in
    WAITING_FOR_REVIEW|IN_REVIEW|PENDING_CONTRACT)
      # The binary in review cannot be swapped without pulling the submission. Ship once
      # Apple has decided; this commit stays pending until then.
      echo "    $version is in review; retrying on a later run"
      return 0 ;;
    READY_FOR_SALE|PENDING_DEVELOPER_RELEASE|PENDING_APPLE_RELEASE|PROCESSING_FOR_APP_STORE|READY_FOR_DISTRIBUTION|ACCEPTED|REPLACED_WITH_NEW_VERSION)
      next="$(echo "$version" | awk -F. '{ printf "%d.%d.%d", $1, $2, ($3 == "" ? 0 : $3) + 1 }')"
      step "$version is $state; start $next"
      "$SCRIPT_DIR/ship.sh" version "$next"
      version="$next" ;;
    "")
      step "Create $version in App Store Connect"
      asc versions create --app "$ASC_APP_APPLE_ID" --version "$version" --platform IOS \
        --release-type AFTER_APPROVAL --if-exists skip --output table ;;
  esac
  step "Logic tests (macOS, no Simulator)"
  ./scripts/test-logic.sh
  SKIP_SIM_TESTS=1 "$SCRIPT_DIR/ship.sh" beta
  if [[ -x scripts/whats-new.sh ]]; then
    step "Release notes from whats-new.json"
    ./scripts/whats-new.sh
    if [[ -n "$(git status --porcelain fastlane/metadata android/play)" ]]; then
      git add fastlane/metadata android/play
      git commit -qm "Update release notes for $version"
      git pull -q --rebase origin main && git push -q origin main
    fi
  fi
  CONFIRM=1 "$SCRIPT_DIR/ship.sh" release
  echo "$target" > "$AUTO_STATE"
  step "Auto-ship done: $version submitted for App Review"
}

case "${1:-}" in
  beta)
    if [[ "${2:-}" != --updated ]]; then
      update_checkout
      exec "$SCRIPT_DIR/ship.sh" beta --updated
    fi
    start_log "Shipping $(git log -1 --format='%h %s')"
    unlock_keychain
    step "Doctor"
    ensure_gems
    run_doctor
    if [[ "${SKIP_SIM_TESTS:-}" == 1 ]]; then
      # The owner's call when the Mac is short on disk or RAM: a Simulator run can exhaust
      # both. The tests still have to compile; only the run is skipped.
      step "Unit tests: compile only (SKIP_SIM_TESTS=1)"
      compile_unit_tests
    else
      step "Unit tests"
      run_calarm_unit_tests
    fi
    step "Stamp, archive, upload"
    stamp_build_number
    archive_and_upload
    finish "$(stamped_build)"
    ;;
  finish)
    build="${2:?usage: ship.sh finish <build number>}"
    start_log "Finishing build $build"
    finish "$build"
    ;;
  auto)
    run_auto
    ;;
  _play)
    update_checkout
    step "Google Play"
    play_release
    ;;
  play)
    update_checkout
    start_log "Google Play $(git log -1 --format='%h %s')"
    play_release
    ;;
  _auto_ship)
    auto_ship "${2:?target commit}"
    ;;
  doctor) run_doctor ;;
  site) ./scripts/check-site.sh "${@:2}" ;;
  stamp) stamp_build_number ;;
  metadata)
    asc_env_ready || { echo "Configure credentials first: ./scripts/configure-credentials.sh <ISSUER_ID>"; exit 1; }
    bundle exec fastlane ios upload_metadata screenshots:true
    ;;
  screenshots) ./scripts/generate-app-store-screenshots.sh ;;
  version)
    version="${2:?usage: ship.sh version <x.y.z>}"
    [[ "$version" =~ ^[0-9]+(\.[0-9]+){1,2}$ ]] || { echo "ERROR: '$version' is not x.y or x.y.z"; exit 1; }
    update_checkout
    load_asc_env
    step "Create version $version in App Store Connect (copying $(marketing_version)'s metadata)"
    asc versions create --app "$ASC_APP_APPLE_ID" --version "$version" --platform IOS \
      --release-type "${RELEASE_TYPE:-AFTER_APPROVAL}" --copy-metadata-from "$(marketing_version)" \
      --if-exists skip --output table
    step "Set MARKETING_VERSION = $version, commit, push"
    set_marketing_version "$version"
    git add "$(pbxproj)"
    git commit -q -m "Start version $version"
    git pull -q --rebase origin main
    git push -q origin main
    echo "Next: add a ## Unreleased CHANGELOG entry, ship.sh beta, test, then ship.sh release."
    echo "Before release: review the website for $version and bump its marker (ship.sh site)."
    ;;
  release)
    update_checkout
    start_log "Releasing $(marketing_version)"
    # App Review opens the support and privacy URLs, and users read the site next to the
    # listing, so a version goes out only once someone has read the site against it.
    step "Website reviewed for this release"
    ./scripts/check-site.sh || { echo "ERROR: fix the site first; nothing was submitted."; exit 1; }
    load_asc_env
    asc_env_ready || { echo "ERROR: App Store Connect credentials missing (fastlane/.env)."; exit 1; }
    ensure_gems
    version="$(marketing_version)"
    build="${2:-$(latest_shipped_build)}"
    [[ -n "$build" ]] || { echo "ERROR: no build given and none in STATUS.md. Run ship.sh beta first."; exit 1; }
    version_id="$(asc_version_id "$version")"
    [[ -n "$version_id" ]] || { echo "ERROR: version $version is not in App Store Connect. Run: ship.sh version $version"; exit 1; }
    state="$(asc_version_state "$version")"
    case "$state" in
      PREPARE_FOR_SUBMISSION|DEVELOPER_REJECTED|REJECTED|METADATA_REJECTED) ;;
      *) echo "ERROR: version $version is $state; only a version being prepared can be submitted."
         echo "       Start the next one with: ship.sh version <x.y.z>"; exit 1 ;;
    esac
    build_id="$(asc_build_id "$build")"
    [[ -n "$build_id" ]] || { echo "ERROR: build $build is not VALID in App Store Connect."; exit 1; }

    step "Upload metadata$([[ "${RELEASE_SCREENSHOTS:-}" == 1 ]] && echo " and screenshots")"
    if [[ "${RELEASE_SCREENSHOTS:-}" == 1 ]]; then
      DELIVER_OVERWRITE_SCREENSHOTS=true bundle exec fastlane ios upload_metadata screenshots:true
    else
      bundle exec fastlane ios upload_metadata
    fi
    step "Attach build $build, release ${RELEASE_TYPE:-AFTER_APPROVAL}"
    asc versions attach-build --version-id "$version_id" --build-id "$build_id" --output table
    asc versions update --version-id "$version_id" --release-type "${RELEASE_TYPE:-AFTER_APPROVAL}" --output table >/dev/null
    step "Validate"
    if ! asc validate --app "$ASC_APP_APPLE_ID" --version-id "$version_id" --output table; then
      echo "ERROR: App Store Connect reports blocking errors above. Nothing was submitted."
      exit 1
    fi
    if [[ "${CONFIRM:-}" != 1 ]]; then
      read -r -p "Type $version to submit CALarm $version (build $build) for App Review: " answer
      [[ "$answer" == "$version" ]] || { echo "Not submitted."; exit 1; }
    fi
    step "Submit $version (build $build) for App Review"
    asc review submit --app "$ASC_APP_APPLE_ID" --version-id "$version_id" --build-id "$build_id" \
      --platform IOS --confirm --output table
    # Apple reads READY_FOR_REVIEW for a few seconds after a submit; reading it once failed
    # the 1.0.3 release on 2026-12-19 after it had gone through.
    for _ in $(seq 1 12); do
      state="$(asc_version_state "$version")"
      [[ "$state" == WAITING_FOR_REVIEW ]] && break
      sleep 10
    done
    echo "    $version is $state"
    [[ "$state" == WAITING_FOR_REVIEW ]] || { echo "ERROR: expected WAITING_FOR_REVIEW."; exit 1; }
    step "Record in STATUS.md, push"
    record_release "$version" "$build" "$state"
    step "Done: $version (build $build) is waiting for App Review"
    ;;
  status)
    load_asc_env
    asc versions list --app "$ASC_APP_APPLE_ID" --platform IOS --output table
    asc builds list --app "$ASC_APP_APPLE_ID" --sort -uploadedDate --limit 5 --output table
    ;;
  *)
    sed -n '2,31p' "$0" | sed 's/^# \{0,1\}//'
    exit 1
    ;;
esac
