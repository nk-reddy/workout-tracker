import Foundation
import SwiftData
#if canImport(os)
import os
#endif

public enum WorkoutSessionService {
    #if canImport(os)
    private static let logger = Logger(subsystem: "com.ironline.app", category: "WorkoutSessionService")
    #endif
    public static func activeSession(from sessions: [WorkoutSession]) -> WorkoutSession? {
        sessions
            .filter { $0.status == .active }
            .sorted { $0.startedAt > $1.startedAt }
            .first
    }

    public static func fetchPreferences(context: ModelContext) -> AppPreferences {
        let descriptor = FetchDescriptor<AppPreferences>()
        if let existing = try? context.fetch(descriptor), let prefs = existing.first(where: { $0.id == "default" }) ?? existing.first {
            return prefs
        }
        let created = AppPreferences()
        context.insert(created)
        saveContext(context)
        return created
    }

    @discardableResult
    public static func startWorkout(
        from day: WorkoutDay,
        context: ModelContext,
        history: [WorkoutSession],
        preferences: AppPreferences
    ) -> WorkoutSession {
        let session = WorkoutSession(
            name: day.name,
            sourceSplitID: day.split?.id,
            sourceSplitNameSnapshot: day.split?.name,
            sourceDayID: day.id,
            sourceDayNameSnapshot: day.name,
            startedAt: Date(),
            targetDurationMinutes: day.targetDurationMinutes ?? preferences.defaultTargetDurationMinutes,
            status: .active
        )
        context.insert(session)

        for routineExercise in day.sortedExercises {
            let sessionExercise = SessionExercise(
                exerciseID: routineExercise.exerciseID,
                exerciseNameSnapshot: routineExercise.exerciseNameSnapshot,
                muscleGroup: routineExercise.muscleGroup,
                equipment: routineExercise.equipment,
                sortOrder: routineExercise.sortOrder,
                restSeconds: routineExercise.restSeconds > 0 ? routineExercise.restSeconds : preferences.defaultRestSeconds,
                notes: routineExercise.notes,
                session: session
            )
            context.insert(sessionExercise)

            let previous = AnalyticsEngine.previousPerformance(
                for: routineExercise.exerciseID,
                sessions: history
            )

            let setCount = max(1, routineExercise.targetSets)
            for setNumber in 1...setCount {
                let prev = previous[setNumber]
                let prefillWeight = routineExercise.targetWeightKg ?? prev?.weightKg ?? 0
                let prefillReps = prev?.reps ?? routineExercise.targetRepsMax

                let loggedSet = LoggedSet(
                    setNumber: setNumber,
                    setType: .working,
                    weightKg: max(0, prefillWeight),
                    targetReps: routineExercise.targetRepsMax,
                    actualReps: max(0, prefillReps),
                    isCompleted: false,
                    previousWeightKg: prev?.weightKg,
                    previousReps: prev?.reps,
                    sessionExercise: sessionExercise
                )
                context.insert(loggedSet)
                sessionExercise.sets.append(loggedSet)
            }

            session.exercises.append(sessionExercise)
        }

        saveContext(context)
        return session
    }

    @discardableResult
    public static func startEmptyWorkout(
        name: String = "Quick Workout",
        context: ModelContext,
        preferences: AppPreferences
    ) -> WorkoutSession {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let session = WorkoutSession(
            name: trimmed.isEmpty ? "Quick Workout" : trimmed,
            startedAt: Date(),
            targetDurationMinutes: preferences.defaultTargetDurationMinutes,
            status: .active
        )
        context.insert(session)
        saveContext(context)
        return session
    }

