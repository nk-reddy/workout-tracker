import Foundation

func registerRestTimerEngineTests(_ runner: TestRunner) {
    let suite = "RestTimerEngine"
    let baseTime = Date(timeIntervalSince1970: 1_700_000_000)

    func makeSession() -> WorkoutSession {
        WorkoutSession(name: "Push Day", startedAt: baseTime)
    }

    func makeExercise() -> SessionExercise {
        SessionExercise(
            exerciseID: UUID(),
            exerciseNameSnapshot: "Barbell Bench Press",
            muscleGroup: .chest,
            equipment: .barbell,
            restSeconds: 90
        )
    }

    runner.register(suite: suite, "initial idle snapshot") {
        let session = makeSession()
        let snap = RestTimerEngine.snapshot(for: session, now: baseTime)
        try assertEqual(snap.status, .idle)
        try assertEqual(snap.remainingSeconds, 0)
        try assertFalse(snap.isActive)
    }

    runner.register(suite: suite, "start sets running state and timestamps") {
        let session = makeSession()
        let ex = makeExercise()
        RestTimerEngine.start(session: session, durationSeconds: 90, exercise: ex, now: baseTime)

        try assertEqual(session.timerStatus, .running)
        try assertEqual(session.timerDurationSeconds, 90)
        try assertEqual(session.timerStartedAt, baseTime)
        try assertEqual(session.timerEndsAt, baseTime.addingTimeInterval(90))
        try assertEqual(session.timerExerciseName, "Barbell Bench Press")
        try assertEqual(session.timerExerciseID, ex.exerciseID)

        let snap = RestTimerEngine.snapshot(for: session, now: baseTime)
        try assertEqual(snap.status, .running)
        try assertEqual(snap.remainingSeconds, 90)
        try assertEqual(snap.elapsedSeconds, 0)
        try assertTrue(snap.isActive)
        try assertApprox(snap.progress, 0.0, tolerance: 1e-6)
    }

    runner.register(suite: suite, "background elapsed accuracy when advancing now") {
        let session = makeSession()
        let ex = makeExercise()
        RestTimerEngine.start(session: session, durationSeconds: 120, exercise: ex, now: baseTime)

        let after35 = baseTime.addingTimeInterval(35)
        let snap35 = RestTimerEngine.snapshot(for: session, now: after35)
        try assertEqual(snap35.status, .running)
        try assertEqual(snap35.remainingSeconds, 85)
        try assertEqual(snap35.elapsedSeconds, 35)
        try assertApprox(snap35.progress, 35.0 / 120.0, tolerance: 0.02)

        let after125 = baseTime.addingTimeInterval(125)
        let snap125 = RestTimerEngine.snapshot(for: session, now: after125)
        try assertEqual(snap125.remainingSeconds, 0)
        try assertEqual(snap125.status, .finished)
        try assertApprox(snap125.progress, 1.0, tolerance: 1e-6)
    }

    runner.register(suite: suite, "pause and resume preserve remaining seconds") {
        let session = makeSession()
        let ex = makeExercise()
        RestTimerEngine.start(session: session, durationSeconds: 90, exercise: ex, now: baseTime)

        let pauseTime = baseTime.addingTimeInterval(30)
        RestTimerEngine.pause(session: session, now: pauseTime)
        try assertEqual(session.timerStatus, .paused)
        try assertEqual(session.timerPausedRemainingSeconds, 60)

        // Advance time far into the future while paused — remaining must stay 60!
        let later = pauseTime.addingTimeInterval(300)
        let pausedSnap = RestTimerEngine.snapshot(for: session, now: later)
        try assertEqual(pausedSnap.status, .paused)
        try assertEqual(pausedSnap.remainingSeconds, 60)
        try assertTrue(pausedSnap.isActive)

        RestTimerEngine.resume(session: session, now: later)
        try assertEqual(session.timerStatus, .running)
        try assertEqual(session.timerEndsAt, later.addingTimeInterval(60))

        let resumedSnap = RestTimerEngine.snapshot(for: session, now: later.addingTimeInterval(20))
        try assertEqual(resumedSnap.status, .running)
        try assertEqual(resumedSnap.remainingSeconds, 40)
    }

    runner.register(suite: suite, "adjust +15, +30, -15, -30 and clamp at 0") {
        let session = makeSession()
        let ex = makeExercise()
        RestTimerEngine.start(session: session, durationSeconds: 60, exercise: ex, now: baseTime)

        RestTimerEngine.adjust(session: session, bySeconds: 15, now: baseTime)
        try assertEqual(RestTimerEngine.snapshot(for: session, now: baseTime).remainingSeconds, 75)

        RestTimerEngine.adjust(session: session, bySeconds: 30, now: baseTime)
        try assertEqual(RestTimerEngine.snapshot(for: session, now: baseTime).remainingSeconds, 105)

        RestTimerEngine.adjust(session: session, bySeconds: -15, now: baseTime)
        try assertEqual(RestTimerEngine.snapshot(for: session, now: baseTime).remainingSeconds, 90)

        RestTimerEngine.adjust(session: session, bySeconds: -30, now: baseTime)
        try assertEqual(RestTimerEngine.snapshot(for: session, now: baseTime).remainingSeconds, 60)

        // Subtract more than remaining -> clamps at 0 (no negative countdown)
        RestTimerEngine.adjust(session: session, bySeconds: -120, now: baseTime)
        let clamped = RestTimerEngine.snapshot(for: session, now: baseTime)
        try assertEqual(clamped.remainingSeconds, 0)
    }

    runner.register(suite: suite, "adjust while paused updates paused remaining and clamps at 0") {
        let session = makeSession()
        let ex = makeExercise()
        RestTimerEngine.start(session: session, durationSeconds: 60, exercise: ex, now: baseTime)
        RestTimerEngine.pause(session: session, now: baseTime.addingTimeInterval(40)) // 20s left

        RestTimerEngine.adjust(session: session, bySeconds: 15, now: baseTime.addingTimeInterval(45))
        try assertEqual(session.timerPausedRemainingSeconds, 35)
        try assertEqual(session.timerStatus, .paused)

        RestTimerEngine.adjust(session: session, bySeconds: -100, now: baseTime.addingTimeInterval(45))
        try assertEqual(session.timerStatus, .finished)
        try assertEqual(RestTimerEngine.snapshot(for: session, now: baseTime.addingTimeInterval(45)).remainingSeconds, 0)
    }

    runner.register(suite: suite, "restart resets to full duration from now") {
        let session = makeSession()
        let ex = makeExercise()
        RestTimerEngine.start(session: session, durationSeconds: 90, exercise: ex, now: baseTime)

        let restartAt = baseTime.addingTimeInterval(50)
        RestTimerEngine.restart(session: session, now: restartAt)

        try assertEqual(session.timerStatus, .running)
        try assertEqual(session.timerEndsAt, restartAt.addingTimeInterval(90))
        let snap = RestTimerEngine.snapshot(for: session, now: restartAt)
        try assertEqual(snap.remainingSeconds, 90)
        try assertEqual(snap.elapsedSeconds, 0)
    }

    runner.register(suite: suite, "skip stops timer and accumulates elapsed rest") {
        let session = makeSession()
        let ex = makeExercise()
        RestTimerEngine.start(session: session, durationSeconds: 90, exercise: ex, now: baseTime)

        let skipAt = baseTime.addingTimeInterval(25)
        RestTimerEngine.skip(session: session, now: skipAt)

        try assertEqual(session.timerStatus, .idle)
        try assertNil(session.timerEndsAt)
        try assertEqual(session.accumulatedRestSeconds, 25)
        let snap = RestTimerEngine.snapshot(for: session, now: skipAt)
        try assertEqual(snap.status, .idle)
        try assertFalse(snap.isActive)
    }

    runner.register(suite: suite, "reconcileFinishedIfNeeded transitions once and accumulates rest") {
        let session = makeSession()
        let ex = makeExercise()
        RestTimerEngine.start(session: session, durationSeconds: 60, exercise: ex, now: baseTime)

        // Not finished yet
        let didFinishEarly = RestTimerEngine.reconcileFinishedIfNeeded(session: session, now: baseTime.addingTimeInterval(30))
        try assertFalse(didFinishEarly)
        try assertEqual(session.timerStatus, .running)
        try assertEqual(session.accumulatedRestSeconds, 0)

        // Finished after backgrounding for 90s
        let didFinish = RestTimerEngine.reconcileFinishedIfNeeded(session: session, now: baseTime.addingTimeInterval(90))
        try assertTrue(didFinish)
        try assertEqual(session.timerStatus, .finished)
        try assertEqual(session.accumulatedRestSeconds, 60)

        // Calling reconcile again must NOT double-transition or double-accumulate
        let didFinishAgain = RestTimerEngine.reconcileFinishedIfNeeded(session: session, now: baseTime.addingTimeInterval(150))
        try assertFalse(didFinishAgain)
        try assertEqual(session.accumulatedRestSeconds, 60)
    }

    runner.register(suite: suite, "starting a new timer accumulates elapsed from previous running timer") {
        let session = makeSession()
        let ex = makeExercise()
        RestTimerEngine.start(session: session, durationSeconds: 90, exercise: ex, now: baseTime)
        // Start another timer 40s later
        RestTimerEngine.start(session: session, durationSeconds: 60, exercise: ex, now: baseTime.addingTimeInterval(40))
        try assertEqual(session.accumulatedRestSeconds, 40)
        try assertEqual(session.timerDurationSeconds, 60)
        try assertEqual(session.timerEndsAt, baseTime.addingTimeInterval(100))
    }
}
