# CALarm for Android

Native Kotlin + Jetpack Compose port of the iOS app. Same job: arm calendar events and ring
the loudest alarm the platform allows. First build, not on Play yet.

## How it maps to iOS

| iOS | Android |
|---|---|
| EventKit + Google Calendar API client | `CalendarContract` provider (`data/CalendarRepository.kt`). Google, Exchange/Outlook and CalDAV accounts all sync into it, so no per-service client |
| AlarmKit | `AlarmManager.setAlarmClock` (exact, Doze-exempt, shows as the next alarm) → `AlarmReceiver` → full-screen, insistent notification on an alarm-usage channel → `AlarmActivity` over the lock screen |
| `rescheduleIfNeeded` on launch, EventKit change notifications | `SyncWorker`: on app resume, on calendar-provider changes (WorkManager content-URI trigger), hourly, and after reboot, clock or timezone change (`RescheduleReceiver`) |
| `UserDefaults` + `EventAlarmPreferences` | `SharedPreferences` behind `KeyValueStore`, same override shape and raw values |

Ported rules live in `core/` as pure Kotlin with JVM unit tests: alarm offsets, occurrence IDs,
per-event overrides with pause/resume, the declined-meeting rule (silent unless the setting is
on or armed by hand), cross-calendar dedupe, busy-twin hiding, one ring per minute
(`AlarmGrouping`), and the departure-board text.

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

## Not done yet

- On-device check of ringing: locked, unlocked, Do Not Disturb, after reboot.
- Release signing and a Play Console listing (`USE_EXACT_ALARM` and full-screen intent need
  the alarm-app declaration there).
- Live Activity equivalent (an ongoing countdown notification), themes and accents, tips,
  activity log.
