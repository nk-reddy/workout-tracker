import Foundation
import SwiftData

public enum RestoreMode: String, CaseIterable, Identifiable, Sendable {
    case merge
    case replace

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .merge: return "Merge"
        case .replace: return "Replace All"
        }
    }
}

public struct RestoreSummary: Equatable, Sendable {
    public var exercisesRestored: Int
    public var splitsRestored: Int
    public var sessionsRestored: Int
    public var preferencesUpdated: Bool

    public init(
        exercisesRestored: Int,
        splitsRestored: Int,
        sessionsRestored: Int,
        preferencesUpdated: Bool
    ) {
        self.exercisesRestored = exercisesRestored
        self.splitsRestored = splitsRestored
        self.sessionsRestored = sessionsRestored
        self.preferencesUpdated = preferencesUpdated
    }
}

public enum BackupError: LocalizedError, Sendable {
    case invalidJSON(String)
    case unsupportedSchemaVersion(Int)
    case invalidData(String)
    case saveFailed(String)

    public var errorDescription: String? {
        switch self {
        case .invalidJSON(let details):
            return "Could not read backup file: \(details)"
        case .unsupportedSchemaVersion(let version):
            return "Unsupported backup schema version (\(version))."
        case .invalidData(let details):
            return "Backup validation failed: \(details)"
        case .saveFailed(let details):
            return "Could not save restored data: \(details)"
        }
    }
}

public enum BackupService {
    private static let maxWeightKg: Double = 10_000
    private static let rotationOverrideKeyPrefix = "ironline.rotation.override."

    public static func exportJSON(context: ModelContext) throws -> Data {
        let allPreferences = try context.fetch(FetchDescriptor<AppPreferences>())
        let preferences = allPreferences.first(where: { $0.id == "default" }) ?? allPreferences.first
        let exercises = try context.fetch(FetchDescriptor<Exercise>(sortBy: [SortDescriptor(\.name)]))
        let splits = try context.fetch(FetchDescriptor<WorkoutSplit>(sortBy: [SortDescriptor(\.sortOrder)]))
        let sessions = try context.fetch(FetchDescriptor<WorkoutSession>(sortBy: [SortDescriptor(\.startedAt)]))

        let prefsDTO = preferences.map {
            PreferencesDTO(
                weightUnit: $0.weightUnit,
                defaultRestSeconds: $0.defaultRestSeconds,
                themeMode: $0.themeMode,
                hapticsEnabled: $0.hapticsEnabled,
                soundEnabled: $0.soundEnabled,
                notificationsEnabled: $0.notificationsEnabled,
                liveActivityEnabled: $0.liveActivityEnabled,
                keepScreenAwakeDuringWorkout: $0.keepScreenAwakeDuringWorkout,
                weeklyWorkoutGoal: $0.weeklyWorkoutGoal,
                defaultTargetDurationMinutes: $0.defaultTargetDurationMinutes
            )
        }

        let exerciseDTOs = exercises.map {
            ExerciseDTO(
                id: $0.id,
                name: $0.name,
                muscleGroup: $0.muscleGroup,
                secondaryMuscles: $0.secondaryMuscles,
                equipment: $0.equipment,
                instructions: $0.instructions,
                defaultRestSeconds: $0.defaultRestSeconds,
                isCustom: $0.isCustom,
                isArchived: $0.isArchived,
                createdAt: $0.createdAt
            )
        }

        let splitDTOs = splits.map { split in
            WorkoutSplitDTO(
                id: split.id,
                name: split.name,
                splitDescription: split.splitDescription,
                isActive: split.isActive,
                sortOrder: split.sortOrder,
                createdAt: split.createdAt,
                updatedAt: split.updatedAt,
                days: split.sortedDays.map { day in
                    WorkoutDayDTO(
                        id: day.id,
                        name: day.name,
                        notes: day.notes,
                        targetDurationMinutes: day.targetDurationMinutes,
                        scheduledWeekdays: day.scheduledWeekdays,
                        sortOrder: day.sortOrder,
                        createdAt: day.createdAt,
                        updatedAt: day.updatedAt,
                        exercises: day.sortedExercises.map { ex in
                            RoutineExerciseDTO(
                                id: ex.id,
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
                                notes: ex.notes
                            )
                        }
                    )
                }
            )
        }

        let sessionDTOs = sessions.map { session in
            WorkoutSessionDTO(
                id: session.id,
                name: session.name,
                sourceSplitID: session.sourceSplitID,
                sourceSplitNameSnapshot: session.sourceSplitNameSnapshot,
                sourceDayID: session.sourceDayID,
                sourceDayNameSnapshot: session.sourceDayNameSnapshot,
                startedAt: session.startedAt,
                finishedAt: session.finishedAt,
                targetDurationMinutes: session.targetDurationMinutes,
                accumulatedRestSeconds: session.accumulatedRestSeconds,
                notes: session.notes,
                status: session.status,
                exercises: session.sortedExercises.map { ex in
                    SessionExerciseDTO(
                        id: ex.id,
                        exerciseID: ex.exerciseID,
                        exerciseNameSnapshot: ex.exerciseNameSnapshot,
                        muscleGroup: ex.muscleGroup,
                        equipment: ex.equipment,
                        sortOrder: ex.sortOrder,
                        restSeconds: ex.restSeconds,
                        notes: ex.notes,
                        isSkipped: ex.isSkipped,
                        substitutedFromName: ex.substitutedFromName,
                        sets: ex.sortedSets.map { set in
                            LoggedSetDTO(
                                id: set.id,
                                setNumber: set.setNumber,
                                setType: set.setType,
                                weightKg: set.weightKg,
                                targetReps: set.targetReps,
                                actualReps: set.actualReps,
                                isCompleted: set.isCompleted,
                                completedAt: set.completedAt,
                                previousWeightKg: set.previousWeightKg,
                                previousReps: set.previousReps,
                                notes: set.notes,
                                achievedPRTypes: set.achievedPRTypes
                            )
                        }
                    )
                }
            )
        }

        let payload = BackupPayload(
            schemaVersion: BackupPayload.currentSchemaVersion,
            exportedAt: Date(),
            appName: "Ironline",
            preferences: prefsDTO,
            exercises: exerciseDTOs,
            splits: splitDTOs,
            sessions: sessionDTOs
        )

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(payload)
    }

