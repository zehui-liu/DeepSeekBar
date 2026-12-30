# DeepSeekBar

[简体中文](README.md) | [English](README_EN.md)

A macOS menu bar utility that shows your DeepSeek platform usage at a glance: available balance, today / this month / all-time spend, token breakdown, and a 7-day / 30-day spend trend.

- App display name: **DeepSeekBar**. The menu bar and popover keep the official DeepSeek whale mark; the app icon is a whale over usage bars (source `Resources/icon/deepseekbar-icon.svg` → `scripts/make-icon.sh` → `Resources/AppIcon.icns`).
- Executable name, SwiftPM module names, build output path (`dist/DeepSeekBar.app`), `CFBundleIdentifier` (`com.zhliu.deepseekbar`), and Keychain service name are all `DeepSeekBar`. The installed app lives at `/Applications/DeepSeekBar.app`.
- License: [MIT](LICENSE) (source files carry an `SPDX-License-Identifier: MIT` header).

## Screenshots

> All screenshots use the built-in demo data (`DEEPSEEKBAR_MOCK=1`) — no real account information is shown.

<p align="center">
  <img src="docs/screenshots/menubar.png" width="220" alt="Menu bar: whale icon + balance">
</p>

| Today | This month (30-day trend) |
| :-: | :-: |
| <img src="docs/screenshots/popover-today.png" width="330" alt="Today popover"> | <img src="docs/screenshots/popover-month.png" width="330" alt="This month popover"> |
| **All time** | **Settings** |
| <img src="docs/screenshots/popover-cumulative.png" width="330" alt="All-time popover"> | <img src="docs/screenshots/settings.png" width="330" alt="Settings"> |

## Features

- **Menu bar**: four styles — today's spend + balance / balance only / today only / this month — switchable in Settings with a live preview. When the snapshot is from an earlier day (offline/stale), the label switches to the real date/month instead of claiming "Today/This month".
- **Popover**:
  - Available balance, topped-up / granted breakdown, ≈ estimated tokens
  - Today / Month / All-time selector with the matching date range on the right
  - Three equal-width stat tiles: spend, tokens, requests (all-time shows total spend, total tokens, total requests and average cost)
  - Token breakdown (cache hit / cache miss / output) stacked bar + legend
  - 7-day / 30-day spend bar chart with hover tooltips
