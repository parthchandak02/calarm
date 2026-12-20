#!/usr/bin/env bash
# Write the store release notes from Calarm/WhatsNew/whats-new.json, the one changelog the
# apps show after an update and in Settings → What's new.
#
#   ./scripts/whats-new.sh            # notes for the app's MARKETING_VERSION
#   ./scripts/whats-new.sh 1.0.2      # notes for a given version
#
# iOS:     fastlane/metadata/en-US/release_notes.txt   (App Store "What's New", <= 4000 chars)
# Android: android/play/release-notes/en-US.txt        (Play "What's new", <= 500 chars)
# A version with no entry leaves the files alone and warns; it never fails a release.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
VERSION="${1:-$(grep -m1 -oE 'MARKETING_VERSION = [0-9.]+' "$ROOT/Calarm.xcodeproj/project.pbxproj" | awk '{print $3}')}"

"$( [ -x /usr/bin/python3 ] && echo /usr/bin/python3 || echo python3 )" -I - "$ROOT" "$VERSION" <<'PY'
import json, pathlib, sys

root, version = pathlib.Path(sys.argv[1]), sys.argv[2]
data = json.loads((root / "Calarm/WhatsNew/whats-new.json").read_text())

def nums(v):
    return [int("".join(c for c in p if c.isdigit()) or 0) for p in v.split(".")]

def same(a, b):
    a, b = nums(a), nums(b)
    n = max(len(a), len(b))
    return a + [0] * (n - len(a)) == b + [0] * (n - len(b))

def notes_for(platform):
    for release in data["versions"]:
        if not same(release["version"], version):
            continue
        if release.get("platforms") and platform not in release["platforms"]:
            continue
        return [n for n in release["notes"] if not n.get("platforms") or platform in n["platforms"]]
    return []

targets = {
    "ios": (root / "fastlane/metadata/en-US/release_notes.txt", 4000),
    "android": (root / "android/play/release-notes/en-US.txt", 500),
}
for platform, (path, limit) in targets.items():
    notes = notes_for(platform)
    if not notes:
        print(f"whats-new: no {platform} notes for {version} in whats-new.json; {path.relative_to(root)} left as is", file=sys.stderr)
        continue
    if platform == "ios":
        text = "\n\n".join(f"{n['title']}. {n['detail']}" for n in notes)
    else:
        # Play allows 500 characters: headlines only, as many as fit.
        lines, text = [], ""
        for n in notes:
            candidate = "\n".join(lines + [f"• {n['title']}"])
            if len(candidate) > limit:
                break
            lines.append(f"• {n['title']}")
            text = candidate
    if len(text) > limit:
        sys.exit(f"whats-new: {platform} notes for {version} are {len(text)} characters, over {limit}")
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text + "\n")
    print(f"whats-new: wrote {path.relative_to(root)} ({len(text)} chars)")
PY
