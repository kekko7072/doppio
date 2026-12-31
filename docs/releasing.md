# Releasing

1. Give the version in `app/pubspec.yaml` (raise the number after `+` too), `app/snap/snapcraft.yaml`, `mcp/package.json`,
   `firmware/core/Cargo.toml` and `firmware/dongle/Cargo.toml`, and move the changelog's "Unreleased" notes under it.
2. Merge to `main`, then push the tag: `git tag v0.2.0 && git push origin v0.2.0`.
3. GitHub Actions builds Android, Linux, a Linux Snap, macOS, Windows and web, checks the board,
   compiles the firmware, runs it in the emulator, and publishes a release with checksums. Nothing is published if any part fails.
4. Publish the website: see [`site/SKILL.md`](../site/SKILL.md).

The Android and macOS builds in a release are previews, not signed with a store identity. The Windows ZIP
contains `Doppio.exe` and its runtime files. Android may
ask you to uninstall the previous preview first; macOS asks for confirmation in Privacy & Security.

App Store and Google Play preparation is tracked in [`stores.md`](stores.md).
Uploads wait until the app has been tested with a real board.
