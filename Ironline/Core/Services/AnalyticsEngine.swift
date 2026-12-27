import Foundation

public struct PreviousSetPerformance: Equatable, Sendable {
    public var weightKg: Double
    public var reps: Int
    public var setNumber: Int
    public var date: Date

    public init(weightKg: Double, reps: Int, setNumber: Int, date: Date) {
        self.weightKg = weightKg
        self.reps = reps
        self.setNumber = setNumber
        self.date = date
    }
}

public struct ExercisePriorRecords: Equatable, Sendable {
    public var heaviestWeightKg: Double
    public var bestEstimatedOneRMKg: Double
    public var maxReps: Int
    public var bestSetVolumeKg: Double
    public var hasPriorHistory: Bool

    public init(
        heaviestWeightKg: Double = 0,
        bestEstimatedOneRMKg: Double = 0,
        maxReps: Int = 0,
        bestSetVolumeKg: Double = 0,
        hasPriorHistory: Bool = false
    ) {
        self.heaviestWeightKg = heaviestWeightKg
        self.bestEstimatedOneRMKg = bestEstimatedOneRMKg
        self.maxReps = maxReps
        self.bestSetVolumeKg = bestSetVolumeKg
        self.hasPriorHistory = hasPriorHistory
    }
}

public struct ExercisePRSummary: Identifiable, Equatable, Sendable {
    public var id: UUID { exerciseID }
    public var exerciseID: UUID
    public var exerciseName: String
    public var muscleGroup: MuscleGroup
    public var equipment: Equipment
    public var heaviestWeightKg: Double
    public var heaviestWeightDate: Date
    public var bestEstimatedOneRMKg: Double
    public var bestEstimatedOneRMDate: Date
    public var maxReps: Int
    public var maxRepsWeightKg: Double
    public var maxRepsDate: Date
    public var bestSetVolumeKg: Double
    public var bestSetVolumeDate: Date
    public var bestSessionVolumeKg: Double
    public var bestSessionVolumeDate: Date
    public var totalCompletedSets: Int
    public var lastPerformedDate: Date
}

public struct ExerciseHistoryPoint: Identifiable, Equatable, Sendable {
    public struct SetRecord: Identifiable, Equatable, Sendable {
        public var id: UUID
        public var setNumber: Int
        public var setType: SetType
        public var weightKg: Double
        public var actualReps: Int
        public var volumeKg: Double
        public var estimatedOneRMKg: Double
        public var achievedPRTypes: [PRType]
    }

    public var id: UUID { sessionID }
    public var sessionID: UUID
    public var sessionName: String
    public var date: Date
    public var topWeightKg: Double
    public var bestEstimatedOneRMKg: Double
    public var totalVolumeKg: Double
    public var totalReps: Int
    public var maxReps: Int
    public var completedWorkingSetCount: Int
    public var sets: [SetRecord]
}

public struct MuscleGroupVolume: Identifiable, Equatable, Sendable {
    public var id: String { muscleGroup.rawValue }
    public var muscleGroup: MuscleGroup
    public var totalSets: Int
    public var totalVolumeKg: Double
}

public struct PeriodConsistencyPoint: Identifiable, Equatable, Sendable {
    public var id: String
    public var label: String
    public var periodStart: Date
    public var workoutCount: Int
    public var totalVolumeKg: Double
    public var totalDurationSeconds: Int
}

public struct SessionComparison: Equatable, Sendable {
    public var previousSessionID: UUID
    public var previousSessionName: String
    public var previousDate: Date
    public var volumeDeltaKg: Double
    public var volumeDeltaPercent: Double?
    public var durationDeltaSeconds: Int
    public var repsDelta: Int
    public var setsDelta: Int
}

public enum AnalyticsEngine {
    private static let prEpsilon: Double = 0.0001

