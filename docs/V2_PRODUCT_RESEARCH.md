# Ironline V2 — Competitive Product & UX Research

Actionable competitive analysis informing Ironline V2's shift toward a **calm, native iOS, hairline-list, 3-tab workout tracker** optimized for effortless two-tap, one-handed logging between sets.

**Sources benchmarked:** Hevy, Strong, Liftin', Apple Fitness, Things 3, plus rotation-split patterns (Liftosaur, Boostcamp) and mobile cognitive-load / thumb-zone ergonomics research.

## Top 8 Design Principles Adopted for Ironline V2

1. **Hairline Lists Over Card Soup:** Reserve elevated surfaces for at most one focal element per screen (the persistent rest bar or next-up workout summary); render sets, routines, and history as calm, hairline-separated rows.
2. **Two-Tap Inline Set Logging (`SET | PREV | WEIGHT | REPS | ✓`):** Pre-fill from history, display `PREV` inline as a tappable quick-fill trigger, and let one checkmark tap lock the set, fire haptics, and auto-start rest—zero modal dialogs.
3. **Direct Numeric Editing + Automatic Focus Progression:** Tapping Weight/Reps opens an inline numeric keypad directly with `Next`/`Done` keyboard progression flowing `Weight → Reps → next incomplete set`, using `.monospacedDigit()`.
4. **Rotation-First, Weekday-Free Splits:** Ordered cycle (`A → B → C`) queuing the next workout regardless of calendar day. Users can **Skip**, **Repeat**, or **Reorder** freely without broken streaks or weekday guilt.
5. **Single Shared Persistent Bottom Rest Timer Bar + Live Activity:** One calm bottom dock anchored in the thumb zone across all active workout states, mirrored natively via ActivityKit (`Text(timerInterval:countsDown:)`) in Dynamic Island and Lock Screen.
6. **Three-Tab Calm Navigation:** Cut down to 3 mutually exclusive, labeled bottom tabs (**Workout**, **Routines**, **History**) maximizing thumb-zone target width.
7. **Progressive Disclosure & Pinned Gym Notes:** Whisper-quiet rows by default, while keeping pinned equipment/setup notes immediately visible under the exercise title.
8. **Receding Chrome, Functional Color & Typographic Hierarchy:** Dark-first neutral canvas (with light-mode parity), electric lime strictly reserved for active state/primary CTAs/completion checks, and large rounded/monospaced numbers paired with crisp muted labels.

## V1 → V2 Design Delta

| Dimension | V1 | V2 |
| :--- | :--- | :--- |
| **Tab architecture** | 4 tabs (`Today`, `Routines`, `History`, `Progress`) | **3 tabs** (`Workout`, `Routines`, `History` w/ integrated `Log \| Calendar \| Progress`) |
| **List aesthetic** | Stacked bordered cards (4 nested rounded-rect layers) | **Hairline-separated flat lists**; elevated surface strictly for active focal chrome |
| **Split scheduling** | Weekday-bound (`M W F`) | **Rotation queue** (`A → B → C`) with free Skip / Repeat / Reorder |
| **Active header** | Tall header + pacing pill + progress bar (~130pt) | **Single slim bar** (minimize, title/elapsed, `Finish`, `⋯`) + `2pt` progress line |
| **Logging table** | 6 cramped columns (`SET \| PREV \| LB \| TGT \| REPS \| ✓`) | **5 clean columns** (`SET \| PREV \| LB/KG \| REPS \| ✓`), tap `PREV` to copy |
| **Rest timer UI** | Disappearing bar + header timer icon + pacing sheet | **Single shared persistent bottom timer bar** (idle + active) + optional expansion sheet + Live Activity |
| **Exercise notes** | Hidden/boxed inside card | **Pinned single-line setup note** right beneath exercise title |
| **Warm-up rest** | Same auto-rest as working sets | **Smart default:** working/drop/failure sets auto-start rest; warm-ups skip auto-rest unless tapped |
| **Visual hierarchy** | Lime & borders everywhere | **Receding charcoal/off-white canvas**, restrained lime accent strictly for primary action & completion |
