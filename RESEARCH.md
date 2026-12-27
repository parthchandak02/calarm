# Research: verified facts, disproved claims, and the architecture question

Durable findings for calarm. This is the **do-not-re-research** file — everything here was
read against a primary source or is explicitly labelled otherwise. It supersedes the
earlier `HANDOFF.md` (September audit) and `PLAN.md` (architecture plan), which were merged
into this document on 2026-09-22.

For *what is happening right now* see [STATUS.md](STATUS.md).
For *what changed when* see [CHANGELOG.md](CHANGELOG.md).
For *how to work in this repo* see [AGENTS.md](AGENTS.md).

**Evidence labels**, used throughout:

| Label | Meaning |
|---|---|
| **CONFIRMED** | Primary source read directly — SDK interface, Apple doc, vendor doc, source code |
| **REPORTED** | Secondhand; credible but uncorroborated |
| **INFERRED** | Reasoning from evidence, flagged as reasoning |

**Provenance caveat.** Some vendor pages were fetched through a summarizing layer, so a few
quoted strings are near-verbatim rather than guaranteed character-exact. Apple
documentation, Apple Developer Forums, GitHub source and the `itunes.apple.com/lookup` API
were read directly. Re-read the source URL before citing any quote externally.

---

## Settled decisions

**Extend this repo, do not rewrite it.** The expensive part — AlarmKit lifecycle
reconciliation — is done and done well, surrounded by a complete release pipeline, accurate
privacy manifests and a coherent design system. Rewriting means re-earning several bug-fix
cycles documented in the commits, the code comments and the twelve skills in `.claude/skills/`.