    public static func previousPerformance(
        for exerciseID: UUID,
        excludingSessionID: UUID? = nil,
        sessions: [WorkoutSession]
    ) -> [Int: PreviousSetPerformance] {
        let candidates = completedSessions(from: sessions, excluding: excludingSessionID)
            .sorted { sessionDate($0) > sessionDate($1) }

        for session in candidates {
            let matchingSets = session.exercises
                .filter { $0.exerciseID == exerciseID }
                .flatMap(\.sortedSets)
                .filter { $0.isCompleted && $0.setType != .warmup && $0.actualReps > 0 }

            guard !matchingSets.isEmpty else { continue }

            let date = sessionDate(session)
            var result: [Int: PreviousSetPerformance] = [:]
            for (index, set) in matchingSets.enumerated() {
                let key = index + 1
                result[key] = PreviousSetPerformance(
                    weightKg: set.weightKg,
                    reps: set.actualReps,
                    setNumber: key,
                    date: date
                )
            }
            return result
        }

        return [:]
    }

    public static func bestPriorRecords(
        for exerciseID: UUID,
        excludingSessionID: UUID? = nil,
        sessions: [WorkoutSession]
    ) -> ExercisePriorRecords {
        var records = ExercisePriorRecords()

        for session in completedSessions(from: sessions, excluding: excludingSessionID) {
            for exercise in session.exercises where exercise.exerciseID == exerciseID {
                for set in exercise.sets where set.isCompleted && set.setType != .warmup && set.actualReps > 0 {
                    records.hasPriorHistory = true
                    if set.weightKg > records.heaviestWeightKg {
                        records.heaviestWeightKg = set.weightKg
                    }
                    let e1rm = set.estimatedOneRMKg
                    if e1rm > records.bestEstimatedOneRMKg {
                        records.bestEstimatedOneRMKg = e1rm
                    }
                    if set.actualReps > records.maxReps {
                        records.maxReps = set.actualReps
                    }
                    let vol = set.volumeKg
                    if vol > records.bestSetVolumeKg {
                        records.bestSetVolumeKg = vol
                    }
                }
            }
        }

        return records
    }

    public static func detectPRs(
        for set: LoggedSet,
        exerciseID: UUID,
        excludingSessionID: UUID? = nil,
        priorCompletedSessions: [WorkoutSession],
        earlierSetsInSession: [LoggedSet] = []
    ) -> [PRType] {
        guard set.setType != .warmup, set.actualReps > 0 else { return [] }

        var records = bestPriorRecords(
            for: exerciseID,
            excludingSessionID: excludingSessionID,
            sessions: priorCompletedSessions
        )

        for earlier in earlierSetsInSession where earlier.id != set.id && earlier.isCompleted && earlier.setType != .warmup && earlier.actualReps > 0 {
            records.hasPriorHistory = true
            if earlier.weightKg > records.heaviestWeightKg {
                records.heaviestWeightKg = earlier.weightKg
            }
            let e1rm = earlier.estimatedOneRMKg
            if e1rm > records.bestEstimatedOneRMKg {
                records.bestEstimatedOneRMKg = e1rm
            }
            if earlier.actualReps > records.maxReps {
                records.maxReps = earlier.actualReps
            }
            let vol = earlier.volumeKg
            if vol > records.bestSetVolumeKg {
                records.bestSetVolumeKg = vol
            }
        }

        guard records.hasPriorHistory else { return [] }

        var achieved: [PRType] = []
        if set.weightKg > 0 && set.weightKg > records.heaviestWeightKg + prEpsilon {
            achieved.append(.heaviestWeight)
        }
        if set.estimatedOneRMKg > 0 && set.estimatedOneRMKg > records.bestEstimatedOneRMKg + prEpsilon {
            achieved.append(.estimatedOneRM)
        }
        if set.actualReps > records.maxReps {
            achieved.append(.maxReps)
        }
        if set.volumeKg > 0 && set.volumeKg > records.bestSetVolumeKg + prEpsilon {
            achieved.append(.bestVolume)
        }
        return achieved
    }

