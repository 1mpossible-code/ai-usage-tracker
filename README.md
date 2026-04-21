# AI Usage Tracker

Native macOS menu bar app scaffold for tracking AI usage limits across:
- Codex
- GitHub Copilot
- Cursor

This repo currently contains:
- SwiftUI menu bar app (`MenuBarExtra`)
- polished popover with provider cards
- Settings window
- configurable menu bar display modes
- **live Codex integration** via local Codex CLI/auth discovery and app-server RPC
- live Copilot integration via `copilot_quota.sh`
- live Cursor integration via `cursor_quota.sh`
- normalized provider models and refresh pipeline

## Requirements
- macOS 13+
- Xcode 15+ or recent Swift toolchain with SwiftPM app support

## Project structure
- `Package.swift` — SwiftPM package manifest
- `Sources/AIUsageTrackerApp/AIUsageTrackerApp.swift` — app entry
- `Sources/AIUsageTrackerApp/Core/` — app state, settings, refresh, store
- `Sources/AIUsageTrackerApp/Models/` — normalized usage models
- `Sources/AIUsageTrackerApp/Providers/` — live Codex/Copilot/Cursor providers
- `Sources/AIUsageTrackerApp/UI/` — menu bar + settings UI
- `Sources/AIUsageTrackerApp/Preview/MockData.swift` — sample usage data
- `SPEC.md` — product and technical spec

## Run
### Open in Xcode
1. Open `Package.swift` in Xcode
2. Select the `AIUsageTrackerApp` scheme
3. Run the app

### Build from terminal
```bash
swift build
```

### Run from terminal
```bash
swift run AIUsageTrackerApp
```

## Current features
- Menu bar icon and summary modes
- Popover listing enabled providers
- Provider-driven refresh pipeline
- **Live Codex refresh** using local CLI/auth discovery
- Provider selection
- Per-provider diagnostics in the menu bar popover/settings
- Settings tabs:
  - General
  - Menu Bar
  - Providers
  - Advanced
- Dashboard buttons pointing to provider web URLs

## Codex integration
Current Codex support prefers structured local Codex RPC and falls back to CLI status parsing:
- discovers the local `codex` CLI on `PATH`
- detects local auth files in standard locations such as `~/.codex/auth.json`
- starts `codex app-server`
- sends `account/read` and `account/rateLimits/read` requests over stdio
- maps structured Codex rate-limit windows into app metrics such as:
  - 5-hour quota
  - weekly quota
- falls back to `codex login status` if RPC is unavailable or yields no usable quota snapshot

### Current behavior
On this machine, the Codex app-server is returning structured quota data, including a 5-hour window and weekly window.

## Next steps
1. Add launch-at-login and notifications
2. Polish menu bar visuals to more closely match the target design
3. Add tests around Codex/Copilot/Cursor parsing and script integration
4. Add secure cookie/token storage UX for Cursor

## Notes
- Codex is live via app-server RPC with CLI fallback
- Copilot is live via `copilot_quota.sh`
- Cursor is live via `cursor_quota.sh`
- Preferences are persisted with `UserDefaults`
- Provider auth/token storage should use Keychain once real integrations are added