**calarm is the iPhone app. The predecessor iOS target is retired.** A separate AlarmKit +
Live Activity + EventKit target was built in the owner's predecessor project and abandoned; the two were substantially the
same app and calarm was far ahead. Do not resurrect it. The parts worth stealing are named
under [Worth stealing from the predecessor iOS target](#worth-stealing-from-the-predecessor-ios-target).

**calarm targets a personal Google calendar.** Work (employer) calendars are out of scope by
policy — see [The work-calendar constraint](#the-work-calendar-constraint).

---

## The work-calendar constraint

Do not add a work calendar as a source, and do not propose one. The owner's employer policy
does not allow a self-written app to read it. Details stay out of this public repo; the owner
may keep them in the gitignored `notes/`.

One open question, the owner's to settle: the work calendar is shared into the personal Google
account as free/busy, and CALarm shows those blocks ("Busy blocks only" in Settings). Leave
that calendar as the owner set it and do not re-raise it.

---

## AlarmKit

### What the SDK actually provides

Read from the iOS 27.0 SDK `AlarmKit.swiftinterface`. **CONFIRMED.**

- **There is no pre-fire hook. Nothing wakes the app when an alarm fires.** The complete
  observation surface is `alarms` (synchronous snapshot), `alarmUpdates` (an **in-process**
  `AsyncSequence` — it needs your process already alive and iterating),
  `authorizationUpdates`, and tap-driven `stopIntent` / `secondaryIntent`.
- iOS 27 added exactly one thing: `appEntityIdentifier: AppIntents.EntityIdentifier?` on
  `AlarmConfiguration.init/timer/alarm`. Siri/Spotlight entity linkage, not a callback.
- `Alarm.State` is `{scheduled, countdown, paused, alerting}`.
- `AlarmPresentation.Alert.title` is a `LocalizedStringResource`, so a runtime-generated
  title needs `LocalizedStringResource(stringLiteral:)` and loses localisation.
- **There is no `com.apple.developer.alarmkit` entitlement.** The gate is
  `NSAlarmKitUsageDescription` plus `requestAuthorization()`. Most public write-ups claim
  otherwise; an Apple engineer has publicly noted that language models keep inventing it.
- `AlarmPresentationState.Mode.Countdown` carries `totalCountdownDuration`,
  `previouslyElapsedDuration`, `startDate` and `fireDate`. Prefer `totalCountdownDuration`
  over "time remaining now" for any layout decision — widget bodies render once and the
  system animates from there.
- **`preAlert` is the countdown duration itself**, not a lead-in offset. Apple's docs:
  *"this would be the duration of a timer."* Any non-nil `countdownDuration` puts the alarm
  into `.countdown` mode. Set `preAlert: nil` (not `0`) for a plain scheduled alarm.

### Alarm sound and vibration (researched 2026-09-24)

- **No public API reads the Ring/Silent switch**, and none notifies on change. Workarounds
  time a played sound or use private API. **CONFIRMED**
  ([forums 718945](https://developer.apple.com/forums/thread/718945)). It would not help anyway:
  the app is not running when an AlarmKit alarm fires.
- **AlarmKit rings through silent mode by design**, like Clock alarms
  ([Apple Support](https://support.apple.com/en-us/118444)). **CONFIRMED**
- **The only sound choices are `AlertConfiguration.AlertSound.default` and `.named(_:)`**, a
  `sound:` parameter on `AlarmConfiguration`. No vibrate-only or haptics option. **CONFIRMED**
  from the iOS 27 SDK `.swiftinterface`.
- **Custom AlarmKit sounds were broken in iOS 26.0**, playing an error tone or the default
  sound; bundle `.caf` files work in later builds, `Library/Sounds` did not
  ([802620](https://developer.apple.com/forums/thread/802620),
  [798140](https://developer.apple.com/forums/thread/798140)). **REPORTED**
- **A silent `.named` sound still vibrates.** **CONFIRMED** on device 2026-09-24 (owner,
  test alarm with vibrate on); this line said "unverified" until 2026-09-28. Still untested:
  whether that vibration obeys Settings → Sounds & Haptics → Haptics ("Never Play", "Don't
  Play in Silent Mode") or Accessibility → Touch → Vibration off. If it does, vibrate mode
  there is a fully silent alarm.
- **A `SetFocusFilterIntent` runs in the background only if it also conforms to
  `LiveActivityIntent`**; a plain one runs only while the app is in the foreground.
  **REPORTED** ([home-assistant/iOS#5656](https://github.com/home-assistant/iOS/pull/5656),
  [Apple docs](https://developer.apple.com/documentation/appintents/setfocusfilterintent)).
  iOS calls `perform` with the default values when the Focus turns off — **REPORTED**,
  unverified on device.

### AlarmKit owns the Live Activity — do not create your own

**CONFIRMED.** The app supplies only the *views*, via a widget extension declaring
`ActivityConfiguration(for: AlarmAttributes<T>.self)`. You never call `Activity.request`.
`AlarmPresentationState` is documented as "the system managed content state of an alarm
Live Activity". If an app schedules an AlarmKit alarm **and** separately calls
`Activity.request` for the same countdown, it gets two. calarm calls `Activity.request`
nowhere — verified 2026-09-22.

> "AlarmKit expects a widget extension if an app supports a countdown presentation.
> Otherwise, the system may unexpectedly dismiss alarms and fail to alert."
> — [Scheduling an alarm with AlarmKit](https://developer.apple.com/documentation/alarmkit/scheduling-an-alarm-with-alarmkit)

### Apple's reliability promise

From the [AlarmKit FAQ](https://developer.apple.com/forums/thread/797158), **CONFIRMED**:

- *"all alarms are expected to persist regardless of app or device state changes, once they
  are successfully scheduled"* — covers reboot, force-quit, crash.
- *"AlarmKit alarms can break through all focus modes."*
- *"There is no set number as a limit… the device may impose a limit"* →
  `maximumLimitReached`.
- *"Hidden or passcode required apps do not work with AlarmKit. Currently, any scheduled
  alarms by such apps will silently fail."*

### Four open threads contradict that promise. No Apple staff reply on any.

| Bug | Evidence | Label |
|---|---|---|
| Alarms fire **at exactly 00:00** instead of the scheduled time. *Bird Rise* dev, production data: across **~13,000 firings in 30 days**, 84% of alarms are scheduled 06:00–09:59 yet **10–15% of actual rings land in 21:00–01:00**. Persists 26.1–26.4 | [thread/820388](https://developer.apple.com/forums/thread/820388) | **CONFIRMED** |
| Alarms **stopped ringing entirely** on 26.2 beta 3/RC after upgrading from 26.1. Reproducible **with Apple's own sample code**. FB21273655 | [thread/809398](https://developer.apple.com/forums/thread/809398) | CONFIRMED |
| Alarms fire **5–45 min late or not until the phone is woken**. sysdiagnose: `mobiletimerd` registers the XPC wake-up, `launchd` drops it, nothing reschedules. FB22887867 (26), FB24483266 (27.0 RC) | [thread/798619](https://developer.apple.com/forums/thread/798619) | REPORTED |
| Alarms don't fire when a foregrounded app is in **landscape**. Affected Apple's own Reminders. Workaround: 1-second `preAlert` | [thread/806681](https://developer.apple.com/forums/thread/806681) | CONFIRMED |

That 13,000-firing dataset is **the only hard reliability number in the entire research
corpus**, and it comes from a developer whose own App Store copy says *"powered by the new
AlarmKit for incredibly reliable alarms."* Marketing is not evidence of mechanism.

iOS 27.0 shipped 2026-09-14; its release notes mention alarms only for independent
Alarm/Timer volume and a China-specific Clock behaviour. **No AlarmKit delivery fix.**

The late-firing *rate* is one developer's impression. The *mechanism* — launchd dropping a
registered XPC wake-up — carries technical substance. Treat the mechanism as credible and
the rate as unmeasured.

### Known Dynamic Island / Live Activity bugs

- **Zombie empty Live Activity.** Swiping the Island away instead of using Stop leaves a
  blank activity that reappears on long-press. FB22295664.
  [thread/812006](https://developer.apple.com/forums/thread/812006)
- **Timer values update unpredictably in the Island** versus reliably in-app.
  [thread/757140](https://developer.apple.com/forums/thread/757140)
- **`Text(date, style: .timer)` over-expands** — unresolved since iOS 16. The compact region
  has no intrinsic size; the Island grows to whatever the content asks for, and timer text
  asks for room to hold every digit combination it could show.
  [thread/723316](https://developer.apple.com/forums/thread/723316)
- **Simulator is unreliable** for AlarmKit Dynamic Island and alert sounds. Test on device.
  calarm's own Settings deliberately blocks the test alarm on Simulator.

Measured glyph widths for `.system(size: 11, weight: .semibold, design: .rounded)`:
`59:59` = 33pt, `23:59:59` = 51pt. calarm reserves 38pt and 58pt respectively.

### Countdown timing and Island width (researched 2026-09-23)

- **On device, `.fixed` plus `preAlert` counts down *from* the fixed date, not to it —
  contradicting the docs.** `Alarm.countdownDuration` doc: *"The UI will appear at a time
  equal to the next scheduled alert date minus the duration."* But on 2026-09-23 (iOS 27,
  build 20260922.1613) an alarm `.fixed(8:59)` with `preAlert` ≈ 1h16m **did not ring at
  8:59**, and at 9:50 its Live Activity was counting toward 10:14:54 = 8:59 + pre-alert. No
  snooze was pressed (snooze was 5 min). **CONFIRMED by device observation**, one instance.
  The Live Activity alarm now uses `schedule: nil` instead. The 8-second test alarm
  (Settings → Status → Alarm timing) re-measures it: ~8s docs, ~16s this behaviour.
  **Re-measured and CONFIRMED 2026-09-24** (build 20260924.1447, iOS 27): the 8-second
  `.fixed` + `preAlert: 8` test alarm rang at ~16s — *Late · 16s* in Settings → Status → Alarm
  timing. The test alarm now uses countdown mode too; the probe is retired.
- **Compensated reading (2026-09-25): `.fixed(F − L)` + `preAlert: L` shows the countdown from
  F − L and rings at F.** This follows from the two device observations above; it has **not**
  itself been observed for L in minutes. **INFERRED.** CALarm's Live Activity windows depend on
  it. If a device follows the docs instead, the same alarm rings at F − L: early, never late.
  With a lead set, the test alarm (`.fixed(+8s)` + 8s) re-measures it: ~16s = compensated
  reading holds, ~8s = *Early*, the docs apply. Unverified too: whether a `.scheduled` alarm
  whose fixed date passes while the phone is locked starts its countdown on time.
- **A snoozed alarm's Live Activity counts to press time + `postAlert`**, not to the event, and
  keeps the event title. `SnoozeAlarmIntent` also calls `AlarmManager.countdown(id:)` on top of
  the system's `.countdown` secondary behaviour. **INFERRED.**
- **The compact Island cannot shrink during an uninterrupted countdown.** Every timer text API
  (`Text(timerInterval:)`, `.timer` style, iOS 18 `SystemFormatStyle.Timer`) drops the hour field
  in its *text* but reserves maximum *width* at render, and AlarmKit re-renders only on
  countdown/paused/alert changes. Apple's WWDC26/223 sample caps width with
  `.frame(maxWidth:)` too. Best available: key width to time remaining *at render*.
  **CONFIRMED** (SDK doc comments, [723316](https://developer.apple.com/forums/thread/723316),
  [WWDC26/223](https://developer.apple.com/videos/play/wwdc2026/223/)).
- **`isDynamicIslandLimitedInWidth`** (WidgetKit, iOS 27) reports a width-limited Island
  (landscape); Apple's sample shows an icon instead of a timer then. **CONFIRMED.**
- **Widget-side `isActivityExpired` cannot work**: it reads `Date()` at render and Live
  Activities have no timeline, so it never re-evaluates. **INFERRED, high confidence.**
- New forum threads: late firing reproduced by Apple DTS with sample code, *"I do not know a
  workaround"* ([846063](https://developer.apple.com/forums/thread/846063)); zombie Live
  Activity unremovable by the app, still in 27 beta 8, FB22791285
  ([819556](https://developer.apple.com/forums/thread/819556)); lock-screen touch dismisses an
  alarm without running either intent, leaving it `.alerting` forever, FB24407814
  ([842638](https://developer.apple.com/forums/thread/842638), REPORTED); `stopIntent` skipped
  on swipe-away ([815064](https://developer.apple.com/forums/thread/815064), REPORTED).

### Timer text format (measured 2026-09-24)

`Text(timerInterval:countsDown:showsHours:)` does **not** zero-pad its leading unit. Rendered
with `ImageRenderer` on the iOS 26.5 Simulator: 5m7s → `5:07`, 45m7s → `45:07`, 2h5m →
`2:05:00` (`125:00` with `showsHours: false`), 14h3m → `14:03:00`, 30h → `30:00:00`. So the
string gets shorter as it crosses 10:00 or 1:00:00, and a Live Activity does not re-render
when it does. Anything drawn per digit behind it must be anchored to the trailing edge
(`CalarmShared/FlapTimer.swift`). SwiftUI `.tracking` adds no space after the last glyph, so
trailing-aligned tracked text needs a `-tracking/2` nudge to centre each glyph in its cell.
**VERIFIED** (rendered, one SDK).

### Compact Island width (measured 2026-09-25)

iOS 26.5 Simulator, iPhone 17 Pro, a throwaway DEBUG harness that started an ActivityKit
activity rendering the production compact views. The harness was never committed and has been
deleted; to re-measure, rebuild one (a second `ActivityConfiguration` for a DEBUG-only
attributes type, started from a launch argument) and keep it out of release builds.

- **The Simulator shows no Live Activity for an AlarmKit countdown alarm**, even authorized
  and scheduled without error. An ActivityKit activity does show. **VERIFIED.**
- **`simctl io screenshot` omits the Dynamic Island**; only the iOS Simulator panel's
  screenshot shows it. Lock Screen cards are captured normally. **VERIFIED.**
- **GeistPixel-Square has proportional digits and no tabular feature**: at 13pt `1` = 6.42pt,
  `0`/`5`/`7` = 7.41, `4` = 8.89. `.monospacedDigit()` does nothing. FlapTimer sizes cells from
  `0`, so values with wide digits overflow the frame and truncate: the compact Island
  showed `44:5…`. **VERIFIED.** Fixed 2026-09-25 by drawing Live Activity digits in SF Mono.
- **Pill width vs trailing width**: iOS widens the leading region to roughly balance the
  trailing one, so each 1pt of trailing width costs ~1.75pt of pill. Pill widths measured:
  trailing 17pt → 158pt, 36 → 188, 54 → 219, 64 → 237, 82 → 267, 91 → 285. Current build:
  1 min 219pt, 45 min 237pt, 2 h 267pt, 14 h 285pt. **VERIFIED** (Simulator).
- HIG gives the iPhone 17 Pro Island compact width as 230pt and asks for leading and
  trailing views of similar size, snug against the camera with no padding between.
  [HIG Live Activities](https://developer.apple.com/design/human-interface-guidelines/live-activities)
  **CONFIRMED.**
- `SystemFormatStyle.Timer` with `maxPrecision: .seconds(60)` renders words (`1 hou…`), and
  `.offset` renders `-44 min`; neither is a compact clock format. **VERIFIED.**

### Live Activity surfaces and the Island opt-out (researched 2026-09-26)

- **A Live Activity cannot skip the Dynamic Island.** "you must support all presentations. The
  system automatically chooses the best presentation for each location"
  ([ActivityKit](https://developer.apple.com/documentation/activitykit/displaying-live-data-with-live-activities)).
  The one forum thread asking for Lock-Screen-only has no reply
  ([773302](https://developer.apple.com/forums/thread/773302)). The only off switch is the
  user's per-app Live Activities toggle, which removes every surface. **CONFIRMED.**
- **The compact views are the default elsewhere too**: Apple Watch Smart Stack (watchOS 11+,
  forwarded "on purpose", only the wearer can disable it,
  [765634](https://developer.apple.com/forums/thread/765634)) and the macOS 26 menu bar. With
  `.supplementalActivityFamilies([.small])` the Watch uses the Lock Screen view instead, branched
  on `activityFamily == .small` (iOS 18 SDK). CarPlay (iOS 26) is contradictory: WWDC25/278 says
  compact by default, WWDC26/223 says the Lock Screen view; buttons are inert there. So blanking
  the compact Island blanks those surfaces as well. **CONFIRMED**
  ([WWDC24/10068](https://developer.apple.com/videos/play/wwdc2024/10068/),
  [WWDC25/278](https://developer.apple.com/videos/play/wwdc2025/278/)). calarm sets no
  supplemental family, so those surfaces show the lit square and digits with no title.
- **Whether AlarmKit's *countdown* reaches the Watch, Mac or CarPlay is unverified.** Only the
  ringing alert is documented to forward to a paired Watch
  ([sample](https://developer.apple.com/documentation/alarmkit/scheduling-an-alarm-with-alarmkit)).
  **INFERRED** that the countdown forwards like any Live Activity.
- **Phones without an Island** show only the Lock Screen view, as a banner only for alerting
  updates while unlocked. **iPad**: Lock Screen view only. **visionOS/tvOS**: none. **StandBy**:
  minimal view, tap for the Lock Screen view at 2x (`isActivityFullscreen`), red in Night Mode.
  **CONFIRMED** ([HIG](https://developer.apple.com/design/human-interface-guidelines/live-activities)).
- **iPhone 18 Pro's Island holds three Live Activities**; two leaves the second one room for
  data. Layout rules for the third slot are not documented. **REPORTED** (Apple VP via
  [AppleInsider](https://appleinsider.com/articles/26/09/09/dynamic-island-now-shows-three-live-activities)).
- **HIG: minimal should show live data, not just a logo.** calarm's minimal is the lit square.
  Two calarm countdowns side by side are two indistinguishable squares. **CONFIRMED** (HIG).
- **Ordering between several activities of one app is `relevanceScore`, which AlarmKit gives the
  app no way to set.** Per-app cap is undocumented (developers report 5,
  [799522](https://developer.apple.com/forums/thread/799522)); whether it applies to AlarmKit is
  unknown. **INFERRED.**
- **The Island drops an activity after 8 hours; the Lock Screen keeps it to 12.** Whether AlarmKit
  countdowns are exempt is not documented, and matters for Island ALL (countdown from scheduling
  time). **CONFIRMED** for ActivityKit, **unknown** for AlarmKit.
- **The Island's `colorScheme` is always dark** (FB20187110,
  [799684](https://developer.apple.com/forums/thread/799684)); **VoiceOver reads compact text
  2–4 times** after updates ([719235](https://developer.apple.com/forums/thread/719235)).
  **REPORTED.**

### AlarmKit presentation edge cases (researched 2026-09-26)

- **An alert-only alarm (`AlarmPresentation(alert:)`, no countdown) has no documented Island or
  Lock Screen presence before it rings.** Countdown and paused are optional. **CONFIRMED**
  (sample) / **INFERRED** (no presence).
- **When the Live Activity cannot render, the system draws its own countdown**: "the system will
  guarantee that a countdown interface will be shown", e.g. after restart before first unlock
  ([WWDC25/230](https://developer.apple.com/videos/play/wwdc2025/230/)). **CONFIRMED.**
- **Nobody documents whether an alarm rings with the app's Live Activities switched off**, or
  after the countdown card is swiped away. The only documented failure is a *missing* widget
  extension. One developer: with no extension a countdown timer still rang but never rendered
  ([expo-alarm-kit#4](https://github.com/nickdeupree/expo-alarm-kit/issues/4), **REPORTED**).
  The app can read `ActivityAuthorizationInfo().areActivitiesEnabled`; calarm does not.
- **Unlocked, the alert is a banner or the Island, not full screen**; one report says it gives a
  single short vibration ([808260](https://developer.apple.com/forums/thread/808260),
  [nilcoalescing](https://nilcoalescing.com/blog/CountdownTimerWithAlarmKit/)). **REPORTED.**
  An AlarmKit banner showing with the app foregrounded since 26.1
  ([806092](https://developer.apple.com/forums/thread/806092)). **REPORTED.**
- **calarm's alert-only alarms carry a 1-second countdown with no countdown presentation**
  (landscape workaround), and snooze (`.countdown`) on them runs `postAlert` with no countdown
  presentation either. What either shows is unobserved.
- **Blank capsule after an alarm fires**, more duplicates of the zombie:
  [807335](https://developer.apple.com/forums/thread/807335),
  [817305](https://developer.apple.com/forums/thread/817305). **REPORTED.**

---

### What other AlarmKit codebases taught (researched 2026-09-26)

No open-source AlarmKit app is ahead of calarm on reconciliation: it already diffs by stable
ID, journals fire times and reschedules on time-zone and clock changes. Most careful peer:
[nightscout/Trio](https://github.com/nightscout/Trio)
(`CriticalAlertAlarmScheduler.swift`); also
[NedaaDevs/nedaa](https://github.com/NedaaDevs/nedaa),
[gdelataillade/flutter_alarmkit](https://github.com/gdelataillade/flutter_alarmkit),
[Cizzuk/Alare](https://github.com/Cizzuk/Alare), Loop
[PR #2520](https://github.com/LoopKit/Loop/pull/2520).

- **Missed-ring detection**: Nedaa treats an alarm that is past due, gone from AlarmKit and never
  stopped or snoozed as *missed* and surfaces it. Adopted 2026-09-26 (`missed` row label,
  Settings → Status).
- **Stop *and* cancel** when removing an alarm that may be alerting (Trio, Alare). **Not adopted,
  deliberately:** calarm's `cancel(alarmID:)` is reached only from sync-driven removal, and the
  Focus Block Creator script changes event IDs by insert-then-remove. Stopping there would
  silence a correct ring whose replacement is already in the past. `terminate` already stops
  alerting alarms once their hold ends.
- **Keep `LiveActivityIntent`s in the app target**: compiled into a static library they get an
  empty type name and do not resolve (Nedaa). calarm's are in `Calarm/Intents`.
- **Stable IDs plus diff, not cancel-all, fixed the 00:00 firing for one developer**; another says
  not ([815714](https://developer.apple.com/forums/thread/815714)). **REPORTED.**
- **Alarms outlive app deletion**, titled with the bundle ID, and a reinstall may not see them
  ([812273](https://developer.apple.com/forums/thread/812273)). Whether an app or TestFlight
  update keeps them: no report either way. **REPORTED.**
- **Setting the clock back past a `.fixed` time means it never rings**
  ([812784](https://developer.apple.com/forums/thread/812784)); a `.fixed` date at or before now
  schedules without error and never fires (Trio adds 2s; calarm refuses under 1s). **REPORTED.**
- **After reboot or iOS update, alarm text showed raw localization keys** on 26.0.1–26.1
  ([802740](https://developer.apple.com/forums/thread/802740)); a relative alarm fired with no UI
  while unlocked ([797618](https://developer.apple.com/forums/thread/797618)). **REPORTED.**
- **A countdown secondary button with zero or missing `postAlert` crashes AlarmKit**
  (flutter_alarmkit). calarm's shortest snooze is 60s. **REPORTED.**
- **`.fixed` ignores time zone** ("at a specific time, not a time relative to the current time
  zone"), so travel does not move calendar alarms. **CONFIRMED** (AlarmKit docs).
- Nedaa independently hit `.fixed` + `preAlert` "alerting at twice the requested delay",
  corroborating the trap in AGENTS.md. **REPORTED.**
- Nobody found names `maximumLimitReached` or knows the real limit; calarm does not name it.

## Android alarms (observed on device, 2026-12-06)

Galaxy S10e, Android 12 (API 31), One UI, ringer in **Silent**. Evidence: `adb shell dumpsys
alarm|notification|audio|window` during real rings.

- **A notification channel's sound does not ring in silent mode**, even with
  `AudioAttributes.USAGE_ALARM`, `IMPORTANCE_HIGH`, `FLAG_INSISTENT` and `CATEGORY_ALARM`. The
  full-screen card showed and no audio player was ever created. *Verified on device.*
- **`MediaPlayer` with `USAGE_ALARM` from a foreground service does ring in silent mode**: a
  player on the alarm stream, routed to the speaker, at the ring time. *Verified on device.* The
  alarm stream is not in the ringer's muted streams (`0x126`: system, ring, notification, DTMF).
- **`setAlarmClock` + full-screen intent opens the alarm activity over a locked keyguard** on
  time (`mCurrentFocus` was `AlarmActivity` with `isKeyguardShowing=true`). *Verified on device.*
- Not yet checked: Do Not Disturb, after a reboot, Android 14+ full-screen-intent permission.

## Android vs iPhone parity (audited 2026-12-11)

Every user-facing iPhone feature was compared with the Android app. These differ on purpose,
because the platform differs (evidence: Android API reference reading, not device-tested):

- **Google / Outlook sign-in.** Android apps read every account the phone syncs through
  `CalendarContract`, so CALarm needs no OAuth client there. Outlook appears once the Outlook
  app's *Sync calendars* is on. The iPhone needs its own Google and Microsoft clients because
  EventKit sees neither unless the account is added to iOS.
- **Focus filter.** iOS lets an app offer a filter per Focus (`SetFocusFilterIntent`). Android
  gives other apps no per-mode hook; an app can only read the current interruption filter
  (`NotificationManager.getCurrentInterruptionFilter`, no permission). So Android's setting
  follows Do Not Disturb and every Mode at once, read when the alarm rings.
- **Live Activity / Dynamic Island.** Android has no Island. The countdown is an ongoing
  notification with a system chronometer; Pause/Resume from the card is AlarmKit-only.
- **Alarm timing probe** (Status → Alarm timing) measures an AlarmKit quirk
  (`.fixed` + pre-alert). `setAlarmClock` has no such quirk, so Android has nothing to measure.
- **Stale sound** (Status shows an alarm armed with the old ring/vibrate choice) cannot happen
  on Android: the ring service reads the sound when it rings.
- **Siri phrases.** Android gets a static launcher shortcut instead.
- **Silent switch.** iOS hides it from apps; Android alarms play on the alarm stream, which
  silent mode does not mute.
- **Unanswered rings.** Android's ring service stops after 10 minutes and records the ring as
  missed; on iOS AlarmKit decides how long it rings.

[NotificationManager reference](https://developer.android.com/reference/android/app/NotificationManager)

## In-app update prompts (researched 2026-12-21)

- **iOS has no in-app update API.** Apps read their own store version from
  `https://itunes.apple.com/lookup?id=<app id>` and link to the App Store. Checked live: it
  returns `version` and `minimumOsVersion`, answers for CALarm in the US and Indian stores, and
  sends `cache-control: max-age=86400`, so a prompt can trail a release by a day or so. That
  lag is useful: Siren, the usual library, waits a day by default because the store data can
  update before the binary is downloadable. **CONFIRMED** (response headers, Siren README).
- **Siren was not adopted**: the job is one request and one comparison. A bare version check never prompts App Review, because the build under
  review is newer than the store's. One developer reports an old rejection for checking
  versions in code; no Apple statement was found either way. **REPORTED**
  ([forum thread](https://developer.apple.com/forums/thread/113983)).
- **Android has an official one: Play In-App Updates** (`com.google.android.play:app-update`
  2.1.0). *Flexible* downloads behind the app, then `completeUpdate()` restarts it;
  *immediate* covers the app with a full-screen page. CALarm uses flexible, since nothing
  should stand between a user and an alarm. It gives a version code, not a name, and errors
  for copies Play did not install, so test through Play's internal app sharing.
  `FakeAppUpdateManager` drives the whole flow in unit tests. **CONFIRMED**
  ([guide](https://developer.android.com/guide/playcore/in-app-updates/kotlin-java),
  [testing](https://developer.android.com/guide/playcore/in-app-updates/test)).
- **An update keeps an app's alarms but can swallow a ring due during it.** `AlarmManagerService`
  skips a package that is being replaced when it clears alarms, but a process cannot start while
  its package is frozen, so an alarm delivered then is dropped, and a ringing service is killed.
  CALarm therefore refuses to restart with a ring under 10 minutes away or sounding. Play's own
  background auto-updates carry the same small risk and are not covered. **CONFIRMED** by
  reading AOSP 16 source, not on a device.
- Google lists the data this library handles: device metadata, app version and installed
  modules, encrypted and deleted after a fixed period. The Play Data safety form is the
  developer's own call. **CONFIRMED**
  ([overview](https://developer.android.com/guide/playcore/in-app-updates)).
  CALarm keeps "no data collected" (2026-12-27): the form counts data sent *from the app* off the
  device, the update check runs in the Play Store's own process, and the smart-arming download
  sends no user data. **INFERRED** from the
  [form's definitions](https://support.google.com/googleplay/android-developer/answer/10787469?hl=en).
- **Committing a Play edit cancels a review in progress by default**; pass
  `changesInReviewBehavior=ERROR_IF_IN_REVIEW` to refuse instead. **CONFIRMED**
  ([edits.commit](https://developers.google.com/android-publisher/api-ref/rest/v3/edits/commit)).

## On-device model for Android smart arming (researched 2026-12-12)

- **Gemini Nano (ML Kit GenAI) only exists on AICore phones** (Pixel 9+, recent flagships), so
  the owner's Galaxy S10e never saw the setting. Replaced by Gemma 3 1B on LiteRT-LM, which
  runs on the CPU of any arm64 phone. *Verified (docs).*
- **LiteRT-LM Kotlin:** `com.google.ai.edge.litertlm:litertlm-android`; 0.17.0 to 0.18.1 carry
  Kotlin metadata 2.4.0 (needs Kotlin 2.3+). In the v0.18.1 sources: `Engine(EngineConfig(modelPath,
  backend = Backend.CPU(), cacheDir))`, `initialize()` (seconds; off the main thread), `close()`
  (throws if a conversation is still open), `createConversation(ConversationConfig(systemInstruction
  = Contents.of(..), samplerConfig = SamplerConfig(topK, topP, temperature), maxOutputToken))`,
  `sendMessage` (blocking), `sendMessageAsync(text, MessageCallback)`, `cancelProcess()`. Newer
  sources rename the streaming call `sendMessageStream` and deprecate `sendMessageAsync`.
  *Verified (source at tag v0.18.1 and main).*
  [Kotlin guide](https://github.com/google-ai-edge/LiteRT-LM/blob/main/docs/api/kotlin/getting_started.md),
  [Android page](https://developers.google.com/edge/litert-lm/android)
- **Gemma 3 1B int4 `.litertlm`:** 529 MB, context 2,048, about 1 GB RSS on CPU (Galaxy S24
  Ultra: 379 tokens/s prefill, 55 decode). The Hugging Face repo `litert-community/Gemma3-1B-IT`
  is **gated** (accept the Gemma licence, signed in), so an app cannot fetch it anonymously; the
  file has to be re-hosted. *Verified (model card).*
  [Model card](https://huggingface.co/litert-community/Gemma3-1B-IT)
  **What the app ships instead (2026-12-12):** CALarm's own fine-tune, converted from the
  ungated `unsloth/gemma-3-1b-it` copy (same byte size and tokenizer as Google's), int4, 576 MB,
  re-hosted with the Gemma terms on the repo's prerelease (`model-gemma3-1b-calarm-v2` since 2026-12-25). GitHub
  release downloads support HTTP range requests, which the resumable download relies on.

## Android widgets (Glance, checked 2026-12-13)

- `androidx.glance:glance-appwidget` 1.2.0 is the current stable. Glance has no Chronometer:
  a live countdown needs `AndroidRemoteViews` with a RemoteViews Chronometer. `update()` does
  not re-run `provideGlance`, so the widget must read its data from Glance state. *Verified
  (developer.android.com, Google Maven).*
- AlarmKit has no ring timeout and gives the app no "unanswered" signal: an alerting alarm
  waits for the user (WWDR reply, https://developer.apple.com/forums/thread/852856). Re-ring on
  iOS is therefore a pre-armed backup alarm.

## App Store Connect API (observed 2026-09-26)

- **Build numbers come back with leading zeros stripped per dotted part**: `20260926.0204`
  is listed as `20260926.204`. Match build numbers numerically. **VERIFIED** (`asc builds list`).
- **An upload can stay `PROCESSING` for hours** while it is absent from the builds list; it
  shows only in `asc builds uploads list`. Seen 2026-09-25: 15:16 upload, still processing
  after 16:14, `VALID` by the next morning. **VERIFIED.**
- The `asc` CLI's default request timeout was exceeded twice by `builds add-groups --latest`
  (which pages up to 200 builds); `ASC_TIMEOUT=90s` succeeded. **VERIFIED.**

## TipKit (researched 2026-09-25)

- **`Tips.resetDatastore()` only takes effect before `Tips.configure()`**, so a reset needs a
  relaunch. To replay tips in place, give each tip an ID containing a generation and bump
  it; TipKit treats them as tips it has never seen. **CONFIRMED** in the Simulator.
  [Apple docs](https://developer.apple.com/documentation/tipkit/tips/resetdatastore())
- **`TipGroup(.ordered)` (iOS 18+) shows one tip at a time**, the next once the previous is
  invalidated or closed. Anchor with `.popoverTip(group.currentTip as? SomeTip)`.
  **CONFIRMED** in the Simulator. [WWDC24 10070](https://developer.apple.com/videos/play/wwdc2024/10070/)
- **`tipViewStyle` and `tipBackground` style popover tips as well as inline `TipView`s**, and
  `Font.custom` renders inside them. **CONFIRMED** in the Simulator.
- Apple's onboarding guidance: teach in context rather than front-loading a tour, and ask for
  a permission where its purpose is obvious. **DOCUMENTED.**

---

## EventKit

- **Zero new API in iOS 26 or 27.** Every header in `EventKit.framework/Headers` grepped for
  `API_AVAILABLE(ios(26` and `ios(27` — no matches. Nothing has improved and nothing is
  coming. **CONFIRMED.**
- `refreshSourcesIfNecessary` is weaker than most people assume. Verbatim from
  `EKEventStore.h`: *"Cause a sync to potentially occur taking into account the necessity of
  it. […] On iOS and macOS, this sync only occurs if deemed necessary."* It is a hint the
  daemon may decline. No completion handler, no error, no force-sync.
- Realistic worst-case staleness for a Google account is **15–60 minutes**, unbounded in Low
  Power Mode. CalDAV has no push in the protocol and Google implements none, so iOS polls.
- **Local identifiers are not stable.** When a CalDAV/Google account resyncs, EventKit
  reissues local IDs for the same logical events. Keying anything durable to
  `eventIdentifier` alone will break — this is what `CalarmShared/EventOccurrenceID` exists
  to avoid, and it is the documented cause of a competitor's worst bug (see
  [Competitive landscape](#competitive-landscape)).

---

## Google Calendar API

### Sync tokens — the rule most people get backwards

From the [Events: list reference](https://developers.google.com/workspace/calendar/api/v3/reference/events/list):

- `nextSyncToken`: *"Omitted if further results are available, in which case `nextPageToken`
  is provided."* **That is the only documented omission condition.** Query parameters do not
  suppress it.
- The restriction runs the other way. Forbidden on a request that **sends** a `syncToken`:
  `iCalUID`, `orderBy`, `privateExtendedProperty`, `q`, `sharedExtendedProperty`, `timeMin`,
  `timeMax`, `updatedMin`.
- And: *"All other query parameters should be the same as for the initial synchronization to
  avoid undefined behavior."*
- `timeMin` **is** allowed on the token-minting request and does not suppress the token.
- 410 GONE means clear local state and full sync.
- Quota: 600 requests/min/user, 1,000,000/day/project. A 30-second poll is 0.33% of the
  per-user ceiling. **Quota is a non-issue.**

With `singleEvents=true` and no `timeMax`, Google expands every recurrence for all time and
one daily standup becomes thousands of rows. The token-minting call must use
`singleEvents=false`.

### Push (`events.watch`)

- Supports only `web_hook` channels to a CA-signed HTTPS URL. **A phone can never be the
  target.** **CONFIRMED.**
- **Domain verification is no longer required.** Google: *"Domain verification in the API
  Console is no longer required to make push notifications work with your domains."* A free
  `*.workers.dev` subdomain satisfies the only remaining requirement, so **the
  commonly-cited "$10/yr domain" cost for a Worker relay is wrong.** **CONFIRMED.**
- **The webhook carries no body.** Just "something changed" in headers. The relay must do an
  OAuth refresh **plus** an incremental `events.list` before it can build a push. Two Google
  round trips on the critical path — that is probably where the real latency lives, not in
  the webhook hop. **CONFIRMED.**
- **Channels expire after ~7 days (default TTL 604800) with no warning, no error, no
  callback — just silence.** Renewal is entirely yours. **CONFIRMED.**
- How practitioners handle it: Pipedream requests a **24-hour** TTL and renews at ~22.8h;
  `todoist-calendar-sync` renews every 12 hours against the 7-day TTL *and* built a liveness
  monitor. Two unrelated production systems renewing 7–14× more often than required, one
  with explicit liveness tracking, says renewal failure is common and **detection is the
  actual engineering problem**.
- **Google Workspace Events API does not support Calendar.** Chat, Drive and Meet only.
- Google's own admission: *"Notifications are not 100% reliable. Expect a small percentage
  of messages to get dropped under normal working conditions."*
- **Nobody has publicly pointed `events.watch` at a `*.workers.dev` URL.** It should work,
  but `"Unauthorized WebHook callback channel"` is a live failure mode with folklore rather
  than diagnosis around it. **INFERRED.** Ten-minute de-risk: make one call and see.
- **No public latency measurement exists.** See
  [Disproved claims](#claims-made-and-then-disproved).

### OAuth verification (researched 2026-09-27)

- `calendar.readonly` is a **sensitive** scope, not restricted: verification needs a demo
  video and a justification, but no CASA security assessment. Unverified, sign-in shows
  "Google hasn't verified this app" and the project has a lifetime 100-user cap. **CONFIRMED**
  (Data Access and Verification Center pages in the console).
- The demo video must show the end-to-end flow including the OAuth grant, the same app name
  and branding, the complete consent screen with the exact scopes, the consent screen
  language set to English, and the app features that use the data. It does not have to show
  Google Calendar itself. The console adds that it must include every OAuth client in the
  project. ([Google Cloud Help](https://support.google.com/cloud/answer/13464321)) **CONFIRMED**
- **An account that already granted access skips the unverified-app screen** and shows an
  abbreviated "already has some access" consent. Revoke at myaccount.google.com/connections
  before recording. **CONFIRMED** (observed in the Simulator, 2026-09-27).
- **The review checks the privacy policy for data protection.** CALarm's first review
  (2026-09-29) failed only on "no data protection mechanisms for sensitive data"; adding a
  section on HTTPS, Keychain token storage, iOS Data Protection and retention, then replying
  on the email thread without resubmitting, got it verified within a week of first
  submission. **CONFIRMED** (observed, 2026-09-27 to 2026-10-03).
- YouTube files a vertical clip under a minute as a Short; submit the `watch?v=` form of the
  link. **INFERRED** that reviewers prefer it; both URLs play.

---

## Microsoft Graph (Outlook) — researched 2026-12-06

- **Scope.** `Calendars.Read` is the least-privileged delegated permission that reads events
  for personal Microsoft accounts as well as work or school ones
  ([event delta reference](https://learn.microsoft.com/graph/api/event-delta)). **CONFIRMED**
  (docs).
- **Redirect URI.** Microsoft's iOS platform registration computes
  `msauth.<bundle id>://auth` from the bundle ID
  ([redirect URIs for iOS](https://learn.microsoft.com/entra/msal/objc/redirect-uris-ios)).
  CALarm uses it with its own PKCE flow in `ASWebAuthenticationSession` instead of MSAL;
  that the platform accepts a non-MSAL client on this URI is **INFERRED** (it is a plain
  public-client authorization-code flow), **not yet tried on device**.
- **calendarView delta can loop.** A May 2026
  [Microsoft Q&A thread](https://learn.microsoft.com/en-us/answers/questions/5883982/calendarview-delta-returns-identical-event-pages-i)
  reports `calendarView/delta` returning identical pages forever with no `deltaLink`.
  **REPORTED** (community, no Microsoft fix). CALarm therefore reads a bounded
  `calendarView` window each sync and caps paging at 20 pages.
- **`calendarView` matches on overlap** and expands recurrences, so in-progress meetings and
  every occurrence in the window come back from one request; times arrive without an offset
  in the zone set by `Prefer: outlook.timezone`. **CONFIRMED** (docs).
- **Registering the app** worked from the owner's personal Microsoft account, which has its
  own Entra "Default Directory" (Entra Free). **CONFIRMED** (done 2026-12-06).
- **Org users cannot self-consent to a new multitenant app without a verified publisher.**
  The Entra overview for the new app says so directly; personal accounts are unaffected.
  Publisher verification needs a Microsoft Partner Network ID. **CONFIRMED** (portal text).
- **A Public client/native platform with the `msauth.<bundle>://auth` URI** is enough for a
  hand-rolled PKCE flow; the "iOS / macOS" platform is MSAL's convenience. The authorize
  endpoint served its normal sign-in page for this client and URI. **INFERRED** until a
  device sign-in completes.

---

## Google Apps Script

- `CalendarTriggerBuilder` has exactly two methods, `onEventUpdated()` and `create()`.
- **The handler receives `{authMode, calendarId, triggerUid}` and nothing else.** Google:
  *"These triggers do not tell you which event changed or how it changed."* The trigger is a
  doorbell; `syncToken` is the letter.
- **Apps Script cannot talk to APNs. Blocked twice.** `Utilities` exposes only
  `computeRsaSha1Signature`, `computeRsaSha256Signature`, `computeHmacSha256Signature`,
  `computeHmacSignature` and `computeDigest` — **no ECDSA/ES256/P-256 primitive anywhere in
  the runtime**, and APNs auth tokens require ES256. `UrlFetchApp` also has no
  protocol-version parameter, and APNs mandates HTTP/2. **CONFIRMED.**
- **FCM is the way through**, because Google service accounts sign **RS256**.
- **`doGet` cannot read request headers, ever.** Google declined the feature in 2023. A
  shared secret must travel in the query string. Avoid parameter names `c` and `sid`, which
  are reserved and return HTTP 405.
- Quotas, consumer vs Workspace: **triggers total runtime 90 min/day vs 6 hr/day**; script
  runtime 6 min/execution; UrlFetch 20,000/day vs 100,000/day; 20 triggers per user per
  script. **No documented limit on inbound requests to a published web app.**
- Apps Script on its **default** Cloud project is exempt from the 7-day refresh-token death
  that applies to OAuth clients in "Testing" status. **Attaching your own Cloud project with
  a Testing consent screen reintroduces that clock.**
- Editing an **existing** deployment keeps the URL; **"New deployment" mints a new URL** and
  your shipped app keeps calling the old one.
- **`onEventUpdated` latency is unpublished.** No SLA, no measurement, anywhere.

`apps-script/Relay.gs` implements both the FCM push path and the `doGet` read-API path.

---

## Cloudflare Worker → APNs

**It works in production, via an undocumented mechanism.** Kenton Varda, Cloudflare Workers
architect, on [workerd#4841](https://github.com/cloudflare/workerd/issues/4841):

> "workerd doesn't have HTTP/2 support, but in production it sends requests through
> Cloudflare's proxy stack which (apparently) upgrades to HTTP/2 before talking to the
> origin."

Note "(apparently)". **CONFIRMED that it works; CONFIRMED that it is undocumented.**

- **You cannot test APNs locally.** Local `workerd` has no HTTP/2, so every `wrangler dev`
  APNs call fails. Use `--remote` or deploy. Plan the dev loop around this.
- **Real corroboration:** [Codakuma](https://codakuma.com/pushy/) replaced OneSignal in a
  shipping App Store app with a ~200-line Worker doing exactly this, deleting 23,000 lines
  of SDK.
- **Sandbox vs production APNs endpoints differ.** A debug-build token sent to
  `api.push.apple.com` returns 410 and the token is deleted. This will eat your first
  afternoon if you don't know it.
- **Don't take the dependency.** `FiveSheepCo/cloudflare-apns2` is 22 stars, 0 issues, last
  pushed 2025-01-04. Zero issues at 22 stars means nobody uses it. Copy its ~150-line
  `apns.ts` as a reference implementation instead.
- JWT must be cached and regenerated ~every 55 minutes; Apple rejects tokens over an hour
  old **and** rate-limits frequent minting.
- **Cron Triggers have no automatic retries by design.** A throw or timeout is gone until the
  next tick. Combined with silent channel expiry, two consecutive cron failures = the alarm
  app stops working and nothing tells you. **A correctness problem, not an inconvenience.**

### How on-time apps actually do it (researched 2026-09-26)

Reliable apps are server-authoritative: the server decides what is due and sends a **visible**
push. Uber moved Live Activity updates to a backend because the app "is not guaranteed to be
running" ([Uber](https://www.uber.com/us/en/blog/live-activity-on-ios/)); Flighty's speed is its
data feed (FlightAware Firehose, ~110s faster,
[FlightAware](https://blog.flightaware.com/partnerspotlight-flighty)); Fantastical's Live
Activities are pushed and can be deferred
([Flexibits](https://flexibits.com/fantastical-ios/help/live-activities)). Gmail and Google
Calendar internals: not found. **CONFIRMED** where linked.

APNs rules that shape the design, **CONFIRMED**
([Apple](https://developer.apple.com/documentation/usernotifications/sending-notification-requests-to-apns)):
- **Offline, APNs keeps one notification per app per device**, until `apns-expiration`; `0`
  means one attempt, never stored. Apple says to resync with the server for what was missed.
- **Priority 5 is batched and power-deferred**; 10 is immediate but budgeted for Live Activities.
- Old peer-reviewed latency: mean under 1s Wi-Fi, under 4s cellular, 0.03% over 100s. Silent
  pushes are "heavily throttled" (DTS, [797329](https://developer.apple.com/forums/thread/797329)).

Patterns from open-source push stacks: ntfy, Mastodon's relay and Matrix Sygnal all send a
**visible `mutable-content` placeholder that tells the extension to fetch**, never the content
itself; Sygnal retries 3× with backoff and drops tokens on 410; Home Assistant uses collapse IDs
so queued pushes do not duplicate; Slack's extension records push IDs and flushes receipts
later. **CONFIRMED** (source read).

**For calarm, INFERRED:** AlarmKit stays the thing that rings; push is only a *resync* signal.
One collapse ID per user, so APNs' keep-latest-only costs nothing; `apns-expiration` at the next
affected ring; priority 10 only for changes due soon; a push never deletes an alarm by itself,
and a failed refetch keeps existing alarms (fail open). The extension posts a receipt so the
Worker can alert when a device goes quiet.

---

## What runs your code while the app is force-quit

Only three mechanisms, plus AlarmKit itself in a different category.

| Mechanism | Wakes force-quit app? | Precise timing? | Verdict |
|---|---|---|---|
| **Visible push → `UNNotificationServiceExtension`** | **YES** (the extension runs, not the app) | YES, server-timed | **The path.** Apple-endorsed |
| **Push-to-start Live Activity** | **YES** — documented to "wake up your app, and grant it background runtime" | YES, server-timed | Viable second call site; entry point is the widget extension |
| **PushKit / VoIP push** | Yes | YES | **Trap.** iOS kills a non-VoIP app that doesn't report a call, then stops launching it at all |
| AlarmKit (pre-scheduled) | Fires regardless of app state | Intended; see above | Different category — it doesn't wake you, it fires on your behalf |
| Silent push (`content-available`) | **NO** — "If something force quits or kills the app, the system discards the held notification" | No | Ruled out |
| `BGAppRefreshTask` / `BGProcessingTask` | **NO** — force-quit sets a flag preventing background launch | No | Ruled out |
| `BGContinuedProcessingTask` (26) | **NO** — "starts in the foreground" by definition | N/A | Ruled out |
| Silent audio session | **NO** — force-quit terminates it | N/A | Also an App Store rejection risk |
| Widget timeline reload | Extension only; "Widgets cannot perform tasks in the background" | No | Ruled out |
| Region / significant-location | Documentation conflicts; unreliable | **No** | Ruled out for our purpose |

**Apple DTS, verbatim**, on running code after a force-quit:

> "If you have to, you can use a Notification Service Extension… The Notification Service
> Extension will be executed for every *visible* push notification… The service extension
> will *not* be executed for push notifications that will not be presented visually."

NSE constraints, from an Apple DTS engineer: **30 seconds, 24 MB**, and *"cannot directly
communicate with the main app except via a shared container."* That makes **App Groups a
hard prerequisite**, and the entitlements file currently has only
`com.apple.developer.siri`.

**Measured rather than searched:** there is **no compile-time barrier** to calling AlarmKit
from an extension. Every `@available(... unavailable)` annotation in the AlarmKit
`.swiftinterface` is `macCatalyst`; there are **zero** `iOSApplicationExtension, unavailable`
markers. A real `AlarmManager.shared.schedule()` call typechecks clean under
`-application-extension`, with `UIApplication.shared` failing as a control. **CONFIRMED by
direct experiment.** What remains unknown is runtime XPC/sandbox policy and whether
authorization resolves for an extension caller.

**Runtime answer (checked 2026-12-21): an NSE cannot use AlarmKit.** A developer whose app is
authorized saw `authorizationState == .notDetermined` inside the NSE, `requestAuthorization()`
threw `com.apple.AlarmKit.Alarm Code=1`, and `mobiletimerd` logged *"Client has not provided
an NSAlarmKitUsageDescription value"* although the key was in the `.appex`. An Apple WWDR
engineer replied that AlarmKit is **not supported from a Notification Service Extension**
and suggested a push at the target time or the Critical Alerts entitlement instead.
*Apple staff reply, no documentation cited.*
[thread/863185](https://developer.apple.com/forums/thread/863185). So the NSE can only show
a "your schedule changed" banner; re-arming waits for the app to open.

---

## Competitive landscape

calendar→alarm is a **real, crowded category**. Effectively none of these existed before
iOS 26, because the mechanism did not. **CONFIRMED** via App Store metadata.

| App | minOS | First release | Notes |
|---|---|---|---|
| **Beacon: Calendar Alarms** | 26.1 | 2025-09-21 | Rules engine. Launched €35/yr, cut to $15/yr after backlash |
| **Cal Alarms** | 26.0 | 2026-02-27 | Only one documenting its sync triggers |
| **Unmissable** | 26.0 | 2025-09-15 | "No cloud sync… data stays on your device" |
| **Meeting Alarms: Calerto** | 26.0 | 2025-09-17 | Accounts + Google sync ⇒ server component |
| **Timely Alarms** | 26.0 | 2025-09-15 | iCloud restore, Live Activities, Siri |
| **KeyAlarm** | — | 2026 | Keyword triggering. $0.99 |
| **Today Planned** | 26.0 | 2023 | Pre-AlarmKit it drove **Shortcuts** to create Clock alarms |
| **Fantastical** | — | 4.1.11, 2026-03 | "Urgent Alarms" on AlarmKit. The most important datapoint here |
| **OnTimer** | 18.0 | 2025 | OAuth + server-held APNs tokens. Already shipping our architecture |
| **CalendarWake** | — | — | Asks users to add a **widget** so timeline refreshes act as a background-execution proxy (INFERRED) |
| **Go Time** | — | 2026 | Pause for 1 hr / until tomorrow / until Monday; rules for accepted meetings, set hours, keyword mute; Watch complication |
| **Muster** | — | 2026 | Each morning flags events that look like they need alarms; arm one or all |
| **Auto Alarm: Accepted Meetings** | — | 2026 | RSVP rules, back-to-back warning, wrap-up alert before the end; fixed "an hour off around DST" |

**2026-12-12 scout (CONFIRMED from listings and version histories):** 7 of 13 iOS apps arm by
rules (keyword, RSVP, calendar); Beacon notifies when sync changes an alarm (1.0.4, 1.1.4);
Calendar Alarms (UK) 2.7 fixed ringing at the old time after a time-zone change. Android
equivalents (Business Calendar 2, Alarmy, Google Clock) all document battery optimisation as
the main cause of missed alarms, and Google Clock warns on volume, DND and Battery Saver. Most
iOS apps have under 35 ratings, so version histories are better evidence than reviews.

**There is already an App Store app called `Calarm`** — squishLogic LLC, id509840570,
shipping since ~2012, minOS 18.0. Pre-AlarmKit; a review states its limitation plainly:
*"alerts play for a while and then stop, whereas alarm keeps going until you stop it."* The
name is taken, by a product solving the same problem worse. **CONFIRMED.**

### Fantastical refused to build this on EventKit

Flexibits shipped "Urgent Alarms" on AlarmKit in March 2026. Their help page, **CONFIRMED**:

> "Calendar accounts must be added directly to Fantastical"
> "All day tasks and events do not support Urgent Alarms"
> "Special Google events (Out of Office, Focus Time, Events from Gmail) do not support
> Urgent Alarms"

Read the first line carefully. Urgent Alarms do **not** work off EventKit-delegated
accounts. **The best-resourced team in this category declined to build alarms on EventKit.**
Every indie competitor does. calarm has a direct Google Calendar API client — the same
choice Fantastical made, and the strongest external evidence that it is the right one.

### Beacon's changelog is the most useful artifact found anywhere

A year of releases, almost entirely one problem — **keeping already-scheduled alarms in sync
with a mutating calendar**:

- 1.2.1 — "Manual alarms are no longer lost when their event is moved to a new time"
- 1.1.8 — "Improved alarm persistence for events further than 1 month away"
- 1.0.9 — "Fixes bug with rules not respecting changes to recurring events"
- 1.0.6 — "Duplicate events and alarms in agenda"
- 1.1.2 — shipped a **"Sync Beacon" Shortcuts action** so the user can force a sync manually

That last one is an admission: **background refresh alone is not trustworthy, and the
category leader worked around it by handing the user a button.** Every one of these bugs is
a bug calarm will have.

### Two shipped-failure artifacts that map onto calarm's work

**Timely Alarms release note. CONFIRMED:**

> "Fixed alarms going silent after a calendar account resynced — an alarm could be left
> running that the app could no longer show or cancel."

**INFERRED (high confidence):** the signature of keying AlarmKit alarms to EventKit *local*
identifiers. This is exactly what `EventOccurrenceID` exists to prevent.

**Calalarm Calendar** (id1590304931) — user reviews, verbatim:

> "at 10pm I was given the alarm about a 7pm meeting"
> "Now 8 hours past a Google calendar event I am finally receiving an alarm."

**INFERRED:** the classic signature of relying on `BGAppRefreshTask`.

### The constraint nobody can engineer around

**Not one app in the category documents re-validating the calendar immediately before the
alarm fires.** AlarmKit alarms are handed to the system and fire **without your app
executing**. So a true pre-fire re-check is probably **impossible by design**. **INFERRED**,
but nothing contradicts it.

Consequence: there is no fire-time safety net. The scheduled set must be correct *in
advance* — which is why push-driven invalidation is worth infrastructure, and why
short-horizon arming bounds the damage when it fails.

### What this means

**Against:** the idea is not novel; six apps shipped it a year ago and one is a polished
paid product.

**For:** *almost none of them do push.* Every EventKit-based player hit the freshness wall
and **worked around** it — Beacon shipped a manual sync action, CalendarWake piggybacks on
widget refreshes, CalAlarms triggers on location changes. Four developers, four hacks, one
unsolved problem. The exception is **OnTimer**, which already ships this architecture. The
reconciliation problem that consumed Beacon's entire first year is **exactly what a
server-side change feed solves**. The differentiator is the backend, not the app.

---

## Target architecture

```
Google Calendar
   │  events.watch webhook  (latency UNMEASURED — see STATUS.md gate 3)
   ▼
Cloudflare Worker  ── holds the refresh token (single-tenant)
   │                 ── owns + renews the watch channel (hourly cron + liveness alert)
   │                 ── OAuth refresh + incremental events.list  ← the real latency
   │                 ── hourly poll as the dropped-notification backstop
   │
   ├── APNs direct (ES256/WebCrypto, no Firebase)
   │      └──► VISIBLE time-sensitive push, mutable-content: 1
   │             └──► NSE shows "schedule changed"; app re-arms on tap
   │                  (an NSE cannot call AlarmKit: Apple, thread/863185)
   │
   └── read endpoint ◄── calarm on every foreground
```

calarm becomes a client with **no Google dependency at all** — one URL and one bearer token
in the Keychain. That deletes GoogleSignIn + AppAuth (8 SPM packages),
`GoogleService-Info.plist`, and the `REVERSED_CLIENT_ID` URL-scheme plumbing (fixed
2026-09-23; its absence was why sign-in never completed before build 20260923.1426).

Three layers of defence, because a missed meeting is this app's worst outcome: push on
change (seconds) → Worker hourly poll (catches Google's dropped notifications) → app refresh
on foreground. Plus **short-horizon arming** (24–48h) so a stale window has a bounded blast
radius.

**Why the Worker over Apps Script**, now that both latencies are known to be unmeasured:
one component instead of two (Apps Script would still need a Worker to sign APNs); no
90 min/day trigger-runtime cap; and it survives a multi-user pivot, which per-user Apps
Script deployments do not.

**Pipedream is out**: its instant trigger "does not emit cancelled events," and a deleted
meeting is precisely the event an alarm app most needs.

Cost: **$0.** The only thing that rots is the watch channel; the mitigation is hourly
renewal **plus liveness alerting** — not renewal alone, because cron has no retries.

### Options considered and their ranking

| | What | Freshness | Cost | Needs $99 Apple? |
|---|---|---|---|---|
| **A** | **Short-horizon arming.** 24–48h, re-arm on foreground, visible "synced 4 min ago" | Bounded blast radius | $0, an afternoon | No |
| **B** | Apps Script `doGet` as a read API the app polls | Poll interval + ~1s | $0 | **No** |
| **C** | B plus `onEventUpdated` pre-computing JSON into `PropertiesService` | Same as B, faster response | $0 | No |
| **D** | Pipedream instant trigger → FCM → visible push | Seconds | Free tier | Yes |
| **E** | Apps Script → FCM → visible push | Seconds | $0 infra | Yes |
| **F** | **Cloudflare Worker + `events.watch` + APNs** ← chosen | Seconds | $0 infra | Yes |
| **G** | Apps Script → APNs directly | **Impossible** | — | — |

**Option A is not optional** — it makes every other option's failure mode survivable, and
it remains the highest value-per-hour work in the project.

**Option B's real prize**, worth remembering even though it cannot meet ≤60s on its own: if
the app talks to a server instead of Google directly, it needs **no Google OAuth at all** —
no client ID, no consent screen, no verification, no 100-grant cap, no 7-day refresh-token
expiry, no `GoogleService-Info.plist`, and 8 SPM packages gone. The target architecture
keeps that property.

### Traps, each with the specific reason

- **Zapier free polls every 15 minutes; IFTTT free is hourly.** Equal to or worse than the
  EventKit staleness you are trying to escape. Make.com and n8n poll rather than watch.
- **ntfy / Pushover / Telegram deliver into *their* app.** No mechanism by which their app
  receiving a push causes calarm to execute code. Fine as a human nudge, useless as a wake.
- **Any design leaning on a silent push.** Not delivered to a force-quit app, budgeted at
  2–3/hour, dropped on undocumented heuristics. **Visible pushes are the reliable channel.**
- **Pushcut's Automation Server** works only while the Pushcut app is visible on screen.
- **Critical Alerts entitlement.** Apple has denied it to alarm apps at least twice with
  matching language — *"this API is not designed for the use you've identified"* — and DTS
  now redirects to AlarmKit. It would also buy nothing: AlarmKit already overrides silent
  mode and Focus with no entitlement. **Do not file for it.**

---

## Claims made and then disproved

Each of these was reached confidently and then found wrong. They are the traps most likely
to be re-entered.

**"Google sign-in has never once completed."** True until build 20260923.1426 wired the
`REVERSED_CLIENT_ID` callback scheme. On 2026-09-24 the phone showed the signed-in account
and its Google calendar list in Settings → Calendar, so sign-in works on device.

**"The syncToken branch is dead code."** Wrong. The stated reason — that `timeMin`/`timeMax`/
`orderBy` make a response ineligible for `nextSyncToken` — is backwards. The token minted
fine and the branch ran on every sync. The real bug was the unmatchable parameter set.

**"The Google sync is properly built."** Wrong, said after reading `GoogleCalendarAPIClient`
and not its caller. The client's plumbing looks good in isolation;
`GoogleCalendarService` used it in a way that made it pointless. **Read the caller before
praising the callee.**

**"There is no calendar or alarm assistant-schema domain for Siri."** Wrong. iOS 27
**renamed** `AssistantSchemas` to `AppSchema`, leaving deprecated markers at the old name.
Both `AppSchema.CalendarIntent` and `AppSchema.ClockIntent` exist, including
`DismissAlarmIntent` and `SnoozeAlarmIntent`.

**"Use NLEmbedding plus k-NN for the behaviour learner."** Half wrong. The k-NN half stands;
`NLEmbedding` is measurably unfit — see [Apple Intelligence](#apple-intelligence).

**"The Worker relay needs a ~$10/yr domain."** Wrong. Domain verification was dropped.

**"EventKit sidesteps the Workspace OAuth block."** True in general, moot for the work
calendar — on that account the local store is **empty**.

**"Webhook latency is 3–10 seconds."** No primary source exists. Traced to content-marketing
blogs for paid sync products; no methodology, no sample size. Google's push documentation
makes **no latency claim at all**. Both the webhook and `onEventUpdated` are unmeasured.

**"calarm is unusual."** Wrong — see [Competitive landscape](#competitive-landscape).

**"None of the competitors do push."** Wrong, said twice. OnTimer does. True only of the
EventKit-based subset.

**"Cloudflare Workers need Firebase to reach APNs."** Wrong. Workers expose WebCrypto ECDSA
P-256 and their production egress negotiates HTTP/2.

**"`.fixed` + `preAlert` counts down to the fixed date."** Apple's docs say so; the device
did the opposite and the 8:59 alarm never rang. See
[Countdown timing](#countdown-timing-and-island-width-researched-2026-09-23).

**"The Apps Script read-API can meet ≤60s."** Wrong — not an Apps Script failing. iOS will
not let a rarely-opened app poll in the background at all.

### Agent claims caught, recorded so you trust the right thing

- A research agent concluded the push architecture is "quietly broken" because a push that
  wakes the app to re-read EventKit reads 15-minute-stale data. Sound reasoning, wrong
  target — it had inspected the predecessor iOS target, not calarm. **calarm has a direct Google API
  client**, so a push leads to a fresh Google fetch.
- One agent claimed `MeetingProvider` in the predecessor project "is already a protocol" (it is an enum).
- Four implementation agents once stalled for 600s and wrote zero files.

**Verify agent claims against primary sources before acting on them.**

---

## Apple Intelligence

Read from `FoundationModels.framework` in the iOS 27.0 SDK. Relevant only if the "make it
smarter" idea returns.

- Two variants, introspectable via `model.variant` in iOS 27: `core3` (3B dense) and
  `coreAdvanced3` (20B sparse). **You cannot request a variant.** `coreAdvanced3` needs
  12 GB RAM (community-reported). **Design for the 3B model.**
- Context window: the interface literally contains `return 4096` back-deployed for iOS
  26.0–26.3, deferring to a dynamic `_contextSize` on 27+. Read `contextSize`, never
  hard-code it.
- **Custom LoRA adapters are `obsoleted: 27.0`.** Fine-tuning on the user's calendar is
  permanently off the table.
- `SystemLanguageModel` has **no network-related error case at all**, while
  `PrivateCloudComputeLanguageModel.Error` has `networkFailure` and friends. An API that
  cannot report a network failure is not making network calls.
- **The number that should drive design decisions:** an independent audit measured **18.4%
  refusal on benign summarisation** (competitors 0%), 69.1% confabulation on false-premise
  questions, and confidence AUROC of **0.47** — worse than a coin flip — at a mean stated
  confidence of 98.8%. Never ask the model how sure it is; always have a silent non-LLM
  fallback.
- Rate limiting: **foreground unlimited, background budgeted**, throwing
  `rateLimited(resetDate:)`. The right place for inference is a charging `BGProcessingTask`
  or the foreground, never a widget extension.
- `SpotlightSearchTool` (iOS 27) has a purpose-built `ContentDomain.calendar` with a
  `similarityMatch` semantic-retrieval flag and `SearchReply.Content` cases `.count` and
  `.statistic`, so the *index* does arithmetic the model would get wrong.

**Measured for smart arming (2026-12-12, Mac mini, `scripts/smart-arming-eval/`).** On 63
holdout events: Apple Foundation Models 88% with the concrete shared rules (68% with vague ones:
it skipped dentists and weddings as "personal"); stock Gemma 3 1B 70% and rings for almost
everything; Gemma 3 270M and Qwen3 0.6B unusable (empty answers / ring everything). Fine-tuning
Gemma 3 1B with LoRA on 3,000 synthetic events labelled by Gemma 3 4B lifted it to 89% and 84%
agreement with Apple (kappa 0.56), surviving int4 `.litertlm` conversion. Laya (open "System
1" decision model, ModernBERT-large, Apache 2.0) scored 70% as multiple choice but 37% as
yes/no, and int8 ONNX dropped it to 56%: wording-sensitive and not phone-sized. TypeSafe's
Jev is closed and cloud-only. Apple's model on macOS refused everything with error 1013 for
~20 min under concurrent load, then recovered. INFERRED: don't run it alongside heavy jobs.

**The user's own rules (2026-12-25, `rules_eval.py`, 82 synthetic cases).** Apple's model follows
88% when the rules end the instructions (85% on the holdout), 70% when they sit in the prompt, and
the 20 events no rule is about all kept their answer. As a separate "does a rule apply?" question it
fell to 78% and silenced more. Weakest: a person ("Rohan") and a day ("Fridays"). It refused 5 of
328 prompts (pills, a medicine), which leaves the default alarm. CALarm's Gemma 3 1B fine-tune of
2026-12-12 follows 50 to 57% however asked, the same as with no rules at all. Fine-tuned further on
matching a rule to an event it reaches 95% (93% on the holdout) when asked first which rule applies, with a second look at a rule that silences.
The cost: 84% on the 63 ordinary holdout events, from 89%, all of it extra alarms and none missed.
Validation loss misled here: it was lowest at iteration 1000, which scored 79% on rules to 1500's 90%.

**`NLEmbedding` is measurably unfit for this app.** Run against the live framework —
English sentence embeddings, distance 0–2, lower is more similar:

```
0.9913  "Weekly engineering standup"  <>  "Daily team sync meeting"
1.1065  "Weekly engineering standup"  <>  "Root canal at the dentist"
1.0884  "1:1 with manager"            <>  "one on one with my boss"
1.2915  "1:1 with manager"            <>  "Flight to Tokyo"
1.1483  "Focus time - do not book"    <>  "Design review w/ Priya (external)"
```

A near-paraphrase (1.0884) scores **worse** than a completely unrelated pair (1.1065). Word
embeddings are worse: a 57k GloVe-era vocabulary knows nothing about standup, retro, sprint,
1:1 or OOO. **Do not build event similarity on this.** Use structured features — recurrence
ID, attendee count, hour of day, organiser-is-me, duration, past dismiss/snooze counts. A
plain frequency table over `(recurrenceID, action)` will beat k-NN for months.

---

## Fixed and verified

Detailed evidence for the September 2026 sync fixes, kept because each write-up explains a
trap that can be re-entered. Shipped in `efc14bd`; see [CHANGELOG.md](CHANGELOG.md).

**Background sync was registered too late to exist.** `BGTaskScheduler` requires every
launch handler to be registered before `didFinishLaunchingWithOptions` returns.
`MorningSyncScheduler.register` was called from `ScheduleStore.bootstrap()`, which runs from
a SwiftUI `.task` — after launch returned. The 6am and hourly syncs were written correctly
and had **never been installed**. Both `submit` calls were also `try?` with no logging, so
failure was invisible too. This was the actual cause of "no live sync".

**The same meeting could produce two alarms.** The only dedup was
`isGoogleMirroredCalendar`, which lowercase-substring-matches `calendar.source.title` for
"google"/"gmail". A Google account added to iOS as a generic CalDAV entry titled "Work" does
not match. Now `ScheduleEventSourcePolicy.merge(eventKit:google:)` — a pure function. Google
wins collisions. The collision key is normalised title plus start time **truncated to the
minute**, because the two sources disagree by sub-second amounts on the same meeting.

**The incremental sync was structurally undefined.** The token was minted from a request
carrying `timeMax` and `orderBy`, both forbidden alongside a `syncToken`, and Google requires
every *other* parameter to match. The parameter set was **impossible to match**. Also
`timeMax` is an absolute date baked into the token, so deltas would never mention an event
past the window. Restructured so the incremental is a **change detector**: one cheap request
per calendar in steady state; the bounded expensive fetch runs only on a non-empty delta,
410, or error. The error path **fails open** deliberately.

**Every calendar ID was double percent-encoded.** Callers encoded with
`addingPercentEncoding(withAllowedCharacters: .urlPathAllowed)`, then `get()` assigned to
`URLComponents.path`, whose setter escapes the `%` again:

```
after addingPercentEncoding: team%20room@group.calendar.google.com
final URL:                   team%2520room@group.calendar.google.com
```

Only bites IDs with characters outside `.urlPathAllowed` — **which includes every Google
holiday calendar** (`en.usa#holiday@group.v.calendar.google.com`). Fixed by assigning to
`percentEncodedPath`.

**Focus blocks would have fired alarms.** calarm decoded no `eventType` at all. The owner
runs a separate Apps Script, "Focus Block Creator", that converts every solo event into
`eventType: 'focusTime'` — so their calendar is deliberately full of blocks whose entire
purpose is not being interrupted. Now filters `focusTime`, `outOfOffice`, `workingLocation`
and `birthday`. `fromGmail` is deliberately **left alertable**. Unknown values **fail open**.

**Concurrency annotations.** This target sets `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`
with `SWIFT_VERSION = 5.0`, so an unannotated `static func` or `struct` is MainActor-isolated
and **nobody has ever seen the diagnostic**. Pure helpers and DTOs need explicit
`nonisolated`. `IsolatedConformances` warnings went from 29 to 15.

---

## Known problems not fixed, and why

- **A Focus change while CALarm is not running does not reschedule.**
  `ScheduleStore.applyFocusVibrate` persists `Key.focusVibrate` but reschedules only if
  `ScheduleStore.active` exists. Armed alarms keep their old sound until the next launch or
  foreground. Turning vibrate *off* that way leaves alarms silent for a while.
- **A missed vibration is missed.** The ringing fallback was removed on 2026-09-25 by the
  owner's rule of exactly one ring per chosen offset. It had also rung after dismissed
  vibrations.
- **`Key.alarmTitles` stores a signature, not a title** (`title|ring` / `title|vibrate`). The
  name is historical; renaming needs a migration and buys nothing.

- **An occurrence-ID change can still leave an orphan alarm behind**, but only when the
  sync that removed it could not be trusted (that source failed, or came back empty) or the
  stored baseline did not list it. Orphans at a fire time no managed alarm shares are kept
  until they fire (fail open). Orphans that coincide with a managed alarm are cancelled as
  duplicates since 2026-09-24. *Correction (2026-12-19):* this file said an orphan "cannot be
  tied back to its meeting"; the alarm journal's `.scheduled` entries do map alarm ID to
  occurrence ID, capped at 500 entries.

- *Fixed 2026-12-19:* a meeting moved or cancelled while CALarm was not running rang at its
  old time, and a moved one lost its per-event setting, because removals and
  `EventContinuity` compared against the in-memory events, empty after a cold launch. The
  stored change baseline (now with start and end) stands in (`RemovedAlarmPolicy`).

- **`ScheduleStore` is a ~640-line god object** with 16 `@Published` properties that
  instantiates its own services, so it cannot be constructed in a test without EventKit and
  AlarmKit. This is the structural obstacle to extending the app. Chip at it by extracting
  pure functions, as `ScheduleEventSourcePolicy` did. Do not attempt a big refactor.
- **`RescheduleCoordinator` has a narrowed but unclosed race.** `perform` cancels the
  previous task and immediately overwrites `inFlightTask` without awaiting cancellation, so
  two overlapping passes can interleave `AlarmManager` calls. The generation token guards
  only `lastSummary`, which is **written and never read**. Everything is `@MainActor` so
  interleaving only happens at `await` points. **Corrected 2026-12-24:** this said the
  reconcile converges. It did not: a cancelled pass saved its fingerprint, so the next pass
  skipped the alarms it never reached. Fixed in 1.0.6 (a cancelled pass saves nothing); the
  overlap itself still has no tests.
- **`CalarmPersistence` grows without bound.** One override per *occurrence*, nothing prunes.
  `removeOverride` is called only from a test's `defer`. Fine at year one, not at year three.
- **Schema version 3 has no migration.** `currentSchemaVersion = 3`, the guard is
  `storedVersion < currentSchemaVersion`, and the body only handles `storedVersion < 2`.
  Harmless today, a landmine when you add step 4.
- **Google events can never show a calendar colour.** `ScheduleStore` hardcodes
  `calendarColorHex: nil` for Google events and `GoogleCalendarListEntry` never decodes
  `backgroundColor`/`colorId`. The calendar-colour tint feature silently does nothing for
  exactly the events the Google path exists to serve.
- **`CalendarSummary.colorHex` holds `cgColor?.components?.description`** — the Swift debug
  description of an array, e.g. `"[1.0, 0.5, 0.0, 1.0]"`. Never rendered, so harmless;
  `CalarmShared/CalendarColor.hexString` is the correct implementation.
- **Dead code**, confirmed zero call sites: `CalarmDeepLink.occurrenceID(from:)`.
- **Tests mutate `UserDefaults.standard`** with no suite isolation, so running the suite
  changes the app's stored state on that machine.
- **`CalarmTests` compiles `CalarmShared/` directly into itself** *and* does
  `@testable import Calarm`, so every shared type exists twice in the test process.
  `CalendarColorTests` is silently testing the test target's copy.
- **All-day events are excluded by design** (`filter { !$0.isAllDay }`). Stated in the UI so
  it doesn't read as a bug.

### Worth stealing from the predecessor iOS target

Not a recommendation to resurrect it — just where the useful bits are, in the predecessor project
under `ios/`:

- `AlarmPlan.swift` — a **pure, Foundation-only** alarm planner with 16 tests, each pinning
  a specific AlarmKit trap (same-minute grouping, truncation, the `preAlert: 1` landscape
  workaround). Compiled into the test target with no framework import.
- `docs/ios-app.md` — an eight-entry table of deliberate design-law departures. Note that
  line 77 claims EventKit freshness is "minutes", which is wrong — it is 15–60 minutes.
- The `CalendarSource` protocol seam, if calarm ever needs more than two sources.

---

## Primary sources

**Apple** — AlarmKit FAQ [797158](https://developer.apple.com/forums/thread/797158) ·
00:00 firing + 13k dataset [820388](https://developer.apple.com/forums/thread/820388) ·
26.2 regression [809398](https://developer.apple.com/forums/thread/809398) ·
late firing [798619](https://developer.apple.com/forums/thread/798619) ·
landscape + `preAlert` fix [806681](https://developer.apple.com/forums/thread/806681) ·
zombie Live Activity [812006](https://developer.apple.com/forums/thread/812006) ·
Island timer updates [757140](https://developer.apple.com/forums/thread/757140) ·
`.timer` over-expansion [723316](https://developer.apple.com/forums/thread/723316) ·
DTS on NSE after force-quit [808088](https://developer.apple.com/forums/thread/808088) ·
NSE limits [770880](https://developer.apple.com/forums/thread/770880) ·
background execution limits [685525](https://developer.apple.com/forums/thread/685525) ·
Critical Alerts denied [690030](https://developer.apple.com/forums/thread/690030) ·
DTS redirects to AlarmKit [812358](https://developer.apple.com/forums/thread/812358) ·
[WWDC25/230](https://developer.apple.com/videos/play/wwdc2025/230/) ·
[WWDC26/223 Live Activities](https://developer.apple.com/videos/play/wwdc2026/223/) ·
[scheduling-an-alarm-with-alarmkit](https://developer.apple.com/documentation/AlarmKit/scheduling-an-alarm-with-alarmkit) ·
[AlarmPresentationState](https://developer.apple.com/documentation/alarmkit/alarmpresentationstate) ·
[pushing-background-updates](https://developer.apple.com/documentation/usernotifications/pushing-background-updates-to-your-app) ·
[UNNotificationServiceExtension](https://developer.apple.com/documentation/usernotifications/unnotificationserviceextension)

**Cloudflare / APNs** — [workerd#4841](https://github.com/cloudflare/workerd/issues/4841) ·
[Codakuma](https://codakuma.com/pushy/) ·
[FiveSheepCo/cloudflare-apns2](https://github.com/FiveSheepCo/cloudflare-apns2) ·
[Workers WebCrypto](https://developers.cloudflare.com/workers/runtime-apis/web-crypto/) ·
[Workers limits](https://developers.cloudflare.com/workers/platform/limits/)

**Google** — [Calendar push guide](https://developers.google.com/workspace/calendar/api/guides/push) ·
[events.watch](https://developers.google.com/workspace/calendar/api/v3/reference/events/watch) ·
[events.list](https://developers.google.com/workspace/calendar/api/v3/reference/events/list) ·
[domain verification retired](https://support.google.com/googleapi/answer/7072069) ·
[Manage App Audience](https://support.google.com/cloud/answer/15549945?hl=en)

**Open source** — [RiseAndGrind](https://github.com/kevinjdolan/RiseAndGrind) (its
`AlarmEventJournal.swift` logs `systemUptime` and `processID` alongside wall clock — the
pattern calarm's alarm journal follows) ·
[dividing-by-zaro/blur](https://github.com/dividing-by-zaro/blur) (AlarmKit Live Activity
with all three modes) ·
[arsensgitacc/CalSync](https://github.com/arsensgitacc/CalSync) (Google Calendar API +
AlarmKit — calarm's exact architecture) ·
[mrblog/CalendarSiren](https://github.com/mrblog/CalendarSiren) ·
[bannzai/Alarmify](https://github.com/bannzai/Alarmify/issues/5) ·
[PuckAlarm](https://github.com/DanielBordencea/PuckAlarm)

**Market** — [Beacon](https://apps.apple.com/us/app/id6752361800) ·
[Show HN: Beacon](https://news.ycombinator.com/item?id=45409519) ·
[9to5Mac on KeyAlarm](https://9to5mac.com/2026/09/05/indie-app-spotlight-keyalarm-calendar-events-into-alarms/) ·
[MacRumors on iOS 26 alarm apps](https://www.macrumors.com/2025/06/11/ios-26-third-party-alarm-apps/)
