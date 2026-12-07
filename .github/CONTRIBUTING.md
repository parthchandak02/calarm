# Contributing to CALarm

CALarm is free and open source under the [MIT License](../LICENSE). Fork it, build it,
change it, ship your own copy. Pull requests are welcome.

## Before you start

- Read [AGENTS.md](../AGENTS.md). It is written for AI agents but is the best short guide
  for humans too: commands, conventions and the traps that have already cost someone a day.
- Read [STATUS.md](../STATUS.md) for what is in progress, so you do not redo it.
- The app's one rule: **a missed meeting is the worst outcome.** When in doubt, show the
  event and ring the alarm.

## Build

| | Needs | Command |
|---|---|---|
| iOS | Xcode 26+, iOS 26 device for alarms | `./deploy.sh 1` (Simulator) · `./deploy.sh 2` (iPhone) |
| iOS logic tests | macOS, no Simulator | `./scripts/test-logic.sh` |
| Android | JDK 21, Android SDK platform 37 | `cd android && ./gradlew testDebugUnitTest assembleDebug lintDebug` |

To run the iOS app on your own iPhone, sign it with your own Apple team: in
`Calarm.xcodeproj/project.pbxproj` replace `DEVELOPMENT_TEAM = M49XY93NTP` with your team ID
and the `com.calarmapp.calarm` bundle ID prefix with one you own (or set both in Xcode's
Signing & Capabilities tab). Do not commit that change.

## Your own keys

A fresh clone builds and runs with no credentials: iPhone calendars on iOS and every synced
calendar on Android work out of the box. Optional integrations need **your own** keys,
which stay in gitignored files:

| Feature | You create | Put it in | Template |
|---|---|---|---|
| Google Calendar (iOS) | iOS OAuth client in Google Cloud | `./scripts/setup-google-oauth.sh <plist>` | `Calarm/GoogleService-Info.plist.example`, `Config/Google.local.xcconfig.example` |
| Outlook (iOS) | Microsoft Entra app registration, public client | `./scripts/setup-microsoft-oauth.sh <client-id>` | `Config/Microsoft.local.xcconfig.example` |
| App Store release | App Store Connect API key | `fastlane/.env` | `fastlane/.env.example` |
| Play release signing | Upload keystore | `android/keystore.properties` | `android/keystore.properties.example` |

Never commit any of those. Turn on the repo's pre-commit check once per clone, which
refuses credential files and private keys:

```bash
git config core.hooksPath .githooks
```

## Pull requests

- One change per PR. Say what changed and why; imperative commit messages.
- Add tests for pure logic (see AGENTS.md, "Tests for pure logic"). Keep Android's `core/`
  rules in step with the Swift versions they port.
- Add a CHANGELOG.md entry under `## Unreleased` for anything a user would notice.
- Anything that rings an alarm must be checked on a real device: neither the iOS Simulator
  nor an emulator proves it.
- Do not add work (employer) calendars, names or tools to this public repo.

## Security

Found a leaked key or a vulnerability? Do not open a public issue. See
[SECURITY.md](../SECURITY.md#reporting-a-vulnerability).
