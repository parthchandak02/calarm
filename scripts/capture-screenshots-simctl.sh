#!/usr/bin/env bash
# Reliable App Store screenshots via simulator + SCREENSHOT_MODE demo data.
# No UI test runner required — avoids AX/flaky XCTest issues on CI.
#
# Usage: ./scripts/capture-screenshots-simctl.sh
# Output: fastlane/screenshots/en-US/*.png (1320×2868 on iPhone 17 Pro Max)

set -euo pipefail
# fastlane needs Ruby 3.2+; prefer Homebrew Ruby over the macOS system Ruby 2.6.
if [ -x /opt/homebrew/opt/ruby/bin/ruby ]; then export PATH="/opt/homebrew/opt/ruby/bin:$PATH"; fi

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

DEVICE_TYPE="${SCREENSHOT_DEVICE_TYPE:-com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro-Max}"
RUNTIME="${SCREENSHOT_RUNTIME:-$(xcrun simctl list runtimes -j | python3 -c "import sys,json; r=[x for x in json.load(sys.stdin)['runtimes'] if x['platform']=='iOS' and x['isAvailable']]; print(r[-1]['identifier'])")}"
BUNDLE_ID="com.calarmapp.calarm"
OUT_DIR="fastlane/screenshots/en-US"
BUILD_PATH="build/screenshot-sim"
DERIVED="$BUILD_PATH/DerivedData"

mkdir -p "$OUT_DIR"

# A throwaway device: a named one may not exist on this Mac, and shutting down "all"
# would kill Simulators other sessions are using.
echo "==> Create and boot simulator: $DEVICE_TYPE on $RUNTIME"
UDID=$(xcrun simctl create "calarm-screenshots" "$DEVICE_TYPE" "$RUNTIME")
trap 'xcrun simctl shutdown "$UDID" 2>/dev/null; xcrun simctl delete "$UDID" 2>/dev/null' EXIT
xcrun simctl bootstatus "$UDID" -b >/dev/null
# A fresh device posts first-boot banners (Apple Intelligence) that land in the first shot.
sleep 25

echo "==> Build Debug for simulator"
xcodebuild \
  -project Calarm.xcodeproj \
  -scheme Calarm \
  -configuration Debug \
  -destination "id=$UDID" \
  -derivedDataPath "$DERIVED" \
  build >/dev/null

APP=$(find "$DERIVED" -name Calarm.app -path '*iphonesimulator*' -type d | head -1)
if [[ -z "${APP:-}" ]]; then
  echo "ERROR: Calarm.app not found after build"
  exit 1
fi

echo "==> Install $APP"
xcrun simctl install "$UDID" "$APP"

echo "==> Status bar (9:41, full battery) for App Store polish"
xcrun simctl status_bar "$UDID" override \
  --time "9:41" \
  --dataNetwork wifi --wifiMode active --wifiBars 3 \
  --cellularMode active --cellularBars 4 \
  --batteryState charged --batteryLevel 100 || echo "WARN: status bar override failed"

capture() {
  local scene="$1"
  local filename="$2"
  local dest="$OUT_DIR/$filename"
  local tmp
  tmp="$(mktemp /tmp/calarm-shot.XXXXXX).png"

  xcrun simctl terminate "$UDID" "$BUNDLE_ID" 2>/dev/null || true
  sleep 0.5
  xcrun simctl launch "$UDID" "$BUNDLE_ID" SCREENSHOT_MODE "SCREENSHOT_SCENE=$scene" >/dev/null
  sleep 2.5
  xcrun simctl io "$UDID" screenshot "$tmp"
  cp -f "$tmp" "$dest"
  rm -f "$tmp"
  echo "  ✓ $dest ($(file -b "$dest" | cut -d, -f1-2))"
}

echo "==> Capture scenes (demo calendar data)"
capture "schedule" "iPhone 17 Pro Max-01_Schedule.png"
capture "event_detail" "iPhone 17 Pro Max-02_Event_Alarms.png"
capture "settings" "iPhone 17 Pro Max-03_Settings.png"
capture "add_alarm" "iPhone 17 Pro Max-04_Add_Alarm.png"

echo ""
echo "Done — $(find "$OUT_DIR" -name '*.png' | wc -l | tr -d ' ') screenshots in $OUT_DIR"
echo "Upload: bundle exec fastlane ios upload_metadata screenshots:true"
