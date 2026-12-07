# Security & privacy (repository)

Last audited: 2026-12-07 (open-source readiness: working tree and all 176 commits on every
branch, iOS, Android and Outlook)

## Reporting a vulnerability

Please **do not open a public issue** for a security problem or a leaked credential. Use
GitHub's private report instead: the repository's **Security** tab → **Report a
vulnerability**. You can expect a reply within a week. If a credential is involved it will
be rotated first and the fix published after.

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
- `android/keystore.properties`, `*.jks`, `*.keystore` (Play upload key: losing or leaking it
  locks out updates), `android/local.properties`, `google-services.json`
- Signing material: `*.p12`, `*.cer`, `*.mobileprovision`, `*.pem`
- An OAuth **client secret** of any kind. Both sign-ins are public clients (PKCE), so none
  is ever needed
- `build/`, `build-device/`, `build-sim/`, `DerivedData/`
- Device UDIDs or named device identifiers in docs/scripts
- Personal machine paths (`/Users/...`) in shared docs or scripts; machine names outside
  AGENTS.md § Owner's setup

All of the above are covered by `.gitignore`. `.githooks/pre-commit` also refuses them, and
staged lines that look like private keys or API secrets; enable it once per clone with
`git config core.hooksPath .githooks`. Templates with empty values (`*.example`) are the
only versions that belong in git.

## Audit 2026-12-07

Scanned the working tree and the full history of every branch (176 commits) for: private
keys, `.p8`/`.p12`/`.jks`/`.mobileprovision`/`.env` files ever added, Google API keys and
OAuth client secrets, GitHub/AWS/Slack tokens, App Store Connect key and issuer IDs,
keystore passwords, personal machine paths and device UDIDs. **Nothing found.** The only
`.env`-shaped file ever committed is `fastlane/.env.example`, with empty values. All commits
are authored by the owner (plus one Dependabot PR).

## Intentionally public in this repo

These identify the app / Apple Developer account but are **not secrets** (they also appear in signed IPAs):

- Bundle IDs: `com.calarmapp.calarm`, `com.calarmapp.calarm.CalarmWidgetExtension`
- Apple Developer Team ID in `Calarm.xcodeproj` and `fastlane/Appfile` (required for local signing)
- The Outlook Entra **client ID** (a GUID in STATUS.md). It identifies a public client and
  grants nothing on its own; the app registration has no secret
- The owner's contact email on the privacy and support pages (App Store requirement)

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

## If something leaks

Rotate first, clean up second: revoke the App Store Connect key (Users and Access →
Integrations), the Google or Microsoft client, or the Play upload key (Play Console → App
integrity → request upload key reset). Removing a file from history does not un-leak it:
forks, clones and caches keep it.
