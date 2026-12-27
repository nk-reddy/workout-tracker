import Foundation
import SwiftData

/// Exercise definition stored locally. Deleting a custom exercise never breaks historical records
/// because SessionExercise snapshots the exercise name, muscle group, and equipment.
@Model
public final class Exercise {
    public var id: UUID = UUID()
    public var name: String = ""
    public var muscleGroupRaw: String = MuscleGroup.chest.rawValue
    public var secondaryMusclesRaw: [String] = []
    public var equipmentRaw: String = Equipment.barbell.rawValue
    public var instructions: String = ""
    public var defaultRestSeconds: Int = 90
    public var isCustom: Bool = false
    public var isArchived: Bool = false
    public var createdAt: Date = Date()

    public init(
        id: UUID = UUID(),
        name: String,
        muscleGroup: MuscleGroup,
        secondaryMuscles: [MuscleGroup] = [],
        equipment: Equipment,
        instructions: String = "",
        defaultRestSeconds: Int = 90,
        isCustom: Bool = false,
        isArchived: Bool = false,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.muscleGroupRaw = muscleGroup.rawValue
        self.secondaryMusclesRaw = secondaryMuscles.map(\.rawValue)
        self.equipmentRaw = equipment.rawValue
        self.instructions = instructions
        self.defaultRestSeconds = defaultRestSeconds
        self.isCustom = isCustom
        self.isArchived = isArchived
        self.createdAt = createdAt
    }

    public var muscleGroup: MuscleGroup {
        get { MuscleGroup(rawValue: muscleGroupRaw) ?? .chest }
        set { muscleGroupRaw = newValue.rawValue }
    }

    public var secondaryMuscles: [MuscleGroup] {
        get { secondaryMusclesRaw.compactMap { MuscleGroup(rawValue: $0) } }
        set { secondaryMusclesRaw = newValue.map(\.rawValue) }
    }

    public var equipment: Equipment {
        get { Equipment(rawValue: equipmentRaw) ?? .barbell }
        set { equipmentRaw = newValue.rawValue }
    }
}

/// Top-level workout split (e.g., Push / Pull / Legs, Upper / Lower, Custom).
@Model
public final class WorkoutSplit {
    public var id: UUID = UUID()
    public var name: String = ""
    public var splitDescription: String = ""
    public var isActive: Bool = true
    public var sortOrder: Int = 0
    public var createdAt: Date = Date()
    public var updatedAt: Date = Date()

    @Relationship(deleteRule: .cascade, inverse: \WorkoutDay.split)
    public var days: [WorkoutDay] = []

    public init(
        id: UUID = UUID(),
        name: String,
        splitDescription: String = "",
        isActive: Bool = true,
        sortOrder: Int = 0,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.splitDescription = splitDescription
        self.isActive = isActive
        self.sortOrder = sortOrder
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    public var sortedDays: [WorkoutDay] {
        days.sorted {
            if $0.sortOrder != $1.sortOrder { return $0.sortOrder < $1.sortOrder }
            return $0.createdAt < $1.createdAt
        }
    }
}

/// A reusable workout day template within a split (e.g., "Push A", "Upper Strength").
@Model
public final class WorkoutDay {
    public var id: UUID = UUID()
    public var name: String = ""
    public var notes: String = ""
    public var targetDurationMinutes: Int?
    /// Optional Weekday.rawValue list (1 = Sunday ... 7 = Saturday).
    public var scheduledWeekdaysRaw: [Int] = []
    public var sortOrder: Int = 0
    public var createdAt: Date = Date()
    public var updatedAt: Date = Date()

    public var split: WorkoutSplit?

    @Relationship(deleteRule: .cascade, inverse: \RoutineExercise.workoutDay)
    public var routineExercises: [RoutineExercise] = []

    public init(
        id: UUID = UUID(),
        name: String,
        notes: String = "",
        targetDurationMinutes: Int? = nil,
        scheduledWeekdays: [Weekday] = [],
        sortOrder: Int = 0,
        split: WorkoutSplit? = nil,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.notes = notes
        self.targetDurationMinutes = targetDurationMinutes
        self.scheduledWeekdaysRaw = scheduledWeekdays.map(\.rawValue)
        self.sortOrder = sortOrder
        self.split = split
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    public var scheduledWeekdays: [Weekday] {
        get { scheduledWeekdaysRaw.compactMap { Weekday(rawValue: $0) }.sorted() }
        set { scheduledWeekdaysRaw = Array(Set(newValue)).sorted().map(\.rawValue) }
    }

    public var sortedExercises: [RoutineExercise] {
        routineExercises.sorted { $0.sortOrder < $1.sortOrder }
    }
}

/// Exercise prescription inside a WorkoutDay. Weights are canonically stored in kilograms (`targetWeightKg`).
@Model
public final class RoutineExercise {
    public var id: UUID = UUID()
    public var exerciseID: UUID = UUID()
    /// Snapshot fields so routine stays readable even if library entry is edited or archived.
    public var exerciseNameSnapshot: String = ""
    public var muscleGroupRawSnapshot: String = MuscleGroup.chest.rawValue
    public var equipmentRawSnapshot: String = Equipment.barbell.rawValue

