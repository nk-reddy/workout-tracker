import Foundation

public struct BackupPayload: Codable, Sendable {
    public static let currentSchemaVersion = 1

    public var schemaVersion: Int
    public var exportedAt: Date
    public var appName: String
    public var preferences: PreferencesDTO?
    public var exercises: [ExerciseDTO]
    public var splits: [WorkoutSplitDTO]
    public var sessions: [WorkoutSessionDTO]

    public init(
        schemaVersion: Int = BackupPayload.currentSchemaVersion,
        exportedAt: Date = Date(),
        appName: String = "Ironline",
        preferences: PreferencesDTO? = nil,
        exercises: [ExerciseDTO],
        splits: [WorkoutSplitDTO],
        sessions: [WorkoutSessionDTO]
    ) {
        self.schemaVersion = schemaVersion
        self.exportedAt = exportedAt
        self.appName = appName
        self.preferences = preferences
        self.exercises = exercises
        self.splits = splits
        self.sessions = sessions
    }
}

public struct PreferencesDTO: Codable, Sendable {
    public var weightUnit: WeightUnit
    public var defaultRestSeconds: Int
    public var themeMode: ThemeMode
    public var hapticsEnabled: Bool
    public var soundEnabled: Bool
    public var notificationsEnabled: Bool
    public var liveActivityEnabled: Bool
    public var keepScreenAwakeDuringWorkout: Bool
    public var weeklyWorkoutGoal: Int
    public var defaultTargetDurationMinutes: Int?
}

public struct ExerciseDTO: Codable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    public var muscleGroup: MuscleGroup
    public var secondaryMuscles: [MuscleGroup]
    public var equipment: Equipment
    public var instructions: String
    public var defaultRestSeconds: Int
    public var isCustom: Bool
    public var isArchived: Bool
    public var createdAt: Date
}

public struct WorkoutSplitDTO: Codable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    public var splitDescription: String
    public var isActive: Bool
    public var sortOrder: Int
    public var createdAt: Date
    public var updatedAt: Date
    public var days: [WorkoutDayDTO]
}

public struct WorkoutDayDTO: Codable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    public var notes: String
    public var targetDurationMinutes: Int?
    public var scheduledWeekdays: [Weekday]
    public var sortOrder: Int
    public var createdAt: Date
    public var updatedAt: Date
    public var exercises: [RoutineExerciseDTO]
}

public struct RoutineExerciseDTO: Codable, Sendable, Identifiable {
    public var id: UUID
    public var exerciseID: UUID
    public var exerciseNameSnapshot: String
    public var muscleGroup: MuscleGroup
    public var equipment: Equipment
    public var sortOrder: Int
    public var targetSets: Int
    public var targetRepsMin: Int
    public var targetRepsMax: Int
    public var targetWeightKg: Double?
    public var restSeconds: Int
    public var notes: String
}

public struct WorkoutSessionDTO: Codable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    public var sourceSplitID: UUID?
    public var sourceSplitNameSnapshot: String?
    public var sourceDayID: UUID?
    public var sourceDayNameSnapshot: String?
    public var startedAt: Date
    public var finishedAt: Date?
    public var targetDurationMinutes: Int?
    public var accumulatedRestSeconds: Int
    public var notes: String
    public var status: SessionStatus
    public var exercises: [SessionExerciseDTO]
}

public struct SessionExerciseDTO: Codable, Sendable, Identifiable {
    public var id: UUID
    public var exerciseID: UUID
    public var exerciseNameSnapshot: String
    public var muscleGroup: MuscleGroup
    public var equipment: Equipment
    public var sortOrder: Int
    public var restSeconds: Int
    public var notes: String
    public var isSkipped: Bool
    public var substitutedFromName: String?
    public var sets: [LoggedSetDTO]
}

public struct LoggedSetDTO: Codable, Sendable, Identifiable {
    public var id: UUID
    public var setNumber: Int
    public var setType: SetType
    public var weightKg: Double
    public var targetReps: Int
    public var actualReps: Int
    public var isCompleted: Bool
    public var completedAt: Date?
    public var previousWeightKg: Double?
    public var previousReps: Int?
    public var notes: String
    public var achievedPRTypes: [PRType]
}

/// Snapshot of a rest timer derived purely from persisted timestamps.
public struct RestTimerSnapshot: Equatable, Sendable {
    public var status: TimerStatus
    public var totalDurationSeconds: Int
    public var remainingSeconds: Int
    public var elapsedSeconds: Int
    public var progress: Double
    public var endDate: Date?
    public var exerciseName: String?
    public var exerciseID: UUID?

    public init(
        status: TimerStatus = .idle,
        totalDurationSeconds: Int = 90,
        remainingSeconds: Int = 0,
        elapsedSeconds: Int = 0,
        progress: Double = 0,
        endDate: Date? = nil,
        exerciseName: String? = nil,
        exerciseID: UUID? = nil
    ) {
        self.status = status
        self.totalDurationSeconds = totalDurationSeconds
        self.remainingSeconds = remainingSeconds
        self.elapsedSeconds = elapsedSeconds
        self.progress = progress
        self.endDate = endDate
        self.exerciseName = exerciseName
        self.exerciseID = exerciseID
    }

    public var isActive: Bool {
        status == .running || status == .paused
    }
}

/// Informational workout pacing breakdown.
public struct WorkoutPacingSnapshot: Equatable, Sendable {
    public var elapsedSeconds: Int
    public var totalRestSeconds: Int
    public var activeTimeSeconds: Int
    public var completedSets: Int
    public var totalSets: Int
    public var remainingSets: Int
    public var completedExercises: Int
    public var totalExercises: Int
    public var remainingExercises: Int
    public var estimatedRemainingSeconds: Int
    public var targetDurationSeconds: Int?
    /// Positive = ahead of target, negative = past target (purely informational).
    public var deltaFromTargetSeconds: Int?
    public var progressFraction: Double
    public var averageSetCycleSeconds: Int

    public var estimatedFinishDate: Date {
        Date().addingTimeInterval(TimeInterval(max(0, estimatedRemainingSeconds)))
    }
}
