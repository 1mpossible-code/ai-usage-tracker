# AI Usage Tracker — Product + Technical Spec

## Goal
Build a native macOS SwiftUI menu bar app that tracks available AI usage limits for:
- OpenAI Codex
- GitHub Copilot
- Cursor

The app should be:
- easy to set up
- optional per provider
- configurable in the menu bar
- available either only on click or as a persistent menu bar summary

---

## Product scope

### Primary use case
A developer wants to glance at remaining AI quota/usage windows without opening multiple dashboards.

### Core behaviors
- Runs as a macOS menu bar app
- Opens a polished popover on click
- Shows enabled providers only
- Supports manual refresh and background refresh
- Lets the user choose what appears in the menu bar
- Opens provider dashboards/settings when needed

### Display modes
1. **Icon only**
2. **Icon + summary text**
3. **Selected provider only**
4. **Show details only on click**

### Per-provider configuration
- Enable/disable provider
- Reorder providers
- Choose whether provider appears in menu bar summary
- Open provider dashboard
- Re-authenticate

---

## UI spec

### Menu bar
Default: icon only.

Optional text examples:
- `95%`
- `Codex 95%`
- `Cdx 95 · Cur 72`
- `Cdx 95 · GHC 12/50`
- lowest remaining provider only

Compact multi-provider summaries should use each provider's short name plus its primary metric in the shortest native form available. Prefer concise provider-specific values such as whole-number remaining percentages, request fractions, or included-usage budget text, and skip providers whose primary metric has no compact value.

### Popover layout
Suggested sections:

1. **Provider summary cards**
   - provider icon
   - metric label
   - percent remaining or used
   - reset/remaining text
   - last updated

2. **Actions**
   - Open Dashboard
   - Refresh
   - Settings
   - Quit

### Settings window
Sections:
- **General**
  - Launch at login
  - Refresh interval
  - Notifications
- **Menu Bar**
  - display mode
  - shown providers
  - summary format
- **Providers**
  - enable/disable
  - auth status
  - reconnect/test
- **Advanced**
  - debug logs
  - clear cache
  - force refresh

---

## Technical architecture

### App stack
- SwiftUI
- `MenuBarExtra`
- `Settings` scene
- `UserDefaults` for preferences
- Keychain for tokens/secrets

### Main modules
- `AppState`
- `SettingsStore`
- `UsageStore`
- `RefreshCoordinator`
- `ProviderRegistry`
- Provider adapters:
  - `CodexProvider`
  - `CopilotProvider`
  - `CursorProvider`

### Shared provider protocol
Each provider should expose:
- `id`
- `displayName`
- `isEnabled`
- `authStatus`
- `refresh() async`
- `dashboardURL`
- `latestSnapshot`

### Normalized data model
```swift
struct UsageSnapshot: Codable {
    let provider: ProviderID
    let status: ProviderStatus
    let metrics: [UsageMetric]
    let lastUpdated: Date?
    let accountLabel: String?
    let dashboardURL: URL?
}

struct UsageMetric: Codable, Identifiable {
    let id: String
    let title: String
    let usedPercent: Double?
    let remainingPercent: Double?
    let detailText: String?
    let resetAt: Date?
}
```

### Refresh behavior
- refresh on launch
- refresh when popover opens
- periodic background refresh
- manual refresh button
- no overlapping refreshes
- provider-specific backoff on errors

---

## Provider research summary

## 1) Codex

### Best source
**Strongest option: local Codex auth + official/OpenAI-backed usage endpoints or local CLI status.**

### Evidence
- OpenAI docs say current limits are available in the **Codex usage dashboard** and remaining limits can be checked in an active CLI session with **`/status`**.
- Codex pricing docs explicitly mention:
  - shared **five-hour window**
  - possible **weekly limits**
  - dashboard availability for current limits
- Community tooling and CodexBar indicate two realistic implementation paths:
  1. read `~/.codex/auth.json` and use authenticated usage APIs
  2. query the local CLI via RPC or parse `codex /status`

### Practical implementation options
**Preferred**
- Reuse local Codex authentication from `~/.codex/auth.json`
- Inspect local CLI availability and auth state before attempting refresh
- Parse `codex login status` output into normalized in-app usage metrics and diagnostics

**Fallback**
- If quota windows are not present, still surface authenticated-session state plus raw CLI diagnostics
- Keep network/API usage optional until a stable authenticated usage endpoint is confirmed

### Feasibility
**High**
- user already has Codex CLI installed
- local auth exists on this machine: `~/.codex/auth.json`
- there is a first-party CLI surface for usage visibility

### Risk
- exact private endpoint shape may change
- `/status` parsing is more brittle than structured API/RPC

---

## 2) GitHub Copilot

### Best source
**Best user-facing source: GitHub billing/usage surfaces. Best app integration source: GitHub auth + internal usage endpoint or official metrics endpoints where available.**

### Evidence
GitHub docs say:
- premium request counters reset on the **1st of each month at 00:00 UTC**
- usage can be viewed in the IDE, billing settings, and analytics
- Copilot CLI prompts consume premium requests
- paid plans include premium request allowances
- some newer plans also have tighter usage limits such as session/weekly limits surfaced in IDE/CLI warnings

