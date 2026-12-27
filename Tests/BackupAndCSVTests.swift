import Foundation
import SwiftData

func registerBackupAndCSVTests(_ runner: TestRunner) {
    let suite = "BackupAndCSV"

    func seedSampleData(into context: ModelContext) throws -> (Exercise, WorkoutSplit, WorkoutSession) {
        let prefs = AppPreferences(weightUnit: .kg, defaultRestSeconds: 120, weeklyWorkoutGoal: 5)
        context.insert(prefs)

        let bench = Exercise(
            name: "Bench Press, Barbell",
            muscleGroup: .chest,
            secondaryMuscles: [.triceps, .shoulders],
            equipment: .barbell,
            instructions: "Lower bar to chest, press up.",
            defaultRestSeconds: 120,
            isCustom: true
        )
        context.insert(bench)

        let split = WorkoutSplit(name: "Test Split", splitDescription: "My \"custom\" split")
        let day = WorkoutDay(name: "Push Day", scheduledWeekdays: [.monday, .thursday], split: split)
        let re = RoutineExercise(
            exerciseID: bench.id,
            exerciseNameSnapshot: bench.name,
            muscleGroup: .chest,
            equipment: .barbell,
            sortOrder: 0,
            targetSets: 3,
            targetRepsMin: 6,
            targetRepsMax: 8,
            targetWeightKg: 80,
            restSeconds: 120,
            workoutDay: day
        )
        day.routineExercises = [re]
        split.days = [day]
        context.insert(split)

        let session = WorkoutSession(
            name: "Push, \"Heavy\"",
            sourceSplitID: split.id,
            sourceSplitNameSnapshot: split.name,
            sourceDayID: day.id,
            sourceDayNameSnapshot: day.name,
            startedAt: Date(timeIntervalSince1970: 1_700_000_000),
            finishedAt: Date(timeIntervalSince1970: 1_700_003_600),
            notes: "Felt great, \"solid\" lockout",
            status: .completed
        )
        let se = SessionExercise(
            exerciseID: bench.id,
            exerciseNameSnapshot: bench.name,
            muscleGroup: .chest,
            equipment: .barbell,
            sortOrder: 0,
            restSeconds: 120,
            session: session
        )
        let set1 = LoggedSet(
            setNumber: 1,
            setType: .working,
            weightKg: 100.0,
            targetReps: 5,
            actualReps: 5,
            isCompleted: true,
            completedAt: Date(timeIntervalSince1970: 1_700_000_600),
            notes: "Pause rep, clean",
            achievedPRTypes: [.heaviestWeight],
            sessionExercise: se
        )
        se.sets = [set1]
        session.exercises = [se]
        context.insert(session)

        try context.save()
        return (bench, split, session)
    }

    runner.register(suite: suite, "exportJSON and restoreJSON in replace mode") {
        let srcContainer = try IronlineSchema.makeContainer(inMemory: true)
        let srcContext = ModelContext(srcContainer)
        let (bench, split, session) = try seedSampleData(into: srcContext)

        let data = try BackupService.exportJSON(context: srcContext)
        try assertTrue(data.count > 0)

        // Restore into a container that already has unrelated data -> replace must wipe it
        let dstContainer = try IronlineSchema.makeContainer(inMemory: true)
        let dstContext = ModelContext(dstContainer)
        dstContext.insert(Exercise(name: "Stale Exercise", muscleGroup: .calves, equipment: .machine))
        dstContext.insert(WorkoutSession(name: "Stale Session", status: .completed))
        try dstContext.save()

        let summary = try BackupService.restoreJSON(data, mode: .replace, context: dstContext)
        try assertEqual(summary.exercisesRestored, 1)
        try assertEqual(summary.splitsRestored, 1)
        try assertEqual(summary.sessionsRestored, 1)

        let exercises = try dstContext.fetch(FetchDescriptor<Exercise>())
        let splits = try dstContext.fetch(FetchDescriptor<WorkoutSplit>())
        let sessions = try dstContext.fetch(FetchDescriptor<WorkoutSession>())

        try assertEqual(exercises.count, 1)
        try assertEqual(exercises[0].id, bench.id)
        try assertEqual(splits.count, 1)
        try assertEqual(splits[0].id, split.id)
        try assertEqual(sessions.count, 1)
        try assertEqual(sessions[0].id, session.id)
        try assertEqual(sessions[0].exercises.first?.sets.first?.achievedPRTypes, [.heaviestWeight])
    }

    runner.register(suite: suite, "restoreJSON in merge mode preserves existing and skips duplicates") {
        let srcContainer = try IronlineSchema.makeContainer(inMemory: true)
        let srcContext = ModelContext(srcContainer)
        let (bench, _, _) = try seedSampleData(into: srcContext)
        let data = try BackupService.exportJSON(context: srcContext)

        let dstContainer = try IronlineSchema.makeContainer(inMemory: true)
        let dstContext = ModelContext(dstContainer)
        let existing = Exercise(name: "Existing Pull-up", muscleGroup: .back, equipment: .bodyweight)
        dstContext.insert(existing)
        try dstContext.save()

        let summary1 = try BackupService.restoreJSON(data, mode: .merge, context: dstContext)
        try assertEqual(summary1.exercisesRestored, 1)
        try assertEqual(summary1.splitsRestored, 1)
        try assertEqual(summary1.sessionsRestored, 1)

        let afterFirst = try dstContext.fetch(FetchDescriptor<Exercise>())
        try assertEqual(afterFirst.count, 2)
        try assertTrue(afterFirst.contains { $0.id == bench.id })
        try assertTrue(afterFirst.contains { $0.id == existing.id })

        // Merging same backup again should not duplicate records
        _ = try BackupService.restoreJSON(data, mode: .merge, context: dstContext)
        let afterSecond = try dstContext.fetch(FetchDescriptor<Exercise>())
        let splitsAfterSecond = try dstContext.fetch(FetchDescriptor<WorkoutSplit>())
        let sessionsAfterSecond = try dstContext.fetch(FetchDescriptor<WorkoutSession>())
        try assertEqual(afterSecond.count, 2)
        try assertEqual(splitsAfterSecond.count, 1)
        try assertEqual(sessionsAfterSecond.count, 1)
    }

    runner.register(suite: suite, "restoreJSON rejects unsupported schemaVersion") {
        let badPayload = BackupPayload(
            schemaVersion: 999,
            exercises: [],
            splits: [],
            sessions: []
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(badPayload)

        let container = try IronlineSchema.makeContainer(inMemory: true)
        let context = ModelContext(container)
        try assertThrows("Unsupported schemaVersion must throw") {
            _ = try BackupService.restoreJSON(data, mode: .merge, context: context)
        }
    }

    runner.register(suite: suite, "restoreJSON rejects malformed JSON") {
        let container = try IronlineSchema.makeContainer(inMemory: true)
        let context = ModelContext(container)
        let garbage = Data("not json at all".utf8)
        try assertThrows("Invalid JSON must throw") {
            _ = try BackupService.restoreJSON(garbage, mode: .merge, context: context)
        }
    }

    runner.register(suite: suite, "exportCSV RFC-4180 quoting, unit conversion, and chronological order") {
        let earlier = WorkoutSession(
            name: "Day 1, \"Start\"",
            startedAt: Date(timeIntervalSince1970: 1_700_000_000),
            finishedAt: Date(timeIntervalSince1970: 1_700_003_600),
            status: .completed
        )
        let e1 = SessionExercise(
            exerciseID: UUID(),
            exerciseNameSnapshot: "Bench Press, Barbell",
            muscleGroup: .chest,
            equipment: .barbell,
            sortOrder: 0,
            session: earlier
        )
        e1.sets = [
            LoggedSet(
                setNumber: 1,
                setType: .working,
                weightKg: 100.0,
                targetReps: 5,
                actualReps: 5,
                isCompleted: true,
                notes: "Good, \"clean\"",
                sessionExercise: e1
            )
        ]
        earlier.exercises = [e1]

        let later = WorkoutSession(
            name: "Day 2",
            startedAt: Date(timeIntervalSince1970: 1_700_100_000),
            finishedAt: Date(timeIntervalSince1970: 1_700_103_600),
            status: .completed
        )
        let e2 = SessionExercise(
            exerciseID: UUID(),
            exerciseNameSnapshot: "Squat",
            muscleGroup: .quads,
            equipment: .barbell,
            sortOrder: 0,
            session: later
        )
        e2.sets = [
            LoggedSet(setNumber: 1, setType: .working, weightKg: 100.0, targetReps: 10, actualReps: 10, isCompleted: true, sessionExercise: e2)
        ]
        later.exercises = [e2]

        // Pass sessions out of order -> CSV must emit chronologically (earlier before later)
        let csvKg = BackupService.exportCSV(sessions: [later, earlier], unit: .kg)
        try assertTrue(csvKg.contains("\"Day 1, \"\"Start\"\"\""), "expected RFC-4180 escaped quotes in CSV:\n\(csvKg)")
        try assertTrue(csvKg.contains("\"Bench Press, Barbell\""), "expected quoted comma field in CSV:\n\(csvKg)")
        try assertTrue(csvKg.contains("\"Good, \"\"clean\"\"\""), "expected escaped note in CSV:\n\(csvKg)")

        let rangeEarlier = try assertNotNil(csvKg.range(of: "Day 1"))
        let rangeLater = try assertNotNil(csvKg.range(of: "Day 2"))
        try assertTrue(rangeEarlier.lowerBound < rangeLater.lowerBound, "CSV rows must be sorted chronologically")

        let csvLb = BackupService.exportCSV(sessions: [earlier], unit: .lb)
        // 100 kg = ~220.46 lb (should contain 220, NOT 100 as the weight)
        try assertTrue(csvLb.contains("220"), "expected converted lb weight ~220 in CSV:\n\(csvLb)")
        try assertTrue(csvLb.contains("lb"), "expected lb unit header/marker in CSV:\n\(csvLb)")
    }
}
