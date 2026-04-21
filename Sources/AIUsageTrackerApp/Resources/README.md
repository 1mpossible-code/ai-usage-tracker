# AIUsageTracker Resources

This directory contains bundled SwiftPM resources for the macOS app target.

## Current contents

- `Config/AppMetadata.json` — user-facing app metadata and URLs that can be loaded at runtime.
- `Config/Defaults.plist` — seed defaults for settings and UI presentation.
- `Branding/AppIconPlaceholder.svg` — placeholder vector artwork source for future app/menu bar icon production.
- `Branding/AccentColor.json` — shared brand color reference for future asset generation.

## Notes

- SwiftPM bundles these files via `Package.swift` using `.copy("Resources")`.
- `AppIconPlaceholder.svg` is a source artifact only; SwiftPM apps do not automatically turn this into a macOS app icon.
- When branded assets are available, generate `.icns` and any Xcode asset catalogs from the files in `Branding/`.
