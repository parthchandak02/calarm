# Status: where the project stands and what comes next

**Last updated: 2026-12-28** — update this date whenever you change this file.

This is the living "pick up where the last agent left off" document. If you are starting a
session, read this first, then [AGENTS.md](AGENTS.md) for the working rules.

- Durable findings and sources: [RESEARCH.md](RESEARCH.md)
- What changed and when: [CHANGELOG.md](CHANGELOG.md)

---

## Right now

| | |
|---|---|
| **Branch** | `main`, pushed; the only branch in use. Untracked `reference-photos/` is gitignored |
| **Where work happens** | On the Mac mini itself (from 2026-09-27), Xcode 27.3 = the release toolchain (since 2026-12-11). Two clones exist there: `/Volumes/ExternalSSD/Projects/calarm` and `~/projects/calarm`, the same folder via a symlink (the one `ship.sh` and `hc` use) |
| **Latest build** | `20261228.0219` — `VALID`, `IN_BETA_TESTING` (verified by `ship.sh`) |
| **App Store** | 1.0.7 (build `20261227.1203`) `WAITING_FOR_REVIEW`, submitted 2026-12-27 by `ship.sh release` |
| **Test gaps** | Closed for iOS on 2026-12-11 (branch `claude/ios-test-gaps`): 323 tests in 33 files, every one run by `scripts/test-logic.sh` on macOS with no Simulator. AlarmKit sits behind `AlarmControlling` (`AlarmEngine` holds every scheduling decision), Google/Outlook sync and Outlook sign-in run against stubbed HTTP, the widget's labels are in `LiveActivityPresentation`. Still untested by automation: the SwiftUI views, the GoogleSignIn SDK sheet itself, and real AlarmKit ringing (device only). Android: `AlarmReceiver`/`AlarmRingService`/`SyncWorker`/reboot receiver and all UI. iOS tests run nowhere but the Mac (no iOS CI, by choice) |
| **Doctor** | 0 warnings |
| **Google sync** | **Working on device.** Signed in on the phone as the personal account (2026-09-24); returns events, including work-calendar busy blocks via a free/busy share. Client now in project `calarmapp-ios` (2026-09-27); new plist installed in both Mac mini clones, sign-in with the new client works in the Simulator (2026-09-27), **on device not yet retested** |
| **Outlook sync** | **Built, not yet tried on device.** Entra app "CALarm" registered 2026-12-06 in the owner's personal Default Directory (signed in as the personal Gmail-based Microsoft account), client ID `4ee881ee-436d-4081-ae73-d545614c1b70`, all Microsoft accounts, public-client redirect `msauth.com.calarmapp.calarm://auth`, delegated `Calendars.Read` + `User.Read`. `Config/Microsoft.local.xcconfig` is set in both Mac mini checkouts. 28 Outlook unit tests pass via `scripts/test-logic.sh` |
| **Backend** | None. No Worker, no relay deployed |
| **Website** | `calarm.parthchandak.info` from `docs/`, reviewed for iOS 1.0.8 / Android 1.0.8 (`calarm-site-reviewed` marker). `scripts/check-site.sh` guards it; `ship.sh release` refuses while it fails |

**Android (started 2026-12-06, branch `claude/android`):** native Kotlin + Compose app in
`android/`. First build compiles (debug and minified release), 45 JVM unit tests pass, lint
clean of errors. Reads every calendar the phone syncs through `CalendarContract`, arms with
`AlarmManager.setAlarmClock`, rings with a full-screen insistent notification. **On device (Galaxy S10e,
Android 12, 2026-12-06):** rang on time over the lock screen, with sound in silent mode, Stop
worked, countdown card showed. Not yet checked: Snooze, unlocked, Do Not Disturb, after reboot.
Play 1.0.0 in review (2026-12-11). **Parity with the iPhone (2026-12-11, branch
`claude/project-thread-j9ceg7`, for the version after 1.0.0):** every iPhone feature now has an
Android counterpart or a recorded platform reason (RESEARCH.md § Android vs iPhone parity).
Built and unit-tested on the Mac mini; **not yet checked on a phone**: moved meeting keeps its
alarm, a missed ring reads `missed`, Status log and Share log, DND → VIBRATE, calendar-colour
tint, tapping the countdown opens the event, first-run tips on a fresh install.
See [android/README.md](android/README.md).

