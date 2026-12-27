---
name: doppio-app
description: Run, change, test or release the Doppio Flutter app (iOS, Android, macOS, Windows, Linux, web). Use for any work in app/.
---

# Doppio app

Goal: as few screens and words as possible. A new user should control something within a minute.

## Where things are

- `lib/core`: protocol, profiles, keymap. No Flutter, no Bluetooth.
- `lib/device`: the dongle, real or simulated, behind `DongleLink`.
- `lib/agent`: the MCP server inside the app. `lib/ui`: screens.

## Run

```bash
flutter run                                    # then "Try without hardware"
flutter build ios --simulator --debug          # iOS simulator
```

## Check before finishing

```bash
flutter analyze && flutter test
flutter test integration_test -d DEVICE        # the whole app on a phone or simulator
```

## Rules

- Protocol changes start in `../protocol`.
- Every key and button must be released when a screen closes or the link drops.
- Never say something works on the dongle unless it was tried on one.

## Release

1. Set `version` in `pubspec.yaml` and add it to `../CHANGELOG.md`.
2. Pushing a `v*` tag builds every platform and attaches the files to a GitHub release.
3. App Store and Google Play uploads start only by hand: see `../docs/releasing.md`.
   Do not upload before the owner has tested the app with real hardware.
