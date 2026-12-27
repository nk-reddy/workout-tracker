import Foundation

public enum RestTimerEngine {
    public static func snapshot(for session: WorkoutSession, now: Date = Date()) -> RestTimerSnapshot {
        let total = max(0, session.timerDurationSeconds)

        switch session.timerStatus {
        case .idle:
            return RestTimerSnapshot(
                status: .idle,
                totalDurationSeconds: total,
                remainingSeconds: 0,
                elapsedSeconds: 0,
                progress: 0,
                endDate: nil,
                exerciseName: session.timerExerciseName,
                exerciseID: session.timerExerciseID
            )

        case .running:
            guard let endDate = session.timerEndsAt else {
                return RestTimerSnapshot(
                    status: .idle,
                    totalDurationSeconds: total,
                    remainingSeconds: 0,
                    elapsedSeconds: 0,
                    progress: 0,
                    endDate: nil,
                    exerciseName: session.timerExerciseName,
                    exerciseID: session.timerExerciseID
                )
            }

            let rawRemaining = endDate.timeIntervalSince(now)
            if rawRemaining <= 0 {
                return RestTimerSnapshot(
                    status: .finished,
                    totalDurationSeconds: total,
                    remainingSeconds: 0,
                    elapsedSeconds: total,
                    progress: 1.0,
                    endDate: endDate,
                    exerciseName: session.timerExerciseName,
                    exerciseID: session.timerExerciseID
                )
            }

            let remaining = Int(ceil(rawRemaining))
            let effectiveTotal = max(total, remaining)
            let elapsed = max(0, effectiveTotal - remaining)
            let progress: Double
            if effectiveTotal > 0 {
                progress = min(1.0, max(0.0, (Double(effectiveTotal) - rawRemaining) / Double(effectiveTotal)))
            } else {
                progress = 1.0
            }

            return RestTimerSnapshot(
                status: .running,
                totalDurationSeconds: effectiveTotal,
                remainingSeconds: remaining,
                elapsedSeconds: elapsed,
                progress: progress,
                endDate: endDate,
                exerciseName: session.timerExerciseName,
                exerciseID: session.timerExerciseID
            )

        case .paused:
            let remaining = max(0, session.timerPausedRemainingSeconds ?? 0)
            let effectiveTotal = max(total, remaining)
            let elapsed = max(0, effectiveTotal - remaining)
            let progress = effectiveTotal > 0 ? min(1.0, max(0.0, Double(elapsed) / Double(effectiveTotal))) : 0

            return RestTimerSnapshot(
                status: .paused,
                totalDurationSeconds: effectiveTotal,
                remainingSeconds: remaining,
                elapsedSeconds: elapsed,
                progress: progress,
                endDate: nil,
                exerciseName: session.timerExerciseName,
                exerciseID: session.timerExerciseID
            )

        case .finished:
            return RestTimerSnapshot(
                status: .finished,
                totalDurationSeconds: total,
                remainingSeconds: 0,
                elapsedSeconds: total,
                progress: 1.0,
                endDate: session.timerEndsAt,
                exerciseName: session.timerExerciseName,
                exerciseID: session.timerExerciseID
            )
        }
    }

    public static func start(
        session: WorkoutSession,
        durationSeconds: Int,
        exercise: SessionExercise? = nil,
        now: Date = Date()
    ) {
        bankRunningRestIfNeeded(session: session, now: now)

        let clampedDuration = max(0, durationSeconds)
        session.timerExerciseName = exercise?.exerciseNameSnapshot
        session.timerExerciseID = exercise?.exerciseID
        session.timerDurationSeconds = clampedDuration
        session.timerPausedRemainingSeconds = nil

        guard clampedDuration > 0 else {
            session.timerStatus = .idle
            session.timerStartedAt = nil
            session.timerEndsAt = nil
            return
        }

        session.timerStatus = .running
        session.timerStartedAt = now
        session.timerEndsAt = now.addingTimeInterval(TimeInterval(clampedDuration))
    }

    public static func pause(session: WorkoutSession, now: Date = Date()) {
        guard session.timerStatus == .running else { return }

        if reconcileFinishedIfNeeded(session: session, now: now) {
            return
        }

        guard let endDate = session.timerEndsAt else {
            session.timerStatus = .idle
            session.timerStartedAt = nil
            session.timerPausedRemainingSeconds = nil
            return
        }

        let rawRemaining = endDate.timeIntervalSince(now)
        let remaining = max(0, Int(ceil(rawRemaining)))
        bankRunningRestIfNeeded(session: session, now: now)

        session.timerStatus = .paused
        session.timerStartedAt = nil
        session.timerEndsAt = nil
        session.timerPausedRemainingSeconds = remaining
    }