    @discardableResult
    public static func evaluateAndStampPRs(
        for session: WorkoutSession,
        history: [WorkoutSession]
    ) -> [PRType] {
        let priorSessions = completedSessions(from: history, excluding: session.id)
        var discovered: [PRType] = []
        var earlierByExercise: [UUID: [LoggedSet]] = [:]

        var allPairs: [(exerciseID: UUID, sortOrder: Int, set: LoggedSet)] = []
        for exercise in session.exercises {
            for set in exercise.sortedSets {
                if !set.isCompleted || set.setType == .warmup || set.actualReps <= 0 {
                    set.achievedPRTypes = []
                } else {
                    allPairs.append((exerciseID: exercise.exerciseID, sortOrder: exercise.sortOrder, set: set))
                }
            }
        }

        allPairs.sort { lhs, rhs in
            let lDate = lhs.set.completedAt ?? .distantFuture
            let rDate = rhs.set.completedAt ?? .distantFuture
            if lDate != rDate { return lDate < rDate }
            if lhs.sortOrder != rhs.sortOrder { return lhs.sortOrder < rhs.sortOrder }
            return lhs.set.setNumber < rhs.set.setNumber
        }

        for pair in allPairs {
            let earlier = earlierByExercise[pair.exerciseID] ?? []
            let prs = detectPRs(
                for: pair.set,
                exerciseID: pair.exerciseID,
                excludingSessionID: session.id,
                priorCompletedSessions: priorSessions,
                earlierSetsInSession: earlier
            )
            pair.set.achievedPRTypes = prs
            for pr in prs where !discovered.contains(pr) {
                discovered.append(pr)
            }
            earlierByExercise[pair.exerciseID, default: []].append(pair.set)
        }

        return discovered
    }

    public static func exercisePRSummaries(from sessions: [WorkoutSession]) -> [ExercisePRSummary] {
        struct Accumulator {
            var exerciseID: UUID
            var exerciseName: String
            var muscleGroup: MuscleGroup
            var equipment: Equipment
            var heaviestWeightKg: Double = 0
            var heaviestWeightDate: Date = .distantPast
            var bestEstimatedOneRMKg: Double = 0
            var bestEstimatedOneRMDate: Date = .distantPast
            var maxReps: Int = 0
            var maxRepsWeightKg: Double = 0
            var maxRepsDate: Date = .distantPast
            var bestSetVolumeKg: Double = 0
            var bestSetVolumeDate: Date = .distantPast
            var bestSessionVolumeKg: Double = 0
            var bestSessionVolumeDate: Date = .distantPast
            var totalCompletedSets: Int = 0
            var lastPerformedDate: Date = .distantPast
        }

        var map: [UUID: Accumulator] = [:]

        for session in completedSessions(from: sessions) {
            let date = sessionDate(session)
            var perExerciseSessionVolume: [UUID: Double] = [:]

            for exercise in session.exercises {
                let validSets = exercise.sets.filter { $0.isCompleted && $0.setType != .warmup && $0.actualReps > 0 }
                guard !validSets.isEmpty else { continue }

                var acc = map[exercise.exerciseID] ?? Accumulator(
                    exerciseID: exercise.exerciseID,
                    exerciseName: exercise.exerciseNameSnapshot,
                    muscleGroup: exercise.muscleGroup,
                    equipment: exercise.equipment
                )

                if date >= acc.lastPerformedDate {
                    acc.lastPerformedDate = date
                    acc.exerciseName = exercise.exerciseNameSnapshot
                    acc.muscleGroup = exercise.muscleGroup
                    acc.equipment = exercise.equipment
                }

                for set in validSets {
                    acc.totalCompletedSets += 1
                    let setVol = set.volumeKg
                    perExerciseSessionVolume[exercise.exerciseID, default: 0] += setVol

                    if set.weightKg > acc.heaviestWeightKg || (abs(set.weightKg - acc.heaviestWeightKg) <= prEpsilon && date > acc.heaviestWeightDate) {
                        acc.heaviestWeightKg = set.weightKg
                        acc.heaviestWeightDate = date
                    }

                    let e1rm = set.estimatedOneRMKg
                    if e1rm > acc.bestEstimatedOneRMKg || (abs(e1rm - acc.bestEstimatedOneRMKg) <= prEpsilon && date > acc.bestEstimatedOneRMDate) {
                        acc.bestEstimatedOneRMKg = e1rm
                        acc.bestEstimatedOneRMDate = date
                    }

                    if set.actualReps > acc.maxReps || (set.actualReps == acc.maxReps && set.weightKg > acc.maxRepsWeightKg) {
                        acc.maxReps = set.actualReps
                        acc.maxRepsWeightKg = set.weightKg
                        acc.maxRepsDate = date
                    }

                    if setVol > acc.bestSetVolumeKg || (abs(setVol - acc.bestSetVolumeKg) <= prEpsilon && date > acc.bestSetVolumeDate) {
                        acc.bestSetVolumeKg = setVol
                        acc.bestSetVolumeDate = date
                    }
                }

                map[exercise.exerciseID] = acc
            }

            for (exerciseID, sessionVolume) in perExerciseSessionVolume {
                guard var acc = map[exerciseID] else { continue }
                if sessionVolume > acc.bestSessionVolumeKg || (abs(sessionVolume - acc.bestSessionVolumeKg) <= prEpsilon && date > acc.bestSessionVolumeDate) {
                    acc.bestSessionVolumeKg = sessionVolume
                    acc.bestSessionVolumeDate = date
                    map[exerciseID] = acc
                }
            }
        }

        return map.values.map { acc in
            ExercisePRSummary(
                exerciseID: acc.exerciseID,
                exerciseName: acc.exerciseName,
                muscleGroup: acc.muscleGroup,
                equipment: acc.equipment,
                heaviestWeightKg: acc.heaviestWeightKg,
                heaviestWeightDate: acc.heaviestWeightDate,
                bestEstimatedOneRMKg: acc.bestEstimatedOneRMKg,
                bestEstimatedOneRMDate: acc.bestEstimatedOneRMDate,
                maxReps: acc.maxReps,
                maxRepsWeightKg: acc.maxRepsWeightKg,
                maxRepsDate: acc.maxRepsDate,
                bestSetVolumeKg: acc.bestSetVolumeKg,
                bestSetVolumeDate: acc.bestSetVolumeDate,
                bestSessionVolumeKg: acc.bestSessionVolumeKg,
                bestSessionVolumeDate: acc.bestSessionVolumeDate,
                totalCompletedSets: acc.totalCompletedSets,
                lastPerformedDate: acc.lastPerformedDate
            )
        }
        .sorted {
            if $0.lastPerformedDate != $1.lastPerformedDate {
                return $0.lastPerformedDate > $1.lastPerformedDate
            }
            return $0.exerciseName.localizedCaseInsensitiveCompare($1.exerciseName) == .orderedAscending
        }
    }

