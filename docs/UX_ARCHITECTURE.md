# Ironline — UX Architecture & Product Research

Concise, actionable UX specification for **Ironline**, an offline-first, one-handed iPhone gym tracker built for speed under fatigue. Aligned with `IronlineTheme`, `IronlineSchema`, and `RestTimerAttributes`.

---

## 1. Competitive Research & Adopted Patterns

Ironline synthesizes the strongest usability patterns from four benchmark apps into an **original dark-first, electric-lime utility experience** (`#0B0C0E` surface, `#C6FF2E` accent, monospaced rounded numerals). No proprietary branding, social feeds, or layouts are copied.

| Pattern | Source Inspiration | Ironline Adaptation |
| :--- | :--- | :--- |
| **One-handed set logging** | **Hevy** (two-tap row completion) & **FitNotes** (large inline targets) | Compact spreadsheet-style set row (`Set · Previous · Weight · Reps · Done`). Single tap on `Done` logs the set, triggers haptics, and starts rest automatically. |
| **Previous performance display** | **Hevy** & **Strong** (inline `Previous` column) | Always visible next to inputs as `185 × 8` (dimmed muted text). Zero navigation required to see last session's exact set number performance. |
| **Auto-prefill** | **FitNotes** (implicit memory) & **Liftin'** (target guidance) | Prefill weight/reps in priority order: (1) last completed session for that exercise & set index, (2) routine `targetWeightKg` / `targetRepsMin`, (3) blank/0 for brand-new exercises. Tapping `Previous` copies its exact values into the active row. |
| **Rest timer behavior** | **Hevy** & **Strong** (auto-start, `±15s` quick adjust) | Persisted on `WorkoutSession` (`timerEndsAt`, `timerPausedRemainingSeconds`). Auto-starts on completing a working/drop/failure set (skippable for warm-ups). Supports `-15s`, `+15s`, Pause/Resume, Skip, and per-exercise overrides. |
| **Live Activities & Dynamic Island** | **Hevy** & **Liftin'** (lock-screen persistence & glances) | Backed by `RestTimerAttributes`. Dynamic Island compact shows countdown ring + remaining time; Lock Screen banner shows workout name, active exercise, `completedSets / totalSets`, and countdown bar. |
| **Routine & split editing** | **Strong** (template update safety) & **FitNotes** (flexible reordering) | Multi-day `WorkoutSplit` → `WorkoutDay` → `RoutineExercise` hierarchy with drag-to-reorder, scheduled weekdays, and optional `targetDurationMinutes`. Post-workout prompt offers explicit choice: *Keep Template*, *Update Targets*, or *Update Structure & Targets*. |
| **Progression charts** | **FitNotes** (raw analytical toggle) & **Liftin'** (1RM & muscle volume) | Clean, uncluttered Swift Charts line/bar views toggling **Est. 1RM (Epley)**, **Heaviest Weight**, **Max Reps**, and **Best Volume**, plus weekly sets per `MuscleGroup`. |
| **PR feedback** | **Hevy** (live badge moment) & **FitNotes** (non-intrusive precision) | Instant inline PR pill + subtle celebratory toast/haptic when a completed set beats history (`Weight PR`, `Est. 1RM PR`, `Rep PR`, `Volume PR`). No full-screen modal blockers or loud audio interruptions mid-lift. |
| **Empty & quick-start workouts** | **Strong** & **Hevy** (instant zero-template launch) | One-tap **Start Empty Workout** always accessible on Today. Ad-hoc sessions support adding/substituting exercises freely and offer **Save as Routine** on completion. |
| **Pacing indicators** | **Liftin'** (session flow focus) & **Hevy** (elapsed vs. historical duration) | Live elapsed timer paired with subtle pacing status against `targetDurationMinutes` (On Pace / Running Long) plus set progress ratio (`8 / 18 sets`) and active-vs-rest time breakdown. |
| **Workout completion summary** | **Liftin'** (structured insights) & **Hevy** (milestone recap) | Clean card summarizing duration, pacing delta, total volume (with delta vs. last same-day session), completed sets/reps, earned PR list, and template-update options. |

### What Ironline Intentionally Leaves Out
- **No social feed / gamified streaks clutter**: Zero popups, likes, or follower chrome.
- **No rigid mandatory wizards**: First-time setup is optional; users can log their first set within 2 taps of opening the app.
- **No auto-overwriting templates**: Live gym swaps (e.g., occupied squat rack) never silently mutate saved routines.

