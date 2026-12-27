import Foundation

func registerPacingEngineTests(_ runner: TestRunner) {
    let suite = "PacingEngine"
    let baseTime = Date(timeIntervalSince1970: 1_700_000_000)

    func makeSessionWithExercises(targetMinutes: Int? = nil) -> WorkoutSession {
        let session = WorkoutSession(
            name: "Upper A",
            startedAt: baseTime,
            targetDurationMinutes: targetMinutes
        )
        let ex1 = SessionExercise(
            exerciseID: UUID(),
            exerciseNameSnapshot: "Bench Press",
            muscleGroup: .chest,
            equipment: .barbell,
            sortOrder: 0,
            restSeconds: 90,
            session: session
        )
        let s1 = LoggedSet(setNumber: 1, weightKg: 80, targetReps: 8, actualReps: 8, isCompleted: true, completedAt: baseTime.addingTimeInterval(60), sessionExercise: ex1)
        let s2 = LoggedSet(setNumber: 2, weightKg: 80, targetReps: 8, actualReps: 8, isCompleted: true, completedAt: baseTime.addingTimeInterval(190), sessionExercise: ex1)
        let s3 = LoggedSet(setNumber: 3, weightKg: 80, targetReps: 8, actualReps: 8, isCompleted: false, sessionExercise: ex1)
        ex1.sets = [s1, s2, s3]

        let ex2 = SessionExercise(
            exerciseID: UUID(),
            exerciseNameSnapshot: "Barbell Row",
            muscleGroup: .back,
            equipment: .barbell,
            sortOrder: 1,
            restSeconds: 90,
            session: session
        )
        let s4 = LoggedSet(setNumber: 1, weightKg: 70, targetReps: 10, actualReps: 10, isCompleted: false, sessionExercise: ex2)
        let s5 = LoggedSet(setNumber: 2, weightKg: 70, targetReps: 10, actualReps: 10, isCompleted: false, sessionExercise: ex2)
        ex2.sets = [s4, s5]

        session.exercises = [ex1, ex2]
        session.accumulatedRestSeconds = 90
        return session
    }

    runner.register(suite: suite, "elapsed, rest, and active time breakdown") {
        let session = makeSessionWithExercises()
        // Active rest timer started 30s ago
        RestTimerEngine.start(session: session, durationSeconds: 90, exercise: session.exercises[0], now: baseTime.addingTimeInterval(270))
        let now = baseTime.addingTimeInterval(300)

        let snap = PacingEngine.snapshot(for: session, defaultRestSeconds: 90, now: now)
        try assertEqual(snap.elapsedSeconds, 300)
        // accumulated 90 + active elapsed 30 = 120
        try assertEqual(snap.totalRestSeconds, 120)
        try assertEqual(snap.activeTimeSeconds, 180)
    }

    runner.register(suite: suite, "remaining sets and exercises counts") {
        let session = makeSessionWithExercises()
        let snap = PacingEngine.snapshot(for: session, defaultRestSeconds: 90, now: baseTime.addingTimeInterval(300))

        try assertEqual(snap.completedSets, 2)
        try assertEqual(snap.totalSets, 5)
        try assertEqual(snap.remainingSets, 3)
        try assertEqual(snap.completedExercises, 0)
        try assertEqual(snap.totalExercises, 2)
        try assertEqual(snap.remainingExercises, 2)
        try assertApprox(snap.progressFraction, 0.4, tolerance: 1e-6)
    }

    runner.register(suite: suite, "ETA uses default rest + work estimate when fewer than 2 completed sets") {
        let session = WorkoutSession(name: "Fresh", startedAt: baseTime)
        let ex = SessionExercise(
            exerciseID: UUID(),
            exerciseNameSnapshot: "Squat",
            muscleGroup: .quads,
            equipment: .barbell,
            sortOrder: 0,
            restSeconds: 120,
            session: session
        )
        ex.sets = [
            LoggedSet(setNumber: 1, weightKg: 100, targetReps: 5, actualReps: 5, isCompleted: false, sessionExercise: ex),
            LoggedSet(setNumber: 2, weightKg: 100, targetReps: 5, actualReps: 5, isCompleted: false, sessionExercise: ex),
            LoggedSet(setNumber: 3, weightKg: 100, targetReps: 5, actualReps: 5, isCompleted: false, sessionExercise: ex)
        ]
        session.exercises = [ex]

        let snap = PacingEngine.snapshot(for: session, defaultRestSeconds: 90, now: baseTime)
        // 3 remaining sets with ~40s work + rest ~120s (or default rest ~90s): ETA should be clearly positive and reasonable
        try assertEqual(snap.remainingSets, 3)
        try assertTrue(snap.estimatedRemainingSeconds >= 120, "expected ETA >= 120s, got \(snap.estimatedRemainingSeconds)")
        try assertTrue(snap.estimatedRemainingSeconds <= 900, "expected ETA <= 900s, got \(snap.estimatedRemainingSeconds)")
        try assertTrue(snap.averageSetCycleSeconds > 0)
    }

    runner.register(suite: suite, "ETA incorporates recorded set cycle durations when >= 2 completed sets") {
        let session = makeSessionWithExercises()
        // Completed sets at t=60 and t=190 -> 130s cycle between them
        let snap = PacingEngine.snapshot(for: session, defaultRestSeconds: 90, now: baseTime.addingTimeInterval(200))
        try assertTrue(snap.averageSetCycleSeconds > 0)
        try assertTrue(snap.estimatedRemainingSeconds > 0)
        // Progress fraction should be 2/5 = 0.4
        try assertApprox(snap.progressFraction, 0.4, tolerance: 1e-6)
    }

    runner.register(suite: suite, "target duration delta: ahead, past, and nil") {
        // Unset target -> nil
        let unset = makeSessionWithExercises(targetMinutes: nil)
        let snapUnset = PacingEngine.snapshot(for: unset, defaultRestSeconds: 90, now: baseTime.addingTimeInterval(300))
        try assertNil(snapUnset.targetDurationSeconds)
        try assertNil(snapUnset.deltaFromTargetSeconds)

        // Generous target (60 min = 3600s) -> positive (ahead)
        let ahead = makeSessionWithExercises(targetMinutes: 60)
        let snapAhead = PacingEngine.snapshot(for: ahead, defaultRestSeconds: 90, now: baseTime.addingTimeInterval(300))
        try assertEqual(snapAhead.targetDurationSeconds, 3600)
        let aheadDelta = try assertNotNil(snapAhead.deltaFromTargetSeconds)
        try assertTrue(aheadDelta > 0, "expected positive delta when ahead of 60m target, got \(aheadDelta)")

        // Tight target (5 min = 300s) with 600s already elapsed -> negative (past target)
        let past = makeSessionWithExercises(targetMinutes: 5)
        let snapPast = PacingEngine.snapshot(for: past, defaultRestSeconds: 90, now: baseTime.addingTimeInterval(600))
        try assertEqual(snapPast.targetDurationSeconds, 300)
        let pastDelta = try assertNotNil(snapPast.deltaFromTargetSeconds)
        try assertTrue(pastDelta < 0, "expected negative delta when past 5m target, got \(pastDelta)")
    }

    runner.register(suite: suite, "skipped exercises excluded from remaining counts and ETA") {
        let session = makeSessionWithExercises()
        // Mark ex2 (2 incomplete sets) as skipped
        session.exercises[1].isSkipped = true
        let snap = PacingEngine.snapshot(for: session, defaultRestSeconds: 90, now: baseTime.addingTimeInterval(200))

        // Only ex1's 3 sets count (2 done, 1 remaining), and ex2 is skipped so not remaining
        try assertEqual(snap.remainingSets, 1)
        try assertEqual(snap.totalSets, 3)
        try assertEqual(snap.remainingExercises, 1)
        try assertApprox(snap.progressFraction, 2.0 / 3.0, tolerance: 1e-6)
    }

    runner.register(suite: suite, "completed workout has 0 remaining and progress 1.0") {
        let session = WorkoutSession(name: "Done", startedAt: baseTime)
        let ex = SessionExercise(
            exerciseID: UUID(),
            exerciseNameSnapshot: "Curl",
            muscleGroup: .biceps,
            equipment: .dumbbell,
            sortOrder: 0,
            restSeconds: 60,
            session: session
        )
        ex.sets = [
            LoggedSet(setNumber: 1, weightKg: 15, targetReps: 12, actualReps: 12, isCompleted: true, completedAt: baseTime.addingTimeInterval(40), sessionExercise: ex)
        ]
        session.exercises = [ex]

        let snap = PacingEngine.snapshot(for: session, defaultRestSeconds: 90, now: baseTime.addingTimeInterval(100))
        try assertEqual(snap.remainingSets, 0)
        try assertEqual(snap.remainingExercises, 0)
        try assertEqual(snap.completedExercises, 1)
        try assertApprox(snap.progressFraction, 1.0, tolerance: 1e-6)
        try assertEqual(snap.estimatedRemainingSeconds, 0)
    }
}