    @discardableResult
    public static func addExercise(
        _ exercise: Exercise,
        to session: WorkoutSession,
        history: [WorkoutSession],
        preferences: AppPreferences,
        context: ModelContext
    ) -> SessionExercise {
        let nextOrder = (session.exercises.map(\.sortOrder).max() ?? -1) + 1
        let rest = exercise.defaultRestSeconds > 0 ? exercise.defaultRestSeconds : preferences.defaultRestSeconds

        let sessionExercise = SessionExercise(
            exerciseID: exercise.id,
            exerciseNameSnapshot: exercise.name,
            muscleGroup: exercise.muscleGroup,
            equipment: exercise.equipment,
            sortOrder: nextOrder,
            restSeconds: rest,
            session: session
        )
        context.insert(sessionExercise)

        let previous = AnalyticsEngine.previousPerformance(
            for: exercise.id,
            excludingSessionID: session.id,
            sessions: history
        )

        for setNumber in 1...3 {
            let prev = previous[setNumber]
            let loggedSet = LoggedSet(
                setNumber: setNumber,
                setType: .working,
                weightKg: max(0, prev?.weightKg ?? 0),
                targetReps: prev?.reps ?? 6,
                actualReps: prev?.reps ?? 6,
                isCompleted: false,
                previousWeightKg: prev?.weightKg,
                previousReps: prev?.reps,
                sessionExercise: sessionExercise
            )
            context.insert(loggedSet)
            sessionExercise.sets.append(loggedSet)
        }

        session.exercises.append(sessionExercise)
        saveContext(context)
        return sessionExercise
    }

    public static func substituteExercise(
        _ oldExercise: SessionExercise,
        with newExercise: Exercise,
        history: [WorkoutSession],
        preferences: AppPreferences,
        context: ModelContext
    ) {
        let previous = AnalyticsEngine.previousPerformance(
            for: newExercise.id,
            excludingSessionID: oldExercise.session?.id,
            sessions: history
        )
        let newRestSeconds = newExercise.defaultRestSeconds > 0
            ? newExercise.defaultRestSeconds
            : preferences.defaultRestSeconds

        if oldExercise.sets.contains(where: \.isCompleted) {
            guard let session = oldExercise.session else {
                saveContext(context)
                return
            }

            let uncompletedSets = oldExercise.sortedSets.filter { !$0.isCompleted }
            guard !uncompletedSets.isEmpty else {
                saveContext(context)
                return
            }
            oldExercise.sets.removeAll { !$0.isCompleted }

            let replacement = SessionExercise(
                exerciseID: newExercise.id,
                exerciseNameSnapshot: newExercise.name,
                muscleGroup: newExercise.muscleGroup,
                equipment: newExercise.equipment,
                sortOrder: oldExercise.sortOrder + 1,
                restSeconds: newRestSeconds,
                notes: oldExercise.notes,
                substitutedFromName: oldExercise.exerciseNameSnapshot,
                session: session
            )
            context.insert(replacement)

            var workingOrdinal = 0
            for (index, set) in uncompletedSets.enumerated() {
                set.sessionExercise = replacement
                set.setNumber = index + 1
                set.achievedPRTypes = []
                if set.setType == .warmup {
                    set.previousWeightKg = nil
                    set.previousReps = nil
                } else {
                    workingOrdinal += 1
                    let prev = previous[workingOrdinal]
                    set.previousWeightKg = prev?.weightKg
                    set.previousReps = prev?.reps
                    set.weightKg = max(0, prev?.weightKg ?? 0)
                    if let prevReps = prev?.reps {
                        set.actualReps = max(0, prevReps)
                    }
                }
                replacement.sets.append(set)
            }

            var ordered = session.sortedExercises
            let insertionIndex = (ordered.firstIndex(where: { $0.id == oldExercise.id }) ?? (ordered.count - 1)) + 1
            ordered.insert(replacement, at: insertionIndex)
            session.exercises.append(replacement)
            for (idx, item) in ordered.enumerated() {
                item.sortOrder = idx
            }
        } else {
            oldExercise.substitutedFromName = oldExercise.exerciseNameSnapshot
            oldExercise.exerciseID = newExercise.id
            oldExercise.exerciseNameSnapshot = newExercise.name
            oldExercise.muscleGroup = newExercise.muscleGroup
            oldExercise.equipment = newExercise.equipment
            oldExercise.restSeconds = newRestSeconds

            var workingOrdinal = 0
            for set in oldExercise.sortedSets where !set.isCompleted {
                set.achievedPRTypes = []
                if set.setType == .warmup {
                    set.previousWeightKg = nil
                    set.previousReps = nil
                } else {
                    workingOrdinal += 1
                    let prev = previous[workingOrdinal]
                    set.previousWeightKg = prev?.weightKg
                    set.previousReps = prev?.reps
                    set.weightKg = max(0, prev?.weightKg ?? 0)
                    if let prevReps = prev?.reps {
                        set.actualReps = max(0, prevReps)
                    }
                }
            }
        }

        saveContext(context)
    }

