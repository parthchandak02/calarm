# Changelog

What changed, when, and why. Newest first.

Format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/). This project has
no public releases yet, so entries are grouped by **TestFlight build** rather than by
semantic version — the build number is the only identifier a tester can see, and it is
stamped into `CURRENT_PROJECT_VERSION` by `scripts/stamp-build-version.sh`.

Every entry names the commits behind it. Prefer reading the commit messages for detail;
this file exists so an agent can see the shape of the project's history without running
`git log` and reconstructing intent from subject lines.

**When you change something, add an entry here.** See [AGENTS.md](AGENTS.md) for the rule.

---

## Build 20261228.0219 — 2026-12-27

1.0.8.

### Fixed

- **Both: Smart arming rings for medicine reminders.** The criteria said to skip personal reminders,
  so Apple's model silenced 7 of 15 medicine events ("Take blood pressure medication"). "Medicine
  doses" is now on the arm list: none of the 15 is silenced on either model (Apple refuses to answer
  one, so the default alarm stays). Apple rings a few more ordinary events: accuracy on the 126
  events is 81%, from 84%, with no more must-ring events missed. The Android model already rang for
  all 15 and is otherwise unchanged. Cases are in `scripts/smart-arming-eval/medicine.jsonl`.
- **`criteriaVersion` is part of `inputKey`**, so an old "no" stops silencing after the update and
  is asked again. Raise it on both platforms whenever the criteria change.

---

## Build 20261227.1203 — 2026-12-27

The owner's three open choices from the 2026-12-24 code review, as 1.0.7.

### Changed

- **Android: nothing goes to Google backup any more.** `allowBackup` is off and
  `data_extraction_rules.xml` also excludes phone-to-phone transfer (Android 12+). The backup
  held event titles, which the privacy page rules out, and restored calendar IDs that mean
  something else on another phone. Settings no longer carry over to a new phone.
- **Android: calendars hidden in the phone's calendar app are listed** in Settings → Calendars,
  marked and off until switched on (`CalendarSelection`). They used to be missing without a word.
  Hidden calendars the phone does not sync are still left out: they hold no events. iOS has no
  such setting to read, so nothing changes there.
- **Both: darker accents in light mode** (`onLight`), at least 4.5:1 on the background and
  surface, checked by a test; they were 1.2 to 3.1. Dark mode, the widget, the Live Activity and
  notifications keep the bright colours.

### Added

- **`play_upload.py --listing` sends the Google Play title and descriptions** from
  `android/play/listing/`. It refuses while a release is in review: the API's default would
  cancel that review.

---

## Build 20261225.1825 — 2026-12-25

### Added

- **Android: your own rules for Smart arming**, now on (`FOLLOWS_RULES`). The new model
  (`model-gemma3-1b-calarm-v2`, `finetune_rules.sh`) follows 95% of the 82 rule cases, from 57%;
  the iPhone's follows 88%. It rings for a few more ordinary events (84% right on the holdout, from
  89%; still none missed). A phone with Smart arming on downloads it by itself over Wi-Fi and drops
  the old one; the default alarm rings until then.
- **Android: a rule must hold on its own to silence an event.** From a list, the model sometimes
  picked a rule about something else. A silencing rule is now asked about again alone, and if it
  does not hold the others are tried without it (`SmartArming.checkRules`). A rule the model wrote
  out with a word changed still counts (`matchRule`).

## Build 20261224.2006 — 2026-12-24

### Added

