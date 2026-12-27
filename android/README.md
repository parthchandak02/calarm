# CALarm for Android

Native Kotlin + Jetpack Compose port of the iOS app. Same job: arm calendar events and ring
the loudest alarm the platform allows. On Google Play since 2026-12.

## How it maps to iOS

| iOS | Android |
|---|---|
| EventKit + Google Calendar API client | `CalendarContract` provider (`data/CalendarRepository.kt`). Google, Exchange/Outlook and CalDAV accounts all sync into it, so no per-service client |
| AlarmKit | `AlarmManager.setAlarmClock` (exact, Doze-exempt, shows as the next alarm) → `AlarmReceiver` → `AlarmRingService` (foreground service playing on the alarm stream, so silent mode does not mute it) + full-screen notification → `AlarmActivity` over the lock screen |
| `rescheduleIfNeeded` on launch, EventKit change notifications | `SyncWorker`: on app resume, on calendar-provider changes (WorkManager content-URI trigger), hourly, and after reboot, clock or timezone change (`RescheduleReceiver`) |
| Live Activity countdown (`LiveActivityWindow`) | Silent ongoing notification with a system chronometer counting down, posted by an exact alarm `CountdownLead` minutes before the ring (`CountdownWindow`) |
| `UserDefaults` + `EventAlarmPreferences` | `SharedPreferences` behind `KeyValueStore`, same override shape and raw values |
| Focus filter (vibrate during a Focus) | Alarms → Do Not Disturb: read at ring time from `NotificationManager.currentInterruptionFilter`. Android gives other apps no per-mode filter |
| Live Activity tap (`calarm://` deep link) | Countdown notification and `AlarmClockInfo` show intent open `MainActivity` with the occurrence ID |
| Google / Outlook sign-in | None needed: accounts added to the phone (Calendars → *Add a calendar account*) sync into the provider |
| WidgetKit Next alarm widget (App Group `group.com.calarmapp.calarm` snapshot) | Glance app widget (`widget/NextAlarmWidget.kt`), fed by `NextAlarmSnapshot` after each sync and ring |
| App Store lookup + link to the store (`AppUpdateChecker`) | Google Play in-app updates, flexible flow (`data/AppUpdater.kt`, rules in `core/AppUpdate.kt`). Debug, staging and sideloaded copies never see an update: Play only answers for copies it installed |
| Siri App Shortcut | Static launcher shortcut, `res/xml/shortcuts.xml` |
| `AlarmJournal` + `ActivityLog` | Same names in `core/`; ring, stop, snooze and an unanswered timeout are recorded by the receiver and ring service |

Ported rules live in `core/` as pure Kotlin with JVM unit tests: alarm offsets, occurrence IDs,
per-event overrides with pause/resume, the declined-meeting rule (silent unless the setting is
on or armed by hand), cross-calendar dedupe, busy-twin hiding, one ring per minute
(`AlarmGrouping`), the departure-board text, the ring and countdown-card plan with what to
cancel (`RingPlan`), and which calendar rows become events (`CalendarRows`).

## Commands

No emulator: the Mac mini cannot spare the RAM. Verify with unit tests and builds; ring
behaviour needs a real device (`adb install app/build/outputs/apk/debug/app-debug.apk`).

```bash
cd android
export JAVA_HOME=/opt/homebrew/opt/openjdk@21/libexec/openjdk.jdk/Contents/Home
export GRADLE_USER_HOME=/Volumes/ExternalSSD/gradle-home   # keeps caches off the internal disk
./gradlew testDebugUnitTest assembleDebug lintDebug
./gradlew --stop                                          # free the daemon's RAM afterwards
```

`local.properties` (gitignored) holds `sdk.dir=/Volumes/ExternalSSD/android-sdk`. The SDK
there has `platforms;android-37.2` and `platform-tools`, installed with Homebrew's
`android-commandlinetools` cask and `sdkmanager --sdk_root=/Volumes/ExternalSSD/android-sdk`.

## Release signing

Copy `keystore.properties.example` to `keystore.properties` (gitignored, with the `.jks`) and
`./gradlew assembleRelease` signs with it; without it the release APK is unsigned.

CI (`.github/workflows/android.yml`) runs tests, a debug build and lint on any change under
`android/`.

## Not done yet

- On-device checks still open: unlocked heads-up, Snooze, Do Not Disturb, after reboot (now
  re-armed before the first unlock, from a plan in device-protected storage: `LockedBootReceiver`). Locked
  ring, sound in silent mode, Stop and the countdown card passed on a Galaxy S10e (Android 12),
  see RESEARCH.md § Android alarms.
- Parity work (moved-meeting continuity, missed alarms, activity log, Do Not Disturb vibrate,
  calendar-colour tint, tips) is built and unit-tested but not yet checked on a phone.

## Releasing to Google Play

- The upload key and its passwords live outside the repo in `~/.config/calarm-android/` on the
  Mac mini (`calarm-upload.jks`, `keystore.properties`). `android/keystore.properties` is a
  gitignored symlink to that file. Play App Signing holds the app signing key.
- `./gradlew testDebugUnitTest lintRelease bundleRelease` builds
  `app/build/outputs/bundle/release/app-release.aab`. Raise `versionCode` for every upload.
- `./gradlew assembleStaging` builds the same shrunk code as `com.calarmapp.calarm.staging`,
  signed with the debug key, so it installs next to the Play build on a test phone.
- Store listing text and graphics: `android/play/listing/en-US/`. Editing a file does not change
  the live page. To send the text, on the Mac mini: `/usr/bin/python3 scripts/lib/play_upload.py
  --listing ~/.config/calarm-android/play-service-account.json com.calarmapp.calarm android/play/listing`.
  Until the service account has "Manage store presence" that ends in a 403: edit the text in Play
  Console → Grow users → Store presence → Store listings instead.