    public static func exerciseHistory(
        for exerciseID: UUID,
        from sessions: [WorkoutSession]
    ) -> [ExerciseHistoryPoint] {
        var points: [ExerciseHistoryPoint] = []

        for session in completedSessions(from: sessions) {
            let matchingExercises = session.exercises.filter { $0.exerciseID == exerciseID }
            guard !matchingExercises.isEmpty else { continue }

            let allCompletedSets = matchingExercises
                .flatMap(\.sortedSets)
                .filter(\.isCompleted)
            let workingSets = allCompletedSets.filter { $0.setType != .warmup && $0.actualReps > 0 }
            guard !workingSets.isEmpty else { continue }

            let topWeight = workingSets.map(\.weightKg).max() ?? 0
            let bestE1RM = workingSets.map(\.estimatedOneRMKg).max() ?? 0
            let totalVolume = workingSets.reduce(0) { $0 + $1.volumeKg }
            let totalReps = workingSets.reduce(0) { $0 + $1.actualReps }
            let maxReps = workingSets.map(\.actualReps).max() ?? 0

            let setRecords = allCompletedSets.map { set in
                ExerciseHistoryPoint.SetRecord(
                    id: set.id,
                    setNumber: set.setNumber,
                    setType: set.setType,
                    weightKg: set.weightKg,
                    actualReps: set.actualReps,
                    volumeKg: set.setType == .warmup ? 0 : set.volumeKg,
                    estimatedOneRMKg: set.setType == .warmup ? 0 : set.estimatedOneRMKg,
                    achievedPRTypes: set.achievedPRTypes
                )
            }

            points.append(
                ExerciseHistoryPoint(
                    sessionID: session.id,
                    sessionName: session.name,
                    date: sessionDate(session),
                    topWeightKg: topWeight,
                    bestEstimatedOneRMKg: bestE1RM,
                    totalVolumeKg: totalVolume,
                    totalReps: totalReps,
                    maxReps: maxReps,
                    completedWorkingSetCount: workingSets.count,
                    sets: setRecords
                )
            )
        }

        return points.sorted { $0.date < $1.date }
    }

