# What only you can do (App Store release)

**Status (2026-12-02):** CALarm 1.0 is submitted and waiting for App Review, release type
After approval. Updates now go through `scripts/ship.sh`; see AGENTS.md § Commands.

## Every App Store update

Run on the Mac mini, or ask the agent to, in this order:

1. `ssh -t macmini-remote '~/projects/calarm/scripts/ship.sh version 1.0.1'` (pick the number)
2. `ssh -t macmini-remote 'SKIP_SIM_TESTS=1 ~/projects/calarm/scripts/ship.sh beta'`, then
   test the TestFlight build on your phone. Repeat as needed.
3. `ssh -t macmini-remote '~/projects/calarm/scripts/ship.sh release'` and type the version
   when asked. It uploads metadata, attaches the build, validates and submits.

## Only in the browser

- Apple agreements (App Store Connect → Business) when they expire or change.
- App Privacy, if what the app collects ever changes (today: Data Not Collected).
- App Compliance declarations, if Apple adds one (it blocked the first 1.0 submit).
- Anything App Review asks in its messages.

## Optional

- Delete the old "CALarm iOS" OAuth client in Google Cloud project `useful-field-497119-k5`.
