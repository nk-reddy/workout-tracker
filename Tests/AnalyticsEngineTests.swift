import Foundation

func registerAnalyticsEngineTests(_ runner: TestRunner) {
    let suite = "AnalyticsEngine"

    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    calendar.firstWeekday = 2 // Monday

    let benchID = UUID()
    let squatID = UUID()
    let rowID = UUID()
    let dayID = UUID()

    let baseDate = calendar.date(from: DateComponents(year: 2025, month: 3, day: 10, hour: 12))! // Monday

    func daysAgo(_ days: Int) -> Date {
        calendar.date(byAdding: .day, value: -days, to: baseDate)!
    }

    func makeCompletedSession(
        name: String = "Push",
        sourceDayID: UUID? = nil,
        date: Date,
        status: SessionStatus = .completed,
        exercises: [(UUID, String, MuscleGroup, [(SetType, Double, Int, Bool)])]
    ) -> WorkoutSession {
        let session = WorkoutSession(
            name: name,
            sourceDayID: sourceDayID,
            startedAt: date,
            finishedAt: status == .completed ? date.addingTimeInterval(3600) : nil,
            status: status
        )
        session.exercises = exercises.enumerated().map { idx, tuple in
            let ex = SessionExercise(
                exerciseID: tuple.0,
                exerciseNameSnapshot: tuple.1,
                muscleGroup: tuple.2,
                equipment: .barbell,
                sortOrder: idx,
                session: session
            )
            ex.sets = tuple.3.enumerated().map { sIdx, s in
                LoggedSet(
                    setNumber: sIdx + 1,
                    setType: s.0,
                    weightKg: s.1,
                    targetReps: s.2,
                    actualReps: s.2,
                    isCompleted: s.3,
                    completedAt: s.3 ? date.addingTimeInterval(Double((sIdx + 1) * 120)) : nil,
                    sessionExercise: ex
                )
            }
            return ex
        }
        return session
    }

    runner.register(suite: suite, "previousPerformance excludes warmups, active, discarded, and current session") {
        let current = makeCompletedSession(
            date: baseDate,
            status: .active,
            exercises: [(benchID, "Bench", .chest, [(.working, 120, 5, true)])]
        )
        let discarded = makeCompletedSession(
            date: daysAgo(1),
            status: .discarded,
            exercises: [(benchID, "Bench", .chest, [(.working, 200, 10, true)])]
        )
        let prior = makeCompletedSession(
            date: daysAgo(3),
            status: .completed,
            exercises: [(benchID, "Bench", .chest, [
                (.working, 80, 8, true),
                (.working, 85, 6, true),
                (.warmup, 150, 10, true) // warmup must be ignored!
            ])]
        )

        let prev = AnalyticsEngine.previousPerformance(
            for: benchID,
            excludingSessionID: current.id,
            sessions: [current, discarded, prior]
        )
        try assertEqual(prev.count, 2)
        try assertApprox(prev[1]?.weightKg ?? -1, 80.0)
        try assertApprox(prev[2]?.weightKg ?? -1, 85.0)
    }

    runner.register(suite: suite, "detectPRs identifies weight, e1RM, max reps, and volume PRs") {
        let prior = makeCompletedSession(
            date: daysAgo(7),
            exercises: [(benchID, "Bench", .chest, [(.working, 80, 8, true)])] // vol 640, e1RM = 80*(1+8/30)=101.33
        )

        let newWeight = LoggedSet(setNumber: 1, setType: .working, weightKg: 90, targetReps: 8, actualReps: 8, isCompleted: true)
        let prs = AnalyticsEngine.detectPRs(
            for: newWeight,
            exerciseID: benchID,
            excludingSessionID: nil,
            priorCompletedSessions: [prior],
            earlierSetsInSession: []
        )
        try assertTrue(prs.contains(.heaviestWeight))
        try assertTrue(prs.contains(.estimatedOneRM))
        try assertTrue(prs.contains(.bestVolume))

        // Higher reps at lighter weight triggers maxReps only
        let repSet = LoggedSet(setNumber: 2, setType: .working, weightKg: 60, targetReps: 12, actualReps: 12, isCompleted: true)
        let repPRs = AnalyticsEngine.detectPRs(
            for: repSet,
            exerciseID: benchID,
            excludingSessionID: nil,
            priorCompletedSessions: [prior],
            earlierSetsInSession: []
        )
        try assertTrue(repPRs.contains(.maxReps))
        try assertFalse(repPRs.contains(.heaviestWeight))
    }

    runner.register(suite: suite, "warm-up sets excluded from PR detection and volume") {
        let prior = makeCompletedSession(
            date: daysAgo(7),
            exercises: [(benchID, "Bench", .chest, [(.working, 80, 8, true)])]
        )
        let warmupSet = LoggedSet(setNumber: 1, setType: .warmup, weightKg: 150, targetReps: 20, actualReps: 20, isCompleted: true)
        let prs = AnalyticsEngine.detectPRs(
            for: warmupSet,
            exerciseID: benchID,
            excludingSessionID: nil,
            priorCompletedSessions: [prior],
            earlierSetsInSession: []
        )
        try assertTrue(prs.isEmpty, "warmup must never trigger PRs, got \(prs)")

        // Volume on session also excludes warmup
        let session = makeCompletedSession(
            date: baseDate,
            exercises: [(benchID, "Bench", .chest, [
                (.warmup, 100, 10, true),
                (.working, 80, 5, true)
            ])]
        )
        try assertApprox(session.totalVolumeKg, 400.0)
    }

    runner.register(suite: suite, "muscleGroupSets counts working completed sets only") {
        let s1 = makeCompletedSession(
            date: daysAgo(2),
            exercises: [
                (benchID, "Bench", .chest, [(.warmup, 40, 10, true), (.working, 80, 8, true), (.working, 80, 8, true)]),
                (rowID, "Row", .back, [(.working, 70, 10, true), (.working, 70, 10, false)]) // incomplete excluded
            ]
        )
        let old = makeCompletedSession(
            date: daysAgo(40),
            exercises: [(squatID, "Squat", .quads, [(.working, 100, 5, true)])]
        )
        let active = makeCompletedSession(
            date: baseDate,
            status: .active,
            exercises: [(benchID, "Bench", .chest, [(.working, 80, 8, true)])]
        )

        let recent = AnalyticsEngine.muscleGroupSets(from: [s1, old, active], since: daysAgo(7))
        let chestEntry = recent.first { $0.muscleGroup == .chest }
        let backEntry = recent.first { $0.muscleGroup == .back }
        let quadsEntry = recent.first { $0.muscleGroup == .quads }

        try assertEqual(chestEntry?.totalSets, 2)
        try assertEqual(backEntry?.totalSets, 1)
        try assertNil(quadsEntry)
    }

    runner.register(suite: suite, "weekly and monthly consistency") {
        let s1 = makeCompletedSession(date: baseDate, exercises: [(benchID, "Bench", .chest, [(.working, 80, 5, true)])])
        let s2 = makeCompletedSession(date: daysAgo(2), exercises: [(squatID, "Squat", .quads, [(.working, 100, 5, true)])])
        let s3 = makeCompletedSession(date: daysAgo(8), exercises: [(rowID, "Row", .back, [(.working, 70, 8, true)])])
        let discarded = makeCompletedSession(date: baseDate, status: .discarded, exercises: [(benchID, "Bench", .chest, [(.working, 80, 5, true)])])

        let weekly = AnalyticsEngine.weeklyConsistency(from: [s1, s2, s3, discarded], weeks: 4, now: baseDate, calendar: calendar)
        try assertEqual(weekly.count, 4)
        let totalWeekly = weekly.reduce(0) { $0 + $1.workoutCount }
        try assertEqual(totalWeekly, 3)

        let monthly = AnalyticsEngine.monthlyConsistency(from: [s1, s2, s3, discarded], months: 3, now: baseDate, calendar: calendar)
        try assertEqual(monthly.count, 3)
        let totalMonthly = monthly.reduce(0) { $0 + $1.workoutCount }
        try assertEqual(totalMonthly, 3)
    }

    runner.register(suite: suite, "streak calculation and completedThisWeek") {
        // Current week (starts Mon Mar 10): 1 workout on Mon Mar 10
        // Last week (Mon Mar 3 - Sun Mar 9): 2 workouts
        // Week before (Mon Feb 24 - Sun Mar 2): 2 workouts
        // 3 weeks ago: 0 workouts -> breaks streak
        let sessions = [
            makeCompletedSession(date: baseDate, exercises: []),
            makeCompletedSession(date: daysAgo(2), exercises: []),
            makeCompletedSession(date: daysAgo(5), exercises: []),
            makeCompletedSession(date: daysAgo(9), exercises: []),
            makeCompletedSession(date: daysAgo(12), exercises: [])
        ]

        let thisWeek = AnalyticsEngine.completedThisWeek(from: sessions, now: baseDate, calendar: calendar)
        try assertEqual(thisWeek, 1)

        // Goal = 2/week: prior 2 weeks hit goal (2 each), current week in progress (1) -> streak is 2
        let streak = AnalyticsEngine.currentStreakWeeks(from: sessions, weeklyGoal: 2, now: baseDate, calendar: calendar)
        try assertEqual(streak, 2)

        // Goal = 1/week: current + prior 2 weeks all hit >= 1 -> streak is 3
        let streak1 = AnalyticsEngine.currentStreakWeeks(from: sessions, weeklyGoal: 1, now: baseDate, calendar: calendar)
        try assertEqual(streak1, 3)
    }

    runner.register(suite: suite, "workoutDayKeys returns unique completed day keys") {
        let s1 = makeCompletedSession(date: baseDate, exercises: [])
        let s2 = makeCompletedSession(date: baseDate.addingTimeInterval(7200), exercises: [])
        let s3 = makeCompletedSession(date: daysAgo(3), exercises: [])
        let active = makeCompletedSession(date: daysAgo(1), status: .active, exercises: [])

        let keys = AnalyticsEngine.workoutDayKeys(from: [s1, s2, s3, active], calendar: calendar)
        try assertEqual(keys.count, 2)
    }

    runner.register(suite: suite, "compare session against previous session of same routine") {
        let prev = makeCompletedSession(
            name: "Push",
            sourceDayID: dayID,
            date: daysAgo(7),
            exercises: [(benchID, "Bench", .chest, [(.working, 80, 8, true), (.working, 80, 8, true)])] // 1280 kg, 16 reps, 2 sets
        )
        let curr = makeCompletedSession(
            name: "Push",
            sourceDayID: dayID,
            date: baseDate,
            exercises: [(benchID, "Bench", .chest, [(.working, 85, 8, true), (.working, 85, 8, true)])] // 1360 kg, 16 reps, 2 sets
        )
        let other = makeCompletedSession(
            name: "Pull",
            sourceDayID: UUID(),
            date: daysAgo(2),
            exercises: [(rowID, "Row", .back, [(.working, 70, 10, true)])]
        )

        let comparison = try assertNotNil(AnalyticsEngine.compare(session: curr, against: [prev, other, curr]))
        try assertApprox(comparison.volumeDeltaKg, 80.0, tolerance: 1e-6)
        try assertEqual(comparison.repsDelta, 0)
        try assertEqual(comparison.setsDelta, 0)
    }

    runner.register(suite: suite, "exercisePRSummaries and exerciseHistory") {
        let older = makeCompletedSession(
            date: daysAgo(10),
            exercises: [(benchID, "Bench", .chest, [(.working, 80, 8, true)])]
        )
        let newer = makeCompletedSession(
            date: daysAgo(2),
            exercises: [(benchID, "Bench", .chest, [(.warmup, 40, 10, true), (.working, 90, 5, true)])]
        )
        let summaries = AnalyticsEngine.exercisePRSummaries(from: [older, newer])
        let bench = try assertNotNil(summaries.first { $0.exerciseID == benchID })
        try assertApprox(bench.heaviestWeightKg, 90.0)
        try assertEqual(bench.maxReps, 8)
        try assertApprox(bench.bestSetVolumeKg, 640.0)

        let history = AnalyticsEngine.exerciseHistory(for: benchID, from: [newer, older])
        try assertEqual(history.count, 2)
        // Sorted chronologically (older first)
        try assertApprox(history[0].topWeightKg, 80.0)
        try assertApprox(history[1].topWeightKg, 90.0)
    }
}
