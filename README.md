# DesktopFlash

**Give your Mac a fresh start.**

DesktopFlash is a native organizer for macOS 14 and later. Scan a folder, see where your files could go, and review every change before applying it. All scanning, icon rendering, and recovery happen on your Mac.

## Install

Download `DesktopFlash-macOS.zip` from [GitHub Releases](https://github.com/schoi2032/desktopflash/releases), unzip it, and move DesktopFlash.app to Applications. The archive contains a universal build for Apple silicon and Intel Macs.

GitHub releases use ad-hoc signing. If macOS blocks the downloaded app, build and run it locally in Xcode using the instructions below. Developer ID signing and notarization require distribution credentials.

## Build

Open `DesktopFlash.xcodeproj`, select the **DesktopFlash** scheme, and press **Run** in Xcode 15.3 or later. To run the same build from Terminal:

```sh
xcodebuild -project DesktopFlash.xcodeproj -scheme DesktopFlash build
```

To create an app bundle with the Swift toolchain:

```sh
Scripts/build-app.sh
open dist/DesktopFlash.app
```

Run `Scripts/test.sh` for the temporary-folder recovery tests. `UNIVERSAL=1 Scripts/build-app.sh` builds both architectures using the macOS SDK. Set `SIGNING_IDENTITY` to a Developer ID identity to sign with the hardened runtime for subsequent notarization.

## Update DesktopFlash

Starting with 0.3.0, choose **DesktopFlash → Check for Updates…** or open **Settings** and click **Check for Updates…**. DesktopFlash checks GitHub when you click the button. If a newer version is available, the updater verifies its signature and asks before installing and relaunching. DesktopFlash settings and recovery records live outside the app bundle.

Install 0.3.0 once from GitHub if you currently use an earlier release. The Xcode debug build omits Sparkle. Use `Scripts/build-app.sh` to build and test the updater with the bundled framework.

## Use DesktopFlash

- **Organize** scans the immediate contents of folders you select. Use the category filters and checkboxes to build a cleanup plan. Turn on **Include existing folders** to suggest groups based on folder names. Click a folder’s destination to choose your own group. Each folder moves with its contents as a unit. Hidden top-level items stay in place.
- **Customize** lets you choose a folder color and symbol independently. You can also use an emoji or import an image. You can reset a folder to its default icon or restore a previous icon from History.
- **My Mac** explains common Finder locations and includes shortcuts and links that open Finder.
- **Workspace** previews a new folder tree with optional folder icons. Save your folder names as a reusable custom template.
- **History** records each approved session and shows which changes can be restored. Undo refuses to replace occupied paths and only removes empty folders created by DesktopFlash.

DesktopFlash stores settings in UserDefaults and versioned JSON recovery records in its macOS Application Support directory. Choose **Settings → Show Recovery Folder** to locate those records. Keep the recovery file if you want to undo past operations. It contains paths and, when restoring folder appearances requires them, copies of icon resources. It stays on your Mac. DesktopFlash uses security-scoped bookmarks to regain access to folders selected in the system picker.

A folder that is offline, moved, or inaccessible may require you to reconnect a drive or select the location again. If a change was interrupted and DesktopFlash cannot verify its outcome, History shows the paths for review. Undo checks filesystem identity and metadata, including metadata for files inside packages.

## Releases

The version is recorded in `Resources/Info.plist`. Update that file and [the changelog](CHANGELOG.md) before tagging a release. GitHub Actions builds and tests pushes to `main`, attaches the packaged app to each successful workflow run, and publishes the signed archive and update feed to GitHub Releases when a stable `vX.Y.Z` tag is pushed. That job needs the repository’s `SPARKLE_SIGNING_KEY` Actions secret. The corresponding public key is embedded from `Resources/UpdatePublicKey.txt`. Keep the private key in Keychain and preserve a secure backup for future releases.