    public static func resume(session: WorkoutSession, now: Date = Date()) {
        guard session.timerStatus == .paused else { return }

        let remaining = max(0, session.timerPausedRemainingSeconds ?? 0)
        guard remaining > 0 else {
            session.timerStatus = .finished
            session.timerStartedAt = nil
            session.timerEndsAt = now
            session.timerPausedRemainingSeconds = nil
            return
        }

        session.timerStatus = .running
        session.timerStartedAt = now
        session.timerEndsAt = now.addingTimeInterval(TimeInterval(remaining))
        session.timerPausedRemainingSeconds = nil
    }

    public static func adjust(session: WorkoutSession, bySeconds delta: Int, now: Date = Date()) {
        guard delta != 0 else { return }

        switch session.timerStatus {
        case .running:
            guard let endDate = session.timerEndsAt else {
                if delta > 0 {
                    start(session: session, durationSeconds: delta, now: now)
                }
                return
            }

            let rawRemaining = endDate.timeIntervalSince(now)
            if rawRemaining <= 0 {
                _ = reconcileFinishedIfNeeded(session: session, now: now)
                if delta > 0 {
                    let preservedName = session.timerExerciseName
                    let preservedID = session.timerExerciseID
                    start(session: session, durationSeconds: delta, now: now)
                    session.timerExerciseName = preservedName
                    session.timerExerciseID = preservedID
                }
                return
            }

            let updatedRemaining = rawRemaining + TimeInterval(delta)
            if updatedRemaining <= 0 {
                bankRunningRestIfNeeded(session: session, now: now)
                session.timerStatus = .finished
                session.timerStartedAt = nil
                session.timerEndsAt = now
                session.timerPausedRemainingSeconds = nil
                return
            }

            let newRemainingCeil = Int(ceil(updatedRemaining))
            let proposedTotal = max(0, session.timerDurationSeconds + delta)
            session.timerDurationSeconds = max(newRemainingCeil, proposedTotal)
            session.timerEndsAt = now.addingTimeInterval(updatedRemaining)

        case .paused:
            let current = max(0, session.timerPausedRemainingSeconds ?? 0)
            let updated = max(0, current + delta)
            if updated == 0 {
                session.timerStatus = .finished
                session.timerStartedAt = nil
                session.timerEndsAt = now
                session.timerPausedRemainingSeconds = nil
                return
            }

            let proposedTotal = max(0, session.timerDurationSeconds + delta)
            session.timerPausedRemainingSeconds = updated
            session.timerDurationSeconds = max(updated, proposedTotal)

        case .finished, .idle:
            if delta > 0 {
                let preservedName = session.timerExerciseName
                let preservedID = session.timerExerciseID
                start(session: session, durationSeconds: delta, now: now)
                session.timerExerciseName = preservedName
                session.timerExerciseID = preservedID
            }
        }
    }

    public static func restart(session: WorkoutSession, now: Date = Date()) {
        bankRunningRestIfNeeded(session: session, now: now)

        let duration = session.timerDurationSeconds > 0 ? session.timerDurationSeconds : 90
        session.timerDurationSeconds = duration
        session.timerStatus = .running
        session.timerStartedAt = now
        session.timerEndsAt = now.addingTimeInterval(TimeInterval(duration))
        session.timerPausedRemainingSeconds = nil
    }

    public static func skip(session: WorkoutSession, now: Date = Date()) {
        bankRunningRestIfNeeded(session: session, now: now)

        session.timerStatus = .idle
        session.timerStartedAt = nil
        session.timerEndsAt = nil
        session.timerPausedRemainingSeconds = nil
    }

    @discardableResult
    public static func reconcileFinishedIfNeeded(session: WorkoutSession, now: Date = Date()) -> Bool {
        guard session.timerStatus == .running, let endDate = session.timerEndsAt else {
            return false
        }
        guard now >= endDate else {
            return false
        }

        bankRunningRestIfNeeded(session: session, now: now)
        session.timerStatus = .finished
        session.timerStartedAt = nil
        session.timerPausedRemainingSeconds = nil
        session.timerEndsAt = endDate
        return true
    }

    public static func currentRunningRestSeconds(for session: WorkoutSession, now: Date = Date()) -> Int {
        guard session.timerStatus == .running, let startedAt = session.timerStartedAt else {
            return 0
        }
        let upperBound: Date
        if let endDate = session.timerEndsAt {
            upperBound = min(now, endDate)
        } else {
            upperBound = now
        }
        return max(0, Int(upperBound.timeIntervalSince(startedAt)))
    }

    private static func bankRunningRestIfNeeded(session: WorkoutSession, now: Date) {
        let elapsed = currentRunningRestSeconds(for: session, now: now)
        if elapsed > 0 {
            session.accumulatedRestSeconds = max(0, session.accumulatedRestSeconds) + elapsed
        }
        session.timerStartedAt = nil
    }
}
