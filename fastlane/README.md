fastlane documentation
----

# Installation

Make sure you have the latest version of the Xcode command line tools installed:

```sh
xcode-select --install
```

For _fastlane_ installation instructions, see [Installing _fastlane_](https://docs.fastlane.tools/#installing-fastlane)

# Available Actions

## iOS

### ios bootstrap_asc

```sh
[bundle exec] fastlane ios bootstrap_asc
```

Create App Store Connect app + register bundle IDs (Apple ID + 2FA; does not use API key)

### ios upload_metadata

```sh
[bundle exec] fastlane ios upload_metadata
```

Upload metadata only (no binary) — descriptions, keywords, URLs

### ios screenshots

```sh
[bundle exec] fastlane ios screenshots
```

Generate App Store screenshots via fastlane snapshot (simulator + demo data)

----

This README.md is auto-generated and will be re-generated every time [_fastlane_](https://fastlane.tools) is run.

More information about _fastlane_ can be found on [fastlane.tools](https://fastlane.tools).

The documentation of _fastlane_ can be found on [docs.fastlane.tools](https://docs.fastlane.tools).
