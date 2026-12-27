import Foundation

public enum PacingEngine {
    public static let estimatedWorkSecondsPerSet: Int = 40

    public static func snapshot(
        for session: WorkoutSession,
        defaultRestSeconds: Int = 90,
        now: Date = Date()
    ) -> WorkoutPacingSnapshot {
        let elapsedSeconds = session.durationSeconds(at: now)
        let activeRest = RestTimerEngine.currentRunningRestSeconds(for: session, now: now)
        let totalRestSeconds = min(elapsedSeconds, max(0, session.accumulatedRestSeconds) + activeRest)
        let activeTimeSeconds = max(0, elapsedSeconds - totalRestSeconds)

        let activeExercises = session.exercises.filter { !$0.isSkipped }
        let totalExercises = activeExercises.count
        let completedExercises = activeExercises.filter { exercise in
            !exercise.sets.isEmpty && exercise.sets.allSatisfy(\.isCompleted)
        }.count
        let remainingExercises = max(0, totalExercises - completedExercises)

        let totalSets = activeExercises.reduce(0) { $0 + $1.sets.count }
        let completedSets = activeExercises.reduce(0) { $0 + $1.completedSetCount }
        let remainingSets = max(0, totalSets - completedSets)

        let safeDefaultRest = max(0, defaultRestSeconds)
        let averageSetCycleSeconds = computeAverageSetCycleSeconds(
            for: session,
            activeExercises: activeExercises,
            defaultRestSeconds: safeDefaultRest
        )

        let timerSnap = RestTimerEngine.snapshot(for: session, now: now)
        let estimatedRemainingSeconds: Int
        if remainingSets == 0 {
            estimatedRemainingSeconds = 0
        } else if timerSnap.isActive {
            let currentRest = max(0, timerSnap.remainingSeconds)
            let subsequentCycles = max(0, remainingSets - 1) * averageSetCycleSeconds
            estimatedRemainingSeconds = currentRest + estimatedWorkSecondsPerSet + subsequentCycles
        } else {
            let precedingCycles = max(0, remainingSets - 1) * averageSetCycleSeconds
            estimatedRemainingSeconds = precedingCycles + estimatedWorkSecondsPerSet
        }

        let targetDurationSeconds = session.targetDurationMinutes.map { max(0, $0 * 60) }
        let deltaFromTargetSeconds = targetDurationSeconds.map { target in
            target - (elapsedSeconds + estimatedRemainingSeconds)
        }

        let progressFraction: Double
        if totalSets > 0 {
            progressFraction = min(1.0, max(0.0, Double(completedSets) / Double(totalSets)))
        } else {
            progressFraction = 0
        }

        return WorkoutPacingSnapshot(
            elapsedSeconds: elapsedSeconds,
            totalRestSeconds: totalRestSeconds,
            activeTimeSeconds: activeTimeSeconds,
            completedSets: completedSets,
            totalSets: totalSets,
            remainingSets: remainingSets,
            completedExercises: completedExercises,
            totalExercises: totalExercises,
            remainingExercises: remainingExercises,
            estimatedRemainingSeconds: estimatedRemainingSeconds,
            targetDurationSeconds: targetDurationSeconds,
            deltaFromTargetSeconds: deltaFromTargetSeconds,
            progressFraction: progressFraction,
            averageSetCycleSeconds: averageSetCycleSeconds
        )
    }

    private static func computeAverageSetCycleSeconds(
        for session: WorkoutSession,
        activeExercises: [SessionExercise],
        defaultRestSeconds: Int
    ) -> Int {
        let completedTimestamps = session.exercises
            .flatMap(\.sets)
            .filter(\.isCompleted)
            .compactMap(\.completedAt)
            .sorted()

        if completedTimestamps.count >= 2 {
            var intervals: [TimeInterval] = []
            for idx in 1..<completedTimestamps.count {
                let delta = completedTimestamps[idx].timeIntervalSince(completedTimestamps[idx - 1])
                if delta >= 5 && delta <= 900 {
                    intervals.append(delta)
                }
            }
            if !intervals.isEmpty {
                let average = intervals.reduce(0, +) / Double(intervals.count)
                return max(15, Int(average.rounded()))
            }
        }

        let remainingRestDurations: [Int] = activeExercises.flatMap { exercise -> [Int] in
            let rest = exercise.restSeconds > 0 ? exercise.restSeconds : defaultRestSeconds
            let remainingInExercise = exercise.sets.filter { !$0.isCompleted }.count
            return Array(repeating: rest, count: remainingInExercise)
        }

        let averageRest: Double
        if !remainingRestDurations.isEmpty {
            averageRest = Double(remainingRestDurations.reduce(0, +)) / Double(remainingRestDurations.count)
        } else {
            averageRest = Double(defaultRestSeconds)
        }

        return max(15, Int((averageRest + Double(estimatedWorkSecondsPerSet)).rounded()))
    }
}