    public static func removeExercise(
        _ exercise: SessionExercise,
        from session: WorkoutSession,
        context: ModelContext
    ) {
        session.exercises.removeAll { $0.id == exercise.id }
        context.delete(exercise)
        for (index, remaining) in session.sortedExercises.enumerated() {
            remaining.sortOrder = index
        }
        saveContext(context)
    }

    public static func moveExercises(
        in session: WorkoutSession,
        fromOffsets: IndexSet,
        toOffset: Int,
        context: ModelContext
    ) {
        var ordered = session.sortedExercises
        let moving = fromOffsets.sorted().compactMap { idx -> SessionExercise? in
            guard ordered.indices.contains(idx) else { return nil }
            return ordered[idx]
        }
        for idx in fromOffsets.sorted(by: >) where ordered.indices.contains(idx) {
            ordered.remove(at: idx)
        }
        let adjustedOffset = toOffset - fromOffsets.filter { $0 < toOffset }.count
        let clampedDestination = max(0, min(ordered.count, adjustedOffset))
        ordered.insert(contentsOf: moving, at: clampedDestination)

        for (index, item) in ordered.enumerated() {
            item.sortOrder = index
        }
        saveContext(context)
    }

    @discardableResult
    public static func addSet(to exercise: SessionExercise, context: ModelContext) -> LoggedSet {
        let sorted = exercise.sortedSets
        let last = sorted.last
        let nextNumber = (exercise.sets.map(\.setNumber).max() ?? 0) + 1
        let defaultType: SetType = (last?.setType == .warmup || last == nil) ? .working : (last?.setType ?? .working)

        let newSet = LoggedSet(
            setNumber: nextNumber,
            setType: defaultType,
            weightKg: max(0, last?.weightKg ?? 0),
            targetReps: max(0, last?.targetReps ?? 6),
            actualReps: max(0, last?.actualReps ?? 6),
            isCompleted: false,
            previousWeightKg: nil,
            previousReps: nil,
            sessionExercise: exercise
        )
        context.insert(newSet)
        exercise.sets.append(newSet)
        saveContext(context)
        return newSet
    }

    public static func removeSet(
        _ set: LoggedSet,
        from exercise: SessionExercise,
        context: ModelContext
    ) {
        exercise.sets.removeAll { $0.id == set.id }
        context.delete(set)
        for (index, remaining) in exercise.sortedSets.enumerated() {
            remaining.setNumber = index + 1
        }
        saveContext(context)
    }

    @discardableResult
    public static func toggleSetCompletion(
        _ set: LoggedSet,
        in session: WorkoutSession,
        history: [WorkoutSession],
        preferences: AppPreferences,
        context: ModelContext
    ) -> (completed: Bool, newPRs: [PRType]) {
        if set.isCompleted {
            set.isCompleted = false
            set.completedAt = nil
            set.achievedPRTypes = []
            saveContext(context)
            return (false, [])
        }

        let now = Date()
        set.isCompleted = true
        set.completedAt = now

        var newPRs: [PRType] = []
        if let exercise = set.sessionExercise, set.setType != .warmup, set.actualReps > 0 {
            let earlierSets = exercise.sets.filter {
                $0.id != set.id && $0.isCompleted && $0.setType != .warmup && $0.actualReps > 0
            }
            newPRs = AnalyticsEngine.detectPRs(
                for: set,
                exerciseID: exercise.exerciseID,
                excludingSessionID: session.id,
                priorCompletedSessions: history,
                earlierSetsInSession: earlierSets
            )
            set.achievedPRTypes = newPRs
        } else {
            set.achievedPRTypes = []
        }

        if session.status == .active, set.setType != .warmup {
            let restDuration = set.sessionExercise?.restSeconds ?? preferences.defaultRestSeconds
            if restDuration > 0 {
                RestTimerEngine.start(
                    session: session,
                    durationSeconds: restDuration,
                    exercise: set.sessionExercise,
                    now: now
                )
            }
        }

        saveContext(context)
        return (true, newPRs)
    }

