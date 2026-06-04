# StarBar

StarBar is a native macOS menu bar app scaffolded with SwiftUI and AppKit.

## Requirements

- macOS 14 or later
- Xcode 26.5 or later
- XcodeGen

## Getting Started

Generate the Xcode project:

```sh
xcodegen generate
```

Build from the command line:

```sh
xcodebuild -project StarBar.xcodeproj -scheme StarBar -configuration Debug -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO build
```

Run tests:

```sh
xcodebuild -project StarBar.xcodeproj -scheme StarBar -configuration Debug -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO test
```

Cut, build, and notarize a Developer ID release:

```sh
scripts/release-notarize.sh --version 1.0.0 --build-number 1
```

Package a stapled release app into a notarized drag-to-Applications DMG:

```sh
scripts/package-dmg.sh --app .asc/artifacts/StarBar-1.0-1-20260601-232719/export/StarBar.app
```

See [docs/release-notarization.md](docs/release-notarization.md) for signing and Apple notarization setup.

## Versioning

The app version is stamped from `MARKETING_VERSION` and the build number is stamped from `CURRENT_PROJECT_VERSION` in `project.yml`. The current version is `1.0.0`.

Always cut a new build when bumping the version: update `MARKETING_VERSION`, increment `CURRENT_PROJECT_VERSION`, run `xcodegen generate`, and release that new build number. Do not reuse a build number for a changed version.

Open in Xcode:

```sh
open StarBar.xcodeproj
```

The app is configured as a menu bar-only app with `LSUIElement` enabled, so it will not appear in the Dock.