    public var sortOrder: Int = 0
    public var targetSets: Int = 3
    public var targetRepsMin: Int = 6
    public var targetRepsMax: Int = 6
    public var targetWeightKg: Double?
    public var restSeconds: Int = 90
    public var notes: String = ""

    public var workoutDay: WorkoutDay?

    public init(
        id: UUID = UUID(),
        exerciseID: UUID,
        exerciseNameSnapshot: String,
        muscleGroup: MuscleGroup,
        equipment: Equipment,
        sortOrder: Int = 0,
        targetSets: Int = 3,
        targetRepsMin: Int = 6,
        targetRepsMax: Int = 6,
        targetWeightKg: Double? = nil,
        restSeconds: Int = 90,
        notes: String = "",
        workoutDay: WorkoutDay? = nil
    ) {
        self.id = id
        self.exerciseID = exerciseID
        self.exerciseNameSnapshot = exerciseNameSnapshot
        self.muscleGroupRawSnapshot = muscleGroup.rawValue
        self.equipmentRawSnapshot = equipment.rawValue
        self.sortOrder = sortOrder
        self.targetSets = max(1, targetSets)
        self.targetRepsMin = max(1, targetRepsMin)
        self.targetRepsMax = max(max(1, targetRepsMin), targetRepsMax)
        self.targetWeightKg = targetWeightKg
        self.restSeconds = max(0, restSeconds)
        self.notes = notes
        self.workoutDay = workoutDay
    }

    public var muscleGroup: MuscleGroup {
        get { MuscleGroup(rawValue: muscleGroupRawSnapshot) ?? .chest }
        set { muscleGroupRawSnapshot = newValue.rawValue }
    }

    public var equipment: Equipment {
        get { Equipment(rawValue: equipmentRawSnapshot) ?? .barbell }
        set { equipmentRawSnapshot = newValue.rawValue }
    }

    public var repRangeLabel: String {
        targetRepsMin == targetRepsMax ? "\(targetRepsMin)" : "\(targetRepsMin)-\(targetRepsMax)"
    }
}

/// A live or completed workout session. Stores snapshots of split/day names so modifying or deleting
/// routines never corrupts historical data.
@Model
public final class WorkoutSession {
    public var id: UUID = UUID()
    public var name: String = ""
    public var sourceSplitID: UUID?
    public var sourceSplitNameSnapshot: String?
    public var sourceDayID: UUID?
    public var sourceDayNameSnapshot: String?

    public var startedAt: Date = Date()
    public var finishedAt: Date?
    public var targetDurationMinutes: Int?
    public var accumulatedRestSeconds: Int = 0
    public var notes: String = ""
    public var statusRaw: String = SessionStatus.active.rawValue

    /// Persisted active rest timer state directly on the session so app kill/restart restores accurately.
    public var timerStatusRaw: String = TimerStatus.idle.rawValue
    public var timerDurationSeconds: Int = 90
    public var timerStartedAt: Date?
    public var timerEndsAt: Date?
    public var timerPausedRemainingSeconds: Int?
    public var timerExerciseName: String?
    public var timerExerciseID: UUID?

    @Relationship(deleteRule: .cascade, inverse: \SessionExercise.session)
    public var exercises: [SessionExercise] = []

    public init(
        id: UUID = UUID(),
        name: String,
        sourceSplitID: UUID? = nil,
        sourceSplitNameSnapshot: String? = nil,
        sourceDayID: UUID? = nil,
        sourceDayNameSnapshot: String? = nil,
        startedAt: Date = Date(),
        finishedAt: Date? = nil,
        targetDurationMinutes: Int? = nil,
        accumulatedRestSeconds: Int = 0,
        notes: String = "",
        status: SessionStatus = .active
    ) {
        self.id = id
        self.name = name
        self.sourceSplitID = sourceSplitID
        self.sourceSplitNameSnapshot = sourceSplitNameSnapshot
        self.sourceDayID = sourceDayID
        self.sourceDayNameSnapshot = sourceDayNameSnapshot
        self.startedAt = startedAt
        self.finishedAt = finishedAt
        self.targetDurationMinutes = targetDurationMinutes
        self.accumulatedRestSeconds = accumulatedRestSeconds
        self.notes = notes
        self.statusRaw = status.rawValue
    }

