# Ironline — Personal iPhone Workout Tracker

Ironline is a native, offline-first SwiftUI + SwiftData workout tracker built for fast, one-handed gym sessions. It requires **no account, no subscription, no backend, and no external APIs**. All workout history, routines, and preferences stay locally on your iPhone.

## Highlights

- **Workout Splits & Routine Builder:** Unlimited custom splits (includes starter **Push / Pull / Legs** and **Upper / Lower** templates), reusable workout days, optional weekday scheduling, drag-and-drop exercise reordering, per-exercise target sets/rep range/weight/rest presets, and a searchable offline library of 85+ exercises with unlimited custom exercises.
- **Active Workout Logging:** One-handed logging table (`SET | PREV | WEIGHT | TARGET | REPS | ✓`), auto-prefill from previous workout performance (falling back to routine target), instant autosave, set types (`Working`, `Warm-up`, `Drop`, `Failure`), add/remove/skip/substitute/reorder exercises, exercise & workout notes, persistent mini-bar across all tabs, and screen-awake toggle.
- **Intelligent Rest Timer:** Timestamp-persisted rest timer that stays accurate across app backgrounding, phone lock, and app restarts. Auto-starts on set completion, supports `-30s / -15s / +15s / +30s`, pause/resume/restart/skip, haptics, sound, local notifications, and a **Live Activity / Dynamic Island** widget extension (`RestTimerWidget`).
- **Informational Workout Pacing:** Elapsed time, total rest vs. active time, completed/remaining sets & exercises, estimated time remaining (based on recorded set cycles when available), and optional target workout duration comparison without pressuring you to shorten rest.
- **History & Progress Analytics:** List and Calendar views, detailed editable workout summaries, session-vs-previous-session comparison, automatic PR detection (Weight, Est. 1RM via Epley, Max Reps, Volume; warm-ups excluded), weekly/monthly consistency charts, sets by muscle group, and per-exercise Swift Charts progression.
- **Data Safety & Portability:** Canonical `kg` storage with lossless `lb ↔ kg` display conversion, snapshot isolation so editing/deleting routines never corrupts history, JSON backup & validated restore (`Merge` or `Replace All`), and RFC-4180 CSV workout history export.
- **Design System:** Dark-first deep charcoal surfaces (`#0B0C0E`, `#14161A`) with electric lime-green accents (`#C6FF2E`), optional Light and System appearance modes, high-contrast monospaced numerals, and generous `>= 44pt` touch targets.

## Repository Structure

```text
Ironline.xcodeproj/        Xcode project (Ironline app + RestTimerWidget extension)
Ironline/
  App/                     App entry point, RootTabView + mini-bar, SettingsView
  Core/
    Models/                SwiftData @Model schema, enums, Codable DTOs
    Services/              UnitConverter, SeedLibrary, RestTimerEngine, PacingEngine,
                           AnalyticsEngine, BackupService, WorkoutSessionService
    LiveActivity/          Shared ActivityKit attributes
  DesignSystem/            Adaptive charcoal/lime Theme, Components, Haptics/Sound
  Services/                Local Notifications & Live Activity controllers
  Features/                Today, Routines, ActiveWorkout, History, Progress
  Assets.xcassets/         Original Ironline 1024x1024 AppIcon & AccentColor
RestTimerWidget/           Lock Screen & Dynamic Island Live Activity extension
Tests/                     Unit & in-memory SwiftData persistence test suite
docs/UX_ARCHITECTURE.md    Competitive UX research & ergonomics blueprint
scripts/
  generate_icon.py         Generates opaque 1024x1024 Ironline AppIcon.png
  generate_xcodeproj.py    Deterministically regenerates Ironline.xcodeproj
  verify.sh                Runs tests, iOS Simulator & Device typechecks, plist lint
```

## Installing on Your iPhone (via Xcode)

### Prerequisites
- A Mac with **Xcode 16+** (on **macOS 26 / Tahoe**, use **Xcode 26+** so `xcodebuild` matches system `CoreDevice`/`Mercury` frameworks).
- An **Apple ID** (a free Personal Team works for installing to your own iPhone; note that free provisioning profiles expire every 7 days, whereas a paid Apple Developer account lasts 1 year).
- An **iPhone running iOS 17.0+** and a USB cable (or paired Wi-Fi debugging).

### Steps
1. Clone this repository and switch to the development branch (or latest approved branch):
   ```bash
   git clone https://github.com/nk-reddy/workout-tracker.git
   cd workout-tracker
   git checkout dev/workout-tracker
   ```
2. Open the project in Xcode:
   ```bash
   open Ironline.xcodeproj
   ```
3. Configure signing for **both** targets (no team ID is committed to this repo):
   - Select the **Ironline** project in the left navigator.
   - Select target **Ironline** → **Signing & Capabilities** → check **Automatically manage signing** → select your **Team**. If the default bundle ID (`com.nkreddy.ironline`) is already taken under your account, change it to a unique reverse-DNS ID (e.g., `com.yourname.ironline`).
   - Select target **RestTimerWidget** → **Signing & Capabilities** → check **Automatically manage signing** → select the **same Team**, and ensure its Bundle Identifier is `<your-app-bundle-id>.RestTimerWidget` (e.g., `com.yourname.ironline.RestTimerWidget`).
4. Connect your iPhone to your Mac, unlock it, and enable **Developer Mode** on your iPhone if prompted (**Settings → Privacy & Security → Developer Mode → On**, then restart).
5. In Xcode's top toolbar, select your **iPhone** as the run destination (scheme: **Ironline**).
6. Press **⌘R** (Run) to build and install Ironline onto your iPhone.
7. If using a free Apple ID, trust the developer certificate on your iPhone the first time: **Settings → General → VPN & Device Management → Developer App → Trust**.
8. Allow notifications when prompted so rest timer alerts fire while the app is backgrounded or your phone is locked.

> **Live Activities note:** Dynamic Island and Lock Screen Live Activities require iOS 17+, `NSSupportsLiveActivities = true` (already configured), and the embedded `RestTimerWidget` extension signed with the same team. Live Activities can be toggled off anytime in **Settings** inside the app.

## Running Automated Checks

```bash
./scripts/verify.sh
```

This runs:
1. Full macOS compilation & execution of the unit and in-memory **SwiftData** persistence test suite (`Tests/`).
2. Full Swift typechecking of all `Ironline` app sources against `iPhoneSimulator18.2.sdk` (`arm64-apple-ios17.0-simulator`).
3. Full Swift typechecking of all `Ironline` app sources against `iPhoneOS18.2.sdk` (`arm64-apple-ios17.0`).
4. Full extension typechecking of `RestTimerWidget` against both Simulator and Device SDKs.
5. `plutil -lint` validation of `Info.plist`, entitlements, `project.pbxproj`, and the shared scheme.

If you add or remove Swift files under `Ironline/` or `RestTimerWidget/`, regenerate the Xcode project with:

```bash
python3 scripts/generate_xcodeproj.py
```

## Privacy & Security

- Zero analytics, tracking, cloud sync, or network requests.
- Personal workout data is stored solely on-device via SwiftData.
- Never commit personal JSON/CSV backups, signing certificates, provisioning profiles, or `.env` files to this repository.
