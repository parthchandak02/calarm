# Security & privacy (repository)

Last audited: 2026-08-13 (Google Calendar OAuth integration)

## What this app stores on device

| Data | Location | Leaves device? |
|------|----------|----------------|
| Alarm preferences per calendar event | `UserDefaults` (via `CalarmPersistence`) | No |
| Default alarm offset & snooze | `UserDefaults` | No |
| Theme (appearance + accent) | `UserDefaults` | No |
| On-device calendar events | EventKit (system); read-only at runtime | No app upload |
| Google connected account email | `UserDefaults` (display only) | No |
| Enabled Google calendar IDs & sync tokens | `UserDefaults` | No |
| Google OAuth tokens (access/refresh) | iOS Keychain (via Google Sign-In SDK) | No app upload |
| Outlook account name & disabled calendar IDs | `UserDefaults` (display / choices) | No |
| Outlook refresh token | iOS Keychain, `AfterFirstUnlockThisDeviceOnly` (`KeychainStore`) | No app upload |

No Calarm-operated accounts, analytics SDKs, or backend servers for user data.

## Optional Google Calendar integration

When the user connects Google Calendar in Settings:

1. **Sign-in** — Google Sign-In presents the OAuth flow. The Google Sign-In SDK stores OAuth tokens in the iOS Keychain.
2. **Network** — CALarm calls the Google Calendar API over HTTPS at `https://www.googleapis.com/calendar/v3/` (calendar list and event endpoints). Requests include a short-lived OAuth access token in the `Authorization` header. Calendar event data is fetched for display and alarm scheduling only; it is not uploaded to any Calarm server.
3. **Local storage** — The connected Google account email, enabled calendar IDs, last sync timestamp, and per-calendar sync tokens are stored in `UserDefaults` via `CalarmPersistence`. Disconnecting clears these preferences and signs out via the Google Sign-In SDK.

Without Google Calendar connected, the app reads only on-device EventKit calendars and makes no Google API calls.

## Optional Outlook integration

When the user connects Outlook in Settings:

1. **Sign-in** — `MicrosoftAuthManager` runs the OAuth 2.0 authorization-code flow with PKCE in `ASWebAuthenticationSession` against `login.microsoftonline.com/common`. CALarm is a public client: there is no client secret anywhere. The refresh token goes to the Keychain; the access token lives only in memory.
2. **Network** — `GET` requests to `https://graph.microsoft.com/v1.0/me/calendars` and `…/calendarView`, scope `Calendars.Read` only. `@odata.nextLink` is followed only when it points at `graph.microsoft.com`, so a response cannot send the token elsewhere.
3. **Disconnect** deletes the Keychain token and the Outlook preferences.

## What must never be committed

- `fastlane/.env` (App Store Connect API keys)
- `*.p8` / `AuthKey_*.p8`
- `ExportOptions.plist` (signing export; local)
- `Calarm/GoogleService-Info.plist` (Google OAuth client ID; local)
- `Config/Google.local.xcconfig` (generated from that plist by `scripts/setup-google-oauth.sh`)
- `Config/Microsoft.local.xcconfig` (Outlook client ID, written by `scripts/setup-microsoft-oauth.sh`)
- `build/`, `build-device/`, `build-sim/`, `DerivedData/`
- Device UDIDs or named device identifiers in docs/scripts
- Personal machine paths (`/Users/...`) in shared docs or scripts; machine names outside
  AGENTS.md § Owner's setup

All of the above are covered by `.gitignore` or project conventions.

## Intentionally public in this repo

These identify the app / Apple Developer account but are **not secrets** (they also appear in signed IPAs):

- Bundle IDs: `com.calarmapp.calarm`, `com.calarmapp.calarm.CalarmWidgetExtension`
- Apple Developer Team ID in `Calarm.xcodeproj` and `fastlane/Appfile` (required for local signing)

## App Store publishing

- API keys and `.p8` files stay in `fastlane/.env` (gitignored) and outside the repo.
- `ExportOptions.plist` is local-only; use `ExportOptions.plist.example` as a template.
- Privacy/support pages in `docs/` are public by design once GitHub Pages is enabled.
- Contact email on support/privacy pages is intentional for App Store Connect URL validation.

## Git history purge (2026-09-24)

Rewritten with `git filter-repo` and force-pushed to `origin/main` (the only branch):

- App Store Connect API key ID and TestFlight tester-group ID → placeholders
- Personal machine paths (`/Users/<name>/…`)
- Employer details: work email, internal policy quotes, internal tool and channel names —
  lines redacted to `[redacted]` in old revisions
- Every author and committer set to the owner's personal address

**Every commit hash changed.** Hashes quoted in CHANGELOG.md before this date refer to the old
history. To update a clone: `git fetch origin && git reset --hard origin/main` (keeps
gitignored files such as `fastlane/.env`).

## Git history purge (2026-06-30)

The following were removed from **all commits** via `git filter-repo` and force-pushed to `origin/main`:

- Physical device UDID (`00008150-…`) from agent docs
- Personal machine paths (`/Users/<name>/…`)
- Xcode “Created by …” file headers in widget sources

**If you cloned before this purge:** delete your local clone and re-clone, or run `git fetch origin && git reset --hard origin/main`. Old commit SHAs (`bb30337`, `719d2b6`, etc.) are invalid on the remote.

Forks and local copies made before the force-push may still contain the old history until their owners rebase or delete the fork.

## Reporting

If you find credentials or personal device data in the repository, rotate affected Apple API keys and open an issue. Do not commit device UDIDs or local machine paths in docs or scripts.
