# App Store and Google Play preparation

This is a release worksheet for the phone app. The shared app identifier is
`io.vezz.doppio`; keep it unchanged after either store creates an app record.
The D1001 board has not yet been manufactured or tested, so do not submit the
app for public release until the real-board checks in `hardware.md` pass.

## Build and signing

The version and build number come from `app/pubspec.yaml`. Increase both for
each new store upload. The normal Android release build remains a debug-signed
preview. A Play upload must use a private upload key and Play App Signing.
Keep the keystore and passwords outside Git. To make a store-signed bundle:

```bash
cd app
export DOPPIO_UPLOAD_KEYSTORE=/absolute/path/to/upload-key.jks
export DOPPIO_UPLOAD_STORE_PASSWORD=...
export DOPPIO_UPLOAD_KEY_ALIAS=...
export DOPPIO_UPLOAD_KEY_PASSWORD=...
DOPPIO_STORE_RELEASE=1 flutter build appbundle --release
```

The output is `app/build/app/outputs/bundle/release/app-release.aab`. The build
fails if any signing input is absent. Record the upload certificate fingerprint
in Play Console; back up the key in the owner's secure storage. Do not use the
debug-signed preview APK or bundle for Play. Current Play submissions require
target API 36 or newer; check the merged manifest before upload.

For iOS, use the existing `io.vezz.doppio` bundle ID and Apple team in Xcode.
Archive the Release scheme with an App Store distribution profile, then upload
through Xcode Organizer or Transporter. Signing and App Store Connect access
must belong to the owner's Apple Developer account. The existing iOS project
has local edits; review those before archiving.

## Listing draft (English)

| Field | Text |
| --- | --- |
| Store name | Doppio: USB Keyboard & Mouse |
| Apple subtitle | Phone control for USB hosts |
| Apple keywords | gamepad,trackpad,gps receiver,hid,bluetooth dongle,remote control,macro |
| Google Play short description | Control a USB host with your phone: keyboard, mouse, gamepad and GPS. |
| Category | Utilities / Tools |
| Website | https://doppio.vezz.io |
| Support | https://github.com/kekko7072/doppio/issues |
| Privacy policy | https://doppio.vezz.io/privacy |

Suggested full description:

> Use your phone as a USB keyboard, mouse, gamepad or GPS receiver with the
> Doppio D1001 Bluetooth-to-USB dongle. Choose a device profile. Type text, use a touch
> trackpad, move a game stick, or share your phone's position while the GPS
> screen is open. Record input sequences and replay them. You can also start
> a local MCP server to let an AI agent you choose control the connected device.
>
> A compatible Doppio dongle is required to control another device. Try the
> built-in simulation to explore the app without hardware. The app has no
> account, ads or analytics.

Keep the first two lines descriptive: store search and previews often truncate
the rest. Use the same feature names in captions for real app screenshots, and
show the D1001 design render with a clear "design render" label. Do not promise
that the simulation controls a second device. Revisit this copy if direct
phone-to-host Bluetooth HID support is added and tested.

The review notes should explain how to choose **Try without hardware** so
reviewers can inspect all screens. Supply a real D1001 unit and pairing steps
if either review team requests hardware for the core function.

## Store console work

- Confirm the developer accounts, legal entity, contact email, distribution
  countries, pricing, and support contact with the owner.
- Google Play: create the app with package `io.vezz.doppio`, enroll in Play App
  Signing, upload the store-signed AAB to internal testing, and complete app
  access, ads, content rating, target audience, and Data safety declarations.
- App Store Connect: create the iOS app record with bundle ID
  `io.vezz.doppio`, upload an archive to TestFlight, complete age rating,
  export compliance, app privacy, support and privacy URLs, and review notes.
- Review privacy answers against the exact release build and included SDKs.
  The current policy says no data is sent to the developer. Location can be
  sent to the user's dongle and USB host; an enabled local MCP server gives
  holders of its access key access to device input and the recent log.
- Capture final screenshots from release builds: two to eight Android phone
  screenshots, at least one current iPhone screenshot, and a 13-inch iPad
  screenshot if iPad distribution stays enabled. Google Play also requires a
  1024 × 500 feature graphic. Show real app screens and avoid a debug banner.
- Run `flutter analyze`, `flutter test`, and the Android and iOS device tours.
  Repeat the Bluetooth, keyboard, mouse, gamepad, GPS, sequence, and agent
  checks against a physical D1001 before public submission.

Store limits and requirements change. Recheck the [Play target API guide](https://developer.android.com/google/play/requirements/target-sdk), [Play preview asset guide](https://support.google.com/googleplay/android-developer/answer/9866151), and [Apple screenshot specifications](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications) before upload.

## Desktop distribution

The tag workflow also builds a Windows bundle with `Doppio.exe`, a Linux Snap,
and a macOS preview app. The Windows executable needs its adjacent DLLs and
`data` folder, so distribute the complete ZIP. The Snap package recipe is
`app/snap/snapcraft.yaml`; keep its version in step with `pubspec.yaml`. It is
marked `devel` while the hardware remains untested. The `bluez` interface
requires a manual connection after installation (`snap connect doppio:bluez`),
and store review may require a permission declaration.

To make the Snap installable through the Snap Store, the owner must register the
`doppio` snap name, upload a successfully tested build, complete the listing,
and release it to the chosen channel. Registration and upload need the owner's
Snap Store account. Do not mark the package stable before real-board testing.

For the Mac App Store, the app already uses sandbox entitlements for Bluetooth
and network access. Create a macOS platform record in App Store Connect for
`io.vezz.doppio`, then archive and validate the Release build with the owner's
Apple Distribution identity and Mac App Store provisioning profile. Upload the
validated archive to TestFlight first. CI's unsigned macOS preview is not a
Mac App Store package. A signed Mac App Store pipeline also needs distribution
certificates, provisioning, and App Store Connect API credentials in protected
CI secrets; those credentials are not in this repository.
