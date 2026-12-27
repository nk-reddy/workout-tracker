import Foundation
import SwiftData

func registerWorkoutPersistenceTests(_ runner: TestRunner) {
    let suite = "WorkoutPersistence"

    runner.register(suite: suite, "SeedLibrary is idempotent and seeds zero fake workouts") {
        let container = try IronlineSchema.makeContainer(inMemory: true)
        let context = ModelContext(container)
        let prefs = WorkoutSessionService.fetchPreferences(context: context)

        SeedLibrary.seedIfNeeded(context: context, preferences: prefs)
        let exercises1 = try context.fetch(FetchDescriptor<Exercise>())
        let splits1 = try context.fetch(FetchDescriptor<WorkoutSplit>())
        let sessions1 = try context.fetch(FetchDescriptor<WorkoutSession>())

        try assertTrue(exercises1.count >= 85, "expected >= 85 seeded exercises, got \(exercises1.count)")
        try assertEqual(splits1.count, 2, "expected 2 starter splits")
        try assertEqual(sessions1.count, 0, "must NOT seed fake workout history")
        try assertTrue(prefs.hasSeededInitialData)

        // All muscle groups must be represented
        let presentMuscles = Set(exercises1.map(\.muscleGroup))
        for group in MuscleGroup.allCases {
            try assertTrue(presentMuscles.contains(group), "missing muscle group \(group.rawValue)")
        }

        // Calling seedIfNeeded a second time must not duplicate anything
        SeedLibrary.seedIfNeeded(context: context, preferences: prefs)
        let exercises2 = try context.fetch(FetchDescriptor<Exercise>())
        let splits2 = try context.fetch(FetchDescriptor<WorkoutSplit>())
        try assertEqual(exercises2.count, exercises1.count)
        try assertEqual(splits2.count, splits1.count)
    }

    runner.register(suite: suite, "CRUD split, duplicate, modify, and delete") {
        let container = try IronlineSchema.makeContainer(inMemory: true)
        let context = ModelContext(container)

        let split = WorkoutSplit(name: "PPL", splitDescription: "Push Pull Legs")
        let day = WorkoutDay(name: "Push", scheduledWeekdays: [.monday], sortOrder: 0, split: split)
        let re = RoutineExercise(
            exerciseID: UUID(),
            exerciseNameSnapshot: "Overhead Press",
            muscleGroup: .shoulders,
            equipment: .barbell,
            sortOrder: 0,
            targetSets: 4,
            targetRepsMin: 6,
            targetRepsMax: 8,
            targetWeightKg: 50,
            restSeconds: 120,
            workoutDay: day
        )
        day.routineExercises = [re]
        split.days = [day]
        context.insert(split)
        WorkoutSessionService.saveContext(context)

        let copy = WorkoutSessionService.duplicateSplit(split, context: context)
        try assertNotEqual(copy.id, split.id)
        try assertEqual(copy.days.count, 1)
        try assertEqual(copy.days[0].routineExercises.count, 1)
        try assertNotEqual(copy.days[0].id, day.id)

        copy.name = "PPL Custom"
        WorkoutSessionService.saveContext(context)

        context.delete(copy)
        WorkoutSessionService.saveContext(context)

        let remaining = try context.fetch(FetchDescriptor<WorkoutSplit>())
        try assertEqual(remaining.count, 1)
        try assertEqual(remaining[0].id, split.id)
    }

    runner.register(suite: suite, "startWorkout prefills from routine AND previous completed workout") {
        let container = try IronlineSchema.makeContainer(inMemory: true)
        let context = ModelContext(container)
        let prefs = WorkoutSessionService.fetchPreferences(context: context)

        let benchID = UUID()
        let ohpID = UUID()
        let split = WorkoutSplit(name: "Upper")
        let day = WorkoutDay(name: "Upper A", targetDurationMinutes: 60, split: split)
        day.routineExercises = [
            RoutineExercise(
                exerciseID: benchID,
                exerciseNameSnapshot: "Bench Press",
                muscleGroup: .chest,
                equipment: .barbell,
                sortOrder: 0,
                targetSets: 2,
                targetRepsMin: 8,
                targetRepsMax: 10,
                targetWeightKg: 60,
                restSeconds: 120,
                workoutDay: day
            ),
            RoutineExercise(
                exerciseID: ohpID,
                exerciseNameSnapshot: "OHP",
                muscleGroup: .shoulders,
                equipment: .barbell,
                sortOrder: 1,
                targetSets: 2,
                targetRepsMin: 8,
                targetRepsMax: 10,
                targetWeightKg: 40,
                restSeconds: 90,
                workoutDay: day
            )
        ]
        split.days = [day]
        context.insert(split)

        // Completed prior workout with Bench Press only (at 82.5 kg x 9)
        let prior = WorkoutSession(
            name: "Upper A",
            sourceSplitID: split.id,
            sourceDayID: day.id,
            startedAt: Date().addingTimeInterval(-86400 * 3),
            finishedAt: Date().addingTimeInterval(-86400 * 3 + 3600),
            status: .completed
        )
        let priorBench = SessionExercise(
            exerciseID: benchID,
            exerciseNameSnapshot: "Bench Press",
            muscleGroup: .chest,
            equipment: .barbell,
            sortOrder: 0,
            session: prior
        )
        priorBench.sets = [
            LoggedSet(setNumber: 1, setType: .working, weightKg: 82.5, targetReps: 8, actualReps: 9, isCompleted: true, sessionExercise: priorBench),
            LoggedSet(setNumber: 2, setType: .working, weightKg: 82.5, targetReps: 8, actualReps: 8, isCompleted: true, sessionExercise: priorBench)
        ]
        prior.exercises = [priorBench]
        context.insert(prior)
        WorkoutSessionService.saveContext(context)

        let session = WorkoutSessionService.startWorkout(from: day, context: context, history: [prior], preferences: prefs)
        let sorted = session.sortedExercises
        try assertEqual(sorted.count, 2)

        // Bench has explicit routine targetWeightKg (60 kg), which takes precedence over prior weight (82.5 kg),
        // while preserving previous performance (82.5 kg x 9) for reference.
        let benchSets = sorted[0].sortedSets
        try assertApprox(benchSets[0].weightKg, 60.0)
        try assertEqual(benchSets[0].previousWeightKg, 82.5)
        try assertEqual(benchSets[0].previousReps, 9)

        // OHP has no history -> falls back to routine targetWeightKg (40 kg)
        let ohpSets = sorted[1].sortedSets
        try assertApprox(ohpSets[0].weightKg, 40.0)
        try assertNil(ohpSets[0].previousWeightKg)
    }

    runner.register(suite: suite, "toggleSetCompletion autosaves and starts rest timer with exercise duration") {
        let container = try IronlineSchema.makeContainer(inMemory: true)
        let context = ModelContext(container)
        let prefs = WorkoutSessionService.fetchPreferences(context: context)

        let session = WorkoutSessionService.startEmptyWorkout(name: "Quick Push", context: context, preferences: prefs)
        let ex = Exercise(name: "Incline Press", muscleGroup: .chest, equipment: .dumbbell, defaultRestSeconds: 105)
        context.insert(ex)
        let se = WorkoutSessionService.addExercise(ex, to: session, history: [], preferences: prefs, context: context)
        let firstSet = se.sortedSets[0]
        firstSet.weightKg = 30
        firstSet.actualReps = 10

        let result = WorkoutSessionService.toggleSetCompletion(
            firstSet,
            in: session,
            history: [],
            preferences: prefs,
            context: context
        )
        try assertTrue(result.completed)
        try assertTrue(firstSet.isCompleted)
        try assertNotNil(firstSet.completedAt)
        try assertEqual(session.timerStatus, .running)
        try assertEqual(session.timerDurationSeconds, 105)
        try assertEqual(session.timerExerciseID, ex.id)
    }

    runner.register(suite: suite, "reorder, substitute, skip, remove exercise, and add/remove sets") {
        let container = try IronlineSchema.makeContainer(inMemory: true)
        let context = ModelContext(container)
        let prefs = WorkoutSessionService.fetchPreferences(context: context)

        let exA = Exercise(name: "Squat", muscleGroup: .quads, equipment: .barbell)
        let exB = Exercise(name: "Leg Press", muscleGroup: .quads, equipment: .machine)
        let exC = Exercise(name: "Hack Squat", muscleGroup: .quads, equipment: .machine)
        context.insert(exA)
        context.insert(exB)
        context.insert(exC)

        let session = WorkoutSessionService.startEmptyWorkout(name: "Legs", context: context, preferences: prefs)
        let seA = WorkoutSessionService.addExercise(exA, to: session, history: [], preferences: prefs, context: context)
        let seB = WorkoutSessionService.addExercise(exB, to: session, history: [], preferences: prefs, context: context)

        // Move index 1 (Leg Press) to index 0
        WorkoutSessionService.moveExercises(in: session, fromOffsets: IndexSet(integer: 1), toOffset: 0, context: context)
        try assertEqual(session.sortedExercises[0].exerciseNameSnapshot, "Leg Press")
        try assertEqual(session.sortedExercises[1].exerciseNameSnapshot, "Squat")

        // Substitute Leg Press -> Hack Squat
        WorkoutSessionService.substituteExercise(seB, with: exC, history: [], preferences: prefs, context: context)
        try assertEqual(seB.exerciseNameSnapshot, "Hack Squat")
        try assertEqual(seB.substitutedFromName, "Leg Press")

        // Add & remove sets
        let initialSetCount = seA.sets.count
        let added = WorkoutSessionService.addSet(to: seA, context: context)
        try assertEqual(seA.sets.count, initialSetCount + 1)
        WorkoutSessionService.removeSet(added, from: seA, context: context)
        try assertEqual(seA.sets.count, initialSetCount)

        // Skip exercise
        seA.isSkipped = true
        WorkoutSessionService.saveContext(context)
        try assertTrue(seA.isSkipped)

        // Remove exercise
        WorkoutSessionService.removeExercise(seB, from: session, context: context)
        try assertEqual(session.exercises.count, 1)
        try assertEqual(session.exercises[0].id, seA.id)
    }

    runner.register(suite: suite, "unfinished session and active timer survive fresh ModelContext") {
        let container = try IronlineSchema.makeContainer(inMemory: true)
        let ctx1 = ModelContext(container)
        let prefs = WorkoutSessionService.fetchPreferences(context: ctx1)
        let session = WorkoutSessionService.startEmptyWorkout(name: "Midnight Session", context: ctx1, preferences: prefs)
        let ex = Exercise(name: "Deadlift", muscleGroup: .back, equipment: .barbell, defaultRestSeconds: 180)
        ctx1.insert(ex)
        let se = WorkoutSessionService.addExercise(ex, to: session, history: [], preferences: prefs, context: ctx1)
        let now = Date()
        RestTimerEngine.start(session: session, durationSeconds: 180, exercise: se, now: now)
        WorkoutSessionService.saveContext(ctx1)

        // Refetch from a completely fresh ModelContext on the same container
        let ctx2 = ModelContext(container)
        let fetchedSessions = try ctx2.fetch(FetchDescriptor<WorkoutSession>())
        let active = try assertNotNil(WorkoutSessionService.activeSession(from: fetchedSessions))
        try assertEqual(active.id, session.id)
        try assertEqual(active.name, "Midnight Session")
        try assertEqual(active.timerStatus, .running)
        try assertEqual(active.timerDurationSeconds, 180)
        try assertEqual(active.timerExerciseName, "Deadlift")
        let endsAt = try assertNotNil(active.timerEndsAt)
        try assertApprox(endsAt.timeIntervalSince(now), 180.0, tolerance: 1.0)
    }

    runner.register(suite: suite, "modifying or deleting split/day never corrupts historical workouts") {
        let container = try IronlineSchema.makeContainer(inMemory: true)
        let context = ModelContext(container)
        let prefs = WorkoutSessionService.fetchPreferences(context: context)

        let split = WorkoutSplit(name: "Original Split")
        let day = WorkoutDay(name: "Original Day", split: split)
        let re = RoutineExercise(
            exerciseID: UUID(),
            exerciseNameSnapshot: "Original Press",
            muscleGroup: .chest,
            equipment: .barbell,
            sortOrder: 0,
            targetSets: 2,
            targetRepsMin: 8,
            targetRepsMax: 8,
            targetWeightKg: 70,
            workoutDay: day
        )
        day.routineExercises = [re]
        split.days = [day]
        context.insert(split)
        WorkoutSessionService.saveContext(context)

        let session = WorkoutSessionService.startWorkout(from: day, context: context, history: [], preferences: prefs)
        for s in session.exercises[0].sets {
            s.weightKg = 75
            s.actualReps = 8
            s.isCompleted = true
        }
        _ = WorkoutSessionService.finishWorkout(session, history: [], context: context)

        // Rename then delete the split completely
        split.name = "Renamed Split"
        day.name = "Renamed Day"
        context.delete(split)
        WorkoutSessionService.saveContext(context)

        let freshCtx = ModelContext(container)
        let sessions = try freshCtx.fetch(FetchDescriptor<WorkoutSession>())
        try assertEqual(sessions.count, 1)
        try assertEqual(sessions[0].sourceSplitNameSnapshot, "Original Split")
        try assertEqual(sessions[0].sourceDayNameSnapshot, "Original Day")
        try assertEqual(sessions[0].status, .completed)
        try assertEqual(sessions[0].exercises.count, 1)
        try assertEqual(sessions[0].exercises[0].exerciseNameSnapshot, "Original Press")
        try assertApprox(sessions[0].totalVolumeKg, 1200.0)
    }

    runner.register(suite: suite, "finishWorkout stamps PRs, clears timer, marks completed; discard deletes cleanly") {
        let container = try IronlineSchema.makeContainer(inMemory: true)
        let context = ModelContext(container)
        let prefs = WorkoutSessionService.fetchPreferences(context: context)

        let ex = Exercise(name: "Back Squat", muscleGroup: .quads, equipment: .barbell, defaultRestSeconds: 150)
        context.insert(ex)

        // Prior workout
        let prior = WorkoutSession(
            name: "Legs",
            startedAt: Date().addingTimeInterval(-86400 * 5),
            finishedAt: Date().addingTimeInterval(-86400 * 5 + 3600),
            status: .completed
        )
        let pSe = SessionExercise(exerciseID: ex.id, exerciseNameSnapshot: ex.name, muscleGroup: .quads, equipment: .barbell, session: prior)
        pSe.sets = [LoggedSet(setNumber: 1, setType: .working, weightKg: 100, targetReps: 5, actualReps: 5, isCompleted: true, sessionExercise: pSe)]
        prior.exercises = [pSe]
        context.insert(prior)
        WorkoutSessionService.saveContext(context)

        // New workout beating weight PR
        let live = WorkoutSessionService.startEmptyWorkout(name: "Legs PR", context: context, preferences: prefs)
        let se = WorkoutSessionService.addExercise(ex, to: live, history: [prior], preferences: prefs, context: context)
        let s1 = se.sortedSets[0]
        s1.weightKg = 110
        s1.actualReps = 5
        _ = WorkoutSessionService.toggleSetCompletion(s1, in: live, history: [prior], preferences: prefs, context: context)
        try assertEqual(live.timerStatus, .running)

        let stamped = WorkoutSessionService.finishWorkout(live, history: [prior], context: context)
        try assertEqual(live.status, .completed)
        try assertNotNil(live.finishedAt)
        try assertEqual(live.timerStatus, .idle)
        try assertNil(live.timerEndsAt)
        try assertTrue(stamped.contains(.heaviestWeight))
        try assertTrue(s1.achievedPRTypes.contains(.heaviestWeight))

        // Discard deletes cleanly
        let toDiscard = WorkoutSessionService.startEmptyWorkout(name: "Abort", context: context, preferences: prefs)
        let discardID = toDiscard.id
        WorkoutSessionService.discardWorkout(toDiscard, context: context)
        let remaining = try context.fetch(FetchDescriptor<WorkoutSession>())
        try assertFalse(remaining.contains { $0.id == discardID })
    }
}