    public static func muscleGroupSets(
        from sessions: [WorkoutSession],
        since: Date? = nil
    ) -> [MuscleGroupVolume] {
        var counts: [MuscleGroup: (sets: Int, volume: Double)] = [:]

        for session in completedSessions(from: sessions) {
            let date = sessionDate(session)
            if let since, date < since { continue }

            for exercise in session.exercises {
                let validSets = exercise.sets.filter { $0.isCompleted && $0.setType != .warmup }
                guard !validSets.isEmpty else { continue }
                let vol = validSets.reduce(0) { $0 + $1.volumeKg }
                let current = counts[exercise.muscleGroup] ?? (0, 0)
                counts[exercise.muscleGroup] = (current.sets + validSets.count, current.volume + vol)
            }
        }

        return counts.map { group, stats in
            MuscleGroupVolume(muscleGroup: group, totalSets: stats.sets, totalVolumeKg: stats.volume)
        }
        .sorted {
            if $0.totalSets != $1.totalSets { return $0.totalSets > $1.totalSets }
            if $0.totalVolumeKg != $1.totalVolumeKg { return $0.totalVolumeKg > $1.totalVolumeKg }
            return $0.muscleGroup.rawValue < $1.muscleGroup.rawValue
        }
    }

    public static func weeklyConsistency(
        from sessions: [WorkoutSession],
        weeks: Int = 8,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> [PeriodConsistencyPoint] {
        let count = max(1, weeks)
        let currentWeekInterval = calendar.dateInterval(of: .weekOfYear, for: now)
        let currentWeekStart = currentWeekInterval?.start ?? calendar.startOfDay(for: now)
        let completed = completedSessions(from: sessions)

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = calendar
        formatter.dateFormat = "M/d"

        return (0..<count).reversed().compactMap { offset -> PeriodConsistencyPoint? in
            guard let start = calendar.date(byAdding: .weekOfYear, value: -offset, to: currentWeekStart),
                  let end = calendar.date(byAdding: .weekOfYear, value: 1, to: start) else {
                return nil
            }
            let matching = completed.filter {
                let date = sessionDate($0)
                return date >= start && date < end
            }
            let totalVolume = matching.reduce(0) { $0 + $1.totalVolumeKg }
            let totalDuration = matching.reduce(0) { $0 + $1.durationSeconds() }
            let label = formatter.string(from: start)
            return PeriodConsistencyPoint(
                id: "w-\(Int(start.timeIntervalSince1970))",
                label: label,
                periodStart: start,
                workoutCount: matching.count,
                totalVolumeKg: totalVolume,
                totalDurationSeconds: totalDuration
            )
        }
    }

    public static func monthlyConsistency(
        from sessions: [WorkoutSession],
        months: Int = 6,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> [PeriodConsistencyPoint] {
        let count = max(1, months)
        let currentMonthInterval = calendar.dateInterval(of: .month, for: now)
        let currentMonthStart = currentMonthInterval?.start ?? calendar.startOfDay(for: now)
        let completed = completedSessions(from: sessions)

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = calendar
        formatter.dateFormat = "MMM"

        return (0..<count).reversed().compactMap { offset -> PeriodConsistencyPoint? in
            guard let start = calendar.date(byAdding: .month, value: -offset, to: currentMonthStart),
                  let end = calendar.date(byAdding: .month, value: 1, to: start) else {
                return nil
            }
            let matching = completed.filter {
                let date = sessionDate($0)
                return date >= start && date < end
            }
            let totalVolume = matching.reduce(0) { $0 + $1.totalVolumeKg }
            let totalDuration = matching.reduce(0) { $0 + $1.durationSeconds() }
            let label = formatter.string(from: start)
            return PeriodConsistencyPoint(
                id: "m-\(Int(start.timeIntervalSince1970))",
                label: label,
                periodStart: start,
                workoutCount: matching.count,
                totalVolumeKg: totalVolume,
                totalDurationSeconds: totalDuration
            )
        }
    }

    public static func workoutDayKeys(
        from sessions: [WorkoutSession],
        calendar: Calendar = .current
    ) -> Set<DateComponents> {
        var keys: Set<DateComponents> = []
        for session in completedSessions(from: sessions) {
            let components = calendar.dateComponents([.year, .month, .day], from: sessionDate(session))
            keys.insert(components)
        }
        return keys
    }

    public static func compare(
        session: WorkoutSession,
        against sessions: [WorkoutSession]
    ) -> SessionComparison? {
        let currentDate = sessionDate(session)
        let normalizedName = session.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        let candidates = completedSessions(from: sessions, excluding: session.id)
            .filter { sessionDate($0) <= currentDate }
            .sorted { sessionDate($0) > sessionDate($1) }

        let previous: WorkoutSession?
        if let sourceDayID = session.sourceDayID {
            previous = candidates.first(where: { $0.sourceDayID == sourceDayID })
                ?? candidates.first(where: {
                    $0.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == normalizedName
                })
        } else {
            previous = candidates.first(where: {
                $0.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == normalizedName
            })
        }

        guard let prev = previous else { return nil }

        let currentVol = session.totalVolumeKg
        let prevVol = prev.totalVolumeKg
        let deltaVol = currentVol - prevVol
        let deltaPct: Double? = prevVol > 0 ? (deltaVol / prevVol) * 100.0 : nil

        return SessionComparison(
            previousSessionID: prev.id,
            previousSessionName: prev.name,
            previousDate: sessionDate(prev),
            volumeDeltaKg: deltaVol,
            volumeDeltaPercent: deltaPct,
            durationDeltaSeconds: session.durationSeconds() - prev.durationSeconds(),
            repsDelta: session.totalReps - prev.totalReps,
            setsDelta: session.completedSetCount - prev.completedSetCount
        )
    }

    public static func currentStreakWeeks(
        from sessions: [WorkoutSession],
        weeklyGoal: Int,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> Int {
        let goal = max(1, weeklyGoal)
        let completed = completedSessions(from: sessions)
        guard !completed.isEmpty else { return 0 }

        guard let currentWeekStart = calendar.dateInterval(of: .weekOfYear, for: now)?.start else {
            return 0
        }

        func countInWeek(starting weekStart: Date) -> Int {
            guard let weekEnd = calendar.date(byAdding: .weekOfYear, value: 1, to: weekStart) else { return 0 }
            return completed.filter {
                let d = sessionDate($0)
                return d >= weekStart && d < weekEnd
            }.count
        }

        var streak = 0
        var weekOffset = 0

        if countInWeek(starting: currentWeekStart) < goal {
            weekOffset = 1
        }

        while weekOffset < 520 {
            guard let weekStart = calendar.date(byAdding: .weekOfYear, value: -weekOffset, to: currentWeekStart) else {
                break
            }
            if countInWeek(starting: weekStart) >= goal {
                streak += 1
                weekOffset += 1
            } else {
                break
            }
        }

        return streak
    }

    public static func completedThisWeek(
        from sessions: [WorkoutSession],
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> Int {
        guard let weekInterval = calendar.dateInterval(of: .weekOfYear, for: now) else {
            return 0
        }
        return completedSessions(from: sessions).filter {
            let date = sessionDate($0)
            return date >= weekInterval.start && date < weekInterval.end
        }.count
    }

    private static func completedSessions(
        from sessions: [WorkoutSession],
        excluding excludedID: UUID? = nil
    ) -> [WorkoutSession] {
        sessions.filter { $0.status == .completed && $0.id != excludedID }
    }

    private static func sessionDate(_ session: WorkoutSession) -> Date {
        session.finishedAt ?? session.startedAt
    }
}
