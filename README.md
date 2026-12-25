<div align="center">

<img src="docs/assets/readme/icon.png" width="128" height="128" alt="CALarm icon">

<h1>CALarm</h1>

<p><b>Your calendar, as real alarms.</b></p>

<p><i>A calendar notification is a banner you swipe away. A meeting deserves an alarm.</i></p>

<h6>

![iOS 26+](https://img.shields.io/badge/iOS-26%2B-111111?style=flat-square&logo=apple&logoColor=white)
![Swift](https://img.shields.io/badge/Swift-SwiftUI-FF736B?style=flat-square&logo=swift&logoColor=white)
![AlarmKit](https://img.shields.io/badge/AlarmKit-native-FF736B?style=flat-square)
![Live Activities](https://img.shields.io/badge/Live%20Activities-Dynamic%20Island-111111?style=flat-square)
![Android](https://img.shields.io/badge/Android-Kotlin%20%2B%20Compose-111111?style=flat-square&logo=android&logoColor=white)
[![App Store](https://img.shields.io/badge/App%20Store-free-555555?style=flat-square&logo=appstore&logoColor=white)](https://apps.apple.com/us/app/calarm-calendar-alarms/id6787163619)
[![Google Play](https://img.shields.io/badge/Google%20Play-available-555555?style=flat-square&logo=googleplay&logoColor=white)](https://play.google.com/store/apps/details?id=com.calarmapp.calarm)
![License: MIT](https://img.shields.io/badge/license-MIT-555555?style=flat-square)

</h6>

<a href="https://apps.apple.com/us/app/calarm-calendar-alarms/id6787163619"><b>App Store</b></a> ·
<a href="#on-android"><b>Android</b></a> ·
<a href="#how-it-works"><b>How it works</b></a> ·
<a href="#features"><b>Features</b></a> ·
<a href="#why-not-just-a-notification"><b>Why</b></a> ·
<a href="#build-it"><b>Build it</b></a>

<br><br>

<img src="docs/assets/readme/schedule.png" width="32%" alt="Schedule with the next-alarm flip board">&nbsp;&nbsp;&nbsp;<img src="docs/assets/readme/settings.png" width="32%" alt="Settings sheet">

<sub>iPhone. Demo calendar data, captured from the app's screenshot mode.</sub>

</div>

<br>

## The problem

Calendar reminders are notifications. Silent mode mutes them, Focus hides them, and a
buried banner is exactly how a meeting gets missed. iOS 26 finally lets third-party apps
schedule **real alarms** through AlarmKit: the same full-screen, ring-through-silent alert
as the Clock app. CALarm connects that to your calendar, and does the same on Android
with the phone's alarm stream.

**Get it:** free on the [App Store](https://apps.apple.com/us/app/calarm-calendar-alarms/id6787163619)
for iPhone (iOS 26+), and on [Google Play](https://play.google.com/store/apps/details?id=com.calarmapp.calarm) for Android 10 or later.

## How it works

<table>
<tr>
<td width="33%" valign="top">

**1 · Read the calendar**

Events come from your iPhone calendars and straight from Google Calendar and Outlook, with
free/busy shares, recurring series and moved meetings kept in step.

</td>
<td width="33%" valign="top">

**2 · Arm what matters**

Tap the square next to a meeting. Pick one or more lead times: at start, 1, 5, 10, 30 or 60
minutes before, or a day ahead.

</td>
<td width="33%" valign="top">

**3 · It rings**

AlarmKit rings through Silent and Focus, even with the app closed, with Snooze and
Dismiss right on the alert.

</td>
</tr>
</table>

## The countdown, everywhere

<div align="center">

<img src="docs/assets/readme/live-activity.png" width="560" alt="Dynamic Island compact, minimal and expanded views, and the Lock Screen card">

<sub>Dynamic Island (compact, minimal, expanded) and the Lock Screen card. Illustration drawn from the widget's layout and font.</sub>

</div>

Minutes before a meeting, a flight-board countdown appears in the Dynamic Island and on
the Lock Screen, then hands off to the alarm. A compact version is built for Apple Watch
and CarPlay.

## On Android

<div align="center">

<img src="docs/assets/readme/android-schedule.png" width="30%" alt="Android schedule with the next-alarm flip board">&nbsp;&nbsp;<img src="docs/assets/readme/android-event.png" width="30%" alt="Android event with two alarms">&nbsp;&nbsp;<img src="docs/assets/readme/android-settings.png" width="30%" alt="Android settings sheet">

<sub>On <a href="https://play.google.com/store/apps/details?id=com.calarmapp.calarm">Google Play</a>. Sample events.</sub>

</div>

The same departure board, built natively in Kotlin and Jetpack Compose. It reads every
calendar the phone already syncs (Google, Samsung, Outlook, Exchange), arms alarms with
`AlarmManager`, and rings full screen over the lock screen, even on silent. No sign-in. The
only network request it makes itself is the optional smart-arming model download; Google Play
handles update checks.

## Features

- **Real alarms, not banners.** Full-screen AlarmKit alerts that break through Silent and Focus.
- **Several alarms per meeting.** A heads-up at 10 minutes and a final call at start.
- **One ring per minute.** Back-to-back events at the same time merge into one alarm, titled `Standup + 2 more`.
- **Google Calendar built in.** Direct API sync with incremental change detection, alongside EventKit.
- **Outlook too.** Outlook.com, Hotmail and Microsoft 365 calendars through Microsoft Graph,
  read-only. The same meeting seen through several calendars rings once.
- **Android.** A native Kotlin app that reads every calendar the phone syncs and rings on
  the alarm stream, over the lock screen and through silent mode. On Google Play.
- **Fails open.** When the app is unsure whether an event still exists, it keeps the alarm.
  A missed meeting is the one outcome it is built to prevent.
- **Knows when it missed.** An alarm journal compares intended and actual ring times, and a
  missed alarm is flagged on its event and in Status.
- **Arm a whole series.** Arm one occurrence of a recurring meeting, or every one of them.
- **Re-ring if unanswered.** An alarm nobody stops rings again 2, 5 or 10 minutes later.
- **Pause all alarms until a date.** For holidays, without losing any choices. A notice tells
  you when a calendar change moves or drops an armed alarm.
- **Smart arming (experimental, off by default).** An on-device language model decides
  which events ring, whatever the default alarm is: Apple's Foundation Models on iPhone, a fine-tuned Gemma 3 1B on Android.
  On iPhone, add your own rules in plain words (“never ring for lunch”). Each event shows its reason, your own choices win, and an event it has not checked keeps the
  default alarm.
- **Next alarm widget.** Home and Lock Screen on iPhone, home screen on Android.
- **Five original alarm sounds**, or the phone's own alarm tone on Android.
- **Vibrate mode and Focus filter.** Buzz instead of ring, automatically inside a chosen Focus.
- **Flip-board design.** Pixel type, split-flap digits, seven accent colours, light and dark.
- **Private by design.** No account, no server, no analytics. Calendars are read on device.

## Why not just a notification?

| | Calendar notification | Clock alarm | **CALarm** |
|---|:---:|:---:|:---:|
| Follows your calendar automatically | ✓ | – | **✓** |
| Rings in Silent mode | – | ✓ | **✓** |
| Breaks through Focus | – | ✓ | **✓** |
| Full-screen alert with Snooze | – | ✓ | **✓** |
| Live countdown in the Dynamic Island | – | – | **✓** |
| Several lead times per event | ✓ | – | **✓** |

## Build it

CALarm is free and open source under the [MIT License](LICENSE). Clone it, build it, change
it. A fresh clone needs **no keys**: iPhone calendars on iOS and every synced calendar on
Android work out of the box.

**iOS** needs Xcode 26+ and an iPhone on iOS 26. The Simulator runs the app but cannot ring
an AlarmKit alarm.

```bash
git clone https://github.com/parthchandak02/calarm.git
cd calarm
./deploy.sh 1               # Simulator
./deploy.sh 2               # connected iPhone
./scripts/test-logic.sh     # logic tests on macOS, no Simulator
```

To install on your own iPhone, sign with your own Apple team: replace `DEVELOPMENT_TEAM`
and the `com.calarmapp.calarm` bundle ID prefix in `Calarm.xcodeproj` (or in Xcode's Signing
tab), and keep that change out of commits.

**Android** needs JDK 21 and the Android SDK. See [android/README.md](android/README.md).

```bash
cd android
./gradlew testDebugUnitTest assembleDebug lintDebug
adb install app/build/outputs/apk/debug/app-debug.apk
```

**Google Calendar and Outlook** are optional and off on a fresh clone. Turn them on with
your own OAuth clients; both are public clients with no secret:

| | Create | Then run |
|---|---|---|
| Google | iOS OAuth client in Google Cloud, Calendar API, `calendar.readonly` | `./scripts/setup-google-oauth.sh <client plist>` |
| Outlook | Microsoft Entra app registration, all account types, redirect `msauth.com.calarmapp.calarm://auth`, delegated `Calendars.Read` + `User.Read` | `./scripts/setup-microsoft-oauth.sh <client-id>` |

Each writes a gitignored file under `Config/`; the `*.example` files show the shape. Release
credentials (App Store Connect API key, Play upload keystore) follow the same pattern:
`fastlane/.env.example` and `android/keystore.properties.example`.

Contributions are welcome: see [CONTRIBUTING](.github/CONTRIBUTING.md). Report security
problems privately, as [SECURITY.md](SECURITY.md#reporting-a-vulnerability) describes.

<details>
<summary><b>Project layout</b></summary>

```
Calarm/                  App: AlarmKit scheduling, EventKit and Google sync, SwiftUI views
CalarmWidgetExtension/   Live Activity, Dynamic Island, Next alarm widget
CalarmShared/            Types compiled into both targets
CalarmTests/             Unit tests for the scheduling and sync logic
android/                 Android app: Kotlin, Jetpack Compose, its own Gradle build
scripts/                 Release pipeline (ship.sh), OAuth setup and asset tools
Config/                  Build settings; *.local.xcconfig (gitignored) holds your client IDs
docs/                    Website, privacy policy and support pages (GitHub Pages)
```

</details>

<details>
<summary><b>Documentation</b></summary>

| | |
|---|---|
| [AGENTS.md](AGENTS.md) | How to work in this repo: commands, conventions, known traps |
| [STATUS.md](STATUS.md) | Where the project stands and what comes next |
| [RESEARCH.md](RESEARCH.md) | Verified AlarmKit, EventKit and Google Calendar facts, with sources |
| [CHANGELOG.md](CHANGELOG.md) | What changed, build by build |
| [SECURITY.md](SECURITY.md) | What must never be committed, and how to report a problem |
| [CONTRIBUTING](.github/CONTRIBUTING.md) | How to build, bring your own keys and send a PR |
| [LICENSE](LICENSE) | MIT |

</details>

<br>

<div align="center">
<sub>Built with AlarmKit, ActivityKit, EventKit and SwiftUI on iOS, and Kotlin and Jetpack Compose on Android. MIT licensed.</sub>
</div>
