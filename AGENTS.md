# AGENTS.md

Instructions for any AI coding agent working in this repository. This is the **canonical**
instruction file — every other harness config points here. See
[Harness wiring](#harness-wiring) before adding another one.

**calarm** turns calendar events into AlarmKit alarms — the loudest thing a third-party
iOS app can do. iOS 26+, Swift, SwiftUI, a widget extension for Live Activities, and a
direct Google Calendar API client alongside EventKit.

## Read this first

| File | Holds | Read when |
|---|---|---|
| **[STATUS.md](STATUS.md)** | Where things stand, what is blocked, what is next | **Always, at session start** |
| [CHANGELOG.md](CHANGELOG.md) | What changed, when, why | Before calling something new or broken |
| [RESEARCH.md](RESEARCH.md) | Verified platform facts, disproved claims, sources | Before researching AlarmKit, EventKit, Google Calendar, push, or background execution |
| [SECURITY.md](SECURITY.md) | What must never be committed | Before touching credentials |

RESEARCH.md exists so you do not repeat finished research, and so you do not re-reach
conclusions that were already disproved — it has a whole section of confident claims that
turned out wrong. Read it before spending a research budget.

## The documentation rule

**Leave the docs true, every session, without being asked.** They are not a courtesy to
humans; they are the handoff mechanism between agents. A stale STATUS.md costs the next
agent an hour, or sends it down a path that was already closed.

Before finishing a piece of work:

- **CHANGELOG.md** — add an entry for anything a user or agent would notice. Name the
  commit. Skip typo fixes.
- **`Calarm/WhatsNew/whats-new.json`** — for anything a *user* would notice, add a short
  note (a few-word title, one-sentence detail, `platforms` if it is on one app only) under
  the version being built. Both apps show it after the update and in Settings → What's new,
  and `scripts/whats-new.sh` turns it into the App Store and Play release notes. Plain
  words, no file names: this is the user's changelog, CHANGELOG.md is the agents'.
- **STATUS.md** — update if the state of play moved, and **always bump `Last updated`**.
- **RESEARCH.md** — add what you verified against a primary source, with URL and evidence
  label. If you disproved something there, correct it *and* record the correction.
- **This file** — update when a command, convention or trap changes.

Unsure where a fact goes? *True now and likely to change?* → STATUS. *Did it happen?* →
CHANGELOG. *True about the platform regardless of this repo?* → RESEARCH.

**Do not add a fifth top-level document.** The previous structure drifted into two
overlapping 700-line session narratives nobody could tell apart.

## Commands

Everything is command line. **No Xcode GUI** — this Mac is RAM-constrained and that is a
standing constraint, not a preference.

```bash
UDID=$(xcrun simctl create "calarm-tmp" \
  com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro \
  com.apple.CoreSimulator.SimRuntime.iOS-26-5)
xcodebuild test -project Calarm.xcodeproj -scheme Calarm \
  -destination "id=$UDID" -only-testing:CalarmTests
xcrun simctl delete "$UDID"
```

```bash
./scripts/ship.sh doctor          # run before anything release-shaped
./scripts/ship.sh beta            # the whole TestFlight ship (on the signing Mac)
./scripts/ship.sh finish <build>  # resume a ship that failed after the upload
./scripts/ship.sh status          # App Store versions, recent builds, review state
./scripts/ship.sh version 1.0.1   # start the next App Store version (ASC + MARKETING_VERSION)
./scripts/ship.sh release [build] # metadata, attach, validate, typed confirm, submit, record
./deploy.sh 1                     # simulator      ./deploy.sh 2   # device
./scripts/test-logic.sh           # every unit test via swift test on macOS, no Simulator (arg: --filter)
./scripts/check-site.sh           # website + App Store text vs the app (--live: fetch the site)
```

**An App Store update is three commands on the Mac mini:** `ship.sh version x.y.z` (once
per release), `ship.sh beta` (as often as needed; test on device), then `ship.sh release`,
which sends STATUS.md's latest TestFlight build to App Review and records it. `release`
asks the owner to type the version before submitting; `ship.sh auto` sets `CONFIRM=1` under
the owner's standing instruction below. By hand, an agent submits only through that path. App Privacy, App Compliance and agreements stay browser-only.

**Releases are hands-off (owner's standing instruction, 2026-12-14).** On the Mac mini a
LaunchAgent runs `ship.sh auto` once a day at 12:00 Mac mini time (owner's instruction,
2026-12-20; on demand: `launchctl kickstart gui/$(id -u)/com.calarmapp.autoship`) from a dedicated clone,
`~/projects/calarm-release` (agents keep working in `~/projects/calarm`). When `main` has new
app code (anything outside `docs/`, `android/`, `scripts/`, `fastlane/`, `.github/`, `.claude/` and top-level `.md`) it runs the
logic tests, ships a TestFlight build and submits it for App Review with `CONFIRM=1`; if the
current version is already live it starts the next patch version first, and while a version
is in review it waits. So **merging to `main` is shipping**: a feature is only merged once its
CHANGELOG entry, `whats-new.json` and the site review marker are done. Signing uses a
dedicated keychain and API-created certificates (`scripts/setup-ci-signing.sh`, secrets in
`~/.config/calarm-ios-ci/`, never in this repo), so nothing prompts for a password. A failed
run opens or comments on the GitHub issue "Auto-ship failed"; its log is in the release
clone's `build/logs/auto-*.log`. Pause with `touch ~/.config/calarm-ios-ci/hold`.
Android rides the same job: whenever `android/`'s `versionCode` is newer than anything on
Google Play, it runs the unit tests, builds the signed bundle and uploads it to production
with the "What's new" text (`ship.sh play`; key `~/.config/calarm-android/play-service-account.json`,
a service account with release rights on CALarm only). Managed publishing is off, so Google's
approval publishes it. Bump `versionCode` and `versionName` together with the iOS version.

**Shipping is one script, `scripts/ship.sh`; its steps are functions in
`scripts/lib/pipeline.sh`.** `SKIP_SIM_TESTS=1 ./scripts/ship.sh beta` skips the Simulator
test run, for when the owner says the Mac cannot spare the disk or RAM; compile the tests first
with `xcodebuild build-for-testing … -destination "generic/platform=iOS Simulator"
CODE_SIGNING_ALLOWED=NO`, which boots no Simulator. fastlane needs Ruby 3.2+: `brew install ruby` (the scripts put `/opt/homebrew/opt/ruby/bin` first on PATH). Per-app settings live in `ios-app.config.sh`, credentials in the
gitignored `fastlane/.env` (see `fastlane/.env.example`). `ship.sh beta` runs on whichever Mac
holds the distribution identity and API key: it refuses if anything but the build stamp is
uncommitted, fast-forwards to `main` and re-runs the updated copy, unlocks the login keychain
(always over SSH; otherwise only if locked), runs doctor and unit tests, stamps, archives and
uploads, then `finish`es: waits for Apple to process that exact build (up to 30 min), adds it
to Internal Testing **by build ID**, verifies `IN_BETA_TESTING`, records it (STATUS *Latest
build*; the top `## Unreleased` CHANGELOG heading becomes `## Build N`), commits and pushes. If
anything after the upload fails, `ship.sh finish <build>` resumes. Timed log in that Mac's
`build/logs/`. Do not add more ship scripts: add a function to the library and a step to
`ship.sh`. Work happens on `main`; no side branches. Before shipping, title
pending CHANGELOG work `## Unreleased — YYYY-MM-DD` so it gets the build number.

**The website ships with the app.** `docs/` is the GitHub Pages site (home, support,
privacy) that the App Store, Google OAuth review and users read. Any change a user would
notice (a calendar source, a platform, a Settings name, a permission, a data flow) updates
those pages and `fastlane/metadata/en-US/description.txt` in the same piece of work, or says
why not. Every new version is reviewed against the site: `./scripts/check-site.sh`
(`ship.sh site`) fails until the `calarm-site-reviewed` marker in `docs/index.html` names
the current versions, `ship.sh release` refuses until then, and the Website workflow fails
on `main` to remind the owner. Bump the marker even when the review changes nothing. See
the `calarm-site-sync` skill.

**Release Mac vs dev Mac toolchains can differ.** An iOS 27 SDK API compiles under Xcode 27
and breaks an Xcode 26 release build. Wrap such code in `#if compiler(>=6.4)` as well as
`#available(iOS 27.0, *)`, and compile on the release Mac before shipping (see Owner's setup).

**Verify a ship against App Store Connect, not the script's output.** This pipeline has
printed success with a build that reached nobody, three times in one day. The signal is
`internalBuildState == IN_BETA_TESTING` on the build's `buildBetaDetail`; the API key's
role gets 403 on `/builds/{id}/betaGroups`.

## Owner's setup

The one place this repo names the owner's machines. Nothing here is secret: `macmini-remote`
is an SSH alias whose host and key live only in the owner's `~/.ssh/config`.

- **Release Mac:** `macmini-remote`, repo at `~/projects/calarm`, Xcode 27.3, the only Xcode there
  since 2026-12-11 (26.6 was removed); 1.0.3 was built and shipped with it on 2026-12-19.
  **Dev Mac:** Xcode 27 (Swift 6.4).
- **The Mac mini is low on power and disk: no Simulator there.** Never download a Simulator
  runtime or boot one on it. Always ship with `SKIP_SIM_TESTS=1`, after compiling the tests
  with `build-for-testing` (see Commands). `~/projects` is a symlink to the external SSD,
  which must be named `ExternalSSD`; a volume named `\` broke every path on 2026-12-02.
- **Ship command — hand the owner exactly this**, nothing longer, no local wrapper scripts:

  ```bash
  ssh -t macmini-remote 'SKIP_SIM_TESTS=1 ~/projects/calarm/scripts/ship.sh beta'
  ```

  The owner types the keychain password; never handle it. Afterwards `git pull` here.
- **Agent-run ship via `hc`** (herdr-core, which replaced `herdr`; `~/.local/bin/hc`): start
  the ship in a persistent terminal with SSH variables cleared, so it outlives the SSH call:

  ```bash
  ssh macmini-remote 'export PATH=$HOME/.local/bin:/opt/homebrew/bin:$PATH; hc rm calarm-ship; hc run --bg --no-parent --outlive-parent --name calarm-ship --cwd ~/projects/calarm -- env SSH_CONNECTION= SSH_CLIENT= SSH_TTY= SKIP_SIM_TESTS=1 ./scripts/ship.sh beta'
  ```

  Watch with `hc read calarm-ship`. If the keychain is locked the script prompts there; the
  owner types the password via `ssh -t macmini-remote '~/.local/bin/hc attach calarm-ship'`
  (`ctrl+\` detaches). Signing is headless with the App Store Connect API key, so a
  reinstalled Xcode needs no Apple ID account. Full playbook: the `herdr-remote-build` skill.
- **`asc` and fastlane quirks are handled in `scripts/lib/pipeline.sh`**, so go through
  `ship.sh` rather than calling them by hand: `load_asc_env` exports the key's real path
  (`asc` 7 refuses a symlink), the library sets a UTF-8 locale (fastlane over SSH dies
  without one) and `DO_NOT_TRACK=1` (`asc` telemetry; also disabled on the Mac mini). If you
  must call `asc` directly, source `fastlane/.env` and export
  `ASC_PRIVATE_KEY_PATH=$(realpath "$ASC_KEY_PATH")` first. Generate screenshots on the dev
  Mac, never the mini; `RELEASE_SCREENSHOTS=1 ship.sh release` uploads them.
- **Compile check on the release Mac** (no keychain needed):

  ```bash
  ssh macmini-remote 'cd ~/projects/calarm && git reset -q --hard HEAD && git pull -q --ff-only origin main && xcodebuild build -project Calarm.xcodeproj -scheme Calarm -destination "generic/platform=iOS Simulator" CODE_SIGNING_ALLOWED=NO -quiet'
  ```

**Android** lives in `android/` (native Kotlin + Jetpack Compose, chosen 2026-12-06). No
emulator, for the same RAM reason as the Simulator: verify with
`./gradlew testDebugUnitTest assembleDebug lintDebug` and a real device. Toolchain paths and
`JAVA_HOME`/`GRADLE_USER_HOME` are in [android/README.md](android/README.md). Pure rules go in
`android/app/src/main/java/com/calarmapp/calarm/core/` with JVM tests, mirroring the iOS
pattern; keep their behaviour in step with the Swift versions they port.

## Hard constraints

- **Never commit a credential.** This repo has already had a history purge for personal
  data. See [SECURITY.md](SECURITY.md). It is public and MIT licensed: run
  `git config core.hooksPath .githooks` in every clone so the pre-commit check runs, and
  give contributors a `*.example` template for any new key, never the key.
- **Never handle the owner's passwords.** Keychain unlocks and logins are theirs to type.
- **Do not add a work (employer) calendar as a source, and keep employer details out of
  this public repo** — names, emails, internal policy or tools. Local notes go in the
  gitignored `notes/`. See
  [RESEARCH.md § The work-calendar constraint](RESEARCH.md#the-work-calendar-constraint).
- **Do not send repo content to third-party services.** No paste sites or file hosts.
- **A missed meeting is this app's worst outcome.** When a design choice is ambiguous,
  fail *open* — show the event, ring the alarm. Every filter here that could hide an event
  defaults to showing it, deliberately. **One owner-approved exception (2026-12-02):** a
  meeting the user *declined* gets no alarm by default (`DeclinedEventPolicy`); it still
  shows, reads `declined`, and rings if armed by hand or with Settings → Alarms →
  Declined meetings → RING. **A second (2026-12-24):** with Smart arming ON the on-device
  model decides, so its "no" silences the default alarm (`SmartArming.effect`). Only a real
  answer about that exact event does; everything else rings. Do not widen this to other filters.

## Code conventions

- **No comments that explain what the code does.** Comments earn their place by explaining
  *why* — a platform bug being worked around, a decision that looks wrong without context.
  Match the surrounding file's density.
- **Commit messages say what changed and why**, imperative mood. No co-author trailers; a
  git hook strips them.
- **Tests for pure logic.** The pattern that works here is extracting a pure function out
  of `ScheduleStore` and testing that, rather than constructing the store.

## Traps

- **`SWIFT_VERSION = 5.0` with `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`.** Unannotated
  statics and structs are MainActor-isolated and **nobody has ever seen the diagnostic**.
  Pure helpers and DTOs need explicit `nonisolated`.
- **`PBXFileSystemSynchronizedRootGroup`** — Sources build phases are empty and adding a
  Swift file needs **no project edit**. Do not hand-add file references.
- **`CalarmShared/` is compiled into each target, not imported as a module.** Do not mark
  its types `public`.
- **AlarmKit owns the Live Activity.** Never call `Activity.request` for an alarm, or you
  get two.
- **On device `.fixed(D)` + `preAlert: P` counts down *from* D and rings at D + P** — the
  opposite of Apple's docs. Live Activity windows rely on it: `.fixed(ring − L)` + `preAlert: L`
  (`LiveActivityWindow`). The ALL setting and a window already due use countdown mode
  (`schedule: nil`). Every Live Activity alarm stores its ring time as a countdown target, and
  `intendedFireDate(for:)` **must** prefer it over the fixed date, which is only when the card
  appears. See the `calarm-alarmkit-reschedule` skill.
- **Never `Font(UIFont)` / `Font(CTFont)` in the widget extension.** It blanked the whole
  Live Activity on device while `Font.custom` rendered. Measure with UIFont if needed, but
  set the font with `.custom`.
- **Never `.fixedSize()` timer text in the widget.** It reserves the widest value it could
  show and the compact Island stretches to fit. Give it an explicit width.
- **System timer text is not zero-padded** (`45:07`, `9:59`, `2:05:00`) and shortens as it
  ticks. `FlapTimer` lays its tiles from the trailing edge for that reason; do not lay them
  out left to right. See RESEARCH.md § Timer text format.
- **The compact Island cannot shrink mid-countdown.** AlarmKit re-renders the widget only
  on state changes; width is sized from time remaining at render.
- **The Simulator cannot ring an AlarmKit alarm** and the app blocks the test alarm there.
  Anything alarm-visual must be verified on device.
- **`Calarm/GoogleService-Info.plist` and `Config/Google.local.xcconfig` are gitignored** —
  Google sign-in is off on a fresh clone until `./scripts/setup-google-oauth.sh <client
  plist>` runs. The plist is in Google Cloud console → Google Auth Platform → Clients →
  "CALarm iOS" (project `calarmapp-ios`, account parth.chandak02@gmail.com). That project
  holds CALarm alone, with only the Calendar API and no billing; keep it that way, since
  Google verifies every scope on a project's consent screen together. OAuth clients and the
  consent screen cannot be created or edited from `gcloud` (the API was shut down in 2026).
- **Outlook is hidden unless `MICROSOFT_CLIENT_ID` is a GUID.** It comes from the gitignored
  `Config/Microsoft.local.xcconfig` (`./scripts/setup-microsoft-oauth.sh <client-id>`) into
  Info.plist `CalarmMicrosoftClientID`. Sign-in is hand-rolled PKCE, not MSAL: no keychain
  group, no URL type, no app-delegate hook. Outlook occurrence IDs are `outlook.<id>_<start>`.
- **A separate Apps Script mutates this calendar.** "Focus Block Creator" converts solo
  events via insert-then-remove, which **changes the event ID** and orphans preferences
  keyed to it.
- **Tip IDs carry a generation** (`CalarmTips`). Never call `Tips.resetDatastore()` to replay
  tips: it is ignored after `Tips.configure()`. Bump the generation (`CalarmTips.replay()`).
  Screenshot mode hides all tips, and its demo preferences mark the install as returning.
- **Alarm permission is asked on the first armed alarm, not at launch.** `rescheduleIfNeeded`
  requests it whenever an event is armed; keep that, or an alarm armed without the list's
  toggle would never get permission.
- **Never `.preferredColorScheme` for the appearance setting.** Set back to System, it left
  the open Settings sheet in the old scheme. `CalarmRootView.applyAppearance` overrides the
  window instead. UI work also follows the owner-feedback rules in the
  `calarm-ios-ui-design` skill.
- **`ScreenshotMode` is a live branch in the launch path**, short-circuiting
  `ScheduleStore.bootstrap()` to inject demo data.

More, with reasoning:
[RESEARCH.md § Known problems](RESEARCH.md#known-problems-not-fixed-and-why).

## Layout

```
Calarm/                  Main app — AlarmKit, EventKit, Google client, views
CalarmWidgetExtension/   Live Activity + Dynamic Island views, Next alarm widget (App Group snapshot)
CalarmShared/            Types compiled into both targets (not a module)
CalarmTests/             Unit tests      CalarmUITests/   Screenshot automation
android/                 Android app: Kotlin + Compose, its own Gradle build (see android/README.md)
apps-script/             Apps Script relay (alternative backend, not deployed)
scripts/                 ship.sh (+ lib/pipeline.sh), credential and asset setup tools
docs/app-store/          Publishing playbooks; docs/ is also the Pages site
.claude/skills/          Task playbooks  .claude/agents/  Subagent definitions
```

## Skills and subagents

Playbooks live in `.claude/skills/<name>/SKILL.md`, subagents in
`.claude/agents/<name>.md`. See the [skills index](.claude/skills/README.md). Reach for
them when editing alarm scheduling, the release pipeline, deep links, occurrence identity,
or UI.

Adding one: create the real directory under `.claude/skills/`. Frontmatter needs `name`
(matching the folder, `a-z0-9-`) and `description` (say *what* and *when*). Keep the body
under 500 lines; push detail into `references/`.

## Harness wiring

One copy of every instruction, read by every harness. Do not add more config files.

| Path | Read natively by | Kind |
|---|---|---|
| `AGENTS.md` | Claude Code, Cursor, Codex, Copilot, Windsurf, Devin, Jules | The canonical file |
| `CLAUDE.md` | Claude Code | Two-line `@AGENTS.md` import — **keep it that way** |
| `.claude/skills/` | Claude Code, Cursor, Copilot | Real directory — author here |
| `.claude/agents/` | Claude Code, Cursor | Real directory |
| `.agents/skills` | Codex | Symlink → `.claude/skills` |
| `.gemini/settings.json` | Gemini CLI | Points `context.fileName` at AGENTS.md |
| `.aider.conf.yml` | Aider | Aider auto-loads nothing without it |

- **Never make `CLAUDE.md` a symlink or a copy.** As an import it costs nothing and never
  double-loads, and it keeps working where native AGENTS.md reading is unavailable — older
  Claude Code, Bedrock and third-party providers, telemetry off. As a symlink it breaks
  Edit/Write, and a Windows clone with `core.symlinks=false` turns it into a nine-byte file
  containing the literal string `AGENTS.md`, with a clean `git status` hiding it. Verified,
  not theoretical.
- **Never add `CLAUDE.local.md`** — it silently disables native AGENTS.md reading.
- **Author skills in `.claude/skills/`, never through `.agents/skills`.** Claude Code
  refuses to write into a symlinked directory. The symlink points this way round on
  purpose: it degrades on a Windows clone, and confining that to Codex leaves AGENTS.md
  and every skill intact for everything else.

Skipped deliberately: `.github/copilot-instructions.md` (Copilot would load it *and*
AGENTS.md, duplicating context), `.cursor/rules/`, `.windsurfrules`, `GEMINI.md`.

```bash
claude plugin validate .claude/agents && claude plugin validate .claude/skills
```