    public var status: SessionStatus {
        get { SessionStatus(rawValue: statusRaw) ?? .active }
        set { statusRaw = newValue.rawValue }
    }

    public var timerStatus: TimerStatus {
        get { TimerStatus(rawValue: timerStatusRaw) ?? .idle }
        set { timerStatusRaw = newValue.rawValue }
    }

    public var sortedExercises: [SessionExercise] {
        exercises.sorted { $0.sortOrder < $1.sortOrder }
    }

    public func durationSeconds(at now: Date = Date()) -> Int {
        let end: Date
        if let finishedAt {
            end = finishedAt
        } else if status == .completed {
            let lastCompleted = exercises.flatMap(\.sets).compactMap(\.completedAt).max()
            end = lastCompleted ?? startedAt
        } else {
            end = now
        }
        return max(0, Int(end.timeIntervalSince(startedAt)))
    }

    public var completedSetCount: Int {
        exercises.reduce(0) { $0 + $1.completedSetCount }
    }

    public var totalSetCount: Int {
        exercises.reduce(0) { $0 + $1.sets.count }
    }

    public var totalReps: Int {
        exercises.reduce(0) { $0 + $1.totalReps }
    }

    public var totalVolumeKg: Double {
        exercises.reduce(0) { $0 + $1.totalVolumeKg }
    }
}

/// An exercise performed inside a specific WorkoutSession.
@Model
public final class SessionExercise {
    public var id: UUID = UUID()
    public var exerciseID: UUID = UUID()
    public var exerciseNameSnapshot: String = ""
    public var muscleGroupRawSnapshot: String = MuscleGroup.chest.rawValue
    public var equipmentRawSnapshot: String = Equipment.barbell.rawValue
    public var sortOrder: Int = 0
    public var restSeconds: Int = 90
    public var notes: String = ""
    public var isSkipped: Bool = false
    public var substitutedFromName: String?

    public var session: WorkoutSession?

    @Relationship(deleteRule: .cascade, inverse: \LoggedSet.sessionExercise)
    public var sets: [LoggedSet] = []

    public init(
        id: UUID = UUID(),
        exerciseID: UUID,
        exerciseNameSnapshot: String,
        muscleGroup: MuscleGroup,
        equipment: Equipment,
        sortOrder: Int = 0,
        restSeconds: Int = 90,
        notes: String = "",
        isSkipped: Bool = false,
        substitutedFromName: String? = nil,
        session: WorkoutSession? = nil
    ) {
        self.id = id
        self.exerciseID = exerciseID
        self.exerciseNameSnapshot = exerciseNameSnapshot
        self.muscleGroupRawSnapshot = muscleGroup.rawValue
        self.equipmentRawSnapshot = equipment.rawValue
        self.sortOrder = sortOrder
        self.restSeconds = max(0, restSeconds)
        self.notes = notes
        self.isSkipped = isSkipped
        self.substitutedFromName = substitutedFromName
        self.session = session
    }

    public var muscleGroup: MuscleGroup {
        get { MuscleGroup(rawValue: muscleGroupRawSnapshot) ?? .chest }
        set { muscleGroupRawSnapshot = newValue.rawValue }
    }

    public var equipment: Equipment {
        get { Equipment(rawValue: equipmentRawSnapshot) ?? .barbell }
        set { equipmentRawSnapshot = newValue.rawValue }
    }

    public var sortedSets: [LoggedSet] {
        sets.sorted { $0.setNumber < $1.setNumber }
    }

    public var completedSetCount: Int {
        sets.filter(\.isCompleted).count
    }

    public var totalReps: Int {
        sets.filter(\.isCompleted).reduce(0) { $0 + $1.actualReps }
    }

    public var totalVolumeKg: Double {
        sets.filter { $0.isCompleted && $0.setType != .warmup }
            .reduce(0) { $0 + ($1.weightKg * Double($1.actualReps)) }
    }
}

/// Individual logged set. Weight is stored canonically in kilograms (`weightKg`).
@Model
public final class LoggedSet {
    public var id: UUID = UUID()
    public var setNumber: Int = 1
    public var setTypeRaw: String = SetType.working.rawValue
    public var weightKg: Double = 0
    public var targetReps: Int = 6
    public var actualReps: Int = 6
    public var isCompleted: Bool = false
    public var completedAt: Date?
    public var previousWeightKg: Double?
    public var previousReps: Int?
    public var notes: String = ""

    /// PR flags recorded when the set was completed/finalized.
    public var achievedPRTypesRaw: [String] = []

    public var sessionExercise: SessionExercise?

