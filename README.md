# Starbar

Starbar is a native macOS menu bar app scaffolded with SwiftUI and AppKit.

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
xcodebuild -project Starbar.xcodeproj -scheme Starbar -configuration Debug -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO build
```

Run tests:

```sh
xcodebuild -project Starbar.xcodeproj -scheme Starbar -configuration Debug -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO test
```

Open in Xcode:

```sh
open Starbar.xcodeproj
```

The app is configured as a menu bar-only app with `LSUIElement` enabled, so it will not appear in the Dock.
