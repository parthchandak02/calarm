#!/usr/bin/env bash
# Run CALarm's unit tests on macOS, without a Simulator.
#
# The Mac mini cannot spare a Simulator, and `xcodebuild test` needs one. Most of the app's
# logic does not: the scheduling engine, sync, sign-in and widget labels all sit behind
# seams (`AlarmControlling`, an injected `URLSession`, a token store), so this builds a
# throwaway Swift package from every source file that compiles on macOS plus every test
# file (named Calarm / CalarmTests, so `@testable import Calarm` works unchanged) and runs
# `swift test`.
#
# Sources are picked by their imports: a file importing an iOS-only framework stays out
# (AlarmKit, ActivityKit, UIKit, ...). Every test file is included; one that needs an
# excluded file has to be listed in IOS_ONLY_TESTS with a reason.
#
#   ./scripts/test-logic.sh            # all tests
#   ./scripts/test-logic.sh AlarmEngine  # only tests whose name matches (swift test --filter)
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/calarm-logic.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT

IOS_ONLY='^import (UIKit|AlarmKit|ActivityKit|BackgroundTasks|GoogleSignIn|AuthenticationServices|AppIntents|WidgetKit)$'
# App files that compile on macOS but need an excluded type; tested through their seams.
EXCLUDED_SOURCES=(
  Calarm/Store/ThemeStore.swift          # CalarmTheme lives in Views/
)
# Test files that need the Simulator. Keep this empty if you can.
IOS_ONLY_TESTS=()

mkdir -p "$WORK/Sources/Calarm" "$WORK/Tests/CalarmTests"
for f in "$ROOT"/Calarm/Config/*.swift "$ROOT"/Calarm/Models/*.swift "$ROOT"/Calarm/Services/*.swift \
         "$ROOT"/Calarm/Store/*.swift "$ROOT"/CalarmShared/*.swift; do
  rel="${f#"$ROOT"/}"
  grep -qE "$IOS_ONLY" "$f" && continue
  [[ " ${EXCLUDED_SOURCES[*]} " == *" $rel "* ]] && continue
  ln -s "$f" "$WORK/Sources/Calarm/"
done

# In Xcode, CalarmShared is compiled into the test target too, so some tests use its types
# without importing Calarm. Here everything is in Calarm, so those get the import added.
for f in "$ROOT"/CalarmTests/*.swift; do
  rel="${f#"$ROOT"/}"
  [[ " ${IOS_ONLY_TESTS[*]:-} " == *" $rel "* ]] && continue
  if grep -q '^@testable import Calarm' "$f"; then
    ln -s "$f" "$WORK/Tests/CalarmTests/"
  else
    { echo '@testable import Calarm'; cat "$f"; } > "$WORK/Tests/CalarmTests/$(basename "$f")"
  fi
done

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
swift test ${1:+--filter "$1"} 2>&1 | grep -E "error:|failed|Executed .* tests" | awk '!seen[$0]++' | tail -40
exit "${PIPESTATUS[0]}"