    public init(
        id: UUID = UUID(),
        setNumber: Int,
        setType: SetType = .working,
        weightKg: Double = 0,
        targetReps: Int = 6,
        actualReps: Int = 6,
        isCompleted: Bool = false,
        completedAt: Date? = nil,
        previousWeightKg: Double? = nil,
        previousReps: Int? = nil,
        notes: String = "",
        achievedPRTypes: [PRType] = [],
        sessionExercise: SessionExercise? = nil
    ) {
        self.id = id
        self.setNumber = max(1, setNumber)
        self.setTypeRaw = setType.rawValue
        self.weightKg = max(0, weightKg)
        self.targetReps = max(0, targetReps)
        self.actualReps = max(0, actualReps)
        self.isCompleted = isCompleted
        self.completedAt = completedAt
        self.previousWeightKg = previousWeightKg
        self.previousReps = previousReps
        self.notes = notes
        self.achievedPRTypesRaw = achievedPRTypes.map(\.rawValue)
        self.sessionExercise = sessionExercise
    }

    public var setType: SetType {
        get { SetType(rawValue: setTypeRaw) ?? .working }
        set { setTypeRaw = newValue.rawValue }
    }

    public var achievedPRTypes: [PRType] {
        get { achievedPRTypesRaw.compactMap { PRType(rawValue: $0) } }
        set { achievedPRTypesRaw = newValue.map(\.rawValue) }
    }

    public var volumeKg: Double {
        weightKg * Double(actualReps)
    }

    /// Epley formula for estimated 1RM (returns weightKg directly for 1 rep, 0 for 0 reps).
    public var estimatedOneRMKg: Double {
        guard weightKg > 0, actualReps > 0 else { return 0 }
        if actualReps == 1 { return weightKg }
        return weightKg * (1.0 + Double(actualReps) / 30.0)
    }
}

/// Persistent singleton user preferences.
@Model
public final class AppPreferences {
    public var id: String = "default"
    public var weightUnitRaw: String = WeightUnit.lb.rawValue
    public var defaultRestSeconds: Int = 90
    public var themeModeRaw: String = ThemeMode.dark.rawValue
    public var hapticsEnabled: Bool = true
    public var soundEnabled: Bool = false
    public var notificationsEnabled: Bool = true
    public var liveActivityEnabled: Bool = true
    public var keepScreenAwakeDuringWorkout: Bool = true
    public var hasSeededInitialData: Bool = false
    public var weeklyWorkoutGoal: Int = 4
    public var defaultTargetDurationMinutes: Int?

    public init(
        id: String = "default",
        weightUnit: WeightUnit = .lb,
        defaultRestSeconds: Int = 90,
        themeMode: ThemeMode = .dark,
        hapticsEnabled: Bool = true,
        soundEnabled: Bool = false,
        notificationsEnabled: Bool = true,
        liveActivityEnabled: Bool = true,
        keepScreenAwakeDuringWorkout: Bool = true,
        hasSeededInitialData: Bool = false,
        weeklyWorkoutGoal: Int = 4,
        defaultTargetDurationMinutes: Int? = 60
    ) {
        self.id = id
        self.weightUnitRaw = weightUnit.rawValue
        self.defaultRestSeconds = max(0, defaultRestSeconds)
        self.themeModeRaw = themeMode.rawValue
        self.hapticsEnabled = hapticsEnabled
        self.soundEnabled = soundEnabled
        self.notificationsEnabled = notificationsEnabled
        self.liveActivityEnabled = liveActivityEnabled
        self.keepScreenAwakeDuringWorkout = keepScreenAwakeDuringWorkout
        self.hasSeededInitialData = hasSeededInitialData
        self.weeklyWorkoutGoal = max(1, min(14, weeklyWorkoutGoal))
        self.defaultTargetDurationMinutes = defaultTargetDurationMinutes
    }

    public var weightUnit: WeightUnit {
        get { WeightUnit(rawValue: weightUnitRaw) ?? .lb }
        set { weightUnitRaw = newValue.rawValue }
    }

    public var themeMode: ThemeMode {
        get { ThemeMode(rawValue: themeModeRaw) ?? .dark }
        set { themeModeRaw = newValue.rawValue }
    }
}

public enum IronlineSchema {
    public static let allModels: [any PersistentModel.Type] = [
        Exercise.self,
        WorkoutSplit.self,
        WorkoutDay.self,
        RoutineExercise.self,
        WorkoutSession.self,
        SessionExercise.self,
        LoggedSet.self,
        AppPreferences.self
    ]

    public static func makeContainer(inMemory: Bool = false) throws -> ModelContainer {
        let schema = Schema(allModels)
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: inMemory)
        return try ModelContainer(for: schema, configurations: [config])
    }
}