---

## 2. One-Handed Gym Ergonomics Rules

Design every active lifting screen assuming a user is standing, fatigued, holding a phone in one hand, and has sweaty thumbs.

1. **Touch Targets (`>= 44 × 44 pt`)**
   - All tappable controls enforce `IronlineTheme.minTouchTarget` (`44pt`), including set checkmarks, `±15s` timer nudges, set-type badges (`W`/`D`/`F`), and toolbar actions.
   - Primary set-completion checkmark uses a generous `44×44pt` hit box with crisp visual feedback (outline circle → solid `#C6FF2E` check).
   - Destructive actions (Discard, Delete) are never adjacent to `Complete Set` or `Finish Workout`.

2. **Thumb-Zone Hierarchy**
   - **Bottom 35% (Primary Zone)**: Tab bar, primary CTAs (`Start Today's Workout`, `Finish`), active rest timer dock (`-15s`, `Pause`, `+15s`, `Skip`), and custom numeric keypad.
   - **Middle 45% (Scan & Tap Zone)**: Exercise cards, inline set rows, previous performance, and add-set buttons.
   - **Top 20% (Glance Zone)**: Navigation title, elapsed clock, pacing pill, progress ratio, and overflow menu (`...`). Never place high-frequency set controls only in the top bar.

3. **Minimal Modal Nesting**
   - **Maximum sheet depth = 1** over the root tab view or active workout cover.
   - Never stack sheet → sheet → alert. Use inline expand/collapse (e.g., exercise notes, set-type menu) or swap content inside the single active sheet (e.g., Exercise Picker → inline Quick Create).
   - **Exception**: OS-native confirmation dialogs for irreversible destructive actions (`Discard Workout`, `Delete Routine`).

4. **Numeric Editing Flow**
   - Tapping a **Weight** or **Reps** cell opens a **docked bottom compact input pad** (no jarring full system keyboard push when unnecessary) with:
     - Monospaced rounded large value display (`heroNumber`).
     - Quick stepper pills: `−` / `+` using `WeightUnit.defaultStep` (`5 lb` / `2.5 kg`), long-press or toggle for `fineStep` (`2.5 lb` / `1.25 kg`), and `±1 rep`.
     - One-tap **"Copy Prev"** chip when previous data exists.
     - **Next Field / Done** button anchored bottom-right so users can walk `Weight → Reps → Check` in one thumb arc.
   - All live numbers use `.monospacedDigit()` (`heroNumber`, `metricNumber`, `tabularBody`) so ticking timers and weight edits never shift layout horizontally.

5. **Visual & Lighting Ergonomics**
   - **Dark Mode Default** (`#0B0C0E` canvas, `#14161A` cards) minimizes gym glare and preserves OLED battery.
   - **Light Mode Parity**: Adaptive semantic tokens automatically shift accent text to `#4A7D00` for WCAG AA contrast on `#F5F6F3` backgrounds.
   - **Keep Screen Awake**: Respects `AppPreferences.keepScreenAwakeDuringWorkout` while an active session is on screen (disabled automatically on finish/background).

---

## 3. Screen-by-Screen Flow & Micro-Interaction Specs

### Navigation Map

```mermaid
flowchart TD
    Root["Tab Bar Root"] --> Today["Today"]
    Root --> Routines["Routines"]
    Root --> History["History"]
    Root --> Progress["Progress"]

    Today -->|"Settings Icon"| Settings["Settings Sheet"]
    Today -->|"Start / Resume"| Active["Active Workout (Full-Screen Cover)"]
    Routines -->|"Start Day"| Active
    Routines -->|"Edit Split / Day"| RoutineEditor["Routine Editor (Push)"]
    Active -.->|"Minimize Chevron"| MiniBar["Persistent Active Mini-Bar"]
    MiniBar -.->|"Tap"| Active
    Active -->|"Timer Dock Tap"| TimerSheet["Expanded Rest Timer Sheet"]
    Active -->|"Finish"| Summary["Workout Summary (Cover Replace)"]
    Summary -->|"Done"| Today
    History -->|"Select Session"| SessionDetail["Session Detail (Push)"]
    Progress -->|"Select Exercise"| ExerciseProgress["Exercise Chart Detail (Push)"]
```