    @discardableResult
    public static func finishWorkout(
        _ session: WorkoutSession,
        history: [WorkoutSession],
        context: ModelContext
    ) -> [PRType] {
        let now = Date()
        _ = RestTimerEngine.reconcileFinishedIfNeeded(session: session, now: now)
        RestTimerEngine.skip(session: session, now: now)

        session.finishedAt = session.finishedAt ?? now
        session.status = .completed

        let prs = AnalyticsEngine.evaluateAndStampPRs(for: session, history: history)
        // Clear any manual rotation skip so the next suggestion advances naturally from this completed workout.
        clearRotationOverride(forSplitID: session.sourceSplitID)
        saveContext(context)
        return prs
    }

    public static func discardWorkout(_ session: WorkoutSession, context: ModelContext) {
        let now = Date()
        RestTimerEngine.skip(session: session, now: now)
        context.delete(session)
        saveContext(context)
    }

    @discardableResult
    public static func duplicateSplit(_ split: WorkoutSplit, context: ModelContext) -> WorkoutSplit {
        let copy = WorkoutSplit(
            name: "\(split.name) Copy",
            splitDescription: split.splitDescription,
            isActive: false,
            sortOrder: split.sortOrder + 1
        )
        context.insert(copy)

        for day in split.sortedDays {
            let dayCopy = WorkoutDay(
                name: day.name,
                notes: day.notes,
                targetDurationMinutes: day.targetDurationMinutes,
                scheduledWeekdays: day.scheduledWeekdays,
                sortOrder: day.sortOrder,
                split: copy
            )
            context.insert(dayCopy)

            for ex in day.sortedExercises {
                let exCopy = RoutineExercise(
                    exerciseID: ex.exerciseID,
                    exerciseNameSnapshot: ex.exerciseNameSnapshot,
                    muscleGroup: ex.muscleGroup,
                    equipment: ex.equipment,
                    sortOrder: ex.sortOrder,
                    targetSets: ex.targetSets,
                    targetRepsMin: ex.targetRepsMin,
                    targetRepsMax: ex.targetRepsMax,
                    targetWeightKg: ex.targetWeightKg,
                    restSeconds: ex.restSeconds,
                    notes: ex.notes,
                    workoutDay: dayCopy
                )
                context.insert(exCopy)
                dayCopy.routineExercises.append(exCopy)
            }

            copy.days.append(dayCopy)
        }

        saveContext(context)
        return copy
    }

    // MARK: - Rotation-Based Next Workout (Weekday-Free)

    private static let rotationOverrideKeyPrefix = "ironline.rotation.override."

    public static func rotationOverrideDayID(forSplitID splitID: UUID?) -> UUID? {
        guard let splitID else { return nil }
        guard let raw = UserDefaults.standard.string(forKey: rotationOverrideKeyPrefix + splitID.uuidString) else {
            return nil
        }
        return UUID(uuidString: raw)
    }

    public static func setRotationOverride(dayID: UUID, forSplitID splitID: UUID?) {
        guard let splitID else { return }
        UserDefaults.standard.set(dayID.uuidString, forKey: rotationOverrideKeyPrefix + splitID.uuidString)
    }

    public static func clearRotationOverride(forSplitID splitID: UUID?) {
        guard let splitID else { return }
        UserDefaults.standard.removeObject(forKey: rotationOverrideKeyPrefix + splitID.uuidString)
    }

