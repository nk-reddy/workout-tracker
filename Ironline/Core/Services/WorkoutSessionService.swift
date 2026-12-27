import Foundation
import SwiftData

public enum WorkoutSessionService {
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
                let prefillWeight = prev?.weightKg ?? routineExercise.targetWeightKg ?? 0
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
                targetReps: prev?.reps ?? 10,
                actualReps: prev?.reps ?? 10,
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
        oldExercise.substitutedFromName = oldExercise.exerciseNameSnapshot
        oldExercise.exerciseID = newExercise.id
        oldExercise.exerciseNameSnapshot = newExercise.name
        oldExercise.muscleGroup = newExercise.muscleGroup
        oldExercise.equipment = newExercise.equipment
        oldExercise.restSeconds = newExercise.defaultRestSeconds > 0
            ? newExercise.defaultRestSeconds
            : preferences.defaultRestSeconds

        let previous = AnalyticsEngine.previousPerformance(
            for: newExercise.id,
            excludingSessionID: oldExercise.session?.id,
            sessions: history
        )

        for set in oldExercise.sortedSets where !set.isCompleted {
            let prev = previous[set.setNumber]
            set.previousWeightKg = prev?.weightKg
            set.previousReps = prev?.reps
            set.weightKg = max(0, prev?.weightKg ?? 0)
            if let prevReps = prev?.reps {
                set.actualReps = max(0, prevReps)
            }
            set.achievedPRTypes = []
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
        let nextNumber = (last?.setNumber ?? 0) + 1
        let defaultType: SetType = (last?.setType == .warmup || last == nil) ? .working : (last?.setType ?? .working)

        let newSet = LoggedSet(
            setNumber: nextNumber,
            setType: defaultType,
            weightKg: max(0, last?.weightKg ?? 0),
            targetReps: max(0, last?.targetReps ?? 10),
            actualReps: max(0, last?.actualReps ?? 10),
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

        if session.status == .active {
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

    public static func nextScheduledWorkoutDay(
        from splits: [WorkoutSplit],
        history: [WorkoutSession],
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> WorkoutDay? {
        let sortedSplits = splits.sorted {
            if $0.sortOrder != $1.sortOrder { return $0.sortOrder < $1.sortOrder }
            return $0.createdAt < $1.createdAt
        }

        let activeSplits = sortedSplits.filter { $0.isActive && !$0.days.isEmpty }
        let candidateSplits = activeSplits.isEmpty ? sortedSplits.filter { !$0.days.isEmpty } : activeSplits
        let candidateDays = candidateSplits.flatMap(\.sortedDays)
        guard !candidateDays.isEmpty else { return nil }

        let completed = history
            .filter { $0.status == .completed }
            .sorted { ($0.finishedAt ?? $0.startedAt) > ($1.finishedAt ?? $1.startedAt) }

        let completedTodayIDs = Set(
            completed
                .filter { calendar.isDate($0.finishedAt ?? $0.startedAt, inSameDayAs: now) }
                .compactMap(\.sourceDayID)
        )

        let todayWeekday = Weekday.from(date: now, calendar: calendar)
        if let todayDay = candidateDays.first(where: {
            $0.scheduledWeekdays.contains(todayWeekday) && !completedTodayIDs.contains($0.id)
        }) {
            return todayDay
        }

        // Next scheduled weekday in the upcoming 6 days
        for offset in 1...6 {
            guard let futureDate = calendar.date(byAdding: .day, value: offset, to: now) else { continue }
            let weekday = Weekday.from(date: futureDate, calendar: calendar)
            if let scheduledDay = candidateDays.first(where: { $0.scheduledWeekdays.contains(weekday) }) {
                return scheduledDay
            }
        }

        // Fallback: rotate after the most recently completed day in active split
        if let lastCompletedDayID = completed.compactMap(\.sourceDayID).first,
           let lastIndex = candidateDays.firstIndex(where: { $0.id == lastCompletedDayID }) {
            let nextIndex = (lastIndex + 1) % candidateDays.count
            return candidateDays[nextIndex]
        }

        return candidateDays.first
    }

    public static func saveContext(_ context: ModelContext) {
        if context.hasChanges {
            try? context.save()
        }
    }
}