GitHub also documents official **Copilot usage metrics REST endpoints**, but those are mainly for **organization/enterprise metrics reports**, not a simple personal real-time quota endpoint.

Community tooling (CodexBar) reports a workable personal integration using:
- GitHub OAuth device flow
- `GET https://api.github.com/copilot_internal/user`

That endpoint appears to return personal quota snapshot data, but it is **internal/unofficial**.

### Practical implementation options
**Preferred for personal app UX**
- Use GitHub OAuth device flow directly in the app
- Fetch personal usage via internal Copilot user endpoint

**Fallback**
- open GitHub billing dashboard and/or instruct user to sign in manually
- for org/enterprise, optionally support official metrics export APIs later

### Feasibility
**Medium**
- workable for a personal app
- likely easiest for consumer accounts via internal endpoint
- official public API story for personal near-real-time quota is weak

### Risk
- personal usage endpoint is internal and may break
- official REST endpoints focus on org/enterprise reporting, not direct personal menu-bar quota display

### CLI installation note
**You do not need to install Copilot CLI just to build usage tracking.**
- `gh` already supports `gh copilot`
- if Copilot CLI is missing, `gh` can download it on demand
- for the app itself, direct OAuth + API is likely cleaner than depending on Copilot CLI

Current machine status:
- `gh` is installed
- `gh auth status` shows you are **not logged in**

---

## 3) Cursor

### Best source
**Best option: Cursor web session + dashboard/API endpoints.**

### Evidence
Cursor docs say:
- each plan includes a **monthly budget of API usage**
- the **dashboard Usage section** shows real-time usage, remaining allowance, and on-demand charges
- usage resets **monthly** based on subscription/billing cycle, not necessarily calendar month

Community tooling indicates the dashboard data can be fetched with authenticated web session cookies. CodexBar documents these endpoints:
- `GET https://cursor.com/api/usage-summary`
- `GET https://cursor.com/api/auth/me`
- `GET https://cursor.com/api/usage?user=ID`

Another open-source extension documents:
- `https://www.cursor.com/api/dashboard/get-filtered-usage-events`

### Practical implementation options
**Preferred**
- Use browser/session cookies for `cursor.com`
- fetch summary from `usage-summary`

**Fallback**
- WebView login flow inside the app to establish a session

### Feasibility
**Medium-High**
- likely straightforward for a non-App-Store macOS utility
- best data appears to live behind authenticated web endpoints

### Risk
- cookie-based auth is less App-Store-friendly
- endpoint names or response shapes may change
- Cursor CLI itself does not appear to expose quota data directly

### CLI installation note
Installing the Cursor CLI does **not** seem sufficient for usage tracking by itself.
The usable quota data appears to come from web/dashboard APIs, not the CLI.

---

## Feasibility matrix

| Provider | Primary source | Setup difficulty | Reliability | Notes |
|---|---|---:|---:|---|
| Codex | local auth / CLI status | Low | High-Medium | strongest MVP candidate |
| Copilot | OAuth + internal personal usage endpoint | Medium | Medium-Low | official personal API unclear |
| Cursor | web session cookies + dashboard API | Medium | Medium | likely fine for direct macOS app |

---

## Recommended MVP order
1. **Codex first**
   - easiest because local CLI and auth already exist
2. **Cursor second**
   - likely available through authenticated dashboard endpoints
3. **Copilot third**
   - doable, but personal real-time usage relies on internal API or indirect surfaces

---

## App distribution recommendation
For this project, prefer a **direct macOS app** over App Store first.

Why:
- browser cookie/session integration is easier
- debugging provider auth is easier
- menu bar utility distribution is simpler
- App Store constraints may complicate provider access patterns

---

## Concrete build phases

### Phase 1 — shell
- create SwiftUI menu bar app
- static mock UI matching the screenshot
- settings window
- fake data provider

### Phase 2 — Codex
- read local auth
- implement live refresh
- support 5-hour + weekly windows
- add dashboard open action

### Phase 3 — Cursor
- session import / login flow
- usage summary fetch
- monthly reset handling

### Phase 4 — Copilot
- GitHub device flow
- fetch personal quota snapshot
- handle monthly and newer session/weekly limit surfaces where available

### Phase 5 — polish
- notifications
- launch at login
- richer menu bar display options
- stale/error indicators

---

## Recommendation for next implementation step
Start with:
1. app shell
2. Codex provider integration
3. mocked adapters for Cursor and Copilot until real auth is wired

This gives a working app quickly while keeping room for the more brittle providers.

---

## Sources
- OpenAI Codex pricing: https://developers.openai.com/codex/pricing
- GitHub Copilot premium requests: https://docs.github.com/en/billing/concepts/product-billing/github-copilot-premium-requests
- GitHub Copilot monitoring usage: https://docs.github.com/en/copilot/how-tos/manage-and-track-spending/monitor-premium-requests
- GitHub Copilot requests: https://docs.github.com/en/copilot/concepts/billing/copilot-requests
- GitHub Copilot usage metrics REST API: https://docs.github.com/en/rest/copilot/copilot-usage-metrics
- Cursor usage and limits: https://cursor.com/help/models-and-usage/usage-limits
- CodexBar provider docs: https://github.com/steipete/CodexBar
- Cursor Transparency extension README: https://github.com/Alorse/cursor-transparency
