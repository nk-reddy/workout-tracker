import Foundation
import SwiftData

func registerV2RotationAndMigrationTests(_ runner: TestRunner) {
    let suite = "V2RotationAndMigration"

    func makeUTCDate(year: Int, month: Int, day: Int, hour: Int = 10, minute: Int = 0) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let components = DateComponents(year: year, month: month, day: day, hour: hour, minute: minute)
        return calendar.date(from: components)!
    }

    func utcCalendar() -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    func makePPLSplit(
        name: String = "PPL",
        isActive: Bool = true,
        sortOrder: Int = 0,
        pushWeekdays: [Weekday] = [.monday],
        pullWeekdays: [Weekday] = [.friday],
        legsWeekdays: [Weekday] = [.wednesday]
    ) -> (split: WorkoutSplit, push: WorkoutDay, pull: WorkoutDay, legs: WorkoutDay) {
        let split = WorkoutSplit(name: name, isActive: isActive, sortOrder: sortOrder)
        let push = WorkoutDay(name: "Push", scheduledWeekdays: pushWeekdays, sortOrder: 0, split: split)
        let pull = WorkoutDay(name: "Pull", scheduledWeekdays: pullWeekdays, sortOrder: 1, split: split)
        let legs = WorkoutDay(name: "Legs", scheduledWeekdays: legsWeekdays, sortOrder: 2, split: split)
        split.days = [push, pull, legs]
        return (split, push, pull, legs)
    }

    func makeCompletedSession(
        for day: WorkoutDay,
        split: WorkoutSplit,
        completedAt: Date,
        durationSeconds: TimeInterval = 3600
    ) -> WorkoutSession {
        WorkoutSession(
            name: day.name,
            sourceSplitID: split.id,
            sourceSplitNameSnapshot: split.name,
            sourceDayID: day.id,
            sourceDayNameSnapshot: day.name,
            startedAt: completedAt.addingTimeInterval(-durationSeconds),
            finishedAt: completedAt,
            status: .completed
        )
    }

    runner.register(suite: suite, "weekday-free rotation ordering ignores conflicting scheduledWeekdaysRaw") {
        let (split, push, pull, legs) = makePPLSplit(
            pushWeekdays: [.monday],
            pullWeekdays: [.friday],
            legsWeekdays: [.wednesday]
        )
        defer { WorkoutSessionService.clearRotationOverride(forSplitID: split.id) }
        WorkoutSessionService.clearRotationOverride(forSplitID: split.id)

        let cal = utcCalendar()
        // Sample dates spanning Monday (Dec 28), Wednesday (Dec 30), Friday (Jan 1), Saturday (Jan 2), Sunday (Jan 3)
        let sampleDates = [
            makeUTCDate(year: 2026, month: 12, day: 28), // Monday
            makeUTCDate(year: 2026, month: 12, day: 30), // Wednesday
            makeUTCDate(year: 2027, month: 1, day: 1),   // Friday
            makeUTCDate(year: 2027, month: 1, day: 2),   // Saturday
            makeUTCDate(year: 2027, month: 1, day: 3)    // Sunday
        ]

        // Empty history -> always Push regardless of weekday
        for date in sampleDates {
            try assertEqual(
                WorkoutSessionService.nextRotationWorkoutDay(from: [split], history: [])?.id,
                push.id
            )
            try assertEqual(
                WorkoutSessionService.nextScheduledWorkoutDay(from: [split], history: [], now: date, calendar: cal)?.id,
                push.id
            )
        }

        // Complete Push on Wednesday (conflicts with scheduledWeekdays [.monday]) -> strictly Pull
        let sPush = makeCompletedSession(for: push, split: split, completedAt: makeUTCDate(year: 2026, month: 12, day: 30))
        for date in sampleDates {
            try assertEqual(
                WorkoutSessionService.nextRotationWorkoutDay(from: [split], history: [sPush])?.id,
                pull.id
            )
            try assertEqual(
                WorkoutSessionService.nextScheduledWorkoutDay(from: [split], history: [sPush], now: date, calendar: cal)?.id,
                pull.id
            )
        }

        // Complete Pull on Monday (conflicts with scheduledWeekdays [.friday]) -> strictly Legs
        let sPull = makeCompletedSession(for: pull, split: split, completedAt: makeUTCDate(year: 2027, month: 1, day: 4))
        for date in sampleDates {
            try assertEqual(
                WorkoutSessionService.nextRotationWorkoutDay(from: [split], history: [sPush, sPull])?.id,
                legs.id
            )
            try assertEqual(
                WorkoutSessionService.nextScheduledWorkoutDay(from: [split], history: [sPush, sPull], now: date, calendar: cal)?.id,
                legs.id
            )
        }

        // Complete Legs on Friday (conflicts with scheduledWeekdays [.wednesday]) -> wraps strictly to Push
        let sLegs = makeCompletedSession(for: legs, split: split, completedAt: makeUTCDate(year: 2027, month: 1, day: 8))
        for date in sampleDates {
            try assertEqual(
                WorkoutSessionService.nextRotationWorkoutDay(from: [split], history: [sPush, sPull, sLegs])?.id,
                push.id
            )
            try assertEqual(
                WorkoutSessionService.nextScheduledWorkoutDay(from: [split], history: [sPush, sPull, sLegs], now: date, calendar: cal)?.id,
                push.id
            )
        }
    }

    runner.register(suite: suite, "cross-split rotation safety keeps Split A advancing after Split B or empty workout") {
        let (splitA, aPush, aPull, aLegs) = makePPLSplit(name: "Split A PPL", isActive: true, sortOrder: 0)

        let splitB = WorkoutSplit(name: "Split B Upper/Lower", isActive: false, sortOrder: 1)
        let bUpper = WorkoutDay(name: "Upper", sortOrder: 0, split: splitB)
        let bLower = WorkoutDay(name: "Lower", sortOrder: 1, split: splitB)
        splitB.days = [bUpper, bLower]

        defer {
            WorkoutSessionService.clearRotationOverride(forSplitID: splitA.id)
            WorkoutSessionService.clearRotationOverride(forSplitID: splitB.id)
        }
        WorkoutSessionService.clearRotationOverride(forSplitID: splitA.id)
        WorkoutSessionService.clearRotationOverride(forSplitID: splitB.id)

        let t0 = makeUTCDate(year: 2026, month: 12, day: 1)
        let t1 = makeUTCDate(year: 2026, month: 12, day: 2)
        let t2 = makeUTCDate(year: 2026, month: 12, day: 3)
        let t3 = makeUTCDate(year: 2026, month: 12, day: 4)
        let t4 = makeUTCDate(year: 2026, month: 12, day: 5)
        let t5 = makeUTCDate(year: 2026, month: 12, day: 6)

        let sAPush = makeCompletedSession(for: aPush, split: splitA, completedAt: t0)
        var history: [WorkoutSession] = [sAPush]

        let last0 = try assertNotNil(WorkoutSessionService.lastCompletedDayInRotation(from: [splitA, splitB], history: history))
        try assertEqual(last0.day.id, aPush.id)
        try assertEqual(WorkoutSessionService.nextRotationWorkoutDay(from: [splitA, splitB], history: history)?.id, aPull.id)

        // Complete a workout from Split B later than A-Push
        let sBUpper = makeCompletedSession(for: bUpper, split: splitB, completedAt: t1)
        history.append(sBUpper)

        let last1 = try assertNotNil(WorkoutSessionService.lastCompletedDayInRotation(from: [splitA, splitB], history: history))
        try assertEqual(last1.day.id, aPush.id, "Split B workout must not reset Split A rotation")
        try assertEqual(last1.completedAt, t0)
        try assertEqual(WorkoutSessionService.nextRotationWorkoutDay(from: [splitA, splitB], history: history)?.id, aPull.id)

        // Complete an empty quick workout (no split/day IDs)
        let sEmpty = WorkoutSession(
            name: "Quick Workout",
            startedAt: t2.addingTimeInterval(-1800),
            finishedAt: t2,
            status: .completed
        )
        history.append(sEmpty)

        let last2 = try assertNotNil(WorkoutSessionService.lastCompletedDayInRotation(from: [splitA, splitB], history: history))
        try assertEqual(last2.day.id, aPush.id, "Empty workout must not reset Split A rotation")
        try assertEqual(WorkoutSessionService.nextRotationWorkoutDay(from: [splitA, splitB], history: history)?.id, aPull.id)

        // Discarded and active sessions from Split A must not advance rotation either
        let sDiscarded = WorkoutSession(
            name: aPull.name,
            sourceSplitID: splitA.id,
            sourceDayID: aPull.id,
            startedAt: t3.addingTimeInterval(-300),
            finishedAt: t3,
            status: .discarded
        )
        let sActive = WorkoutSession(
            name: aLegs.name,
            sourceSplitID: splitA.id,
            sourceDayID: aLegs.id,
            startedAt: t4,
            status: .active
        )
        history.append(contentsOf: [sDiscarded, sActive])

        let last3 = try assertNotNil(WorkoutSessionService.lastCompletedDayInRotation(from: [splitA, splitB], history: history))
        try assertEqual(last3.day.id, aPush.id)
        try assertEqual(WorkoutSessionService.nextRotationWorkoutDay(from: [splitA, splitB], history: history)?.id, aPull.id)

        // Completing A-Pull advances Split A cleanly to A-Legs
        let sAPull = makeCompletedSession(for: aPull, split: splitA, completedAt: t5)
        history.append(sAPull)

        let last4 = try assertNotNil(WorkoutSessionService.lastCompletedDayInRotation(from: [splitA, splitB], history: history))
        try assertEqual(last4.day.id, aPull.id)
        try assertEqual(last4.completedAt, t5)
        try assertEqual(WorkoutSessionService.nextRotationWorkoutDay(from: [splitA, splitB], history: history)?.id, aLegs.id)
    }

    runner.register(suite: suite, "skip and repeat overrides persist without fake workouts and clear on completion") {
        let container = try IronlineSchema.makeContainer(inMemory: true)
        let context = ModelContext(container)
        let prefs = WorkoutSessionService.fetchPreferences(context: context)

        let (split, push, pull, legs) = makePPLSplit(name: "SkipTest PPL", isActive: true, sortOrder: 0)
        let otherSplit = WorkoutSplit(name: "Other Split", isActive: false, sortOrder: 1)
        let otherDay = WorkoutDay(name: "Other Day", sortOrder: 0, split: otherSplit)
        otherSplit.days = [otherDay]
        context.insert(split)
        context.insert(otherSplit)
        WorkoutSessionService.saveContext(context)

        defer {
            WorkoutSessionService.clearRotationOverride(forSplitID: split.id)
            WorkoutSessionService.clearRotationOverride(forSplitID: otherSplit.id)
        }
        WorkoutSessionService.clearRotationOverride(forSplitID: split.id)
        WorkoutSessionService.clearRotationOverride(forSplitID: otherSplit.id)

        try assertNil(WorkoutSessionService.rotationOverrideDayID(forSplitID: split.id))
        try assertEqual(WorkoutSessionService.nextRotationWorkoutDay(from: [split], history: [])?.id, push.id)

        // Skip Push -> Pull (persists across calls, zero fake workouts created)
        let skippedToPull = WorkoutSessionService.skipRotationDay(push, in: [split])
        try assertEqual(skippedToPull?.id, pull.id)
        try assertEqual(WorkoutSessionService.rotationOverrideDayID(forSplitID: split.id), pull.id)
        try assertEqual(WorkoutSessionService.nextRotationWorkoutDay(from: [split], history: [])?.id, pull.id)
        try assertEqual(WorkoutSessionService.nextRotationWorkoutDay(from: [split], history: [])?.id, pull.id)
        try assertEqual(
            WorkoutSessionService.nextRotationWorkoutDay(from: [split], history: [], usePersistedOverride: false)?.id,
            push.id
        )
        try assertEqual(try context.fetch(FetchDescriptor<WorkoutSession>()).count, 0, "skipRotationDay must not log a fake workout")

        // Skip Pull -> Legs, then Legs -> Push (wrap-around)
        let skippedToLegs = WorkoutSessionService.skipRotationDay(pull, in: [split])
        try assertEqual(skippedToLegs?.id, legs.id)
        try assertEqual(WorkoutSessionService.nextRotationWorkoutDay(from: [split], history: [])?.id, legs.id)

        let skippedToPush = WorkoutSessionService.skipRotationDay(legs, in: [split])
        try assertEqual(skippedToPush?.id, push.id)
        try assertEqual(WorkoutSessionService.nextRotationWorkoutDay(from: [split], history: [])?.id, push.id)

        // Finishing a workout in a different split must NOT clear Split A's skip override
        WorkoutSessionService.setRotationOverride(dayID: pull.id, forSplitID: split.id)
        let otherSession = WorkoutSessionService.startWorkout(from: otherDay, context: context, history: [], preferences: prefs)
        _ = WorkoutSessionService.finishWorkout(otherSession, history: [], context: context)
        try assertEqual(WorkoutSessionService.rotationOverrideDayID(forSplitID: split.id), pull.id)

        // Repeat override: even with Push completed, explicitly repeating Push persists until completion
        let priorPush = makeCompletedSession(for: push, split: split, completedAt: makeUTCDate(year: 2026, month: 12, day: 1))
        context.insert(priorPush)
        WorkoutSessionService.saveContext(context)
        WorkoutSessionService.setRotationOverride(dayID: push.id, forSplitID: split.id)
        try assertEqual(WorkoutSessionService.nextRotationWorkoutDay(from: [split], history: [priorPush])?.id, push.id)

        // Completing Pull clears the override and advances cleanly to Legs
        WorkoutSessionService.setRotationOverride(dayID: pull.id, forSplitID: split.id)
        let livePull = WorkoutSessionService.startWorkout(from: pull, context: context, history: [priorPush], preferences: prefs)
        _ = WorkoutSessionService.finishWorkout(livePull, history: [priorPush], context: context)
        try assertNil(WorkoutSessionService.rotationOverrideDayID(forSplitID: split.id), "finishWorkout must clear rotation override")
        try assertEqual(
            WorkoutSessionService.nextRotationWorkoutDay(from: [split], history: [priorPush, livePull])?.id,
            legs.id
        )
    }

    runner.register(suite: suite, "irregular training gaps and back-to-back days advance cleanly") {
        let (split, push, pull, legs) = makePPLSplit(
            pushWeekdays: [.monday],
            pullWeekdays: [.wednesday],
            legsWeekdays: [.friday]
        )
        defer { WorkoutSessionService.clearRotationOverride(forSplitID: split.id) }
        WorkoutSessionService.clearRotationOverride(forSplitID: split.id)

        let cal = utcCalendar()
        // Tuesday, then 6 days later on Monday, then back-to-back Tuesday, then Wednesday, then 30-day gap
        let tue1 = makeUTCDate(year: 2026, month: 12, day: 1)  // Tuesday
        let mon2 = makeUTCDate(year: 2026, month: 12, day: 7)  // Monday (6 days later)
        let tue2 = makeUTCDate(year: 2026, month: 12, day: 8)  // Tuesday (back-to-back)
        let wed2 = makeUTCDate(year: 2026, month: 12, day: 9)  // Wednesday (back-to-back)
        let fri3 = makeUTCDate(year: 2027, month: 1, day: 8)   // Friday (30 days later)

        let steps: [(WorkoutDay, Date, WorkoutDay)] = [
            (push, tue1, pull),
            (pull, mon2, legs),
            (legs, tue2, push),
            (push, wed2, pull),
            (pull, fri3, legs)
        ]

        var history: [WorkoutSession] = []
        for (completedDay, date, expectedNext) in steps {
            let session = makeCompletedSession(for: completedDay, split: split, completedAt: date)
            history.append(session)

            let last = try assertNotNil(WorkoutSessionService.lastCompletedDayInRotation(from: [split], history: history))
            try assertEqual(last.day.id, completedDay.id)
            try assertEqual(last.completedAt, date)

            try assertEqual(
                WorkoutSessionService.nextRotationWorkoutDay(from: [split], history: history)?.id,
                expectedNext.id
            )
            try assertEqual(
                WorkoutSessionService.nextScheduledWorkoutDay(from: [split], history: history, now: date, calendar: cal)?.id,
                expectedNext.id
            )
        }
    }

    runner.register(suite: suite, "warm-up set does not auto-start rest timer; working, drop, and failure sets do") {
        let container = try IronlineSchema.makeContainer(inMemory: true)
        let context = ModelContext(container)
        let prefs = WorkoutSessionService.fetchPreferences(context: context)
        prefs.defaultRestSeconds = 90

        let ex1 = Exercise(name: "Barbell Bench Press", muscleGroup: .chest, equipment: .barbell, defaultRestSeconds: 135)
        let ex2 = Exercise(name: "Lateral Raise", muscleGroup: .shoulders, equipment: .dumbbell, defaultRestSeconds: 60)
        context.insert(ex1)
        context.insert(ex2)

        let session = WorkoutSessionService.startEmptyWorkout(name: "Push", context: context, preferences: prefs)
        let se1 = WorkoutSessionService.addExercise(ex1, to: session, history: [], preferences: prefs, context: context)
        let sWarmup = se1.sortedSets[0]
        let sWorking = se1.sortedSets[1]
        let sDrop = se1.sortedSets[2]
        let sFailure = WorkoutSessionService.addSet(to: se1, context: context)

        sWarmup.setType = .warmup
        sWarmup.weightKg = 40
        sWarmup.actualReps = 10

        sWorking.setType = .working
        sWorking.weightKg = 80
        sWorking.actualReps = 8

        sDrop.setType = .dropSet
        sDrop.weightKg = 60
        sDrop.actualReps = 12

        sFailure.setType = .failure
        sFailure.weightKg = 50
        sFailure.actualReps = 15

        // 1. Warm-up set completes WITHOUT auto-starting the rest timer
        let warmupResult = WorkoutSessionService.toggleSetCompletion(
            sWarmup, in: session, history: [], preferences: prefs, context: context
        )
        try assertTrue(warmupResult.completed)
        try assertTrue(sWarmup.isCompleted)
        try assertNotNil(sWarmup.completedAt)
        try assertEqual(warmupResult.newPRs, [])
        try assertEqual(sWarmup.achievedPRTypes, [])
        try assertEqual(session.timerStatus, .idle, "warm-up set must NOT auto-start rest timer")
        try assertNil(session.timerEndsAt)

        // 2. Working set DOES auto-start rest timer with exercise restSeconds (135s)
        let workingResult = WorkoutSessionService.toggleSetCompletion(
            sWorking, in: session, history: [], preferences: prefs, context: context
        )
        try assertTrue(workingResult.completed)
        try assertTrue(sWorking.isCompleted)
        try assertEqual(session.timerStatus, .running)
        try assertEqual(session.timerDurationSeconds, 135)
        try assertEqual(session.timerExerciseID, ex1.id)
        try assertNotNil(session.timerEndsAt)

        // 3. Drop set DOES auto-start rest timer
        RestTimerEngine.skip(session: session)
        try assertEqual(session.timerStatus, .idle)
        let dropResult = WorkoutSessionService.toggleSetCompletion(
            sDrop, in: session, history: [], preferences: prefs, context: context
        )
        try assertTrue(dropResult.completed)
        try assertTrue(sDrop.isCompleted)
        try assertEqual(session.timerStatus, .running)
        try assertEqual(session.timerDurationSeconds, 135)
        try assertEqual(session.timerExerciseID, ex1.id)

        // 4. Failure set DOES auto-start rest timer
        RestTimerEngine.skip(session: session)
        try assertEqual(session.timerStatus, .idle)
        let failureResult = WorkoutSessionService.toggleSetCompletion(
            sFailure, in: session, history: [], preferences: prefs, context: context
        )
        try assertTrue(failureResult.completed)
        try assertTrue(sFailure.isCompleted)
        try assertEqual(session.timerStatus, .running)
        try assertEqual(session.timerDurationSeconds, 135)
        try assertEqual(session.timerExerciseID, ex1.id)

        // 5. Warm-up toggled while a timer is already running must not overwrite the running timer
        let se2 = WorkoutSessionService.addExercise(ex2, to: session, history: [], preferences: prefs, context: context)
        let se2Warmup = se2.sortedSets[0]
        se2Warmup.setType = .warmup
        let existingEndsAt = try assertNotNil(session.timerEndsAt)
        _ = WorkoutSessionService.toggleSetCompletion(
            se2Warmup, in: session, history: [], preferences: prefs, context: context
        )
        try assertTrue(se2Warmup.isCompleted)
        try assertEqual(session.timerExerciseID, ex1.id)
        try assertEqual(session.timerDurationSeconds, 135)
        try assertEqual(session.timerEndsAt, existingEndsAt)

        // 6. Working set on second exercise uses its own restSeconds (60s)
        let se2Working = se2.sortedSets[1]
        se2Working.setType = .working
        _ = WorkoutSessionService.toggleSetCompletion(
            se2Working, in: session, history: [], preferences: prefs, context: context
        )
        try assertEqual(session.timerStatus, .running)
        try assertEqual(session.timerDurationSeconds, 60)
        try assertEqual(session.timerExerciseID, ex2.id)
    }

    runner.register(suite: suite, "V1 to V2 JSON export/restore preserves routines, history, weights, PRs, preferences, and active session") {
        let srcContainer = try IronlineSchema.makeContainer(inMemory: true)
        let srcContext = ModelContext(srcContainer)

        let prefs = AppPreferences(
            weightUnit: .lb,
            defaultRestSeconds: 105,
            themeMode: .system,
            hapticsEnabled: false,
            soundEnabled: true,
            notificationsEnabled: false,
            liveActivityEnabled: true,
            keepScreenAwakeDuringWorkout: false,
            hasSeededInitialData: true,
            weeklyWorkoutGoal: 5,
            defaultTargetDurationMinutes: 55
        )
        srcContext.insert(prefs)

        let bench = Exercise(
            name: "Barbell Bench Press",
            muscleGroup: .chest,
            secondaryMuscles: [.triceps, .shoulders],
            equipment: .barbell,
            instructions: "Control descent, pause, press.",
            defaultRestSeconds: 120,
            isCustom: true,
            isArchived: false,
            createdAt: makeUTCDate(year: 2026, month: 10, day: 1)
        )
        let cableFly = Exercise(
            name: "Cable Fly (Legacy)",
            muscleGroup: .chest,
            equipment: .cable,
            instructions: "Squeeze across midline.",
            defaultRestSeconds: 60,
            isCustom: false,
            isArchived: true,
            createdAt: makeUTCDate(year: 2026, month: 10, day: 2)
        )
        srcContext.insert(bench)
        srcContext.insert(cableFly)

        let pplSplit = WorkoutSplit(
            name: "V1 PPL",
            splitDescription: "Legacy weekday-tagged split",
            isActive: true,
            sortOrder: 0,
            createdAt: makeUTCDate(year: 2026, month: 10, day: 3),
            updatedAt: makeUTCDate(year: 2026, month: 10, day: 4)
        )
        let pushDay = WorkoutDay(
            name: "Push",
            notes: "Heavy compound start",
            targetDurationMinutes: 60,
            scheduledWeekdays: [.monday, .thursday],
            sortOrder: 0,
            split: pplSplit,
            createdAt: makeUTCDate(year: 2026, month: 10, day: 3),
            updatedAt: makeUTCDate(year: 2026, month: 10, day: 4)
        )
        let pullDay = WorkoutDay(
            name: "Pull",
            notes: "Back thickness",
            targetDurationMinutes: 50,
            scheduledWeekdays: [.tuesday, .friday],
            sortOrder: 1,
            split: pplSplit,
            createdAt: makeUTCDate(year: 2026, month: 10, day: 3),
            updatedAt: makeUTCDate(year: 2026, month: 10, day: 4)
        )
        let pushRE = RoutineExercise(
            exerciseID: bench.id,
            exerciseNameSnapshot: bench.name,
            muscleGroup: .chest,
            equipment: .barbell,
            sortOrder: 0,
            targetSets: 4,
            targetRepsMin: 6,
            targetRepsMax: 8,
            targetWeightKg: 82.5,
            restSeconds: 120,
            notes: "Top set RPE 8",
            workoutDay: pushDay
        )
        let pullRE = RoutineExercise(
            exerciseID: cableFly.id,
            exerciseNameSnapshot: "Lat Pulldown",
            muscleGroup: .back,
            equipment: .cable,
            sortOrder: 0,
            targetSets: 3,
            targetRepsMin: 10,
            targetRepsMax: 12,
            targetWeightKg: 60.0,
            restSeconds: 90,
            workoutDay: pullDay
        )
        pushDay.routineExercises = [pushRE]
        pullDay.routineExercises = [pullRE]
        pplSplit.days = [pushDay, pullDay]

        let secondarySplit = WorkoutSplit(name: "Secondary UL", isActive: false, sortOrder: 1)
        let upperDay = WorkoutDay(name: "Upper", targetDurationMinutes: 45, scheduledWeekdays: [.saturday], sortOrder: 0, split: secondarySplit)
        secondarySplit.days = [upperDay]

        srcContext.insert(pplSplit)
        srcContext.insert(secondarySplit)

        defer {
            WorkoutSessionService.clearRotationOverride(forSplitID: pplSplit.id)
            WorkoutSessionService.clearRotationOverride(forSplitID: secondarySplit.id)
        }

        // Completed session 1 (Push) with canonical kg weights, PRs, accumulatedRestSeconds, and targetDurationMinutes
        let canonicalBenchKg = 102.05828325 // ~225 lb
        let completed1 = WorkoutSession(
            name: "Push A",
            sourceSplitID: pplSplit.id,
            sourceSplitNameSnapshot: pplSplit.name,
            sourceDayID: pushDay.id,
            sourceDayNameSnapshot: pushDay.name,
            startedAt: makeUTCDate(year: 2026, month: 11, day: 1, hour: 9),
            finishedAt: makeUTCDate(year: 2026, month: 11, day: 1, hour: 10),
            targetDurationMinutes: 60,
            accumulatedRestSeconds: 420,
            notes: "Strong lockout",
            status: .completed
        )
        let c1Ex = SessionExercise(
            exerciseID: bench.id,
            exerciseNameSnapshot: bench.name,
            muscleGroup: .chest,
            equipment: .barbell,
            sortOrder: 0,
            restSeconds: 120,
            notes: "Paused",
            substitutedFromName: "Dumbbell Press",
            session: completed1
        )
        let c1Set1 = LoggedSet(
            setNumber: 1,
            setType: .warmup,
            weightKg: 60.0,
            targetReps: 8,
            actualReps: 8,
            isCompleted: true,
            completedAt: makeUTCDate(year: 2026, month: 11, day: 1, hour: 9, minute: 5),
            sessionExercise: c1Ex
        )
        let c1Set2 = LoggedSet(
            setNumber: 2,
            setType: .working,
            weightKg: canonicalBenchKg,
            targetReps: 5,
            actualReps: 5,
            isCompleted: true,
            completedAt: makeUTCDate(year: 2026, month: 11, day: 1, hour: 9, minute: 12),
            previousWeightKg: 100.0,
            previousReps: 5,
            notes: "New PR",
            achievedPRTypes: [.heaviestWeight, .estimatedOneRM],
            sessionExercise: c1Ex
        )
        c1Ex.sets = [c1Set1, c1Set2]
        completed1.exercises = [c1Ex]
        srcContext.insert(completed1)

        // Completed session 2 (Pull) with skipped exercise and drop-set volume/rep PRs
        let completed2 = WorkoutSession(
            name: "Pull A",
            sourceSplitID: pplSplit.id,
            sourceSplitNameSnapshot: pplSplit.name,
            sourceDayID: pullDay.id,
            sourceDayNameSnapshot: pullDay.name,
            startedAt: makeUTCDate(year: 2026, month: 11, day: 3, hour: 17),
            finishedAt: makeUTCDate(year: 2026, month: 11, day: 3, hour: 17, minute: 50),
            targetDurationMinutes: 50,
            accumulatedRestSeconds: 300,
            status: .completed
        )
        let c2Ex = SessionExercise(
            exerciseID: cableFly.id,
            exerciseNameSnapshot: "Rear Delt Fly",
            muscleGroup: .shoulders,
            equipment: .cable,
            sortOrder: 0,
            restSeconds: 60,
            isSkipped: true,
            session: completed2
        )
        let c2Set1 = LoggedSet(
            setNumber: 1,
            setType: .dropSet,
            weightKg: 25.0,
            targetReps: 12,
            actualReps: 15,
            isCompleted: true,
            completedAt: makeUTCDate(year: 2026, month: 11, day: 3, hour: 17, minute: 20),
            achievedPRTypes: [.maxReps, .bestVolume],
            sessionExercise: c2Ex
        )
        c2Ex.sets = [c2Set1]
        completed2.exercises = [c2Ex]
        srcContext.insert(completed2)

        // Unfinished active session with a running rest timer
        let activeTimerStart = makeUTCDate(year: 2026, month: 12, day: 27, hour: 5, minute: 30)
        let activeSession = WorkoutSession(
            name: "Push Live",
            sourceSplitID: pplSplit.id,
            sourceSplitNameSnapshot: pplSplit.name,
            sourceDayID: pushDay.id,
            sourceDayNameSnapshot: pushDay.name,
            startedAt: makeUTCDate(year: 2026, month: 12, day: 27, hour: 5, minute: 15),
            targetDurationMinutes: 60,
            accumulatedRestSeconds: 180,
            notes: "In progress",
            status: .active
        )
        let activeEx = SessionExercise(
            exerciseID: bench.id,
            exerciseNameSnapshot: bench.name,
            muscleGroup: .chest,
            equipment: .barbell,
            sortOrder: 0,
            restSeconds: 120,
            session: activeSession
        )
        let activeSet1 = LoggedSet(
            setNumber: 1,
            setType: .working,
            weightKg: 85.0,
            targetReps: 8,
            actualReps: 8,
            isCompleted: true,
            completedAt: activeTimerStart,
            sessionExercise: activeEx
        )
        let activeSet2 = LoggedSet(
            setNumber: 2,
            setType: .working,
            weightKg: 85.0,
            targetReps: 8,
            actualReps: 8,
            isCompleted: false,
            sessionExercise: activeEx
        )
        activeEx.sets = [activeSet1, activeSet2]
        activeSession.exercises = [activeEx]
        RestTimerEngine.start(session: activeSession, durationSeconds: 120, exercise: activeEx, now: activeTimerStart)
        srcContext.insert(activeSession)
        try srcContext.save()

        // Confirm the running rest timer survives a fresh ModelContext on the source container
        let srcVerifyCtx = ModelContext(srcContainer)
        let srcActive = try assertNotNil(WorkoutSessionService.activeSession(from: try srcVerifyCtx.fetch(FetchDescriptor<WorkoutSession>())))
        try assertEqual(srcActive.timerStatus, .running)
        try assertEqual(srcActive.timerDurationSeconds, 120)
        try assertEqual(srcActive.timerExerciseID, bench.id)
        try assertApprox(try assertNotNil(srcActive.timerEndsAt).timeIntervalSince(activeTimerStart), 120.0, tolerance: 0.5)

        // Export to JSON and confirm V1-shaped payload keys are present
        let jsonData = try BackupService.exportJSON(context: srcContext)
        let jsonText = try assertNotNil(String(data: jsonData, encoding: .utf8))
        try assertTrue(jsonText.contains("\"scheduledWeekdays\""))
        try assertTrue(jsonText.contains("\"targetDurationMinutes\""))
        try assertTrue(jsonText.contains("\"accumulatedRestSeconds\""))
        try assertTrue(jsonText.contains("\"weeklyWorkoutGoal\""))
        try assertTrue(jsonText.contains("\"defaultTargetDurationMinutes\""))

        // Restore into a completely fresh container and refetch via a separate ModelContext
        let dstContainer = try IronlineSchema.makeContainer(inMemory: true)
        let dstContext = ModelContext(dstContainer)
        let summary = try BackupService.restoreJSON(jsonData, mode: .replace, context: dstContext)
        try assertEqual(summary.exercisesRestored, 2)
        try assertEqual(summary.splitsRestored, 2)
        try assertEqual(summary.sessionsRestored, 3)
        try assertTrue(summary.preferencesUpdated)

        let freshDst = ModelContext(dstContainer)

        // 1. Preferences preserved
        let dstPrefs = WorkoutSessionService.fetchPreferences(context: freshDst)
        try assertEqual(dstPrefs.weightUnit, .lb)
        try assertEqual(dstPrefs.defaultRestSeconds, 105)
        try assertEqual(dstPrefs.themeMode, .system)
        try assertFalse(dstPrefs.hapticsEnabled)
        try assertTrue(dstPrefs.soundEnabled)
        try assertFalse(dstPrefs.notificationsEnabled)
        try assertTrue(dstPrefs.liveActivityEnabled)
        try assertFalse(dstPrefs.keepScreenAwakeDuringWorkout)
        try assertTrue(dstPrefs.hasSeededInitialData)
        try assertEqual(dstPrefs.weeklyWorkoutGoal, 5)
        try assertEqual(dstPrefs.defaultTargetDurationMinutes, 55)

        // 2. Exercises preserved
        let dstExercises = try freshDst.fetch(FetchDescriptor<Exercise>())
        try assertEqual(dstExercises.count, 2)
        let dstBench = try assertNotNil(dstExercises.first { $0.id == bench.id })
        try assertEqual(dstBench.secondaryMuscles, [.triceps, .shoulders])
        try assertEqual(dstBench.instructions, "Control descent, pause, press.")
        try assertEqual(dstBench.defaultRestSeconds, 120)
        try assertTrue(dstBench.isCustom)
        let dstCable = try assertNotNil(dstExercises.first { $0.id == cableFly.id })
        try assertTrue(dstCable.isArchived)

        // 3. Splits, days, weekday arrays, target durations, and routine exercises preserved
        let dstSplits = try freshDst.fetch(FetchDescriptor<WorkoutSplit>())
        try assertEqual(dstSplits.count, 2)
        let dstPPL = try assertNotNil(dstSplits.first { $0.id == pplSplit.id })
        try assertEqual(dstPPL.name, "V1 PPL")
        try assertTrue(dstPPL.isActive)
        try assertEqual(dstPPL.sortedDays.count, 2)

        let dstPush = dstPPL.sortedDays[0]
        try assertEqual(dstPush.id, pushDay.id)
        try assertEqual(dstPush.targetDurationMinutes, 60)
        try assertEqual(dstPush.scheduledWeekdays, [.monday, .thursday])
        try assertEqual(dstPush.notes, "Heavy compound start")
        let dstPushRE = try assertNotNil(dstPush.sortedExercises.first)
        try assertEqual(dstPushRE.targetSets, 4)
        try assertEqual(dstPushRE.targetRepsMin, 6)
        try assertEqual(dstPushRE.targetRepsMax, 8)
        try assertApprox(try assertNotNil(dstPushRE.targetWeightKg), 82.5)
        try assertEqual(dstPushRE.restSeconds, 120)
        try assertEqual(dstPushRE.notes, "Top set RPE 8")

        // 4. Completed sessions, canonical kg weights, PRs, accumulatedRestSeconds, and snapshots preserved
        let dstSessions = try freshDst.fetch(FetchDescriptor<WorkoutSession>())
        try assertEqual(dstSessions.count, 3)

        let dstC1 = try assertNotNil(dstSessions.first { $0.id == completed1.id })
        try assertEqual(dstC1.status, .completed)
        try assertEqual(dstC1.sourceSplitID, pplSplit.id)
        try assertEqual(dstC1.sourceSplitNameSnapshot, "V1 PPL")
        try assertEqual(dstC1.sourceDayID, pushDay.id)
        try assertEqual(dstC1.targetDurationMinutes, 60)
        try assertEqual(dstC1.accumulatedRestSeconds, 420)
        try assertEqual(dstC1.notes, "Strong lockout")
        let dstC1Ex = try assertNotNil(dstC1.sortedExercises.first)
        try assertEqual(dstC1Ex.substitutedFromName, "Dumbbell Press")
        let dstC1Set2 = dstC1Ex.sortedSets[1]
        try assertApprox(dstC1Set2.weightKg, canonicalBenchKg, tolerance: 1e-6)
        try assertApprox(try assertNotNil(dstC1Set2.previousWeightKg), 100.0)
        try assertEqual(dstC1Set2.previousReps, 5)
        try assertEqual(dstC1Set2.achievedPRTypes, [.heaviestWeight, .estimatedOneRM])
        try assertApprox(dstC1.totalVolumeKg, canonicalBenchKg * 5.0, tolerance: 1e-4)

        let dstC2 = try assertNotNil(dstSessions.first { $0.id == completed2.id })
        try assertEqual(dstC2.accumulatedRestSeconds, 300)
        try assertEqual(dstC2.targetDurationMinutes, 50)
        let dstC2Ex = try assertNotNil(dstC2.sortedExercises.first)
        try assertTrue(dstC2Ex.isSkipped)
        try assertEqual(dstC2Ex.sortedSets[0].achievedPRTypes, [.maxReps, .bestVolume])

        // 5. Active session structure, sets, and canonical weights preserved
        //    (Note: WorkoutSessionDTO does not currently serialize in-flight rest timer fields across JSON restore.)
        let dstActive = try assertNotNil(WorkoutSessionService.activeSession(from: dstSessions))
        try assertEqual(dstActive.id, activeSession.id)
        try assertEqual(dstActive.status, .active)
        try assertNil(dstActive.finishedAt)
        try assertEqual(dstActive.targetDurationMinutes, 60)
        try assertEqual(dstActive.accumulatedRestSeconds, 180)
        try assertEqual(dstActive.notes, "In progress")
        let dstActiveSets = try assertNotNil(dstActive.sortedExercises.first).sortedSets
        try assertEqual(dstActiveSets.count, 2)
        try assertTrue(dstActiveSets[0].isCompleted)
        try assertFalse(dstActiveSets[1].isCompleted)
        try assertApprox(dstActiveSets[0].weightKg, 85.0)
        try assertApprox(dstActiveSets[1].weightKg, 85.0)

        // 6. Rotation picks up cleanly after restore (last completed in PPL was Pull -> next is Push)
        try assertEqual(
            WorkoutSessionService.nextRotationWorkoutDay(from: dstSplits, history: dstSessions)?.id,
            pushDay.id
        )
    }
}
