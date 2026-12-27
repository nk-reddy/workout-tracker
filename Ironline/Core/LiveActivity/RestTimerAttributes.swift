import Foundation

#if canImport(ActivityKit)
import ActivityKit

public struct RestTimerAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        public var endDate: Date
        public var totalDurationSeconds: Int
        public var pausedRemainingSeconds: Int?
        public var isPaused: Bool
        public var exerciseName: String
        public var workoutName: String
        public var completedSets: Int
        public var totalSets: Int

        public init(
            endDate: Date,
            totalDurationSeconds: Int,
            pausedRemainingSeconds: Int? = nil,
            isPaused: Bool = false,
            exerciseName: String,
            workoutName: String,
            completedSets: Int,
            totalSets: Int
        ) {
            self.endDate = endDate
            self.totalDurationSeconds = totalDurationSeconds
            self.pausedRemainingSeconds = pausedRemainingSeconds
            self.isPaused = isPaused
            self.exerciseName = exerciseName
            self.workoutName = workoutName
            self.completedSets = completedSets
            self.totalSets = totalSets
        }
    }

    public var sessionID: String

    public init(sessionID: String) {
        self.sessionID = sessionID
    }
}
#endif