    public static func restoreJSON(
        _ data: Data,
        mode: RestoreMode,
        context: ModelContext
    ) throws -> RestoreSummary {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        let payload: BackupPayload
        do {
            payload = try decoder.decode(BackupPayload.self, from: data)
        } catch {
            throw BackupError.invalidJSON(error.localizedDescription)
        }

        guard payload.schemaVersion >= 1 && payload.schemaVersion <= BackupPayload.currentSchemaVersion else {
            throw BackupError.unsupportedSchemaVersion(payload.schemaVersion)
        }

        try validatePayload(payload)

        if mode == .replace {
            let existingSessions = try context.fetch(FetchDescriptor<WorkoutSession>())
            for session in existingSessions { context.delete(session) }
            let existingSplits = try context.fetch(FetchDescriptor<WorkoutSplit>())
            for split in existingSplits { context.delete(split) }
            let existingExercises = try context.fetch(FetchDescriptor<Exercise>())
            for exercise in existingExercises { context.delete(exercise) }
        }

        var existingExercisesByID: [UUID: Exercise] = [:]
        var existingSplitsByID: [UUID: WorkoutSplit] = [:]
        var existingSessionsByID: [UUID: WorkoutSession] = [:]

        if mode == .merge {
            for ex in try context.fetch(FetchDescriptor<Exercise>()) {
                existingExercisesByID[ex.id] = ex
            }
            for split in try context.fetch(FetchDescriptor<WorkoutSplit>()) {
                existingSplitsByID[split.id] = split
            }
            for session in try context.fetch(FetchDescriptor<WorkoutSession>()) {
                existingSessionsByID[session.id] = session
            }
        }

        var exercisesRestored = 0
        for dto in payload.exercises {
            if let existing = existingExercisesByID[dto.id] {
                existing.name = dto.name
                existing.muscleGroup = dto.muscleGroup
                existing.secondaryMuscles = dto.secondaryMuscles
                existing.equipment = dto.equipment
                existing.instructions = dto.instructions
                existing.defaultRestSeconds = max(0, dto.defaultRestSeconds)
                existing.isCustom = dto.isCustom
                existing.isArchived = dto.isArchived
                existing.createdAt = dto.createdAt
            } else {
                let model = Exercise(
                    id: dto.id,
                    name: dto.name,
                    muscleGroup: dto.muscleGroup,
                    secondaryMuscles: dto.secondaryMuscles,
                    equipment: dto.equipment,
                    instructions: dto.instructions,
                    defaultRestSeconds: max(0, dto.defaultRestSeconds),
                    isCustom: dto.isCustom,
                    isArchived: dto.isArchived,
                    createdAt: dto.createdAt
                )
                context.insert(model)
                existingExercisesByID[model.id] = model
            }
            exercisesRestored += 1
        }

        var splitsRestored = 0
        for splitDTO in payload.splits {
            let split: WorkoutSplit
            if let existing = existingSplitsByID[splitDTO.id] {
                split = existing
                split.name = splitDTO.name
                split.splitDescription = splitDTO.splitDescription
                split.isActive = splitDTO.isActive
                split.sortOrder = splitDTO.sortOrder
                split.createdAt = splitDTO.createdAt
                split.updatedAt = splitDTO.updatedAt
            } else {
                split = WorkoutSplit(
                    id: splitDTO.id,
                    name: splitDTO.name,
                    splitDescription: splitDTO.splitDescription,
                    isActive: splitDTO.isActive,
                    sortOrder: splitDTO.sortOrder,
                    createdAt: splitDTO.createdAt,
                    updatedAt: splitDTO.updatedAt
                )
                context.insert(split)
                existingSplitsByID[split.id] = split
            }

            var existingDaysByID = Dictionary(split.days.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            for dayDTO in splitDTO.days {
                let day: WorkoutDay
                if let existingDay = existingDaysByID[dayDTO.id] {
                    day = existingDay
                    day.name = dayDTO.name
                    day.notes = dayDTO.notes
                    day.targetDurationMinutes = dayDTO.targetDurationMinutes
                    day.scheduledWeekdays = dayDTO.scheduledWeekdays
                    day.sortOrder = dayDTO.sortOrder
                    day.createdAt = dayDTO.createdAt
                    day.updatedAt = dayDTO.updatedAt
                } else {
                    day = WorkoutDay(
                        id: dayDTO.id,
                        name: dayDTO.name,
                        notes: dayDTO.notes,
                        targetDurationMinutes: dayDTO.targetDurationMinutes,
                        scheduledWeekdays: dayDTO.scheduledWeekdays,
                        sortOrder: dayDTO.sortOrder,
                        split: split,
                        createdAt: dayDTO.createdAt,
                        updatedAt: dayDTO.updatedAt
                    )
                    context.insert(day)
                    split.days.append(day)
                    existingDaysByID[day.id] = day
                }

                var existingRoutineByID = Dictionary(day.routineExercises.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
                for exDTO in dayDTO.exercises {
                    if let existingEx = existingRoutineByID[exDTO.id] {
                        existingEx.exerciseID = exDTO.exerciseID
                        existingEx.exerciseNameSnapshot = exDTO.exerciseNameSnapshot
                        existingEx.muscleGroup = exDTO.muscleGroup
                        existingEx.equipment = exDTO.equipment
                        existingEx.sortOrder = exDTO.sortOrder
                        existingEx.targetSets = max(1, exDTO.targetSets)
                        existingEx.targetRepsMin = max(1, exDTO.targetRepsMin)
                        existingEx.targetRepsMax = max(existingEx.targetRepsMin, exDTO.targetRepsMax)
                        existingEx.targetWeightKg = exDTO.targetWeightKg
                        existingEx.restSeconds = max(0, exDTO.restSeconds)
                        existingEx.notes = exDTO.notes
                    } else {
                        let exModel = RoutineExercise(
                            id: exDTO.id,
                            exerciseID: exDTO.exerciseID,
                            exerciseNameSnapshot: exDTO.exerciseNameSnapshot,
                            muscleGroup: exDTO.muscleGroup,
                            equipment: exDTO.equipment,
                            sortOrder: exDTO.sortOrder,
                            targetSets: max(1, exDTO.targetSets),
                            targetRepsMin: max(1, exDTO.targetRepsMin),
                            targetRepsMax: max(max(1, exDTO.targetRepsMin), exDTO.targetRepsMax),
                            targetWeightKg: exDTO.targetWeightKg,
                            restSeconds: max(0, exDTO.restSeconds),
                            notes: exDTO.notes,
                            workoutDay: day
                        )
                        context.insert(exModel)
                        day.routineExercises.append(exModel)
                        existingRoutineByID[exModel.id] = exModel
                    }
                }
            }
            splitsRestored += 1
        }

        var sessionsRestored = 0
        for sessionDTO in payload.sessions {
            let session: WorkoutSession
            if let existing = existingSessionsByID[sessionDTO.id] {
                session = existing
                session.name = sessionDTO.name
                session.sourceSplitID = sessionDTO.sourceSplitID
                session.sourceSplitNameSnapshot = sessionDTO.sourceSplitNameSnapshot
                session.sourceDayID = sessionDTO.sourceDayID
                session.sourceDayNameSnapshot = sessionDTO.sourceDayNameSnapshot
                session.startedAt = sessionDTO.startedAt
                session.finishedAt = sessionDTO.finishedAt
                session.targetDurationMinutes = sessionDTO.targetDurationMinutes
                session.accumulatedRestSeconds = max(0, sessionDTO.accumulatedRestSeconds)
                session.notes = sessionDTO.notes
                session.status = sessionDTO.status
                if mode == .merge && sessionDTO.status != .active {
                    session.timerStatusRaw = TimerStatus.idle.rawValue
                    session.timerEndsAt = nil
                    session.timerPausedRemainingSeconds = nil
                }
            } else {
                session = WorkoutSession(
                    id: sessionDTO.id,
                    name: sessionDTO.name,
                    sourceSplitID: sessionDTO.sourceSplitID,
                    sourceSplitNameSnapshot: sessionDTO.sourceSplitNameSnapshot,
                    sourceDayID: sessionDTO.sourceDayID,
                    sourceDayNameSnapshot: sessionDTO.sourceDayNameSnapshot,
                    startedAt: sessionDTO.startedAt,
                    finishedAt: sessionDTO.finishedAt,
                    targetDurationMinutes: sessionDTO.targetDurationMinutes,
                    accumulatedRestSeconds: max(0, sessionDTO.accumulatedRestSeconds),
                    notes: sessionDTO.notes,
                    status: sessionDTO.status
                )
                context.insert(session)
                existingSessionsByID[session.id] = session
            }

            var existingSessionExercisesByID = Dictionary(session.exercises.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            for exDTO in sessionDTO.exercises {
                let ex: SessionExercise
                if let existingEx = existingSessionExercisesByID[exDTO.id] {
                    ex = existingEx
                    ex.exerciseID = exDTO.exerciseID
                    ex.exerciseNameSnapshot = exDTO.exerciseNameSnapshot
                    ex.muscleGroup = exDTO.muscleGroup
                    ex.equipment = exDTO.equipment
                    ex.sortOrder = exDTO.sortOrder
                    ex.restSeconds = max(0, exDTO.restSeconds)
                    ex.notes = exDTO.notes
                    ex.isSkipped = exDTO.isSkipped
                    ex.substitutedFromName = exDTO.substitutedFromName
                } else {
                    ex = SessionExercise(
                        id: exDTO.id,
                        exerciseID: exDTO.exerciseID,
                        exerciseNameSnapshot: exDTO.exerciseNameSnapshot,
                        muscleGroup: exDTO.muscleGroup,
                        equipment: exDTO.equipment,
                        sortOrder: exDTO.sortOrder,
                        restSeconds: max(0, exDTO.restSeconds),
                        notes: exDTO.notes,
                        isSkipped: exDTO.isSkipped,
                        substitutedFromName: exDTO.substitutedFromName,
                        session: session
                    )
                    context.insert(ex)
                    session.exercises.append(ex)
                    existingSessionExercisesByID[ex.id] = ex
                }

                var existingSetsByID = Dictionary(ex.sets.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
                for setDTO in exDTO.sets {
                    if let existingSet = existingSetsByID[setDTO.id] {
                        existingSet.setNumber = max(1, setDTO.setNumber)
                        existingSet.setType = setDTO.setType
                        existingSet.weightKg = max(0, setDTO.weightKg)
                        existingSet.targetReps = max(0, setDTO.targetReps)
                        existingSet.actualReps = max(0, setDTO.actualReps)
                        existingSet.isCompleted = setDTO.isCompleted
                        existingSet.completedAt = setDTO.completedAt
                        existingSet.previousWeightKg = setDTO.previousWeightKg
                        existingSet.previousReps = setDTO.previousReps
                        existingSet.notes = setDTO.notes
                        existingSet.achievedPRTypes = setDTO.achievedPRTypes
                    } else {
                        let setModel = LoggedSet(
                            id: setDTO.id,
                            setNumber: max(1, setDTO.setNumber),
                            setType: setDTO.setType,
                            weightKg: max(0, setDTO.weightKg),
                            targetReps: max(0, setDTO.targetReps),
                            actualReps: max(0, setDTO.actualReps),
                            isCompleted: setDTO.isCompleted,
                            completedAt: setDTO.completedAt,
                            previousWeightKg: setDTO.previousWeightKg,
                            previousReps: setDTO.previousReps,
                            notes: setDTO.notes,
                            achievedPRTypes: setDTO.achievedPRTypes,
                            sessionExercise: ex
                        )
                        context.insert(setModel)
                        ex.sets.append(setModel)
                        existingSetsByID[setModel.id] = setModel
                    }
                }
            }
            sessionsRestored += 1
        }

        var preferencesUpdated = false
        let allPrefs = try context.fetch(FetchDescriptor<AppPreferences>())
        let existingPrefs = allPrefs.first(where: { $0.id == "default" }) ?? allPrefs.first
        if let prefsDTO = payload.preferences {
            let targetPrefs = existingPrefs ?? AppPreferences()
            if existingPrefs == nil {
                context.insert(targetPrefs)
            }
            targetPrefs.weightUnit = prefsDTO.weightUnit
            targetPrefs.defaultRestSeconds = max(0, prefsDTO.defaultRestSeconds)
            targetPrefs.themeMode = prefsDTO.themeMode
            targetPrefs.hapticsEnabled = prefsDTO.hapticsEnabled
            targetPrefs.soundEnabled = prefsDTO.soundEnabled
            targetPrefs.notificationsEnabled = prefsDTO.notificationsEnabled
            targetPrefs.liveActivityEnabled = prefsDTO.liveActivityEnabled
            targetPrefs.keepScreenAwakeDuringWorkout = prefsDTO.keepScreenAwakeDuringWorkout
            targetPrefs.weeklyWorkoutGoal = max(1, min(14, prefsDTO.weeklyWorkoutGoal))
            targetPrefs.defaultTargetDurationMinutes = prefsDTO.defaultTargetDurationMinutes
            if exercisesRestored > 0 || splitsRestored > 0 {
                targetPrefs.hasSeededInitialData = true
            }
            preferencesUpdated = true
        } else if let existingPrefs, (exercisesRestored > 0 || splitsRestored > 0) {
            existingPrefs.hasSeededInitialData = true
        }

        do {
            try context.save()
        } catch {
            context.rollback()
            throw BackupError.saveFailed(error.localizedDescription)
        }

        if mode == .replace {
            let defaults = UserDefaults.standard
            for key in defaults.dictionaryRepresentation().keys where key.hasPrefix(rotationOverrideKeyPrefix) {
                defaults.removeObject(forKey: key)
            }
        }

        return RestoreSummary(
            exercisesRestored: exercisesRestored,
            splitsRestored: splitsRestored,
            sessionsRestored: sessionsRestored,
            preferencesUpdated: preferencesUpdated
        )
    }

    public static func exportCSV(sessions: [WorkoutSession], unit: WeightUnit) -> String {
        let isoFormatter = ISO8601DateFormatter()
        isoFormatter.formatOptions = [.withInternetDateTime]

        let header = [
            "Date",
            "Workout",
            "Split",
            "Exercise",
            "Muscle Group",
            "Equipment",
            "Set Number",
            "Set Type",
            "Weight (\(unit.symbol))",
            "Reps",
            "Volume (\(unit.symbol))",
            "Est 1RM (\(unit.symbol))",
            "PRs",
            "Completed",
            "Notes"
        ].map(escapeCSVField).joined(separator: ",")

        var rows: [String] = [header]

        let sortedSessions = sessions
            .filter { $0.status == .completed }
            .sorted { $0.startedAt < $1.startedAt }

        for session in sortedSessions {
            let dateString = isoFormatter.string(from: session.finishedAt ?? session.startedAt)
            let splitName = session.sourceSplitNameSnapshot ?? ""

            for exercise in session.sortedExercises {
                for set in exercise.sortedSets {
                    let weightDisplay = UnitConverter.formatWeight(set.weightKg, unit: unit, includeUnit: false)
                    let volumeKg = (set.isCompleted && set.setType != .warmup) ? set.volumeKg : 0
                    let e1rmKg = (set.isCompleted && set.setType != .warmup) ? set.estimatedOneRMKg : 0
                    let volumeDisplay = UnitConverter.formatWeight(volumeKg, unit: unit, includeUnit: false)
                    let e1rmDisplay = UnitConverter.formatWeight(e1rmKg, unit: unit, includeUnit: false)
                    let prsString = set.achievedPRTypes.map(\.rawValue).joined(separator: "; ")

                    let row = [
                        dateString,
                        session.name,
                        splitName,
                        exercise.exerciseNameSnapshot,
                        exercise.muscleGroup.rawValue,
                        exercise.equipment.rawValue,
                        String(set.setNumber),
                        set.setType.rawValue,
                        weightDisplay,
                        String(set.actualReps),
                        volumeDisplay,
                        e1rmDisplay,
                        prsString,
                        set.isCompleted ? "true" : "false",
                        set.notes
                    ].map(escapeCSVField).joined(separator: ",")

                    rows.append(row)
                }
            }
        }

        return rows.joined(separator: "\n")
    }

    private static func validatePayload(_ payload: BackupPayload) throws {
        if let prefs = payload.preferences {
            if prefs.defaultRestSeconds < 0 {
                throw BackupError.invalidData("Default rest duration cannot be negative.")
            }
            if prefs.weeklyWorkoutGoal < 1 || prefs.weeklyWorkoutGoal > 14 {
                throw BackupError.invalidData("Weekly workout goal must be between 1 and 14.")
            }
            if let target = prefs.defaultTargetDurationMinutes, target < 0 {
                throw BackupError.invalidData("Default target duration cannot be negative.")
            }
        }

        var seenExerciseIDs: Set<UUID> = []
        for exercise in payload.exercises {
            if !seenExerciseIDs.insert(exercise.id).inserted {
                throw BackupError.invalidData("Duplicate exercise ID found for '\(exercise.name)'.")
            }
            if exercise.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                throw BackupError.invalidData("Exercise name cannot be empty.")
            }
            if exercise.defaultRestSeconds < 0 {
                throw BackupError.invalidData("Exercise rest duration cannot be negative for '\(exercise.name)'.")
            }
        }

        var seenSplitIDs: Set<UUID> = []
        var seenDayIDs: Set<UUID> = []
        for split in payload.splits {
            if !seenSplitIDs.insert(split.id).inserted {
                throw BackupError.invalidData("Duplicate split ID found for '\(split.name)'.")
            }
            for day in split.days {
                if !seenDayIDs.insert(day.id).inserted {
                    throw BackupError.invalidData("Duplicate workout day ID found for '\(day.name)'.")
                }
                if let target = day.targetDurationMinutes, target < 0 {
                    throw BackupError.invalidData("Target duration cannot be negative for day '\(day.name)'.")
                }
                for ex in day.exercises {
                    if ex.targetSets < 1 {
                        throw BackupError.invalidData("Target sets must be at least 1 for '\(ex.exerciseNameSnapshot)'.")
                    }
                    if ex.targetRepsMin < 1 || ex.targetRepsMax < ex.targetRepsMin {
                        throw BackupError.invalidData("Invalid rep range for '\(ex.exerciseNameSnapshot)'.")
                    }
                    if let weight = ex.targetWeightKg, (!weight.isFinite || weight < 0 || weight > maxWeightKg) {
                        throw BackupError.invalidData("Invalid target weight for '\(ex.exerciseNameSnapshot)'.")
                    }
                    if ex.restSeconds < 0 {
                        throw BackupError.invalidData("Rest duration cannot be negative for '\(ex.exerciseNameSnapshot)'.")
                    }
                }
            }
        }

        var seenSessionIDs: Set<UUID> = []
        for session in payload.sessions {
            if !seenSessionIDs.insert(session.id).inserted {
                throw BackupError.invalidData("Duplicate session ID found for '\(session.name)'.")
            }
            if let finishedAt = session.finishedAt, finishedAt < session.startedAt {
                throw BackupError.invalidData("Session finish time cannot precede start time for '\(session.name)'.")
            }
            if session.accumulatedRestSeconds < 0 {
                throw BackupError.invalidData("Accumulated rest cannot be negative for session '\(session.name)'.")
            }
            if let target = session.targetDurationMinutes, target < 0 {
                throw BackupError.invalidData("Target duration cannot be negative for session '\(session.name)'.")
            }
            for ex in session.exercises {
                if ex.restSeconds < 0 {
                    throw BackupError.invalidData("Rest duration cannot be negative for '\(ex.exerciseNameSnapshot)'.")
                }
                for set in ex.sets {
                    if !set.weightKg.isFinite || set.weightKg < 0 || set.weightKg > maxWeightKg {
                        throw BackupError.invalidData("Invalid set weight in '\(ex.exerciseNameSnapshot)'.")
                    }
                    if let prevWeight = set.previousWeightKg, (!prevWeight.isFinite || prevWeight < 0 || prevWeight > maxWeightKg) {
                        throw BackupError.invalidData("Invalid previous weight in '\(ex.exerciseNameSnapshot)'.")
                    }
                    if set.targetReps < 0 || set.actualReps < 0 {
                        throw BackupError.invalidData("Rep counts cannot be negative in '\(ex.exerciseNameSnapshot)'.")
                    }
                    if let prevReps = set.previousReps, prevReps < 0 {
                        throw BackupError.invalidData("Previous reps cannot be negative in '\(ex.exerciseNameSnapshot)'.")
                    }
                }
            }
        }
    }

    private static func escapeCSVField(_ field: String) -> String {
        var sanitized = field
        if let first = sanitized.first,
           first == "=" || first == "+" || first == "-" || first == "@" || first == "\t" || first == "\r" {
            sanitized = "'" + sanitized
        }
        if sanitized.contains(",") || sanitized.contains("\"") || sanitized.contains("\n") || sanitized.contains("\r") {
            let escaped = sanitized.replacingOccurrences(of: "\"", with: "\"\"")
            return "\"\(escaped)\""
        }
        return sanitized
    }
}
