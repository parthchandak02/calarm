#!/usr/bin/env bash
# Run CALarm's pure-logic unit tests on macOS, without a Simulator.
#
# The Mac mini cannot spare a Simulator, and `xcodebuild test` needs one. Pure policy and
# mapping code does not, so this builds a throwaway Swift package from those sources and
# their tests (named Calarm / CalarmTests, so `@testable import Calarm` works unchanged)
# and runs `swift test`. UIKit, AlarmKit and EventKit code stays out; test it with
# `xcodebuild build-for-testing` (compile only) and on device.
#
#   ./scripts/test-logic.sh
#
# Add a file to SOURCES or TESTS when a new pure type or test file can run here.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/calarm-logic.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT

SOURCES=(
  Calarm/Config/MicrosoftOAuthConfig.swift
  Calarm/Models/AlarmOffsetOption.swift
  Calarm/Models/CalendarSource.swift
  Calarm/Models/DepartureBoard.swift
  Calarm/Models/ScheduleEvent.swift
  Calarm/Models/ScheduleEventSourcePolicy.swift
  Calarm/Models/SettingsSummary.swift
  Calarm/Services/OutlookCalendarAPIClient.swift
  Calarm/Services/OutlookCalendarModels.swift
  CalarmShared/EventOccurrenceID.swift
  CalarmShared/LiveActivityWindow.swift
)
TESTS=(
  CalarmTests/LiveActivityWindowTests.swift
  CalarmTests/OutlookCalendarTests.swift
  CalarmTests/ScheduleEventSourcePolicyTests.swift
  CalarmTests/SettingsSummaryTests.swift
)

mkdir -p "$WORK/Sources/Calarm" "$WORK/Tests/CalarmTests"
for f in "${SOURCES[@]}"; do ln -s "$ROOT/$f" "$WORK/Sources/Calarm/"; done
for f in "${TESTS[@]}"; do ln -s "$ROOT/$f" "$WORK/Tests/CalarmTests/"; done
# The Xcode test target compiles CalarmShared directly (LiveActivityWindowTests has no
# @testable import), so link the shared file into the test target here too.
ln -s "$ROOT/CalarmShared/LiveActivityWindow.swift" "$WORK/Tests/CalarmTests/"

# MicrosoftAuthManager imports UIKit; its one pure helper is mirrored here for the tests.
sed -n '/nonisolated static func formEncoded/,/^    }$/p' "$ROOT/Calarm/Services/MicrosoftAuthManager.swift" \
  | { echo 'import Foundation'; echo 'enum MicrosoftAuthManager {'; cat; echo '}'; } \
  > "$WORK/Sources/Calarm/MicrosoftAuthManagerStub.swift"

cat > "$WORK/Package.swift" <<'SWIFT'
// swift-tools-version:6.2
import PackageDescription
// Mirrors the app target: Swift 5 mode with MainActor default isolation.
let settings: [SwiftSetting] = [.swiftLanguageMode(.v5), .defaultIsolation(MainActor.self)]
let package = Package(
    name: "CalarmLogic",
    platforms: [.macOS(.v15)],
    targets: [
        .target(name: "Calarm", swiftSettings: settings),
        .testTarget(name: "CalarmTests", dependencies: ["Calarm"], swiftSettings: settings),
    ]
)
SWIFT

cd "$WORK"
swift test 2>&1 | grep -E "error:|failed|Executed .* tests" | tail -20
exit "${PIPESTATUS[0]}"