The app is installable from TestFlight and works off EventKit alone. Everything in
[The plan](#the-plan) below is about making it *trustworthy*, not about making it work.

---

## Waiting on the owner

**The three choices of 1.0.7.** Not yet seen on a phone: the darker accents in light mode (both);
on Android, hide a calendar in the phone's calendar app, see it listed as hidden and off in
Settings → Calendars, then switch it on and see its events.

**Medicine reminders (1.0.8).** Tested on the Mac's models, not on a phone: with Smart arming on, add
a "Take medication" event and see it keep its alarm.

**Smart arming rules (1.0.6).** iPhone: to check on device: add "Never ring for ClassPass"
in Settings → Alarms and see that event turn off within a minute and the rest keep their alarms.
Android: the same check, after the new model has downloaded over Wi-Fi (576 MB, by itself if Smart
arming is on). It rings a few more ordinary events than the last one did (lunch, a retro).

**Less text (1.0.6, PR stacked on the code review's).** Not yet seen on a phone: check that most
Smart arming reasons fit on one line in the schedule at the owner's text size.

**Code review of 2026-12-24 (1.0.6).** The clear bugs are fixed, see the CHANGELOG. To check on
device: disconnect Google and see its alarms go (iPhone); let a second meeting ring over a first
(Android). Found and not fixed:
- iPhone: background refresh probably does nothing when iOS has to launch the app for it: the
  store is created by the window's `.task` (`MorningSyncScheduler`). Needs a device test.
- iPhone: connecting one Google account hides EventKit calendars of every other Google account
  (`CalendarService.isGoogleMirroredCalendar` matches any "google" or "gmail" source).
- iPhone: one failing Google or Outlook calendar freezes that whole source.
- iPhone: a ring AlarmKit delivers late is cancelled if CALarm is opened first
  (`isStaleAlarm` has no grace); one that rings hours early uses up the real one.
- iPhone: tapping the Island on a cold launch can open only the list; the "Event unavailable"
  alert never shows (`resolveDeepLinkIfNeeded` clears its own message).
- iPhone: a lapsed Google sign-in is not shown in Status. Both: the board and widget keep
  counting down when alarm permission is off.
- App Review notes (`fastlane/metadata/review_information/notes.txt`) mention neither Outlook,
  Smart arming nor the update check. The auto-ship logic has no tests.

**Update prompt (1.0.4, PR from `claude/project-thread-lgl0i5`).** Merging it ships 1.0.4 to
both stores. It can only be seen for real once a version *newer* than 1.0.4 is live: then
opening 1.0.4 shows the banner and Settings → Update available. Android needs a copy installed
from Play.

**Google Play listing (2026-12-27).** The corrected description (no more "no internet access") was
entered in Play Console by hand and sent for review; it goes live when Google approves it.
`play_upload.py --listing` (android/README.md) cannot do this yet: it got a 403 at the commit, probably
because the service account lacks "Manage store presence" (Play Console → Users and permissions).
Data safety shows nothing collected or shared, which fits the app (RESEARCH.md § In-app update
prompts); the one loose end, Google backup, goes away with 1.0.7. **Owner:** Play Console asks for
a trader status declaration by February 2027, or it removes the apps from Google Play.

**Auto-ship and macOS "access files on a removable volume" prompts (fixed 2026-12-20).**
The 2026-12-19 hang was macOS asking whether Homebrew's `python3.15`, then `gh`, may read the
external SSD, with nobody at the screen. The pipeline now uses Apple's `/usr/bin/python3` and
calls `gh` with `-R`, so neither reads the SSD; a run on 2026-12-20 finished on its own in 6 s.
A leftover `gh` prompt may be on screen: Allow or Don't Allow, either is fine. If auto-ship
goes quiet again, look at the Mac mini's screen first (Homebrew `ruby` for fastlane is the
remaining candidate after an upgrade).

**Check moved and cancelled meetings (1.0.3, PR from `claude/project-thread-9wai87`).**
iPhone: arm a Google meeting, force-quit CALarm, move it on the web, then open CALarm: the
old alarm must be gone and the new time armed (Settings → Status lists armed alarms). Same
with one deleted on the web. Android: arm a meeting a few minutes out, move it on the web,
and with the phone offline (so sync can't re-arm first) the old time must not ring and an
"Alarm changes" notice should appear; open the app and the new time is armed. Also check a
ring with the phone locked after a reboot still rings (the check is skipped then).

**Try Connect Outlook on device (next build).** Settings → Calendars → Connect Outlook
Calendar with a personal Outlook.com/Hotmail account: events should appear within a sync.
**Work or school accounts will likely be refused** until the app has a verified publisher:
Entra warns "End users cannot grant consent to newly registered multitenant apps without
verified publishers" (needs a Microsoft Partner Network ID), or a tenant admin consents.

**App Store 1.0: LIVE (approved 2026-12-03, `READY_FOR_DISTRIBUTION`), was submitted 2026-12-02** (build `20261202.1703`, release After approval, so it goes live when Apple approves). Check with `asc versions list --app 6787163619`. History of the prep: Version 1.0 has build `20261202.1703` attached,
metadata and new screenshots uploaded, age rating all None, Free in all territories, content
rights "no third-party content", review contact and notes set. `asc validate`: 0 errors. Left:
1. ~~Sign the expired Apple agreement~~: done 2026-12-02 (Free Apps Agreement renewed).
   Paid Apps is "Pending User Info" and is not needed for a free app.
2. **App Privacy** (browser only, no public API): **Data Not Collected**.
3. ~~Review contact~~: set 2026-12-02 in App Store Connect (the phone stays out of this repo).
4. ~~Gate 1~~: passed 2026-12-02, owner's call (see Gate 1 below).
5. ~~App Compliance~~: owner declared "not a regulated medical device"; done. The first submit on
   2026-12-02 failed with "unfulfilled compliance requirement". These are the App Store
   Regulations and Permits declarations (medical device, personal services); CALarm is none
   of them. Then submit, release type **After approval** (owner's choice, already set).

**Security check (2026-12-02):** gitleaks and trufflehog over the full history found nothing;
no credential, provisioning or `.env` file is tracked; no employer reference in tree or
history. Network use is Google Calendar over HTTPS with `calendar.readonly` only. Deep links
only navigate. **Open source (2026-12-07):** MIT licensed, CONTRIBUTING in `.github/`, pre-commit
secret check in `.githooks/`; full-history audit of every branch found nothing (SECURITY.md).
Keep the repo **public**: GitHub Pages serves the privacy and support URLs
from `/docs`, and Pages on a private repo needs a paid plan, so making it private would
break both App Store and Google OAuth review links.
Full checklist: [YOUR_ACTIONS.md](docs/app-store/YOUR_ACTIONS.md).

**Check declined meetings (next build).** A meeting you declined shows `declined` and does
not ring. Tap its square: it arms and rings. Settings → Alarms → Declined meetings → RING:
all declined meetings get their default alarm back. Works for iOS calendars and Google.

**Check the next-alarm board (next build).** Arm an event a few minutes out, background CALarm
for a while, reopen it: the board counts to that ring, not hours ahead. When it rings, the
board moves straight to the following alarm; it must never count to a meeting's start. If
it still reads wrong, Settings → Status → *Share log* right away.

**Check the default-alarm offer (next build).** Settings → Alarms, tap another default: a prompt
names how many armed events use a different time. *Change N events* sets them all (the −10m
rows become the new default); *Only new events* leaves them. The Look row shows an accent
square plus a sun/moon/half icon, and there is no line under the countdown.

**Check the owner-feedback UI round on device (next build).** Home: the countdown has no event
line under it, and day headers are flap tiles that stay opaque when pinned while scrolling (the
Simulator demo list is too short to pin). Settings → Look: Light → System (phone in dark)
turns the open sheet dark at once. Settings → Calendars: "Turn all on/off" in each section, and
the footer says "next 8 days". Test alarm popup says 16 seconds with Island at 5.

**Check the first-run tips and the moved alarm prompt on device (next build).** Delete and
reinstall CALarm (the tips only show on a fresh install). Launch: **no alarm permission prompt**
should appear, and the calendar screen shows a "Start with your calendar" tip. Allow calendar
access; a "Tap the square to arm" tip points at the first upcoming event. Tap the square: iOS
asks to allow alarms, and the event arms once allowed. Then the row, bell and gear tips follow
one at a time. Settings → *Show tips again* brings them back. An existing install updated in
place should show no tips.

**Check the Live Activity lead and the vibrate/snooze fixes (next build, unreleased).** With
Settings → Alarms → Island at **5**:
- Run the test alarm: the card should appear ~8s after the tap, *not* at the tap, and ring at
  ~16s. Settings → Status → Alarm timing should read *On time · 16s*. *Early · 8s* means the
  device follows Apple's docs and every alarm would ring 5 min early — set Island to ALL.
- Arm a real event 15 min out, force-quit CALarm: no card until start − 5 min, then a
  countdown that rings on time.
- Snooze a ringing alarm with the app open, then snooze the re-ring too: each should re-ring
  after its snooze.
- Vibrate on: a real event's alarm should only vibrate — no ring a minute later, dismissed or
  not (the fallback is removed; one ring per chosen offset).

**Check the Live Activity countdown on device (next build).** Build 2129 drew the Lock Screen
card and the compact Island's countdown blank in countdown and paused states; the ringing
state rendered. Cause (inferred, not provable off device): `FlapTimer` set its text with a
UIFont-backed `Font(uiFont)`; now `.custom`. Arm an event, lock the phone, and check: the card
shows the title row and tiles; digits sit on their tiles; after 10:00 or 1:00:00 the left tile
goes blank and the rest stay aligned; the compact Island is a short pill (lit square + tiles). Also check the
in-app countdown's new flip looks right on device.

**Check missed-alarm detection (next build).** Arm an event a few minutes out, lock the phone,
let it ring out without touching it. About 5 minutes after the ring time the row should read
`missed` and Settings → Status → *Missed alarms* should name it. Then arm another and tap
Dismiss: it must *not* show as missed. Also check the Watch/CarPlay Live Activity shows the
meeting title, and the minimal Island (start a timer in Clock too) is a draining ring.

**Live Activity edge cases nobody documents (researched 2026-09-26).** On device: (1) turn
Settings → CALarm → Live Activities **off**, arm an event with Island at 5 — does it ring?
(2) swipe the countdown card away mid-countdown — does it still ring? (3) with the phone
unlocked and in use, how loud is the alert? (4) snooze an alert-only alarm — what shows? (5) is
the countdown on the Watch / Mac menu bar, and does it show a title? See RESEARCH.md § Live
Activity surfaces.

*The vibrate-fallback check is retired*: the fallback was removed (2026-09-25, owner's
one-ring rule). Vibration itself is confirmed (2026-09-24).

**Confirm one ring per minute (build 20260924.1342+).** After installing, open CALarm once. A minute with
several events (e.g. 1:00 PM "Busy" + "Meeting Free Block") should ring once, titled
"<event> + N more", and the list should no longer show a "Busy" block next to a titled event
at the same time.

**Run the vibrate test matrix (next build).** Settings → Status now lists each armed alarm's
sound (`VIB`/`RING`; red = not updated to the current mode) and has *Share log*. For each case,
check Status before the alarm, note what actually happened, then share the log:
1. Manual toggle on, app open → VIB, vibrates. 2. Same with the silent switch off → vibrates.
3. Toggle on, force-quit before the alarm → vibrates. 4. Focus filter on, app open → FOCUS
`on · vibrate`, VIB. 5. Focus turned on with CALarm backgrounded → does a FOCUS line appear
without opening the app? 6. Focus on with CALarm force-quit → expected to ring (known gap).
7. Focus **off** with CALarm force-quit → expected silent (known gap, the dangerous one).
8. A scheduled Focus ending on its own → is the FOCUS `off` line logged? 9. Haptics "Never
Play" → vibration or nothing? 10. Vibrate on, snooze, turn vibrate off before the re-ring.

**Confirm the work free/busy share is allowed.** Work-calendar busy blocks reach the app
through the personal Google account. The owner chose to keep it on and check policy
themselves (2026-09-24). Do not file anything for them.

*Older items below are from builds 1106–1613 and have not been confirmed done.*

**1. Confirm the calendar fix.** (2026-09-24: all 20 EventKit calendars are switched off and
Google supplies events; all-off now reads nothing, so this item is moot unless an iOS-only
calendar is wanted.) Build 1613 changed the per-calendar filter from an
allow-list to a deny-list. The previous build reported `ek 40 · google off · 4 cals`,
meaning the filter was cutting the schedule down to 4 calendars. Open **Settings →
Calendar**; if calendars are switched off, tap **Turn all calendars back on**. Then
**Settings → Status → Events loaded** should read something like `ek 78 · google off ·
all 9 cals`.

If a calendar is still missing after that, it is a different cause — most likely it holds
only all-day events, which the app skips by design.

**2. Confirm the Dynamic Island fix.** Fire the 8-second test alarm on the phone. The
countdown should sit against the right edge of the pill. This could not be verified on this
machine: the app blocks test alarms on Simulator, and the Simulator app is missing from
this Xcode install.

**3. Gate 1 data is accumulating.** The alarm journal has been recording since build 1332
(2026-09-22). Retrieve it with:

```bash
log show --predicate 'subsystem == "com.calarmapp.calarm" AND category == "alarmjournal"' --last 7d --info
```

---

## Direction (decided 2026-09-27)

A multi-agent review (UX, engineering, features, adversarial) settled the order: **reliability
fixes → one consolidated on-device check + Gate 1 → push (Gates 2–3) or stop.** No new
features or redesign until Gate 1 has data.

- **Done (unreleased):** four missed-meeting bugs, see CHANGELOG *Unreleased — 2026-09-27*.
- **Next:** ship, then collapse *Waiting on the owner* into one 15-minute checklist that
  doubles as the Gate 1 overnight run; pull the journal. Then a "synced N min ago" line on home.
- **Rejected, with reasons:** ~~Foundation Models deciding to *skip* an alarm~~ (reversed by the
  owner 2026-12-24 for Smart arming only, see below), a database (no bug traced to
  UserDefaults), a global auto-arm default (work busy blocks would all ring; alarm fatigue),
  more screens, travel-time alarms, Control Center control, join-meeting button.
- **Feature scout (2026-12-12):** 25 apps and repos; ranked shortlist at
  https://claude.ai/artifact/VZZfVt8JWXRsdqXuyRW62J, re-checked weekly by a scheduled scout.
  Built from it (merged to `main` in PR 26, 2026-12-13): pause until a date, alarm-moved notice,
  Android ring hardening and Direct Boot re-arm, dead-code cuts. **Not yet checked on a phone.**
- **Smart arming (built 2026-12-12, experimental, off by default; not yet tried on a phone).**
  Since 1.0.5 (owner, 2026-12-24) the on-device LLM decides for every event the user has not set,
  whatever the default alarm is: a wrong "no" is now a silent meeting. Fail-open limits are in
  `SmartArming.swift` and the CHANGELOG. iPhone: Apple Foundation Models. Android: CALarm's fine-tuned Gemma 3 1B
  from the repo release `model-gemma3-1b-calarm-v2` (576 MB, SHA-256 in
  `SmartArmingModelSource`). Owner's rules: LLM only, no keyword rules; same answers on both
  platforms (scores in `scripts/smart-arming-eval/results/report-holdout.md`).
  To check on device: turn it on with a default alarm set, confirm the download on
  Android, rows show a sparkle and the reason ("left off: …" when silenced), arming a left-off
  event by hand sticks, turning it off brings the default alarms back, S10e speed (1.6 s/event on the Mac CPU). Retrain with
  `scripts/smart-arming-eval/finetune.sh`, then `finetune_rules.sh`, when the shared rules change.
- **Merged 2026-12-13 in PR 27 (not yet on a phone; Mac mini: iOS 432 tests, Android 221 tests, builds and lint pass):** ring again if unanswered (iOS: a backup alarm at
  ring + 3 + N min for the 8 soonest rings, cancelled by Stop/Snooze; Android: 3-min ring then one
  re-ring), arm every occurrence (`calarm.seriesOverrides`), Next alarm widget (iOS adds the App
  Group `group.com.calarmapp.calarm` to the app and widget: the first release archive must register
  it; if `-allowProvisioningUpdates` with the API key can't, add it once in the developer portal),
  five original alarm sounds (`scripts/generate-alarm-sounds.py`). Check on device: a custom `.caf`
  plays through AlarmKit, the backup ring never fires after Stop, the widget advances while the app
  is closed.
- **Later:** Siri `ClockIntent` wiring, board-style pass on event detail and Settings
  de-duplication. Owner decisions pending: delete `apps-script/` + `backend/`, pre-1.0 storage
  migrations, the vibrate-fallback cleanup.

---

## The plan

Three gates, in order. **Each can invalidate an entire branch of the work**, which is why
they come before more code. The evidence behind each is in [RESEARCH.md](RESEARCH.md).

### Gate 1 — Does AlarmKit fire reliably on this phone? (PASSED 2026-12-02)

**Result:** the owner's Share log for 2026-11-26 to 12-02 (build 20261003.1408) shows about 38
alarms, each dismissed 1 to 47 s after its ring minute, none missed, including 1 AM and 4 AM
rings. The journal records dismissals, not fire times, so "on time" is inferred, and lock or
charge state was not logged. The owner accepted it as a pass. The same log exposed the
cold-launch Google bug fixed in build 20261202.1703.

The dominant risk. A production dataset of ~13,000 firings shows 10–15% landing in the
wrong window, and the late-firing report covers iOS 27.0 RC.

Harness: arm ~10 alarms across a day and **overnight on a locked, uncharged phone** — the
condition every report points at. The alarm journal (shipped in build 1332) records
intended versus actual.

Constraints the harness must respect, all discovered in research:

- `alarmUpdates` is **in-process**. It cannot observe a fire on a phone where calarm has
  been killed since midnight. Reconcile **on next launch**, which `AlarmJournalStore` does.
- `try? AlarmManager.shared.alarms` **cannot distinguish "framework broken" from "nothing
  scheduled"**. Hence the durable intent ledger.
- AlarmKit **silently deletes spent one-shot alarms**. Disappearance is normal, not a miss.
- AlarmKit **rejects `schedule` for a UUID it already holds** — cancel before re-scheduling.
- **Cancelling a ringing alarm silently ends the wake-up**, so a naive "reconcile everything
  on launch" pass is dangerous — launch-during-ringing is a likely state.
- `maximumLimitReached` is real. Budget alarm slots.

Check two cheap unknowns in the same run: whether any alarm armed *before* the iOS 27
upgrade is silently dead (FB21273655), and AlarmKit's practical scheduling horizon and
concurrent-alarm ceiling. Beacon shipped *"improved alarm persistence for events further
than 1 month away"*, so a real horizon problem exists.

- **Fires reliably** → proceed. Freshness is the real problem and the plan holds.
- **Reproduces** → stop and fix the alert layer first. `preAlert: 1` is already shipped;
  next would be verifying the widget extension's entitlements, then a redundant pre-alarm
  notification. Sync work moves to the back.

**No open-source project computes `actualFireDate − intendedFireDate`. Gate 1 is original
work.**

### Gate 2 — Can a Notification Service Extension arm an alarm while the app is dead? (~1 afternoon)

**Answered 2026-12-21: no.** An Apple WWDR engineer says AlarmKit is not supported from a
Notification Service Extension; a developer saw `.notDetermined` and `Code=1` there with an
authorized app ([thread/863185](https://developer.apple.com/forums/thread/863185), RESEARCH.md
§ What runs your code while the app is force-quit). Take the **No** branch below. The widget
extension (question 3) is untested but the same reasoning likely applies. The original
questions are kept for the record:

Compile-time is proven clear — there are zero `iOSApplicationExtension, unavailable` markers
in AlarmKit's interface, and a real `schedule()` call typechecks under
`-application-extension`. Three runtime questions remain:

1. Does `AlarmManager.shared.schedule()` succeed inside an NSE? Distinguish **throws**,
   **silently no-ops**, and **works** — watch Console for `alarmd`, `apsd`, and the
   extension process.
2. Does `authorizationState` resolve for an extension caller? `NSAlarmKitUsageDescription`
   lives in the *app's* Info.plist. If the NSE reports `.notDetermined` while the app
   reports `.authorized`, the path is dead.
3. Same two questions for the **widget extension**, which given AlarmKit's structural
   coupling to a widget may be the intended call site.

Prerequisite: **App Groups**, since a shared container is the only sanctioned NSE↔app IPC.
Set file protection to `.completeUntilFirstUserAuthentication` or container writes fail on a
cold-booted locked phone.

- **Yes** → complete solution; a calendar change re-arms alarms with the app never opened.
- **No** → the visible push still delivers a tappable "your schedule changed" banner and the
  app re-arms on tap. Most of the value, a fraction of the work.

### Gate 3 — Stand up the Worker and measure edit-to-buzz (~2 hrs)

Single-tenant Worker, personal Google account. **First action, before any code:** one
`events.watch` call against a `*.workers.dev` URL, to settle whether Google accepts it.

Then measure the full chain — calendar mutation → webhook → OAuth refresh → `events.list` →
JWT sign → APNs → device — and confirm <60s. **Log each hop separately**, since the two
Google round trips are the suspect, not the webhook. Run it ~100 times across a day.

**Nobody has published this number. It would be the first public data.**

---

## After the gates

1. **Short-horizon arming** (24–48h) plus a visible "synced N min ago". Highest value per
   hour in the project, no infrastructure, nothing that rots, and no gate depends on it.
2. Rip out GoogleSignIn/AppAuth; point at the Worker read endpoint.
3. Push handler + APNs device-token registration.
4. Whatever gate 1 forces on the alert layer.
5. **Swift 6 migration.** `SWIFT_VERSION` is 5.0. Existing warnings show what is coming:
   four isolation errors in `AlarmAppIntents.swift` and four captured-`self` errors in
   `GoogleAuthManager.swift`.
6. **App Groups.** Done 2026-12-13 (PR 27): the app and widget extension both carry
   `group.com.calarmapp.calarm`, used by the Next alarm widget. Gate 2 can reuse it.
7. **Wire the two Siri schemas.** `AppSchema.ClockIntent`'s `DismissAlarmIntent` and
   `SnoozeAlarmIntent` map onto intents calarm already has. Close to free.

## Owner actions, not agent actions

These need credentials or console access an agent should not have:

- ~~Consent screen "In production"~~ — External, In production, verified.
- ~~`REVERSED_CLIENT_ID` URL scheme~~ — done 2026-09-23 via `Config/Calarm.xcconfig`.
- **Google branding:** `parthchandak.info` is verified in Search Console for parth.chandak02@gmail.com (Domain property, via Cloudflare, 2026-09-27). **Never delete its `google-site-verification` TXT records.** Site: `calarm.parthchandak.info` (GitHub Pages, Cloudflare CNAME, DNS only).
- **Delete the old "CALarm iOS" client** in project `useful-field-497119-k5` once sign-in works on device. The `calarmapp-ios` consent screen is already In production.
- ~~Google data-access verification~~ — **verified** (Verification Center shows branding and
  data access verified, seen 2026-10-03). Submitted 2026-09-27; the 2026-09-29 review failed
  only the privacy policy, fixed with a data-protection section in `docs/privacy.html`.
  No more unverified-app warning and no 100-user cap. Keep the scope set unchanged: adding
  a sensitive scope means re-verifying. Demo video (Unlisted)
  `https://www.youtube.com/watch?v=1O6eJmY1BPc`.
- **Cloudflare account** — existing or new? Free tier suffices.

## Open questions

1. **Does the multi-user pivot come back?** The Worker survives it; per-user Apps Script
   deployments do not. Cheaper to know before the Worker is written.
2. **Given the competitive field, is the goal still to build this?** Six apps shipped this a
   year ago. The honest case for yes: almost none of them do push, and the reconciliation
   problem that consumed Beacon's entire first year is exactly what a server-side change
   feed solves. The honest case for no: KeyAlarm is $0.99. See
   [RESEARCH.md § Competitive landscape](RESEARCH.md#competitive-landscape).
3. **What should the visible push say?** A visible push is mandatory for the NSE to run, so
   its text is the only lever left. It should say *what changed* — information the alarm
   itself cannot carry. Note the tension: a banner plus an alarm is two interruptions for
   one meeting.
4. **The name `Calarm` is already taken on the App Store.** Matters only if this ever ships
   publicly.

## Known local environment problems

- **`Simulator.app` is missing from this Xcode install**, and the simulator MCP integration
  reports Xcode "not selected" even though `xcode-select -p` prints the path it asks for.
  Consequence: an agent on this machine can build and run tests but **cannot drive the UI or
  verify anything visual**. Repairing the Xcode install would remove that blind spot.
- *Superseded 2026-12-19: the Mac mini now runs Xcode 27.3 (macOS upgraded).* Was: **`macmini-remote` is on macOS 26.5.2 with Xcode 26.6.** Xcode 27 needs macOS 26.6+, and
  FileVault is on, so the macOS update's restart could strand the machine at the unlock
  screen without physical or Screen Sharing access. Deferred until someone can reach it.
  On 2026-12-02 Xcode had vanished from it entirely; 26.6 was reinstalled with `xcodes`
  (no Simulator runtimes, by the owner's choice: the Mac mini ships with `SKIP_SIM_TESTS=1`).
  The same day its SSD was found renamed to `\`, breaking `~/projects`; renamed back.
  Four stale Simulator runtime images remain under `/Library/Developer/CoreSimulator/Volumes`.
  **Deadline:** `asc validate` reports that from April 2027 uploads must use the iOS 27 SDK
  (Xcode 27), which this Mac mini cannot run until macOS reaches 26.6+ [VERIFY against
  Apple's upcoming-requirements page].
- **The `asc` API key's role cannot read `/builds/{id}/betaGroups`** — returns 403. Verify
  TestFlight distribution via `internalBuildState` instead, which is the state TestFlight
  actually gates on.