- **iPhone: your own rules for Smart arming** (owner's request, 2026-12-25). Settings → Alarms, under
  Smart arming: type "Never ring for lunch", at most 10. Only the model reads them; there is no
  keyword matching. They go last in the session's instructions (`SmartArming.instructions(rules:)`),
  where Apple's model followed 88% of 82 synthetic cases against 70% in the prompt
  (`scripts/smart-arming-eval/rules_eval.py`). Changing a rule reopens every answer
  (`rulesKey`): what was left off rings by default until it is asked again, and this is the one case
  where the model may take back an alarm it set, though never one whose ring time has come. An alarm
  set by hand still wins.
- **Android: the same, built but hidden** (`SmartArmingModelSource.FOLLOWS_RULES`). Its model followed
  57% and ignored nearly every "never ring" rule; a fine-tune is under way (`finetune_rules.sh`).

### Fixed

Found by a review of the whole code base, seven agents by area (owner's request, 2026-12-24).

- **iPhone: alarms could stay unset after two syncs overlapped.** A cancelled reschedule saved its
  fingerprint as if it had finished, so the next pass skipped the alarms it never reached.
- **iPhone: opening CALarm before Google had signed in undid the 1.0.3 moved-meeting fix** and
  could announce "removed" for alarms still set. The baseline now keeps the rings of any source a
  sync could not check (`RemovedAlarmPolicy.unverified`), and nothing is rescheduled before the
  first load. Google sign-in is also retried when the app comes to the front.
- **iPhone: disconnecting a source, or turning all its calendars off, left its alarms ringing**
  with no row to turn them off.
- **iPhone: the ring-again backup ignored the chosen sound; Dismiss on a sync error did nothing.**
- **Android: the check before each ring could silence a meeting that was still on**, when one
  occurrence had been edited or answered, or another tool had re-created the event
  (`RingCheck.matches`).
- **Android: a failed or suddenly empty calendar read cancelled every alarm.** Alarms and
  remembered settings are now kept, as on iPhone.
- **Android: one moved occurrence of a repeating meeting lost its alarm** (it gets its own event
  ID there); it is now matched by series.
- **Android: the alarm screen kept the first meeting when a second one rang**, and stayed open
  after the sound ended. It follows the ring now, and the replaced meeting counts as unanswered.
- **Android: "Turn all alarms on" armed declined meetings; alarms armed over two days ahead were
  never reported missed; a failed sync stopped change detection until the app was opened.**
- **Both: a copy declined on one account beat the same meeting accepted on another**, so nothing
  rang. **A one-off meeting moved by more than a day lost its alarm.** **"Every occurrence" was
  forgotten after 30 days**, so for every quarterly meeting; it is now kept for 400.
- **Auto-ship:** a merge touching many files could be read as "no app code" and never ship
  (SIGPIPE under `pipefail`); it waits while any version is in review, not only the one on `main`;
  a Google Play failure no longer stops the iPhone release; record commits rebase before pushing.

### Changed

- **Less text, on both platforms** (owner's request, 2026-12-25). Smart arming's reason is one line
  in the schedule: `SmartArming.shortReason` keeps the first part of a reason over 18 characters
  when it is shown, and the event page has all of it. The prompt is unchanged, so decisions are too.
  Its Settings text is two sentences, its status is `10 armed · 5 left off · checked Fri 8:47 AM`,
  and the decision list stays closed until asked for. Other footnotes in Settings, event detail and
  the empty states were cut to what the labels and tiles do not already say.

## Build 20261224.1529 — 2026-12-24

### Added

- **Smart arming shows what it did, on both platforms.** A sparkle and the model's reason sit
  under each event it armed or left off (the owner chose this over a tap-for-why sheet and a
  header list, 2026-12-24), and the event page adds when. Settings → Alarms lists its decisions,
  what is still to check, or why there is nothing to decide. Wording is pure and shared:
  `SmartArmingReport`. Starts 1.0.5.

### Changed

- **Smart arming decides whatever the default alarm is.** It used to look only at events with no
  alarm, so with any default set it did nothing. Owner's call (2026-12-24): the toggle alone
  decides. A yes rings at the default's time (10 minutes when the default is OFF); a no is
  silent. Fail-open limits: the default rings until the model has answered, when it fails or is
  unavailable (iOS) or deleted (Android), when the event changed since (`droppingStaleSkips`), and
  for events shared only as busy; an event whose alarm is about to ring or has rung is not asked
  about. Skips saved by older versions promised to change nothing, so they are asked again
  (`maySilence` is nil). Measured on the holdout set, Apple's model missed 1 of 37 events that
  should ring, the Android model 0 of 37.

### Fixed

- **Smart arming could silence two kinds of event it had not really judged** (found in review
  before 1.0.5 shipped). A "no" about an event that was edited while the model was thinking was
  applied to the edited one (`SmartArming.current` now drops it). Events with a hidden title were
  only recognised on free/busy-only calendars connected through Google sign-in; now placeholder
  titles ("Busy", "Untitled", "(No title)", "Private appointment") count on every source, and
  Android also checks the calendar's free/busy access level. Android's parser no longer reads an
  echoed "SKIP|ARM" as a no.

## Build 20261223.0332 — 2026-12-21

### Added

- **CALarm says when an update is out, on both platforms.** Checked once a day when the app
  opens; a banner sits above the schedule and a line in Settings while the phone is behind.
  Closing the banner hides it for a day. iOS asks Apple's public lookup endpoint
  (`AppUpdateChecker`) and links to the App Store, the only route iOS allows. Android uses
  Google Play's in-app updates, flexible flow (`AppUpdater`): the download runs behind the
  app and installs when the user taps Restart. Why these: RESEARCH.md § In-app update prompts.
  New dependency `com.google.android.play:app-update`; the privacy page describes both checks.
- **Restart waits for a close alarm.** With a ring sounding or under 10 minutes away, Android's
  Restart says so instead: an app being updated cannot ring.
- **Play listing no longer claims "no internet access"**, untrue since the smart-arming
  download (1.0.2). The file is fixed; the live listing is edited in Play Console.

### Fixed

- **Android: a sync in the last two seconds before a ring cancelled it.** The ring counted as too
  soon to set, so it dropped out of the plan and its live alarm was cancelled. Opening the app,
  the hourly sync or a calendar change could trigger it. Rings due within seconds are now left
  with the OS (`AlarmPlanner.Plan.inFlight`).
- **Play upload sign-in times out after 60 s** (`scripts/lib/play_upload.py`). The token
  request had no timeout; one stalled connection on 2026-12-19 hung the auto-ship run and
  held its lock, so nothing shipped for hours and no failure issue opened.
- **Auto-ship's failure report names the repository for `gh` (`-R`)**, so it no longer reads
  `.git` on the external SSD and waits on the same macOS prompt; a failed run now files its
  issue instead of hanging.
- **Auto-ship runs its Python helpers with Apple's `/usr/bin/python3`.** The 2026-12-19
  hang was a macOS privacy dialog, "python3.15 would like to access files on a removable
  volume", waiting unanswered on the Mac mini: a background job's Homebrew Python could
  not read the release clone on the external SSD. Apple binaries are exempt, and Homebrew
  upgrades would keep re-asking.
- **App Store keywords no longer repeat the name and subtitle** (Apple's validate warning).
  "calendar", "alarm", "meeting" and "countdown" are indexed from the name and subtitle
  already; the freed space holds outlook, standup, Dynamic Island and Live Activity. Goes
  out with the next version's metadata. The other warning, no iPad screenshots, does not
  apply: the app is iPhone-only (`TARGETED_DEVICE_FAMILY = 1`).
- **`ship.sh release` waits for WAITING_FOR_REVIEW** for up to two minutes. Apple reads
  READY_FOR_REVIEW for a few seconds after a submit, so the 1.0.3 release reported a failure
  (issue #33) after it had gone through, and auto-ship did not record the commit as shipped.

---

## Build 20261219.1449 — 2026-12-19

### Fixed

- **A meeting moved or cancelled while CALarm was closed rang at its old time (iOS).** Occurrence
  IDs embed the start time, so a move gives the meeting a new ID and leaves its old alarm an
  orphan. `ScheduleStore.reload` found removed IDs only by diffing against the events in
  memory, which are empty after a cold launch or a background refresh, the very syncs that
  see a change made on the web. Nothing was cancelled, `reconcileOrphanAlarms` keeps future
  orphans on purpose, and the old alarm rang, while the 1.0.2 change notice said it would
  not. Now the stored baseline of armed rings (`AlarmChangeNotifier.baseline`, which gained
  start and end times) stands in for memory, both for cancelling (`RemovedAlarmPolicy`) and
  for carrying an armed setting to the moved occurrence (`EventContinuity`). Absence is
  trusted only from a source that fetched this sync, and not from one that came back empty
  after holding two or more events, so an offline or failed fetch still cancels nothing.

### Added

- **Android checks the calendar right before ringing.** `AlarmReceiver` asks the provider
  whether each meeting in a calendar ring still starts within a minute of the armed time
  (`RingCheck`). Only when every one is moved, cancelled or deleted does it stay quiet, post
  an "Alarm changes" notice and re-sync; a failed query, a locked phone, snoozes, re-rings and
  test rings all ring. iOS cannot do this: AlarmKit runs no app code before a ring.
- **Support page: why an alarm rang for a moved meeting**, and the Background App Refresh
  setting that keeps iOS current. Site marker bumped to iOS 1.0.3 / Android 1.0.3.

---

## Build 20261214.1548 — 2026-12-14

### Added

- **What's new after an update, and a changelog in Settings (iOS and Android).** After an
  update, a small dismissible card under the schedule header says "Thanks for updating to
  1.0.2", lists the first two headlines and links to the rest; closing it or opening the
  notes stores the version under `calarm.whatsNew.lastSeenVersion` (same key on both), so it
  shows once per version. A fresh install sees nothing; someone updating from a version
  without this feature (permissions asked or settings saved, the tips' returning-user test)
  sees the current version's notes, and skipped versions are shown together. Settings →
  *What's new* lists every version. The one source is `Calarm/WhatsNew/whats-new.json`
  (newest first, optional `platforms` per version or note): iOS bundles it through the
  synchronized `Calarm/` group, Android packages it as an asset (`sourceSets.main.assets`),
  and `scripts/whats-new.sh` writes `fastlane/metadata/en-US/release_notes.txt` and
  `android/play/release-notes/en-US.txt` (≤ 500 chars, headlines) from it; `ship.sh auto`
  runs that before submitting. Rules in `WhatsNew` (Swift) and `core/WhatsNew.kt` with tests
  on both, including one that parses the shipped file. Android goes to versionName 1.0.2
  (versionCode 2) so both apps key the notes on the same version.
- **Choose the alarm sound (iOS and Android).** Settings → Alarms → *Sound* now offers System
  default plus five sounds made for CALarm (Beacon, Klaxon, Chime, Pulse, Rise), with a
  Preview button that plays the choice quietly for at most 3 s. Android also offers PHONE,
  which opens the phone's alarm-tone picker. The sounds are original, synthesized by
  `scripts/generate-alarm-sounds.py` (stdlib Python; 44.1 kHz 16-bit mono loops, 14–15 s), so
  they carry no third-party licence: bundle `.caf` (linear PCM) on iOS, played through
  AlarmKit `.named(...)`; `res/raw` `.wav` on Android. Both store the id under
  `calarm.alarm.sound`. Vibrate still plays nothing, whatever is chosen. On iOS a change
  reschedules armed alarms (the stored signature becomes `ring:<id>`; the system sound keeps
  `ring`, so existing alarms are not churned). On Android the sound is read at ring time and
  falls back from the choice to the phone's alarm tone, the default alarm, the ringtone, then
  the generated beep. Unverified on device: that AlarmKit plays a bundled 15 s `.caf`.
  (c492e97, c947256, 78473c2)
- **Ring again if unanswered (iOS and Android).** Settings → Alarms → *Ring again if
  unanswered*: OFF / 2 / 5 / 10 min, default 5, key `calarm.alarm.reRingMinutes` on both. A
  calendar ring nobody stops or snoozes rings once more at ring + 3 min + the gap; a snooze,
  the test alarm and the re-ring itself never re-ring. Activity log: "rang again: <title>".
  **Android** (f9ef4dd): with it on, a ring sounds 3 min instead of 10, then
  `AlarmRingService` sets one `rering|` ring the gap later (like a snooze: journaled, kept
  across reboots); off keeps the single 10-minute ring. **iPhone** (9400391): AlarmKit has no
  ring timeout and does not tell the app a ring went unanswered (an alerting alarm waits for
  Stop or Snooze, [forums 852856](https://developer.apple.com/forums/thread/852856)), so each
  of the soonest 8 rings gets an alert-only backup alarm at that time, cancelled by the Stop
  and Snooze intents and by disarming, moving or removing a ring still to come. It catches a
  ring silenced without either intent (side button while locked, the lock-screen-touch bug
  FB24407814) and one left ringing. Backups are armed after every ring and stood down when a
  ring is refused, so they never take a ring's slot under AlarmKit's undocumented limit.
  Unverified on device.

- **Arm every occurrence of a repeating meeting (iOS and Android).** Event detail for a
  repeating event has a *Repeats* section: *Every one* arms the whole series with this
  event's alarms (the default if it has none), *Only this* disarms the series and keeps the
  alarms on this occurrence alone. An occurrence's own choice still wins, so turning one off
  in an armed series skips just that one (the list reads `skipped`, and *Ring for this one
  again* or the square hands it back to the series). Declined occurrences stay silent unless
  armed by hand or Settings rings declined meetings. Series IDs, namespaced by source:
  EventKit `eventIdentifier` of a repeating or detached event (`eventkit:`), Google
  `recurringEventId` (`google:`), Graph `seriesMasterId` (`outlook:`, now requested in
  `$select`), Android `EVENT_ID`, or `ORIGINAL_ID` for an exception (`android:<calendar>:`).
  Stored under `calarm.seriesOverrides` on both platforms, kept while the series appears and
  30 days after it was last seen. Rules in `SeriesArming` (Swift and Kotlin) with tests on
  both. (4d5e843, 0d4c0c4)
- **Next alarm widget (iOS and Android).** Shows the next armed ring (title, ring time, a
  countdown in the system's own ticking timer), "Paused until …" while alarms are paused, and
  "No alarms armed" otherwise; tapping opens the app at that event. Board look, like the Live
  Activity. iPhone (`ba373fa`): WidgetKit, Home Screen small and medium (medium also lists the
  next two rings) and Lock Screen rectangular and inline. After every reschedule the app writes
  the upcoming rings (up to 16) and any pause to the new App Group `group.com.calarmapp.calarm`
  (`NextAlarmSnapshot`) and reloads the widget only if that changed; the widget's timeline has an
  entry at each ring, so it moves on with the app closed. Further than a day out it shows the
  ring's day instead of a timer. Android (`6c3fe4e`): Jetpack Glance 1.2.0, small and medium,
  published after every sync and refreshed at each ring; the countdown is a system
  Chronometer.
- **Smart arming, experimental (iOS and Android).** Settings → Alarms → *Smart arming*, off by
  default. An on-device language model reads each upcoming event you have not touched (title,
  calendar, time, length, attendees, your RSVP, repeats, free/busy, and your last ten hand
  choices) and may **arm** it with the default alarm; it can never disarm anything, your own
  choices always win, declined meetings stay silent, and any error, refusal or 20 s timeout
  changes nothing. Auto-armed rows read "AI · reason". Runs in the foreground after a sync, at
  most 12 events per run. Both platforms use word-for-word the same rules (a test fails if
  they drift). iPhone: Apple Foundation Models, offered when Apple Intelligence is available.
  Android: CALarm's fine-tune of Gemma 3 1B (int4, 576 MB) on LiteRT-LM (`litertlm-android`
  0.18.1, CPU, greedy), offered on phones with 4 GB RAM, downloaded once on Wi-Fi from the
  repo's `model-gemma3-1b-calarm-v1` release and checked against its SHA-256; this is the
  Android app's first INTERNET permission, used for that download only. The owner chose an
  LLM over keyword rules and Gemma on every Android phone over Gemini Nano (2026-12-12).
- **Smart-arming eval kit** (`scripts/smart-arming-eval/`): 126 synthetic events with expected
  answers, harnesses for Apple Foundation Models, Gemma (Ollama, MLX, LiteRT-LM) and the open
  Laya decision model, and `compare.py` (accuracy, arm recall, agreement, kappa). Holdout
  (even ids, never tuned or trained on): Apple 88% / caught 97%; stock Gemma 3 1B 70%, 71%
  agreement with Apple (kappa 0.18); **fine-tuned Gemma 89% / caught 100%, 84% agreement
  (kappa 0.56)**, measured on the shipped .litertlm. Fine-tune: LoRA with MLX on 3,000
  generated events labelled by Gemma 3 4B (never by Apple's model), converted with litert-torch
  (`finetune.sh`). Laya was ruled out for phones: int8 ONNX fell from 70% to 56%.

- **Pause all alarms until a date (iOS and Android).** Settings → Alarms → *Resume on* a date,
  then *Pause alarms*. Rings before that day are held back; rings from that day on stay
  scheduled, so the pause ends by itself even if CALarm is never opened. Per-event arming is
  untouched. The home board reads ALARMS PAUSED with the resume date. Key
  `calarm.alarm.pausedUntil` on both (`AlarmPause`). From the 2026-12-12 feature scout (Go
  Time, Calerto, Today Planned have it).
- **A quiet notice when a calendar change moves or removes an armed alarm (iOS and Android).**
  Each sync compares its rings with the last sync's (`AlarmChangeSummary`); a move of a minute
  or more, or a ring that will no longer happen, posts one silent notification and always goes
  to Settings → Status. Changes the user made in the app are not reported. Settings → Alarms →
  *Tell me when an alarm moves* (default ON, key `calarm.alarm.notifyAlarmChanges`). iOS asks for
  provisional notification permission only when there is a first change to report, so there
  is no new launch prompt. From Beacon 1.0.4/1.1.4.
- **Android: a ring can no longer fail silently.** If the alarm sound will not load, CALarm
  tries the default alarm and ringtone, then plays a generated beep (`AlarmTone`), and logs it.
  It takes transient audio focus while ringing, and rings quietly (with vibration) when the
  phone is already on a call. Pattern from AOSP DeskClock's `AsyncRingtonePlayer`.
- **Android: Status warns what could keep an alarm from being heard** (`RingHealth`): alarm
  volume off or low, vibrate-instead on, and battery optimisation, with a button for the
  system request and steps for Samsung and Xiaomi. Red warnings also show on the schedule.
- **Android: alarms re-arm after a reboot before the phone is unlocked** (Direct Boot,
  `LockedBootReceiver` + `BootPlan` in device-protected storage). Before, an overnight reboot
  meant no ring until the phone was unlocked (Fossify Clock #17). Before unlock the ring uses
  safe defaults: sound on, 5-minute snooze, no journal writes.

### Removed

- About 650 lines of dead code and stale release docs: unused App Intents (`OpenAlarmApp`,
  `PauseAlarmIntent`, `ResumeAlarmIntent`), `AlarmScheduler` forwarders and unused members,
  unused Android helpers (`InMemoryStore` moved to tests), the fastlane lanes that bypassed
  `ship.sh` (`build_release`, `release`, `precheck_metadata`, `bump_build`),
  `APP_STORE_CHECKLIST.md`, `scripts/capture-screenshots.sh`, unused `deploy-lib.sh` functions,
  `docs/app-store/PRIVACY_POLICY_OUTLINE.md`. The `herdr-remote-build` skill now teaches `hc`.

### Added (Android parity)

- **Android reaches feature parity with the iPhone (for the version after 1.0.0).** Audited
  every iPhone feature on 2026-12-11 and ported the missing ones: a moved or re-created meeting
  keeps its alarm (`EventContinuity`, with the last sync's occurrences stored); a ring that never
  fired or rang out unanswered reads `missed` on its row and in Status (`AlarmJournal`); Settings →
  Status shows an activity log by day with *Share log*, missed alarms and scheduling failures, and
  a failure banner shows on the schedule; changing the default alarm offers *Change N events* /
  *Only new events*; Alarms → Do Not Disturb → VIBRATE (Android has no Focus filter for other
  apps, so this follows Do Not Disturb and Modes as a whole); Look → *Use each calendar's
  colour* tints the countdown and alarm notifications, with a preview; tapping the countdown
  notification or the status bar's next alarm opens the event, with *Event unavailable* when it
  is gone; first-run tips and *Show tips again* (skipped for returning users); a "Today's
  schedule" launcher shortcut; Calendars → *Add a calendar account*; the empty list links to
  calendar choice; the test alarm says whether it was set. New tests: `EventContinuityTest`,
  `AlarmJournalTest`, `ActivityLogTest`, `DefaultAlarmChangeTest`, `TipsAndSoundTest`.
- **iPhone: Island → OFF.** Android's countdown setting had OFF and the iPhone's did not. OFF
  hands every alarm to AlarmKit alert-only, the shape later alarms in a sequence already use.
  The test alarm still shows its card, so Alarm timing can measure it.
- **iOS: tests for everything that decides whether a meeting rings.** The audit of
  2026-12-10 found AlarmKit scheduling, the schedule edits, sync failures, sign-in, Stop and
  Snooze and the widget untested, and `scripts/test-logic.sh` running only 3 of 28 test files.
  Now 323 tests in 33 files, all of them run by `test-logic.sh` on macOS with no Simulator.
  How: `AlarmEngine` (pulled out of `AlarmScheduler`, which is now a thin AlarmKit adapter)
  makes every scheduling decision against `AlarmControlling`, which tests fake; the Stop and
  Snooze intents call `AlarmEngine.stop`/`snooze`; `EventAlarmEditor` (pulled out of
  `ScheduleStore`) owns toggle, add/remove alarm times, bulk on/off and default changes;
  `GoogleCalendarService`, `OutlookCalendarService` and `MicrosoftAuthManager` take their auth,
  network and token store as parameters (the UIKit sign-in sheet moved to
  `OutlookWebSignIn.swift`, Google's `connect(presenting:)` to `GoogleAuthManager.swift`);
  the widget's words moved to `LiveActivityPresentation`, `FlapLayout` to its own file.
  New `AlarmEngineTests`, `EventAlarmEditorTests`, `CalendarSyncFailureTests`, `SignInTests`,
  `LiveActivityPresentationTests`. `test-logic.sh` now picks sources by import and runs every
  test file. No behaviour change intended.
- **README and website show Android and the App Store listing.** The README links the live
  App Store page, adds a Google Play "coming soon" badge and an *On Android* section with the
  Play screenshots; the site's home page adds an *On Android too* section, a "coming soon to
  Google Play" note beside the App Store button, and says the calendar stays on your *phone*.
  Support notes the Android app is coming. Switch "coming soon" to a Play link once the listing
  is live.
- **Android 1.0.0 release setup.** Version 1.0.0 for the first Play upload, a `staging` build
  type (the shrunk release build under `com.calarmapp.calarm.staging` with the debug key, to test
  on a phone beside the real app), and the Play listing text and graphics in `android/play/`.
  The upload key lives outside the repo, in `~/.config/calarm-android/` on the Mac mini.
- **Android: tests for the alarm path that was untested.** `RingPlan` (pulled out of
  `AlarmScheduler.replaceAll`) decides which rings and countdown cards to set, which card shows
  now, and which old keys to cancel, so a deleted or moved meeting can no longer keep a ring
  without a failing test. `CalendarRows` (pulled out of `CalendarRepository`) is the row filter:
  all-day, cancelled, ended and switched-off calendars are dropped, declined and untitled
  meetings kept. New `RingPlanTest`, `CalendarRowsTest`, `AlarmGroupingTest`, `ScheduleEventTest`.
- **Website release check.** `scripts/check-site.sh` (`ship.sh site`) checks the Pages site
  and App Store description against the app: local links, store URLs, the minimum iOS,
  every calendar service the code calls named on every page, and a
  `calarm-site-reviewed` marker in `docs/index.html` that must name the current iOS and
  Android versions. `ship.sh release` refuses while it fails, `ship.sh doctor` warns, and
  `.github/workflows/site.yml` runs it on PRs, on `main` and weekly against the live site.
  `calarm-site-sync` skill for the review; PR template with a website line.
- **Open source release.** MIT `LICENSE`; `.github/CONTRIBUTING.md` (build both apps, bring
  your own keys, PR rules); README covers Android, Outlook, signing a fork and the key
  templates; `Config/Google.local.xcconfig.example` and `Config/Microsoft.local.xcconfig.example`.
- **`.githooks/pre-commit`** refuses credential files (`.p8`, `.jks`, `.env`,
  `keystore.properties`, `*.local.xcconfig`, …) and staged lines that look like private keys
  or API secrets. Enable with `git config core.hooksPath .githooks`.
- **Privacy policy covers Android** (`docs/privacy.html`): what the Android app reads (phone
  calendars, read-only), what it stores, and that it makes no network requests, for the Google
  Play listing.
- **Android: where Outlook calendars come from.** Settings → Calendars explains that Outlook
  events reach CALarm once the Outlook app's *Sync calendars* is on (PR 18, `57a4e90`).

### Changed

- **Website and App Store text mention Outlook** (home page, a support section for
  connecting and disconnecting Outlook, the App Store description for the next version). The
  new check found them missing; site marked reviewed for iOS 1.0.1 and Android 0.1.0.
- `.gitignore` also covers Android and Apple signing material (`*.jks`, `*.keystore`,
  `keystore.properties`, `*.p12`, `*.mobileprovision`, `google-services.json`, …) at any depth.
- SECURITY.md: private vulnerability reporting, what to rotate if something leaks, and the
  2026-12-07 audit of every branch's full history (nothing found).

## Build 20261206.1131 — 2026-12-03

### Added

- **Outlook calendars.** Settings → Calendars → Connect Outlook Calendar signs in with a
  Microsoft account (Outlook.com, Hotmail, Microsoft 365) and reads events read-only from
  Microsoft Graph (`Calendars.Read`), alongside iOS calendars and Google. Per-calendar
  toggles, declined meetings, sync errors in the banner and Settings → Status, and a lapsed
  sign-in keeps the last events instead of cancelling their alarms. The same meeting seen
  through Google, Outlook and iOS rings once (Google wins, then Outlook, then iOS). Sign-in is
  PKCE in `ASWebAuthenticationSession` with no new dependency; the refresh token is in the
  Keychain. **Hidden until a client ID is configured** with
  `scripts/setup-microsoft-oauth.sh`; needs an Entra app registration first.
- **`scripts/test-logic.sh`** runs pure-logic unit tests on macOS with `swift test`, no
  Simulator, for the Mac mini.
- **Android app, first build** (`android/`, not part of any iOS build). Native Kotlin and
  Jetpack Compose. Ports the pure rules (offsets, occurrence IDs, per-event overrides,
  declined meetings, dedupe, busy twins, one ring per minute, board text) with 45 JVM tests;
  reads calendars from Android's `CalendarContract`, schedules with
  `AlarmManager.setAlarmClock`, and rings through a full-screen alarm notification. Re-arms on
  calendar changes, hourly and after reboot. Alarm timing, lock-screen ring and silent-mode sound checked on a Galaxy S10e.
- **Android alarms ring in silent mode.** First device test (Galaxy S10e) showed the alarm card
  with no sound: a notification's sound obeys the ringer. A foreground service now plays the
  alarm on the alarm stream, looping with vibration until Stop, Snooze or ten minutes.
- **Android countdown notification**, the Live Activity's counterpart: a silent chronometer
  card counting down to the next ring, from 5 minutes before by default. Plus Android CI
  (`.github/workflows/android.yml`) and optional release signing from a gitignored
  `keystore.properties`.
- **Android looks like the iOS app.** The schedule is the same departure board (Geist Pixel
  flip tiles, mono titles, lit arm squares), and the event screen, add-alarm sheet and
  board-style Settings follow the iOS screens, compared side by side on the S10e.

### Changed

- **Website redesign** (calarm.parthchandak.info, GitHub Pages from `docs/`). The landing
  page now uses the app's own look: a live flap-board countdown in Geist Pixel, the real
  screenshots, how it works, and an App Store link in place of "Coming soon". Support was
  rewritten around the app's real settings; the privacy policy is restyled with its text
  unchanged (Google's verification links to it). One shared `docs/assets/site.css`.

## Build 20261203.1030 — 2026-12-02

### Changed

- **Release pipeline: one command each for TestFlight and the App Store** (b94ce28).
  `ship.sh version`, `ship.sh release` and `ship.sh status` are new; `release` replaces
  the ten hand-run `asc` and fastlane commands of the 1.0 submission. Every failure from
  the 2026-12-02 ships is now fixed in the library (locale, `asc` key symlink and
  telemetry, stale gems) or caught by doctor with its fix (missing Xcode, a backslash in
  the repo path). `SKIP_SIM_TESTS=1` now compiles the tests instead of skipping them.

- **Declined meetings no longer ring by default.** An event you declined (your own RSVP:
  EventKit `participantStatus == .declined` for the current user, Google attendee
  `self: true` with `responseStatus: declined`) still shows, labelled `declined`, but its
  default alarm is suppressed. Arming one by hand rings it (stored as `ringWhenDeclined`
  on the event), and Settings → Alarms → Declined meetings → RING restores alarms for all
  of them. "Turn all on" skips declined meetings. Owner's request: declined work meetings
  were still ringing. A deliberate exception to the fail-open rule, recorded in AGENTS.md.
  11 tests.

## Build 20261202.1703 — 2026-12-02

### Fixed

- **Google alarms no longer vanish at cold launch.** The first sync ran before GoogleSignIn
  restored the session, so Google read as signed out, its events counted as removed and
  their alarms were cancelled; nothing re-synced when sign-in landed, so they stayed gone
  until the next calendar change (owner's log: `SYNC ios 35` with no Google part, Status
  `google 0` while Connected). The store now re-syncs when sign-in completes, and a sync
  that cannot reach Google keeps the last Google events armed while Google is still wanted
  (`ScheduleEventSourcePolicy.retainedGoogleEvents`, 3 tests). The log reads
  `google kept N (signing in)` when that happens.

## Build 20261202.1610 — 2026-12-02

No user-facing changes. First build after the Mac mini lost Xcode; shipped with
`SKIP_SIM_TESTS=1` (tests compiled, not run).

### Fixed (release pipeline)

- **Signing needs no Apple ID in Xcode.** The doctor's Release probe now passes the App
  Store Connect API key, as the archive already did; a reinstalled Xcode has no account
  and failed with "No Accounts" (8ffe7dc).
- **Export no longer fails with "Copy failed".** Xcode's packaging rsync started Homebrew's
  rsync 3.x as its server, which rejects `--extended-attributes`; the export now runs with
  `/usr/bin` first on PATH (688773e).

## Build 20261003.1408 — 2026-10-03

No user-facing changes recorded.

## Unreleased — 2026-12-03

### Changed

- **Website redesign** (calarm.parthchandak.info, GitHub Pages from `docs/`). The landing
  page now uses the app's own look: a live flap-board countdown in Geist Pixel, the real
  screenshots, how it works, and an App Store link in place of "Coming soon". Support was
  rewritten around the app's real settings; the privacy policy is restyled with its text
  unchanged (Google's verification links to it). One shared `docs/assets/site.css`.

## Unreleased

### Changed

- **App Store prep: iPhone only, no data collected.** `TARGETED_DEVICE_FAMILY` is now `1`
  (there were no iPad screenshots or iPad testing, and iPad can be added later but not
  removed). `PrivacyInfo.xcprivacy` declares no collected data types: it listed
  `…Calendars`, which is not an Apple data type, and Email, but both stay on the device and
  the privacy policy already says so. The calendar permission string drops an unprovable
  "faster Google sync" claim. Store metadata rewritten: description (8 days, not 7),
  keywords, promotional text, marketing URL, copyright, categories, and review notes with the
  real Settings path and why Sign in with Apple does not apply. Stale release notes removed;
  a first version takes none.
- **Privacy policy states how Google user data is protected.** Google's verification review
  (2026-09-29) failed the policy on "does not specify any data protection mechanisms for
  sensitive data". `docs/privacy.html` gains a *How we protect your data* section (HTTPS only,
  OAuth tokens in the Keychain via the Google Sign-In SDK, sandboxed storage under iOS Data
  Protection, no backend, read-only scope), a retention section that says what Disconnect
  deletes, and the no-AI/ML-training affirmation Google asks Workspace API apps for.

## Build 20260929.1707 — 2026-09-29

### Changed

Owner feedback, 2026-09-29:

- **Changing the default alarm offers to apply it to armed events.** A per-event setting
  outlives the default, so events armed under an earlier default (or the 10-minute fallback
  when the default was Off) kept ringing at −10m after the default became 1. After a change,
  Settings → Alarms asks "Use … everywhere?" and, on confirm, gives every upcoming armed event
  the new default as its only alarm (`DefaultAlarmChange`, the owner's choice over only
  events on the old default). Choosing "No alarm" never offers: it would disarm meetings.
- **The Look row shows the theme instead of naming it:** a square in the accent colour and a
  sun, moon or half-circle for Light, Dark or System.
- **No rule under the next-alarm countdown.** The first day header draws its own right below.

Compiled with `build-for-testing` (no Simulator); 2 new unit tests, not run.

## Build 20260929.1602 — 2026-09-29

### Fixed

- **The next-alarm board shows only real rings.** Owner report, 2026-09-29: a 4:00 meeting
  armed at −10m rang on time at 3:50, but the board read `18:39:43` a minute before, and
  `09:48` after the ring, counting to the meeting start. The start was a fallback in
  `ScheduleEvent.nextAlarmDate` for an event whose alarms had all rung; nothing rings then.
  The board now picks the next ring itself every second (`DepartureBoard.nextRing`), so it
  moves to the following alarm the moment one rings, and measures against the clock rather
  than the `TimelineView` entry date. The list highlighted the right event in the same frame,
  so the 18h reading was the board alone; the stale entry date after a stretch in the
  background is the inferred cause (the reading matches 3:50 counted from 9:10:17 PM the
  night before), not proven on device.

### Changed

- **`SKIP_SIM_TESTS=1 ./scripts/ship.sh beta`** ships without the Simulator test run, for when
  the Mac cannot spare the disk or RAM. This build used it, after a `build-for-testing`
  compile of the app and tests; the 194 unit tests did not run.

## Build 20260928.1333 — 2026-09-28

### Added

- **Settings → Status lists every armed alarm with the sound it will play** (`VIB`, `RING`,
  `TEST`), soonest first. A sound is fixed when an alarm is scheduled, so an alarm that has
  not caught up with the current vibrate setting shows in red as *not updated yet*. The line
  under it names the current mode and what asked for it (`vibrate · focus`).
- **Share log** on Settings → Status exports build, checks, armed alarms and the full
  activity log as timestamped plain text, so a test run can be read off the phone.
- RESCHED log lines name the sound mode (`4 alarms · vibrate · setting · next 9:55`), and a
  Focus change that reaches CALarm without a running store says *not applied until CALarm
  opens*.

## Build 20260927.1620 — 2026-09-27

### Fixed

Four reliability bugs found by a multi-agent review (UX, engineering, features, adversarial),
each able to cost a meeting or corrupt Gate 1 data:

- **A started Google meeting no longer loses its snoozed or ringing alarm.** The Google path
  kept only events with `startDate >= now`, so the first reload after a meeting began dropped
  it and `cancelRemoved` cancelled its alarm mid-snooze. Google now keeps in-progress events,
  as EventKit already did (`GoogleSyncPolicy.isInWindow`), and `cancelRemoved` never cancels
  an alarm that is ringing or inside its hold (`AlarmSchedulingHelpers.survivesEventRemoval`).
- **A disarmed alarm no longer shows as missed.** `terminate()` wrote no journal entry, so an
  alarm removed by `cancelUndesiredAlarms` read as unobserved, then missed. It now records
  `.cancelled`, and the reconciler honours only a cancel *before* the intended fire, so
  cleanup after an unanswered ring still leaves the miss visible.
- **A failed Google fetch no longer strands stale data.** Sync tokens were saved before the
  window fetch that depended on them; a failure spent the delta and later passes read
  "nothing changed". Tokens are now committed only after success, the fetch is single-flight
  (a calendar toggled mid-fetch triggers a fresh one), and the window is refetched hourly so
  days rolling into the 8-day horizon appear without an edit.
- **An armed meeting keeps its alarm when its ID changes.** Occurrence IDs embed the start
  time, so a move, a Focus Block Creator re-insert or an EventKit↔Google swap produced a new
  ID that fell back to the default ("No alarm"). `EventContinuity.carriedSettings` moves an
  armed setting to the same underlying event (within 24h) or the same title in the same minute.
  Only armed settings travel, so a wrong match adds a ring rather than silencing one.

19 new unit tests (190 total).

### Changed

- **Playbook for Google's OAuth demo video** (`docs/app-store/GOOGLE_OAUTH_DEMO.md`): checkout,
  simulator recording, a font-free ffmpeg edit (tested), the verification justification text
  and submission steps. Written for a machine other than the Mac mini.
- **Site moved to `calarm.parthchandak.info`.** GitHub Pages now serves `docs/` on the
  owner's domain (Cloudflare CNAME, DNS only, so GitHub issues the certificate). Homepage,
  privacy and support URLs in fastlane metadata and `ios-app.config.sh` follow. Google OAuth
  branding rejects a shared `github.io` host as not owned.
- **Google sign-in moved to its own Cloud project, `calarmapp-ios`.** The iOS client lived in
  a personal project that also held Gmail, Drive and Chat access; Google verifies a consent
  screen's scopes together, and Gmail is restricted, which would have forced a paid security
  assessment. The new project has only the Calendar API, no billing, no keys or service
  accounts. Raw client plists are now gitignored.
- **README rewritten as a pitch.** Icon hero, fresh screenshots from screenshot mode, a
  Dynamic Island and Lock Screen illustration drawn from the widget's layout and pixel font,
  a comparison with calendar notifications and Clock alarms, and developer detail folded
  away. Assets in `docs/assets/readme/`.

## Build 20260926.1356 — 2026-09-26

### Changed

Owner UI feedback, 2026-09-26 (code landed inside `15a22ce` by a concurrent session; spacing
follow-up in the commit after it):

- **Test alarm popup states the real ring time.** The button said 16s and the popup said
  "about 8 seconds". 16s is correct under an Island window (`.fixed(+8)` + 8s pre-alert rings
  at +16); 8s only under ALL. Both now read `AlarmScheduler.testAlarmExpectedRing(lead:)`.
- **Calendars footer names the window:** "upcoming events in the next 8 days", computed from
  `recommendedCalendarFetchDays`. Counts now cover only events not yet started in both sources.
- **Turn all on / turn all off per source** (Google and iOS) on the Calendars page. Any Google
  calendar on/off change now forces a full re-fetch; the incremental path kept events from a
  calendar just switched off and could miss one just switched on.
- **Appearance changes apply instantly, including the open Settings sheet.** Going back to
  System left the sheet in the old scheme under `.preferredColorScheme`; the window's
  `overrideUserInterfaceStyle` is set instead.
- **Day headers are flap date tiles** on an opaque band ("TODAY" + SAT 26, today lit in the
  accent), chosen by the owner from three options. The old translucent chip ghosted the rows
  scrolling under it.
- **Next-alarm board is only the countdown.** The title and "Rings … · starts …" line repeated
  the first row of the list.
- Design rules from owner feedback are now in the `calarm-ios-ui-design` skill.

- **Live Activity on Apple Watch and CarPlay shows the meeting.** The widget opts into the
  `.small` activity family, so those surfaces get state, title and countdown instead of the
  compact Island's lit square and digits.
- **Minimal Island is a draining ring**, not a static square, per HIG (minimal shows live data).
  Two CALarm countdowns sharing the Island are now distinguishable. Paused shows a dimmed ring.
- **Missed alarms are shown.** An alarm whose time passed with no ring, stop or snooze seen
  reads `missed` (red) on its event row and appears under Settings → Status → *Missed alarms*
  for 24 hours. It means AlarmKit did not fire, the alarm rang unanswered, or it was dismissed
  by a path that skips the stop intent. Built from the existing alarm journal
  (`AlarmJournalReconciler.missed`), after Nedaa's pattern.
- RESEARCH.md: Live Activity surfaces, the Island opt-out (there is none) and AlarmKit
  presentation edge cases; STATUS lists the device checks nobody documents.

## Build 20260926.1256 — 2026-09-26

### Changed

- **One ship script.** `scripts/ship.sh` is the only entry point; its steps are functions in
  `scripts/lib/pipeline.sh`. A TestFlight ship used to chain seven scripts four levels deep
  (`ship-testflight.sh` → `ship.sh beta` → `release.sh` → `stamp-build-version.sh`, plus
  `ios-doctor.sh`, `add-testflight-internal-group.sh`, `asc-build-id.sh`, `record-build.sh`),
  and the upload, tester step and verification disagreed about which build they meant. Now:
  `ship.sh beta` ships; **`ship.sh finish <build>`** resumes anything after the upload (it is
  what had to be done by hand twice on 2026-09-25/26); `ship.sh doctor`, `stamp`, `metadata`,
  `screenshots`. The ship command is now `ship.sh beta` (AGENTS.md § Owner's setup).
- **`ship.sh beta` no longer discards local work.** The old wrapper ran `git reset --hard`,
  safe only on the release Mac; it now refuses if anything but the build stamp is uncommitted.

### Removed

- `ship.sh all` and `build`, `preflight-release.sh` and `verify-asc-api.sh` (their checks moved
  into `doctor`: export-encryption key, placeholder URLs, tester group ID, jq), and the broken
  fastlane `upload_beta` lane.

### Fixed

- **TestFlight testers get the build that was just uploaded, every time.** App Store Connect
  drops leading zeros from build numbers (`20260926.0204` is listed as `20260926.204`), so the
  old exact-string match never found a build stamped before 10:00 and the tester step fell back
  to `--latest`, the *previous* build while Apple was still processing. The lookup now matches
  numerically, returns only processed builds, and assigns by build ID; it waits up to 30 min
  and then says to run `ship.sh finish <build>` instead of guessing. `ASC_TIMEOUT` defaults to
  90s (the default timed out twice).

## Build 20260926.0204 — 2026-09-26

No user-facing changes recorded.

## Build 20260925.1515 — 2026-09-25

### Added

- **First-run tips.** New installs get Apple TipKit tips that point at the real controls,
  one at a time: arm square → tap a row → bell → gear, plus an inline tip on the calendar
  access screen. Each tip disappears once its action is done (or on its ×). Anyone who has
  used CALarm before (a permission already asked, Google connected, or any saved preference)
  skips them. **Settings → Show tips again** brings them all back without a relaunch.
  Styled with CALarm's fonts and theme (`Calarm/Views/CalarmTips.swift`).

- **The Live Activity now appears only shortly before each alarm** (Settings → Alarms →
  *Island · min before ring*: ALL / 10 / 5 / 2, default 5). Every upcoming alarm gets its own
  window instead of the next one counting down for hours: it is scheduled `.fixed(ring − L)`
  with a pre-alert of L, which on device starts the card at ring − L and rings at the ring
  time (`CalarmShared/LiveActivityWindow.swift`). Windows are clipped to the previous ring so
  cards never overlap. ALL keeps the old behaviour exactly. On a device that follows Apple's
  documented timing instead, alarms would ring L early, never late; the test alarm measures
  which (it now rings at ~16s with a lead set, *Early · 8s* if the device follows the docs).

### Changed

- **The alarm permission prompt waits for the first armed alarm**, not app launch. The arm
  tip explains it first. Any reschedule with an armed event (bulk arm, event detail, a default
  offset) and the test alarm also ask, so no armed alarm is left without permission.
- **Vibrate means vibrate only: the ringing fallback is gone.** Owner's rule: exactly one ring
  per chosen offset (an event at 12:45 with −1m rings at 12:44 only). The fallback a minute
  after an undismissed vibration was a second ring, and it could ring after a dismiss: while
  vibrating, a just-fired alarm still anchored it, and a reschedule in that minute re-created it
  after the stop intent had cancelled it. Every reconcile now cancels fallbacks left by earlier
  builds, including those of events no longer listed; the stop and snooze intents still cancel
  them for one release.

### Fixed

- **Snoozing could silently cancel the snooze**, in ring mode too. A snoozed alarm is no longer
  in the upcoming schedule, so the app's AlarmKit observer cancelled it as undesired. The snooze
  intent now records when the snooze ends (`Key.snoozedUntil`), and cleanup holds the alarm
  until 60s after that, so a second snooze survives too (keyed to the first ring it was
  cancelled at 9:06 after a 9:00 ring). A ringing alarm is held five minutes past the ring or
  the snooze it follows, and a short event no longer ends its own snooze or ring
  (`AlarmSchedulingHelpers.shouldEndWithEvent`).
- **A missing stored ring time made cleanup read a window's card time as its ring time** and
  cancel it early. The fallback reading is now fixed date + pre-alert, and stored ring times are
  no longer pruned when reading AlarmKit's alarms throws.
- **A forced reschedule under a second before an alarm cancelled it** without replacing it; the
  too-soon check now comes first.
- **An alarm that already rang is not re-armed for the same fire date** (`Key.rangFireDates`),
  so if a device follows Apple's documented timing a window alarm rings early once, not twice.
- **Live Activity digits drifted off their tiles and truncated (`44:5…`).** Geist Pixel's
  digits are proportional (a `4` is 40% wider than a `1`) with no tabular figures, and the
  system draws the timer as one string. The Lock Screen and expanded Island digits are now SF
  Mono (owner's pick); labels stay pixel. Cells size from the widest digit, rounded up.
- **The compact Island was wider than Apple's 230pt compact width at 10 min or more left.** The
  compact timer drops its tiles and tracking and sits 2pt from the camera. iOS widens the
  leading side to match the trailing, so each point saved there saves ~1.75pt of pill.
  Simulator harness: dropping tiles measured 237 → 225pt at 45 min; the margin change is unmeasured.
- **A failed read of AlarmKit's alarms made the reschedule cancel and recreate everything**,
  ringing alarms included. It now leaves them armed and reports a failure so it retries.
- **A snooze recorded the setting's length, not the alarm's**, so changing the snooze while an
  alarm rang made cleanup cancel the snooze before it re-rang.

## Build 20260924.2243 — 2026-09-24

### Changed

- **The next-alarm countdown flips like a real split-flap board.** Each tile is two halves:
  the old top half falls forward on the midline hinge and the new bottom half lands with a
  small settle, darkening as each turns edge-on (500 ms, `FlipTile`). Reduce Motion swaps
  without motion. Tuned by the owner in `notes/ui-redesign/flip.html`.
- **Live Activity tiles look mechanical when still:** a lighter upper flap, a darker lower
  one, a hinge gap and a drop shadow. They cannot flip: iOS ticks the timer text itself.

### Fixed

- **The Live Activity countdown was blank on device.** In build 2129 the Lock Screen card was
  an empty black box and the compact Island showed no time while counting down or paused;
  only the ringing state drew. `FlapTimer` set its font with `Font(UIFont)`, which the
  widget renderer does not draw; it now uses `.custom`, as every view that rendered does.
- **The compact Island stretched into a long pill.** `FlapTimer` gave the timer text
  `.fixedSize()`, and timer text asks for the width of the longest value it could show. It is
  now framed to its tiles' exact width, as the pre-2129 countdown was. Regression from 241078d.
  The compact Island's leading side is the lit square instead of the title, which cost ~64pt
  and truncated anyway (owner's call).

## Build 20260924.2129 — 2026-09-24

### Changed

- **The Live Activity and Dynamic Island are a flight board.** The countdown is Geist Pixel
  digits on split-flap tiles with HRS / MIN / SEC under them on the Lock Screen, pixel labels
  (`STANDUP · 9:00 AM`, `RINGS 8:50 AM`, `SNOOZED`, `PAUSED`), a black card, the title in the
  compact Island and a lit square as the minimal Island. The widget now bundles its own copy
  of the font. Option B of three mocked in the owner's `notes/ui-redesign/live-activity.html`.

## Build 20260924.2104 — 2026-09-24

### Changed

- **The next-alarm countdown is a full flight board**, `DD:HH:MM:SS` with DAYS / HRS / MIN /
  SEC under each pair, flipping every second (was `MM:SS` or `H:MM` with a unit).
- **Day headers pop:** white pixel text on a flap tile, a size below the countdown.
- **Settings is tinted** with a wash of the accent from the top, so it reads as a different
  place from the schedule. The nav bar is transparent there so the wash runs under it.

### Fixed

- **Screenshot mode lost its demo schedule** a beat after launch: the real calendar status
  arrived and replaced the faked full access, and foregrounding reloaded real (empty) data.

## Build 20260924.2036 — 2026-09-24

### Changed

- **Settings is a departure board.** The custom four-tab bar is gone. Settings opens at half
  height on four lines that show their current state: *Alarms −10m · 5m · ring*, *Calendars
  3 of 5 · Google*, *Look*, and *Status all good / N issues*. Each pushes to its own page:
  - **Alarms:** flap tiles replace ~15 list rows, with a plain-English summary sentence.
  - **Calendars:** one line per calendar with the lit square and its upcoming event count.
  - **Look:** a live row and Island preview, accent squares, and appearance tiles.
  - **Status:** an activity log, newest first: `RESCHED`, `SYNC`, `RANG`, `SNOOZED`,
    `DISMISSED`, `FOCUS`, `TEST`, `FAIL`. Current problems are pinned on top as `NOW` lines
    with their fix, and the raw checks are one dim line at the bottom. The log is new
    (`ActivityLog`, on-device only, 7 days, repeats within 10 minutes collapse). The owner
    picked it over the verdict layout.
  The 8-second test alarm sits on the root and Status. Chosen from options mocked in the
  owner's `notes/ui-redesign/settings.html` (2026-09-24).

### Fixed

- **iOS calendar colours were never read.** `CalendarSummary.colorHex` held a description of
  the colour components rather than a hex string; it now uses `CalendarColor.hexString`.

---

## Build 20260924.1948 — 2026-09-24

### Changed

- **The schedule is a departure board.** One split-flap countdown to the next ring replaces
  the banner, NEXT capsule and tinted row that all said the same thing. Each event is one line
  (time, title in SF Mono, short offset like `−10m`, a lit square that glows when armed, with a
  haptic). Day headers read `TODAY · WED 24`; started events dim. Toolbar buttons are Liquid
  Glass. Chosen from five directions (owner, 2026-09-24).
- **The default accent is amber `#FFB000`** (was orange); Amber moved first in the picker.
  A chosen accent is kept.

### Fixed

- **Switching every iOS calendar off read all of them.** `filteredCalendars()` fell back to
  "every calendar" when nothing was left on, so with all 20 off the phone still loaded 37
  EventKit events and could ring for calendars the owner had turned off. All off now reads
  none, as the switches say.
- **The test alarm rang at ~16s instead of 8s.** It was deliberately `.fixed` plus a pre-alert
  to probe AlarmKit's timing; the device has answered (*Late · 16s*, RESEARCH.md), so it now
  uses countdown mode like the Live Activity alarm and rings on time.
- **RESEARCH.md's whole AlarmKit section had been deleted** by the edit that removed the
  employer section (`858f891`), a slice that ran to the wrong `---`. Restored.

---

## Build 20260924.1743 — 2026-09-24

### Changed

- **The ship script is generic.** `scripts/ship-on-mini.sh` is now `scripts/ship-testflight.sh`:
  it runs on any Mac holding the signing identity, at the Mac or over SSH, and unlocks the
  keychain only when needed (always over SSH). The owner's machine and exact command live in
  one place, AGENTS.md § Owner's setup.
- **History rewritten (force-pushed 2026-09-24).** Old revisions no longer carry the ASC key
  ID, tester-group ID, `/Users/…` paths, the work email, or employer policy and tool names
  (those lines read `[redacted]`); every commit is authored and committed by the owner's
  personal address. **All commit hashes changed**; the ones quoted in this file were remapped.
  Details and how to update a clone: SECURITY.md. The employer notes moved to the gitignored
  `notes/`.
- **No personal values in scripts.** The ASC key ID default in `configure-credentials.sh`
  (now discovered from `~/Keys/AuthKey_*.p8`), the tester-group ID default in
  `add-testflight-internal-group.sh` (now required from `fastlane/.env`), the team ID in
  `.env.example`, and `/Users/...` paths in the icon scripts and two docs are gone.

---

## Build 20260924.1518 — 2026-09-24

A three-way audit (docs, code review, build/config) after the day's builds.

### Fixed

- **The vibrate fallback was cancelled the moment its vibration started.** Desired alarms
  were built from future fire times only, so once the vibrating alarm fired, its fallback was
  "undesired" and the reconcile its own alerting triggered cancelled it. Alarms that fired
  within the last minute now still anchor their fallback (`AlarmSoundPolicy.fallbackFireDate
  (anchor:upcomingFireDates:now:)`).
- **Snoozing a vibrating alarm left the post-snooze vibration with no fallback.**
  `SnoozeAlarmIntent` now moves the fallback to snooze end + 60s
  (`AlarmScheduler.moveFallbackAfterSnooze`), and reconcile leaves a fallback alone while its
  vibrating alarm is ringing or snoozed.
- **An orphan could be cancelled against an alarm that would never ring.** The duplicate check
  counted fallbacks and alarms about to be cancelled; it now counts desired primaries only.
- **A Focus change could be lost to suspension.** `applyFocusVibrate` awaits the reschedule.
- **The list could hide the busy block responsible for an alarm** when its titled twin had
  alarms off. It now stays unless the twin also rings.
- Settings → Status showed "Unknown" for a calendar permission not yet asked.
- `ship.sh all` still used the broken fastlane `upload_beta` lane; it now uses `release.sh`.
- `ship-remote.sh` rebases the stamp commit before pushing, so a push to `main` during the
  build no longer strands the mini.
- **Shipping is one command, `ssh -t macmini-remote '~/projects/calarm/scripts/ship-on-mini.sh'`.** `scripts/ship-on-mini.sh` updates
  itself from `main`, prompts for the keychain, ships, waits for `IN_BETA_TESTING` in ASC before recording anything, and `scripts/record-build.sh`
  writes the build into STATUS and CHANGELOG, so no agent follow-up is needed. Timed steps,
  full log in the mini's `build/logs/`. The short-lived local wrapper `scripts/ship-remote.sh`
  is gone.

### Added

- Privacy manifest declares `SystemBootTime` (`35F9.1`) for the alarm journal's
  `systemUptime`.
- `reference-photos/` is gitignored.

### Removed

- All ten `origin/cursor/*` branches (2026-08-12..21), at the owner's request; `main` is the
  only branch. Nine held unmerged commits, unreviewed. Final tips, for recovery while GitHub
  still has the objects: `alarm-persistence-countdown-fix-b61b` 052ad9f, `calendar-live-activity-color-ece7` 09dc63e, `consolidated-release-86bd` 0779934, `dynamic-island-width-fix-597e` 4aef4e7, `google-calendar-sync-b61b` 4cdedbf, `ios-ui-design-skill-597e` 0b4e1f3, `p0-ui-fixes-b7e6` 0779934, `review-fixes-ece7` 9ab74c3, `settings-tabs-design-597e` c64e210, `testflight-ship-aec2` 3ec54e6.

### Changed

- Docs and skills brought in line with the day's code: the ship flow is
  `scripts/ship-on-mini.sh`, orphan and signature semantics, vibrate-mode known problems,
  Google sign-in confirmed on device.

`CalarmTests` — 102 passing (4 new).

---

## Build 20260924.1447 — 2026-09-24

### Added

- **Vibrate instead of ringing.** Settings → Alarms → Alarm sound, or automatically while a
  chosen Focus is on (Settings → Focus → a Focus → Focus Filters → CALarm, via
  `CalarmFocusFilter`). A vibrating alarm uses the bundled silent sound
  `calarm-silence.caf`; AlarmKit has no vibrate-only option. **A ringing fallback follows one
  minute later** unless the vibration is dismissed or snoozed (the stop and snooze intents
  cancel it by `AlarmSchedulingHelpers.fallbackAlarmID`). A fallback that would land on
  another alarm's minute is dropped; that alarm's own fallback covers it. The test alarm uses
  the current sound mode, so it doubles as the vibration check.
  `CalarmTests/AlarmSoundPolicyTests.swift` — 4 tests. `73032a3`

---

## Build 20260924.1342 — 2026-09-24

### Changed

- **Alarms in the same minute ring once.** The same meeting reaches the app through several
  calendars under different titles — "Busy" from the work calendar's free/busy share next
  to the titled invite, a flight from both Flighty and Gmail — so title-and-minute dedup never
  paired them, and each rang 2s after the last. `AlarmGrouping` now merges every alarm firing
  in the same minute into one AlarmKit alarm titled "First + N more"; titled events lead busy
  blocks. No event is hidden from alarming. The 2s collision stagger is gone. Each alarm's
  scheduled title is stored (`Key.alarmTitles`) so a group gaining a member reschedules.
- **The schedule hides a busy-only block when a titled event starts the same minute.** List
  only; the block still counts towards the grouped alarm. `ScheduleEvent.isBusyOnly` is new.

### Fixed

- A row whose reminder had passed said "Reminder passed" twice.

`CalarmTests/AlarmGroupingTests.swift` — 4 tests; `ScheduleEventSourcePolicyTests` — 3 more.
`e4e9434`.

### Changed (tooling)

- Ship with `./scripts/ship-remote.sh`, which commits the build stamp to `main` (`a4d6f47`).
  Stamps: 1342 `2ae2fb7`, 1447 `a2b14bd`.

---

## Build 20260924.1039 — 2026-09-24

Stamp not committed to `main`; this build predates `ship-remote.sh`.

### Fixed

- **Every alarm rang twice, back to back.** When a meeting's occurrence ID changed — EventKit
  events swapped for their Google copies once Google sign-in returned events, the Focus Block
  Creator re-inserting an event, or a reload cancelled before `cancelRemoved` finished — the
  old AlarmKit alarm became an orphan, and `reconcileOrphanAlarms` kept every *future* orphan
  until it fired, alongside the new alarm for the same meeting. An orphan is now cancelled
  when a managed alarm fires within 30s of it; orphans at their own time are still kept, so
  a meeting briefly missing from a fetch still rings. The orphan pass also runs after each
  reschedule, once the replacement exists, and `cancelRemoved` no longer stops on task
  cancellation. `78b1a08` `CalarmTests/AlarmSchedulingHelpersTests.swift` — 2 tests.

---

## Build 20260923.1426 — 2026-09-23

### Added

- **Google Calendar sign-in is wired end to end.** iOS OAuth client "CALarm iOS" created in
  project `useful-field-497119-k5` (consent screen already *In production*, External, so no
  7-day token expiry; unverified, so a warning screen and a 100-user cap). The sign-in
  callback scheme — the missing `REVERSED_CLIENT_ID` in `CFBundleURLTypes` that meant sign-in
  had never completed — now comes from `$(GOOGLE_REVERSED_CLIENT_ID)`, set by the committed
  `Config/Calarm.xcconfig` and overridden by a gitignored `Config/Google.local.xcconfig`.
- `scripts/setup-google-oauth.sh <client plist>` installs the plist and writes that local
  xcconfig; run once per building Mac. `ship.sh doctor` warns when it has not been run.
  `4cd7e9f`

### Fixed

- **Google calendars subscribed after first sign-in were hidden.** Same allow-list bug as the
  EventKit filter in build 1613; now a deny-list with a migration.
  `CalarmTests/GoogleCalendarPreferencesTests.swift` — 4 tests.

---

## Build 20260923.1106 — 2026-09-23

A phantom countdown: at 9:50 the lock screen counted down a 9:00 event toward 10:14:54, a
time with no event. No snooze was pressed, and no offset of a 9:00 event lands on 10:14:54;
the fixed fire date (8:59) *plus* the pre-alert does.

### Fixed

- **The Live Activity alarm rang late by its own pre-alert.** It was `.fixed(fireDate)` with
  `preAlert` = seconds until fire. Apple documents that as counting down *to* the fixed date;
  on device it behaved as counting down *from* it. It is now a countdown-mode alarm
  (`schedule: nil`), which starts now and rings after `preAlert` under either reading. This
  is also the likely root of the "stuck countdown" hours-late fires patched in `813c3cb`.
  `2a44b76`
- **Opening the app killed a real snooze.** Countdowns past their fire time were cancelled
  after 60s; the grace is now snooze length + 60s.
- **The Dynamic Island countdown was wider than needed.** Width now follows time remaining
  at render — 28pt under 10 min, 38pt under an hour, 58pt above. It still cannot shrink
  mid-countdown; AlarmKit does not re-render between state changes.

### Added

- Live Activity shows **"Starts 9:00 AM"**, or **"Snoozed · starts 9:00 AM"**, so a
  countdown that outlives its meeting explains itself.
- Paused Live Activity shows the time left instead of the bare word "Paused".
- iOS 27: a width-limited Island (landscape) shows an icon instead of digits.
- **Settings → Status → Alarm timing** reports when the 8-second test alarm actually rang
  (~8s on time, ~16s means iOS starts `.fixed` countdowns at the fixed date).
- `CalarmTests/CountdownPresentationTests.swift` — 8 tests.

### Changed

- The iOS 27 width-limited check compiles only under Swift 6.4. The release Mac runs Xcode
  26.6, whose SDK lacks it, and the first ship attempt failed its Release build. `4261c91`
- `ship.sh beta` runs the unit tests once. The `| xcbeautify || xcodebuild test` fallback
  re-ran the suite whenever xcbeautify was missing — which it is on the release Mac — or a
  test failed.

### Removed

- The widget's `isActivityExpired` check. It read the clock only at render, and Live
  Activities have no timeline, so it could never hide anything on time.

---

## Build 20260922.1613 — 2026-09-22

Two user-reported bugs, both found to have real causes rather than cosmetic ones.

### Fixed

- **The per-calendar filter hid calendars it had never seen.** It stored an *allow-list*,
  so a calendar subscribed after the list was written — or one whose EventKit identifier
  changed on an account resync — was absent from the list and silently excluded from the
  schedule. Now stores the calendars you switch *off*, with a migration that inverts any
  existing allow-list. Anything unrecognised defaults to visible. `b04f698`
- **The Dynamic Island countdown stretched the pill.** The compact region asked for a flat
  58pt regardless of format; `m:ss` needs 38pt, so the digits sat ~31pt short of the pill's
  right edge. Width is now derived from the format, and the format from the countdown's
  *total* duration rather than the time remaining at render — the widget body renders once
  and the system animates the digits from there. `dd6d82c`

### Added

- Settings → Calendar reports how many calendars are switched off and offers a one-tap
  reset. The Events-loaded diagnostic reports enabled-of-total (`4/9 cals`). `b04f698`
- `CalarmTests/CalendarFilterPreferencesTests.swift` — 6 tests covering the deny-list
  semantics and the allow-list migration, including the case where EventKit has not
  answered yet. `b04f698`

---

## Build 20260922.1501 — 2026-09-22

Deploy-pipeline repair. Three separate defects, all with the same signature: a green
success message and a build that reached no tester.

### Fixed

- **`release.sh` exited non-zero after a successful upload.** `find build/export` fails
  under `set -euo pipefail` when the directory does not exist — and with
  `destination: upload` xcodebuild writes no IPA, so it never does. The script died before
  reaching the branch that handles exactly that case, taking every chained step with it.
  `bc2f4cb`
- **`ship.sh beta` used the broken path.** It called `fastlane ios upload_beta`, which
  builds through gym; gym never received the App Store Connect API key auth that
  `release.sh` passes to xcodebuild, so it failed with *No Accounts / No signing
  certificate iOS Distribution*. Now calls `./release.sh`. `bc2f4cb`
- **Group assignment raced App Store Connect processing.** `asc builds add-groups --latest`
  resolves to the newest *processed* build, which right after an upload is the previous
  one — so it re-assigned an already-distributed build and stranded the new one. Now polls
  for the stamped `CURRENT_PROJECT_VERSION` before assigning. `e137a14`
- **EventKit events vanished when Google returned nothing.** `reload()` suppressed mirrored
  EventKit events whenever Google was merely *connected*, so a Google fetch that silently
  returned nothing emptied the schedule. Suppression now requires Google to have actually
  returned events. `285da3f`
- **The settings tab bar squared off its own rounded corners.** The selected tab painted an
  unclipped rectangle inside a 16pt rounded container. `fe1b498`

---

## Build 20260922.1332 — 2026-09-22

### Added

- **Alarm journal.** Records intended versus actual fire times so alarm reliability can be
  measured rather than guessed at — the instrumentation Gate 1 in
  [STATUS.md](STATUS.md) depends on. Writes to both `os.Logger`
  (`subsystem: com.calarmapp.calarm`, `category: alarmjournal`) and UserDefaults.
  `CalarmShared/AlarmJournal.swift` is a pure reconciler with 10 tests; the IO side is
  `Calarm/Services/AlarmJournalStore.swift`. Reconciles on launch, because `alarmUpdates`
  is in-process and cannot observe a fire that happened while the app was dead. `c157712`
- **`preAlert: 1` on alarms without a Live Activity.** A one-second pre-alert, and not a
  cosmetic one: AlarmKit alarms fail to present when the foregrounded app is in landscape,
  and Apple's own Reminders works around it the same way. `12f570c`
- `HANDOFF.md` and `PLAN.md` — architecture research, since merged into
  [RESEARCH.md](RESEARCH.md). `f56eb6c`

### Fixed

Five calendar sync bugs in one commit (`efc14bd`) — each is written up with its evidence in
[RESEARCH.md § Fixed and verified](RESEARCH.md#fixed-and-verified):

- Background sync was registered too late to exist. `BGTaskScheduler` handlers must be
  registered before `didFinishLaunchingWithOptions` returns; registration happened from a
  SwiftUI `.task`. The 6am and hourly syncs were written correctly and had **never been
  installed**.
- The same meeting could produce two alarms when a Google account was added to iOS as a
  generic CalDAV entry.
- The incremental Google sync was structurally undefined — its sync token was minted from a
  request carrying parameters Google forbids alongside a `syncToken`.
- Every calendar ID was double percent-encoded, which broke every Google holiday calendar.
- Focus blocks would have fired alarms. `eventType` was decoded nowhere.

---

## Build 20260821.2037 — 2026-08-21

### Fixed

- Stale AlarmKit alarms firing hours after their events. `813c3cb`
- Calendar color hex byte rounding in a unit test. `b123216`

### Added

- Optional calendar-color tint for the Live Activity and Dynamic Island. `58f9ccc`

---

## 2026-08-19

### Fixed

- AlarmKit reschedule races and stale Dynamic Island countdown UX. `543c2f5`

### Changed

- TestFlight ship skips Simulator boots on this Mac (RAM constraint). `dec2f5e`

---

## 2026-08-13

### Added

- **Google Calendar direct sync** with EventKit merge — the architectural choice that
  [RESEARCH.md](RESEARCH.md) later found Fantastical also made, and every indie competitor
  did not. `1379e64`, `8fd5fb8`
- Agent skills, then under `.cursor/skills/` — moved to `.claude/skills/` on 2026-09-22. `8fd5fb8`

---

## 2026-08-12

### Fixed

- Alarm persistence, Dynamic Island theme, countdown sizing. `3dd20aa`
- Stacked countdown notifications. `693c86f`

---

## 2026-07-26

### Added

- Alarm scheduling fixes, the release pipeline, and the first Cursor skills. `5256d47`

---

## 2026-07-03

### Added

- App Store publishing scaffold, screenshot automation, GitHub Pages. `adb6b65`, `f933f26`
- Durable local preferences via `CalarmPersistence`. `f671987`

### Security

- Git history purged of personal data; `SECURITY.md` added. `e985c69`, `4e15b00`

### Changed

- Bundle ID switched to `com.calarmapp.calarm`. `8553176`

---

## 2026-06-30

### Added

- Initial app: AlarmKit alarms with Live Activities. `171d7bd`
