---
name: calarm-site-sync
description: >-
  Review and update CALarm's public pages (the GitHub Pages site in docs/: home, support,
  privacy; and the App Store description) for a new release or feature. Use when
  scripts/check-site.sh or the Website workflow fails, before ship.sh release, when a
  feature changes what users see, or when asked whether the site is up to date.
---

# Keep the CALarm website in step with the app

The site at `calarm.parthchandak.info` is served by GitHub Pages from `docs/` on `main`.
App Store Connect links its support and privacy pages, Google's OAuth review reads the
privacy page, and the Play listing will too. A page that describes last month's app costs
trust, and a privacy page that misses a data flow can cost a review.

## What enforces it

| Where | What happens |
|---|---|
| `scripts/check-site.sh` (`ship.sh site`) | Offline: links, store URLs, `iOS <min>` stated, every calendar service the code calls named on every page, review marker vs current versions |
| `ship.sh release` | Refuses to submit while the check fails |
| `ship.sh doctor` | Warns |
| `.github/workflows/site.yml` | Same check on PRs and pushes to `main` that touch the app, site or metadata; weekly `--live` run fetches the pages and confirms Pages deployed `main` |

The review marker is `<meta name="calarm-site-reviewed" content="ios X; android Y">` in
`docs/index.html`. `ship.sh version x.y.z` (or an Android `versionName` bump) makes it
stale on purpose, so the Website check on `main` fails and GitHub emails the owner.

## The review, step by step

1. **What changed for users.** Read CHANGELOG.md from the version the marker names to now.
   Only user-visible changes matter: new calendar sources, platforms, settings names,
   permissions, data the app reads or sends, minimum OS, price.
2. **Read every page against it**: `docs/index.html` (hero, How it works, The details),
   `docs/support.html` (one section per calendar source, Settings paths spelled as the app
   spells them), `docs/privacy.html` (every network destination and stored token; the
   "Last updated" date if you change it), and `fastlane/metadata/en-US/description.txt`.
3. **Change only what is now wrong.** No changes is a valid outcome. Do not advertise a
   feature before users can get it: an iOS feature is live when its version is
   `READY_FOR_DISTRIBUTION`; Android features wait for a Play listing.
4. **Bump the marker** to the current `MARKETING_VERSION` and Android `versionName`, even if
   nothing else changed: that is the record that the review happened.
5. `./scripts/check-site.sh` passes. Commit both together, e.g. "Review the site for 1.0.2".
6. **Privacy changes are outward-facing.** A new data flow means the privacy page changes
   *before* the build that adds it is submitted, and App Store Connect's App Privacy answers
   may need the owner (browser only).

## Extending the check

Add a fact when the site states something the code can prove (a version, a service, a
permission). Keep it grep-cheap and runnable on macOS bash 3.2. Do not check marketing
wording; that is the review's job.

## House style for the pages

Plain sentences, Settings paths in `<strong>` with `→`, matching the existing pages.