- **All-time totals**: aggregated from 2024-04-26 (the earliest date the platform's usage picker allows).
  - First tries one wide-range request, validating the echoed `start`/`end` (seconds or milliseconds, 2-hour tolerance) against the request; if rejected or truncated, falls back to paged 31-day windows summed together. Buckets are filtered by explicit wall-clock day bounds, so DST transitions neither drop nor double-count a day.
  - If any window fails the whole sum is discarded — the previous value stays, or the UI falls back to "— / Last 30 days only". Results are cached per day and recomputed when the day rolls over; an in-flight computation for the same account/day is never cancelled by later refreshes.
- **Language**: Settings → General → Language — instant 简体中文 / English switch (defaults to the system language, persisted to `UserDefaults` key `settings.language`).
- **States**: normal / loading (skeleton) / stale (last snapshot kept + top retry banner) / signed out / failed.
- **Sign-in**: opens the official DeepSeek login page in an in-app `WKWebView`, reads `localStorage.userToken` and stores it in the login Keychain. Re-opening reuses the existing window. Signing out or a 401 clears WebKit website data; the watcher keeps its baseline in `sessionStorage` so a pre-existing stale token is ignored while a fresh token survives redirects. Sign-in waits for any pending website-data clear to finish.
- **Data**: private web endpoints `get_user_summary`, `usage/by_api_key/amount`, `usage/by_api_key/cost`.
  - A normal refresh fetches this month + the last 30 days in one window and derives today / month / trend. Queries pass `start/end/tz` with local wall-clock day boundaries (DST-aware).
  - Display currency comes from the wallet with the largest balance (CNY wins ties); only cost series in that currency are summed.
  - If a native request is challenged by risk control, it falls back to same-origin `fetch` inside a hidden `WKWebView` sharing the login data store: concurrent callers share one load task, JS only runs after the page is ready, JS `fetch` has a 15s timeout, and the hidden view is released after 180s idle or immediately on sign-out / account switch / 401.
- **Settings**: open from the gear at the top-right of the popover; same card size as usage (minimum 568pt, grows with large text), dismiss with Done or Esc:
  - Account: sign in again / sign out
  - General: language, launch at login (handles `.requiresApproval` by prompting and opening Login Items settings), refresh when opened, auto-refresh interval 1/5/15/30 min (restarts the scheduler immediately without cancelling an in-flight refresh)
  - Menu Bar: live preview + 4 style choices
  - Notifications: low-balance and daily-spend alerts (thresholds clamped to ≥ 0; authorization requested on first launch; per-day dedup keys scoped by a short account hash and written only after successful delivery)
- **Cache**: latest snapshot and today's all-time totals live in `~/Library/Application Support/DeepSeekBar/snapshot.json`; shown instantly at launch, marked stale when offline.
- **Memory**: ~20 MB at cold idle (`phys_footprint`), ~38–39 MB peak after first opening the popover, settling to ~33 MB after close once the periodic `malloc_zone_pressure_relief` runs; the hidden fallback `WKWebView` is released after 3 minutes idle.
- **Debugging**: `DEEPSEEKBAR_MOCK=1` uses built-in demo data and never touches the real Keychain/cache; `--render-preview` renders popover/settings/signed-out states to PNG without opening the UI (`DEEPSEEKBAR_LANG=en` forces English for that run).

## Installation

Requirements: macOS 14+; building requires full Xcode (the UI uses SwiftUI macros; Command Line Tools lack the `SwiftUIMacros` plugin. Verified with Xcode 27.3 / Swift 6.4.4).

```bash
# One-time: create the local self-signed code-signing identity "DeepSeekBar Dev"
# so Keychain authorization survives rebuilds
./scripts/setup-signing.sh

# Build release → install/replace /Applications/DeepSeekBar.app → launch from there
./scripts/install.sh

# Reinstall the existing dist build without rebuilding
./scripts/install.sh --no-build
```

After installation, the Launch-at-Login item automatically points at `/Applications/DeepSeekBar.app`.

## Build / Run / Test

```bash
# Self-tests (321 assertions: decoding, time zones/DST, aggregation, lifetime validation /
# millisecond echoes / tolerance, currency selection, formatting, zh/en, cache, demo data)
swift run DeepSeekBarSelfTest
# or with SwiftPM's native build backend:
swift run --build-system native DeepSeekBarSelfTest

# Regenerate the app icon (requires Google Chrome; only needed if deepseekbar-icon.svg changes)
./scripts/make-icon.sh

# Build dist/DeepSeekBar.app only (no install)
./scripts/bundle.sh release
open dist/DeepSeekBar.app

# Launch with mock data (no sign-in needed)
DEEPSEEKBAR_MOCK=1 /Applications/DeepSeekBar.app/Contents/MacOS/DeepSeekBar

# Headless preview: render popover states and settings to PNG
BIN="$(swift build --show-bin-path)/DeepSeekBar"
DEEPSEEKBAR_MOCK=1 "$BIN" --render-preview /tmp/dsb_preview
# English preview (this process only, not persisted)
DEEPSEEKBAR_MOCK=1 DEEPSEEKBAR_LANG=en "$BIN" --render-preview /tmp/dsb_preview_en
```

## Project Layout

```
Package.swift                    SwiftPM manifest (macOS 14+, tools 6.0, MIT)
LICENSE                          MIT license
README.md / README_EN.md         Chinese / English documentation
.gitignore                       ignores .build, dist, .DS_Store, Xcode user data
docs/screenshots/                README screenshots (demo data, desensitized)
Resources/
  Info.plist                     LSUIElement=true, bundle id com.zhliu.deepseekbar, display name DeepSeekBar
  AppIcon.icns                   App icon (generated by scripts/make-icon.sh)
  icon/deepseekbar-icon.svg            App icon source (whale + usage bars)
scripts/
  setup-signing.sh               create the local self-signed identity "DeepSeekBar Dev" (once)
  make-icon.sh                   render SVG → iconset → AppIcon.icns via headless Chrome
  bundle.sh                      build and assemble dist/DeepSeekBar.app (stable identity, ad-hoc fallback)
  install.sh                     build and replace /Applications/DeepSeekBar.app, then launch it
Sources/DeepSeekBarCore/         Pure logic library (no UI dependency, unit-testable)
  Models.swift                   API DTOs, FlexDecimal, domain snapshot models (incl. lifetime)
  PlatformClient.swift           Platform API client (headers, envelope validation, error mapping, zh/en messages)
  Language.swift                 AppLanguage enum (zh / en)
  UsageTime.swift                Time zones / query ranges / day buckets (DST-safe windows & explicit day bounds)
  Aggregator.swift               API responses → snapshot; currency choice, lifetime totals/validation, bucket filtering
  Formatting.swift               Money / tokens (K/M/B/T) / percent / relative time formatting
  SnapshotCache.swift            Snapshot JSON cache
  DemoData.swift                 Mock data (mock mode, preview rendering, tests)
Sources/DeepSeekBar/             App layer (SwiftUI + AppKit)
  DeepSeekBarApp.swift           @main: MenuBarExtra(.window) + model environment injection + bootstrap
  AppModel.swift                 Global state: refresh (incl. pending refresh on token change), lifetime task, auth, notifications
  Support/
    AppGlyph.swift               In-app glyph (whale) and menu bar NSImage
    AppSettings.swift            Settings storage (UserDefaults, @Observable)
    KeychainStore.swift          Login token read/write in the login Keychain
    L10n.swift                   Bilingual copy + observable language state
    LaunchAtLogin.swift          SMAppService launch-at-login (incl. requires-approval handling)
    LoginWindowController.swift  WKWebView login window and token watcher script
    Motion.swift                 Shared motion vocabulary (spring / crossFade / hover; reduced-motion fallbacks)
    NotificationService.swift    Low-balance / daily-spend alerts (authorization, per-account dedup, async delivery)
    PreviewRenderer.swift        `--render-preview` PNG renderer (dev/debug helper)
    Theme.swift                  Adaptive colors, text scaling, card style (@Environment accessibility)
    WebViewFetcher.swift         Hidden WKWebView same-origin fetch fallback
    WhaleLogo.swift              DeepSeek whale vector path parser + Shape
  Views/
    Components.swift             Segmented control, press feedback, icon/secondary buttons
    MenuBarLabel.swift           Menu bar icon + text
    PopoverView.swift            Popover: header/balance/period selector/stale banner/footer/logged-out/error/skeleton
    SettingsCardView.swift       In-popover settings card
    StatTilesView.swift          Equal-width stat tile row and layout
    TokenCompositionView.swift   Token breakdown stacked bar and legend
    TrendChartView.swift         Spend trend bar chart with hover tooltip
Tests/DeepSeekBarSelfTest/       Self-test executable (runnable without an xctest host)
  main.swift / Harness.swift     Lightweight test runner
  DecodingTests.swift            API decoding and error mapping
  UsageTimeTests.swift           Day buckets, time zones, DST, lifetime windows
  AggregatorTests.swift          Snapshot aggregation, lifetime validation, ms echoes, DST filtering, currency choice
  FormattingTests.swift          Money / tokens / relative time / error messages (zh + en)
  SnapshotCacheTests.swift       Cache round-trip and demo data
```

## Development Notes

- **Idiomatic SwiftUI**: `@State` for local state; `@Bindable` for bindings (`$model.period`, `$settings.refreshInterval`); `@Environment(AppModel.self)` for the shared model (injected via `.environment(model)` on the `MenuBarExtra` content/label and in `PreviewRenderer`); accessibility uses SwiftUI environment values `@Environment(\.accessibilityReduceMotion)`, `\.accessibilityReduceTransparency`, `.colorSchemeContrast`. `AppModel`, `AppSettings`, and `L10n` are `@Observable`.
- These macros require the `SwiftUIMacros` plugin shipped with full Xcode; a Command Line Tools-only toolchain cannot compile the project.
- `UNUserNotificationCenter.current()` throws in non-`.app` processes; `NotificationService` checks the bundle first.
- If the status item is missing at first launch, macOS may have folded it into the `<<` overflow area because the menu bar is full (or the notch covers it) — reduce other status items.
- **Motion & accessibility**: shared parameters live in `Support/Motion.swift`. Usage/settings switch with a same-path push/pop (`.move` + opacity); state changes use critically damped springs (response 0.32 / 0.34, damping 1.0); small controls use a response 0.26 spring; press 100ms, hover 150ms; segmented control thumbs slide by measured width; the refresh glyph is driven by `TimelineView` and stops at its current angle; tooltips fade. System Reduce Motion / Reduce Transparency / Increase Contrast are observed live through SwiftUI environment values.
- **Signing & Keychain**: the app is signed with the local self-signed identity "DeepSeekBar Dev". Its designated requirement (`identifier "com.zhliu.deepseekbar" and certificate leaf = H"..."`) stays constant across rebuilds, so approving the Keychain item once ("Always Allow") keeps working. Without the certificate, `bundle.sh` falls back to ad-hoc signing; the cdhash changes every build and macOS asks for the Keychain password again.

## Privacy & Security

- The login token is stored only in the login Keychain (service `com.zhliu.deepseekbar`, account `platform-user-token`) — never in config files or logs.
- Notification dedup keys store only the first 6 bytes of a SHA-256 of the token, never the token itself.
- No analytics, telemetry, or third-party SDKs; the app only talks to `platform.deepseek.com` platform endpoints.
- The snapshot cache lives at `~/Library/Application Support/DeepSeekBar/snapshot.json`; signing out (including a 401) deletes the Keychain item and cache and clears WebKit website data.

## Known Limitations

- The usage endpoints are private web APIs; platform changes may break parsing (the popover reports the error and keeps the last snapshot).
- All-time totals start at 2024-04-26 (the lower bound of the web date picker); if the platform tightens per-request range limits, paging needs more windows.
- macOS 14+ only; notifications and launch-at-login rely on a properly signed `.app` and may be restricted under ad-hoc signing.
- In DST zones, hour-level attribution on the fall-back day is limited by the platform's single `tz` parameter (windows and boundaries are handled per local calendar day; unaffected in China).

## License

Released under the [MIT License](LICENSE), Copyright (c) 2026 zhliu. You may use, modify, and distribute it, including commercially, provided the copyright and license notices are retained.
