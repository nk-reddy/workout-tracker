import Foundation

#if canImport(ActivityKit) && os(iOS)
import ActivityKit
#endif

@MainActor
public final class LiveActivityService {
    public static let shared = LiveActivityService()

    private init() {}

    public func startOrUpdate(session: WorkoutSession, enabled: Bool) {
        #if canImport(ActivityKit) && os(iOS)
        guard enabled else {
            end()
            return
        }

        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            return
        }

        guard session.status == .active,
              session.timerStatus == .running || session.timerStatus == .paused else {
            end()
            return
        }

        let state = makeContentState(from: session)
        let staleDate: Date? = state.isPaused ? nil : state.endDate.addingTimeInterval(60)
        let content = ActivityContent(state: state, staleDate: staleDate)
        let targetSessionID = session.id.uuidString

        let existing = Activity<RestTimerAttributes>.activities
        if let matching = existing.first(where: { $0.attributes.sessionID == targetSessionID }) {
            for other in existing where other.id != matching.id {
                Task { await other.end(nil, dismissalPolicy: .immediate) }
            }
            Task {
                await matching.update(content)
            }
            return
        }

        for other in existing {
            Task { await other.end(nil, dismissalPolicy: .immediate) }
        }

        let attributes = RestTimerAttributes(sessionID: targetSessionID)
        do {
            _ = try Activity<RestTimerAttributes>.request(
                attributes: attributes,
                content: content,
                pushType: nil
            )
        } catch {
            // Gracefully ignore Live Activity errors on unsupported/restricted environments.
        }
        #endif
    }

    public func end() {
        #if canImport(ActivityKit) && os(iOS)
        let activities = Activity<RestTimerAttributes>.activities
        guard !activities.isEmpty else { return }
        for activity in activities {
            Task {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
        #endif
    }

    #if canImport(ActivityKit) && os(iOS)
    private func makeContentState(from session: WorkoutSession) -> RestTimerAttributes.ContentState {
        let now = Date()
        let isPaused = session.timerStatus == .paused
        let totalDuration = max(1, session.timerDurationSeconds)
        let pausedRemaining = isPaused
            ? max(0, session.timerPausedRemainingSeconds ?? totalDuration)
            : nil

        let endDate: Date
        if isPaused {
            endDate = now.addingTimeInterval(TimeInterval(pausedRemaining ?? 0))
        } else if let timerEndsAt = session.timerEndsAt {
            endDate = timerEndsAt
        } else {
            endDate = now.addingTimeInterval(TimeInterval(totalDuration))
        }

        let trimmedTimerExercise = session.timerExerciseName?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let fallbackExercise = session.sortedExercises
            .first(where: { !$0.isSkipped && $0.completedSetCount < $0.sets.count })?
            .exerciseNameSnapshot
        let exerciseName: String
        if let trimmedTimerExercise, !trimmedTimerExercise.isEmpty {
            exerciseName = trimmedTimerExercise
        } else if let fallbackExercise, !fallbackExercise.isEmpty {
            exerciseName = fallbackExercise
        } else {
            exerciseName = "Next Set"
        }

        let workoutName = session.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "Workout"
            : session.name

        return RestTimerAttributes.ContentState(
            endDate: endDate,
            totalDurationSeconds: totalDuration,
            pausedRemainingSeconds: pausedRemaining,
            isPaused: isPaused,
            exerciseName: exerciseName,
            workoutName: workoutName,
            completedSets: session.completedSetCount,
            totalSets: session.totalSetCount
        )
    }
    #endif
}