*Persistent Mini-Bar*: When an active workout is minimized, a slim `56pt` bar sits directly above the Tab Bar showing workout name, live elapsed clock, active rest countdown (if running), and tap-to-resume.

---

### 3.1 Today (Tab 1)
- **Goal**: Start the right workout in **1 tap** and see weekly consistency at a glance.
- **Layout**:
  - **Top Bar**: Date subtitle, screen title (`Today`), Settings gear button (trailing).
  - **Hero Card (Today's Workout)**:
    - *If an active session exists*: High-contrast **Resume Workout** card showing elapsed time, `completedSets / totalSets`, and active rest timer if running.
    - *If a `WorkoutDay` matches today's weekday*: Day name, split subtitle, exercise count, estimated duration (`~60 min`), primary lime **Start Workout** button, and compact exercise preview list.
    - *If rest day / unscheduled*: Shows next scheduled day as secondary preview + **Start Another Day** picker chip.
  - **Quick Action**: Full-width secondary button **Start Empty Workout** (`44pt+`).
  - **Weekly Goal Strip**: Horizontal Mon–Sun dot/pill calendar showing completed sessions vs. `weeklyWorkoutGoal` (e.g., `3 / 4 workouts`).
  - **Recent Activity Snapshot**: Last 2 completed sessions (tap pushes to Session Detail).
- **Micro-interactions**: Tapping Start immediately creates a `WorkoutSession`, copies template snapshots into `SessionExercise` / `LoggedSet`, pre-fills previous weights, triggers light impact haptic, and presents Active Workout.

---

### 3.2 Routines & Split Editor (Tab 2)
- **Goal**: Build, organize, and launch structured training splits with zero friction.
- **Routines List**:
  - Active `WorkoutSplit` pinned at top with expandable day cards.
  - Each day card shows: day name, scheduled weekday badges (`M W F`), exercise count, target duration, quick **Start** button (trailing thumb-friendly pill), and tap-to-edit.
  - Secondary section for inactive/archived splits; **`+ New Split`** button in toolbar/bottom.
- **Split / Day Editor (Push)**:
  - Inline editable split/day name, notes, weekday toggle pills (`Mon`–`Sun`, `44pt` tall), and `targetDurationMinutes` stepper (`None`, `30`–`120 min`).
  - **Routine Exercise List**: Drag handle to reorder, swipe-to-delete, tap card to expand inline controls (`targetSets`, `targetRepsMin`–`Max`, `targetWeightKg` in active unit, `restSeconds` chips `60/90/120/180s`, notes).
  - **`+ Add Exercise`** opens single-sheet Exercise Picker (search, `MuscleGroup` & `Equipment` filter chips, inline **+ Create Custom**).
- **Micro-interactions**: Changing a routine shows subtle "Saved locally" implicit persistence (no Save button trap); leaving edits automatically commits to SwiftData.

---

### 3.3 Active Workout (Full-Screen Cover)
- **Goal**: Ultra-fast, distraction-free logging with live context.
- **Header (Top Glance Zone)**:
  - Minimize chevron (`↓` to mini-bar), Workout Name + live elapsed clock (`tabularBody`), Pacing badge (see §3.5), and **Finish** button (lime pill when `>= 1` set completed, muted otherwise).
- **Body (Scrollable Exercise Cards)**:
  - Each `SessionExercise` card shows:
    - Name, muscle/equipment tag, `substitutedFromName` subtitle (if swapped), rest duration chip (`90s` — tap to cycle/adjust), overflow menu (`Substitute`, `Add Note`, `Move Up/Down`, `Skip Exercise`, `Remove`).
    - Column headers: `SET`, `PREV`, `LB`/`KG`, `REPS`, `✓`.
    - **Set Rows**:
      - `SET`: Number (`1`, `2`, `3`) or badge (`W` warm-up, `D` drop, `F` failure). Tap toggles `SetType` via compact popover.
      - `PREV`: Last session's `weight × reps` (muted). Tap copies directly into the row.
      - `Weight` / `Reps`: `44pt` tall rounded input pills; highlight with `#C6FF2E` border when active in keypad.
      - `Done ✓`: `44×44pt` toggle. On check: validates `reps > 0` (warns inline if 0), marks `isCompleted = true`, records `completedAt`, runs PR check, triggers success haptic, **auto-starts rest timer** (unless `setType == .warmup` or user skipped auto-rest), and updates Live Activity.
      - Completed row subtly shifts background tint (`accentSoft`) and locks PR trophy pill if achieved.
    - Footer: **`+ Add Set`** (copies last set's weight/reps) and subtle collapse chevron when all sets are done (auto-hint, never forces collapse).
  - Bottom of list: **`+ Add Exercise`** and subtle red-text **`Discard Workout`**.
- **Bottom Dock**:
  - Hosts **Rest Timer Bar** when timer is running/paused/finished (see §3.4), or **Compact Numeric Keypad** when editing a cell (keypad overlays/replaces timer dock seamlessly with a slim timer strip kept visible above it).
- **PR Feedback Micro-Interaction**:
  - When a set earns one or more `PRType` flags, display a non-blocking **top toast banner** (`3s` auto-dismiss, tap to dismiss) reading e.g., `New Est. 1RM PR · 242 lb`, accompanied by a crisp notification-success haptic.

---

### 3.4 Rest Timer (Dock, Sheet, Live Activity & Dynamic Island)
- **States** (`TimerStatus`): `.idle` → `.running` → `.paused` ↔ `.running` → `.finished` → `.idle`.
- **Docked Bar** (`64pt` height, thumb zone):
  - Displays linear progress rail along top edge, exercise name hint, large monospaced countdown (`01:24`), `-15s`, `Pause/Resume`, `+15s`, and `Skip` (`×`) — all `>= 44pt` hit areas.
  - Tap timer readout to expand **Rest Timer Sheet**.
- **Expanded Rest Timer Sheet** (optional focus view):
  - Large circular countdown ring (`heroNumber(54)`), quick preset pills (`60s`, `90s`, `120s`, `180s`, `300s`), `-15s / +15s`, `Pause / Resume`, `Reset`, `Skip Rest`.
- **Completion Feedback**:
  - When reaching `00:00`: transitions to `.finished`, flashes soft lime pulse + `"Rest Complete — Next Set"` banner, fires haptic + optional chime + local notification (if app backgrounded).
  - Automatically dismisses `finished` state when user starts/completes the next set or taps `Dismiss`.
- **Live Activity & Dynamic Island (`RestTimerAttributes`)**:
  - **Compact Leading**: Small lime timer icon / progress arc.
  - **Compact Trailing**: Native `Text(timerInterval:)` live countdown (`1:24`).
  - **Minimal**: Tiny circular ring.
  - **Expanded / Lock Screen**: Workout name, active `exerciseName`, `completedSets / totalSets` pill, native countdown bar, and `"Paused"` label with `pausedRemainingSeconds` when paused.
  - Guarded cleanly by `AppPreferences.liveActivityEnabled` and ActivityKit authorization.

---

### 3.5 Pacing Indicators
Keep pacing helpful, calm, and non-punitive — never rush a heavy compound set.
- **Inputs**:
  - `elapsed = session.durationSeconds(at: now)`
  - `target = session.targetDurationMinutes` (falls back to `preferences.defaultTargetDurationMinutes`, or hidden if `nil`)
  - `progressRatio = completedSets / max(1, totalSets)`
  - `activeRestSplit = accumulatedRestSeconds` vs. active lifting time (`elapsed - accumulatedRestSeconds`)
- **Active Workout Header Pill** (subtle, glanceable):
  - *No target set*: Shows elapsed clock + `8/18 sets`.
  - *On Pace* (`elapsed <= target × 1.05`): Neutral muted pill `42m / 60m`.
  - *Approaching End* (`90%–105%` of target): Subtle info/amber tint (`warningSoft`).
  - *Running Long* (`elapsed > target × 1.05`): Amber pill `+7m` (never flashing red — strength training sometimes needs longer rests).
- **Thin Session Progress Bar**: `3pt` horizontal lime bar pinned below the Active Workout header showing `completedSets / totalSets`.
- **Rest Alert**: If a user forgets to check their phone after rest finishes (`> 2m` overdue), show a soft secondary chip `"Rested 3:15"` inside the dock.

---

### 3.6 Workout Completion Summary
- **Trigger**: User taps **Finish** (if uncompleted sets remain, inline action dialog asks: *"Finish with 3 incomplete sets?"* → `Finish Anyway` / `Keep Training`).
- **Layout** (replaces Active Workout cover so Back cannot re-open a closed session):
  - Header badge: `"Workout Complete"`, session name, date, and duration.
  - **4-Tile KPI Grid** (`metricNumber`):
    1. **Duration** (+ delta vs. `targetDurationMinutes` or last same-day session)
    2. **Total Volume** (active unit + `%` delta vs. last same-day session)
    3. **Sets Completed** (`18 sets` + `working` count)
    4. **PRs Earned** (`2 PRs` highlighted in lime/accent)
  - **Pacing Breakdown Bar**: Visual horizontal split of *Active / Lift* vs. *Rest* time (`accumulatedRestSeconds`).
  - **Personal Records List** (if any): Exercise name, set values (`225 × 5`), and `PRType` badge chips.
  - **Exercise Breakdown**: Compact summary of each exercise (best set + completed set count).
  - **Optional Template Prompt** *(shown only when session diverged from its source `WorkoutDay`)*:
    - *Keep Original Template* (default)
    - *Update Weights & Reps Only*
    - *Update Exercises & Targets*
  - **Empty Workout Prompt** *(when `sourceDayID == nil` and `>= 1` exercise logged)*: Toggle or button **Save as New Routine**.
  - **Notes field** (optional session reflection).
  - **Bottom Primary CTA**: **Done** (`#C6FF2E` fill) + secondary **Share Summary** (plain formatted text via system share sheet).

---

### 3.7 History (Tab 3)
- **Goal**: Fast lookup and clean audit trail of past sessions.
- **List View**:
  - Grouped by Month (`December 2026`).
  - Compact session card: Day/Workout name, relative/short date, duration, total volume, completed set count, PR trophy count badge (if `> 0`), and `sourceSplitNameSnapshot` tag.
  - Subtle search bar / filter pill by routine day or PR sessions.
- **Session Detail View (Push)**:
  - Summary KPI strip + active/rest pacing breakdown + session notes.
  - List of `SessionExercise` snapshots with every `LoggedSet`, previous comparison, `SetType` badge, and PR pills.
  - Overflow menu: **Edit Session** (fix typos in weights/reps/notes, recomputes PRs cleanly), **Repeat Workout** (starts a new live session from this historical snapshot), **Delete Session** (destructive confirmation).

---

### 3.8 Progress (Tab 4)
- **Goal**: High-signal analytical charts without visual clutter.
- **Top Segmented Control**: **Exercises** | **Volume** | **PRs**.
- **Exercises View**:
  - Searchable list of exercises with at least 1 completed working set, showing latest best set, trend delta arrow, and sparkline preview.
  - **Exercise Detail (Push)**:
    - Metric chips: **Est. 1RM** (Epley), **Max Weight**, **Best Set Volume**, **Max Reps**.
    - Time range chips: `1M`, `3M`, `6M`, `1Y`, `All`.
    - Clean line chart with interactive touch scrub (shows exact date + value tooltip + haptic tick).
    - Below chart: All-time PR cards + chronological history of that exercise.
- **Volume View**:
  - Weekly **Workouts Completed** bar chart vs. `weeklyWorkoutGoal` dashed line.
  - **Weekly Sets by Muscle Group** horizontal bar chart (`MuscleGroup`), highlighting balanced/under-trained groups.
- **PRs View**:
  - Reverse-chronological feed of achieved PRs filterable by `PRType` and `MuscleGroup`.

---

### 3.9 Settings (Sheet from Today / History / Progress)
Single grouped list, zero nested clutter:
- **Units & Defaults**:
  - **Weight Unit**: Segmented control `lb` / `kg` (instant global conversion).
  - **Default Rest Timer**: Stepper/chips (`30s`–`300s`).
  - **Default Target Duration**: Optional (`Off`, `30`–`120 min`).
  - **Weekly Workout Goal**: Stepper (`1`–`14`).
- **Appearance**:
  - **Theme**: `Dark` (default) / `Light` / `System`.
- **Workout Experience**:
  - Toggles for `Haptics`, `Timer Sound`, `Background Notifications`, `Live Activity & Dynamic Island`, and `Keep Screen Awake`.
- **Exercise Library**:
  - Manage custom & archived exercises.
- **Data & Privacy**:
  - **Export Data** (JSON / CSV backup via share sheet) & **Import Backup** (non-destructive merge or replace confirmation).
  - Short note confirming all data is stored locally on device.

---

## 4. Edge Cases & Resilience

| Edge Case | Required UX Behavior |
| :--- | :--- |
| **Interrupted workout restore** (app killed, force-quit, battery died) | On app launch, query `WorkoutSession` where `status == .active`. Present the **Resume Workout** card on Today (or auto-restore prompt banner). Recompute elapsed duration from `startedAt`. Reconcile rest timer from persisted `timerEndsAt`: if still in the future, resume countdown and re-sync Live Activity; if `timerEndsAt <= now`, transition to `.finished` silently (show `"Rest Complete"` badge, do **not** spam past-due alert sound). If paused, restore `timerPausedRemainingSeconds`. |
| **Modifying/deleting routines or exercises** | Because `WorkoutSession`, `SessionExercise`, and `RoutineExercise` store snapshot fields (`exerciseNameSnapshot`, `muscleGroupRawSnapshot`, `equipmentRawSnapshot`, `sourceSplitNameSnapshot`, `sourceDayNameSnapshot`), renaming, reordering, editing targets, archiving, or deleting routines/custom exercises **never** alters historical logs or breaks charts. Deleted custom exercises remain readable in History and Progress. |
| **Unit switching (`lb` ↔ `kg`)** | All weights are stored canonically in **kilograms** (`weightKg`, `targetWeightKg`). Switching units updates *only* display formatting, keypad step size (`5 lb / 2.5 kg` and `2.5 lb / 1.25 kg`), chart axes, and volume labels instantaneously. Avoid write-back rounding drift on unit toggle — convert on read, and round only when the user actively edits a cell. |
| **Empty states** | Keep every empty state concise with a single clear CTA: <br>• *No splits/routines*: `"Build your first split"` + **Create Split** / **Load Starter Split** + **Start Empty Workout**. <br>• *No history*: `"Completed workouts appear here"` + **Start Workout**. <br>• *No exercise chart data (< 2 sessions)*: Show single data point or `"Log 2 sessions to see trends"` (no broken/flat fake line). <br>• *Empty workout (0 exercises)*: Large centered **+ Add Exercise** button inside the active screen. <br>• *Rest day (no scheduled workout)*: Show next upcoming day + **Pick Any Routine** + **Start Empty Workout**. |
| **Discarding confirmation** | • **0 completed sets**: Discard immediately without blocking dialog (low regret, supports accidental tap). <br>• **`>= 1` completed set**: Show destructive confirmation dialog: *"Discard workout? X completed sets will be lost."* with `Keep Workout` (default/cancel) and `Discard` (destructive red). <br>• Never auto-save a discarded session to History; mark/delete cleanly and end Live Activity immediately. |
| **Finishing with incomplete sets** | If user taps **Finish** with unchecked sets remaining, offer: `Finish & Log Completed` (strips/ignores unchecked sets in stats) vs. `Keep Training`. If **0 sets** are completed, route to Discard confirmation instead of saving an empty session. |
| **Duplicate / offline / time-zone safety** | Entire app operates 100% offline with zero spinners. Store timestamps as absolute `Date`; compute weekly goals/calendar grouping in the user's current `Calendar`. Clamp `durationSeconds` and `remainingSeconds` to `>= 0` to survive clock adjustments. |
| **Equipment without external weight** | For `Equipment.bodyweight`, allow `weightKg == 0` gracefully — display `"BW"` (or `"+25 lb"` for weighted dips/pull-ups), treat `Rep PR` as primary highlight, and avoid forcing `"0 lb × 10"` clutter. |

---

## 5. UX Acceptance Checklist for Implementation
- [ ] All active workout logging targets are `>= 44×44pt` and reachable in the lower two-thirds of the screen.
- [ ] Logging a set takes at most **2 taps** (1 to edit if changed, 1 to check off) with automatic rest timer trigger.
- [ ] `PREV` column is inline, legible, and tap-to-copy.
- [ ] Active rest timer survives app backgrounding, force-quit, and Lock Screen via persisted `WorkoutSession` fields + `RestTimerAttributes`.
- [ ] Dark and Light modes both meet contrast expectations using `IronlineTheme` tokens exclusively.
- [ ] Modifying or deleting any split/day/custom exercise leaves past `WorkoutSession` history intact.
- [ ] Toggling `lb` ↔ `kg` produces zero rounding drift in historical stored weights.