    /// Advances the rotation queue past `currentDay` without logging a fake workout.
    @discardableResult
    public static func skipRotationDay(
        _ currentDay: WorkoutDay,
        in splits: [WorkoutSplit]
    ) -> WorkoutDay? {
        let candidateDays = rotationDays(from: splits)
        guard let idx = candidateDays.firstIndex(where: { $0.id == currentDay.id }),
              !candidateDays.isEmpty else { return nil }
        let nextDay = candidateDays[(idx + 1) % candidateDays.count]
        setRotationOverride(dayID: nextDay.id, forSplitID: activeRotationSplit(from: splits)?.id)
        return nextDay
    }

    /// Returns the most recently completed workout day matching the active rotation (nil if none yet).
    public static func lastCompletedDayInRotation(
        from splits: [WorkoutSplit],
        history: [WorkoutSession]
    ) -> (day: WorkoutDay, completedAt: Date)? {
        let candidateDays = rotationDays(from: splits)
        guard !candidateDays.isEmpty else { return nil }
        let candidateIDs = Set(candidateDays.map(\.id))

        let completed = history
            .filter { $0.status == .completed }
            .sorted { ($0.finishedAt ?? $0.startedAt) > ($1.finishedAt ?? $1.startedAt) }

        for session in completed {
            if let sourceDayID = session.sourceDayID,
               candidateIDs.contains(sourceDayID),
               let day = candidateDays.first(where: { $0.id == sourceDayID }) {
                return (day, session.finishedAt ?? session.startedAt)
            }
        }
        return nil
    }

    /// Returns ordered workout days from the active split (or first non-empty split).
    public static func rotationDays(from splits: [WorkoutSplit]) -> [WorkoutDay] {
        activeRotationSplit(from: splits)?.sortedDays ?? []
    }

    public static func activeRotationSplit(from splits: [WorkoutSplit]) -> WorkoutSplit? {
        let sortedSplits = splits.sorted {
            if $0.sortOrder != $1.sortOrder { return $0.sortOrder < $1.sortOrder }
            return $0.createdAt < $1.createdAt
        }
        if let active = sortedSplits.first(where: { $0.isActive && !$0.days.isEmpty }) {
            return active
        }
        return sortedSplits.first(where: { !$0.days.isEmpty })
    }

    /// Pure rotation-based next workout suggestion (completely ignores weekdays).
    public static func nextRotationWorkoutDay(
        from splits: [WorkoutSplit],
        history: [WorkoutSession],
        usePersistedOverride: Bool = true
    ) -> WorkoutDay? {
        guard let split = activeRotationSplit(from: splits) else { return nil }
        let candidateDays = split.sortedDays
        guard !candidateDays.isEmpty else { return nil }

        // Manual skip/repeat override persists until the next workout completes.
        if usePersistedOverride,
           let overrideID = rotationOverrideDayID(forSplitID: split.id),
           let overrideDay = candidateDays.first(where: { $0.id == overrideID }) {
            return overrideDay
        }

        // Advance from the most recently completed workout day *within this rotation*.
        if let last = lastCompletedDayInRotation(from: splits, history: history),
           let lastIndex = candidateDays.firstIndex(where: { $0.id == last.day.id }) {
            return candidateDays[(lastIndex + 1) % candidateDays.count]
        }

        return candidateDays.first
    }

    /// Compatibility wrapper forwarding to pure rotation-based ordering (weekday-free in V2).
    public static func nextScheduledWorkoutDay(
        from splits: [WorkoutSplit],
        history: [WorkoutSession],
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> WorkoutDay? {
        _ = now
        _ = calendar
        return nextRotationWorkoutDay(from: splits, history: history, usePersistedOverride: false)
    }

    public static func saveContext(_ context: ModelContext) {
        guard context.hasChanges else { return }
        do {
            try context.save()
        } catch {
            #if canImport(os)
            logger.error("Failed to save ModelContext: \(error.localizedDescription, privacy: .public)")
            #endif
        }
    }
}
