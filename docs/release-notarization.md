# StarBar Release and Notarization

StarBar is distributed as a Developer ID signed macOS app inside a notarized
drag-to-Applications DMG. The release flow is:

1. Archive the `StarBar` scheme in Release configuration.
2. Export the archive with `method=developer-id`.
3. Zip the exported `.app`.
4. Submit the zip to Apple notarization with `asc notarization submit --wait`.
5. Staple the accepted ticket to the exported app.
6. Package the stapled app into a DMG with an `Applications` shortcut.
7. Submit the DMG to Apple notarization.
8. Staple the accepted ticket to the DMG.

## One-time setup

Confirm Xcode, `asc`, and App Store Connect auth are available:

```sh
xcodebuild -version
asc auth status --verbose
```

Confirm the local keychain has a valid Developer ID Application certificate, or
that Xcode automatic signing can create/use one during export:

```sh
security find-identity -v -p codesigning | grep "Developer ID Application"
```

If that command prints nothing, the release helper will still try
`xcodebuild -exportArchive -allowProvisioningUpdates` with automatic Developer
ID signing. If export fails, create or download a **Developer ID Application**
certificate from Apple Developer Certificates, then install it in the login
keychain. App Store Connect API keys can notarize the upload, but they cannot
create this certificate for you.

## Cut, build, notarize

Run the release helper from the repo root:

```sh
scripts/release-notarize.sh --version 1.0.0 --build-number 1
```

## Version and build stamping

StarBar reads its user-facing version from `MARKETING_VERSION` and its build
number from `CURRENT_PROJECT_VERSION` in `project.yml`. The app Info.plist uses
those build settings directly, and Settings shows both values as `Version` and
`Build Number`.

Always cut a new build when bumping the version. For every `MARKETING_VERSION`
change, increment `CURRENT_PROJECT_VERSION`, run `xcodegen generate`, and ship
that new build number. Never reuse a build number for a changed version.

StarBar's Xcode project sets `DEVELOPMENT_TEAM` to `HQ58J8P5M8`, the Latch
Creative Studios, LLC team. To override that for a one-off build:

```sh
TEAM_ID=OTHER_TEAM_ID scripts/release-notarize.sh --version 1.0.0 --build-number 1
```

Artifacts are written under `.asc/artifacts/StarBar-<version>-<build>-<timestamp>/`.
The final distributable is:

```text
.asc/artifacts/.../StarBar-<version>-<build>.dmg
```

To export a Developer ID signed build without submitting it to Apple:

```sh
scripts/release-notarize.sh --skip-notarize
```

To package an already exported and stapled app into a notarized install DMG:

```sh
scripts/package-dmg.sh --app .asc/artifacts/StarBar-<version>-<build>-<timestamp>/export/StarBar.app
```

The DMG helper renders a branded Finder background with
`scripts/render-dmg-background.swift`, hides it under `.background/`, and uses
Finder automation to set the icon positions for the classic
`StarBar.app -> Applications` install flow.

For a fully signed DMG container, the local keychain must contain a
`Developer ID Application` identity. Xcode automatic signing can export and sign
`StarBar.app`, but it does not expose a local identity that generic `codesign`
can use for the DMG file. Once that identity is installed, the package helper
will sign the DMG before submitting it to notarization.

## Current machine status

As checked on this machine:

- `xcodebuild` is installed and can build a Release app.
- `asc` is installed and has a default authenticated profile.
- The release Team ID is `HQ58J8P5M8` for Latch Creative Studios, LLC.
- No local `Developer ID Application` identity is listed by `security find-identity`, but Xcode automatic export can produce a Developer ID signed app for this team.
- DMG creation and notarization work, but DMG container signing needs a local Developer ID identity.
- The project now has Hardened Runtime enabled, which is required for Developer ID notarization.
