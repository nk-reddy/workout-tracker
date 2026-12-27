# Ironline — Personal iPhone Workout Tracker

**Ironline V2** is a calm, minimal, offline-first native SwiftUI + SwiftData workout tracker built around one principle:

> **Fewer taps. Less clutter. More training.**

No account, no subscription, no backend, no external APIs, and no social bloat. All workout history, routines, and preferences stay locally on your iPhone.

## What's New in V2

- **3-Tab Minimal Navigation:** Reduced from 4 tabs to **Workout**, **Routines**, and **History** (`Log | Calendar | Progress`), with Settings accessible from every tab via the gear icon.
- **Calm 2-Tap Workout Launchpad:** The **Workout** tab opens straight to your active workout (or next suggested routine in rotation), compact saved routines, and empty workout start — removing dashboard clutter, goals, streaks, and weekday labels.
- **Flexible Rotation-Based Splits:** Removed weekday scheduling and missed-day pressure. Define routines in any order, train on irregular days, and **Skip**, **Repeat**, or **Reorder** freely.
- **Hairline Active Workout Logging:** Replaced stacked rounded cards with clean, hairline-separated sections, a slim single header, a streamlined 5-column table (`SET | PREV | LB/KG | REPS | ✓`), tappable `PREV` quick-copy, pinned exercise setup notes, direct inline numeric editing, keyboard `Next/Done` progression, and deferred saves.
- **Single Shared Persistent Rest Timer Bar:** Always visible at the bottom of the active workout (via `.safeAreaInset`) with calm idle state, live depleting progress line, `−15s / +15s / Pause / Skip`, optional expansion sheet, smart warm-up skip (working/drop/failure sets auto-start rest), local notifications, and Lock Screen / Dynamic Island Live Activities.
- **Seamless V1 → V2 Upgrade:** All 8 SwiftData `@Model` classes and stored fields, bundle IDs (`com.nkreddy.ironline` and `com.nkreddy.ironline.RestTimerWidget`), JSON backups, and CSV exports remain 100% compatible.

## Repository Structure

```text
Ironline.xcodeproj/        Xcode project (Ironline 2.0.0 + RestTimerWidget)
Ironline/
  App/                     IronlineApp (with StoreRecoveryView), RootTabView (3 tabs), SettingsView
  Core/
    Models/                SwiftData @Model schema, enums, Codable DTOs
    Services/              UnitConverter, SeedLibrary, RestTimerEngine, AnalyticsEngine,
                           BackupService, WorkoutSessionService (rotation engine)
    LiveActivity/          Shared ActivityKit attributes
  DesignSystem/            Adaptive charcoal/lime Theme, hairline Components, Haptics/Sound
  Services/                Local Notifications & Live Activity controllers
  Features/                Today (Workout tab), Routines, ActiveWorkout, History, Progress
  Assets.xcassets/         Original Ironline 1024x1024 AppIcon & AccentColor
RestTimerWidget/           Lock Screen & Dynamic Island Live Activity extension
Tests/                     56 unit, SwiftData persistence, rotation & V1→V2 migration tests
docs/                      UX research & architecture docs (V1 + V2)
scripts/
  generate_icon.py         Generates opaque 1024x1024 Ironline AppIcon.png
  generate_xcodeproj.py    Deterministically regenerates Ironline.xcodeproj
  verify.sh                Runs tests, iOS Simulator & Device typechecks, plist lint
```

## Updating From V1 (or Installing Fresh) on Your iPhone

1. Pull the latest `main` branch:
   ```bash
   git checkout main
   git pull origin main
   ```
2. Open the project in **Xcode 27+** (or Xcode 16+ on macOS 15):
   ```bash
   open Ironline.xcodeproj
   ```
3. Under **Signing & Capabilities**, enable **Automatically manage signing** and select your Apple ID **Team** on **both** `Ironline` and `RestTimerWidget`.
   - **Important when updating from V1:** Keep the exact same Bundle Identifiers you used for V1 so iOS updates the app in place and preserves all existing SwiftData workouts, splits, exercises, and preferences. (No `DEVELOPMENT_TEAM` is committed to GitHub.)
4. Connect your iPhone (iOS 17+, Developer Mode enabled), select it as the run destination, and press **⌘R**. Do **not** uninstall V1 first.

## Running Automated Checks

```bash
./scripts/verify.sh
```

This verifies:
1. Full macOS compilation & execution of all **56** unit, SwiftData persistence, rotation, and V1→V2 migration tests (`Tests/`).
2. Full Swift typechecking of all 33 `Ironline` app sources against `iPhoneSimulator.sdk`.
3. Full Swift typechecking of all 33 `Ironline` app sources against `iPhoneOS.sdk`.
4. Full extension typechecking of `RestTimerWidget` against both Simulator and Device SDKs.
5. `plutil -lint` validation of `Info.plist`, entitlements, `project.pbxproj`, and scheme XML.

## Privacy & Security

- Zero analytics, tracking, cloud sync, or network requests.
- Personal workout data stays solely on-device via SwiftData.
- Never commit personal JSON/CSV backups, signing team IDs, certificates, provisioning profiles, or `.env` files.
