#if DEBUG
import Foundation
import SwiftData

/// Isolated, in-memory fixture generator used exclusively for UI screenshot QA when both
/// `-UITesting` and `-UITestingPopulated` launch arguments are present.
/// Never compiled into Release builds and never writes to persistent user stores.
@MainActor
enum DebugPreviewFixtures {
    static func seedPopulatedHistoryIfRequested(context: ModelContext) {
        let args = ProcessInfo.processInfo.arguments
        guard args.contains("-UITesting"), args.contains("-UITestingPopulated") else { return }

        let existingSessions = (try? context.fetch(FetchDescriptor<WorkoutSession>())) ?? []
        guard existingSessions.isEmpty else { return }

        let splits = (try? context.fetch(FetchDescriptor<WorkoutSplit>(sortBy: [SortDescriptor(\.sortOrder)]))) ?? []
        guard let ppl = splits.first(where: { $0.name.contains("Push") }) ?? splits.first else { return }
        let daysByName = Dictionary(ppl.sortedDays.map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })

        guard let pushDay = daysByName["Push"],
              let pullDay = daysByName["Pull"],
              let legsDay = daysByName["Legs"] else { return }

        let allExercises = (try? context.fetch(FetchDescriptor<Exercise>())) ?? []
        let byName = Dictionary(allExercises.map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })

        let calendar = Calendar.current
        let now = Date()

        func date(daysAgo: Int, hour: Int, minute: Int = 15) -> Date {
            let base = calendar.date(byAdding: .day, value: -daysAgo, to: now) ?? now
            return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: base) ?? base
        }

        func makeCompletedSession(
            day: WorkoutDay,
            daysAgo: Int,
            hour: Int,
            durationMinutes: Int,
            notes: String,
            entries: [(String, [(Double, Int, SetType)])]
        ) {
            let started = date(daysAgo: daysAgo, hour: hour)
            let finished = started.addingTimeInterval(Double(durationMinutes * 60))
            let session = WorkoutSession(
                name: day.name,
                sourceSplitID: ppl.id,
                sourceSplitNameSnapshot: ppl.name,
                sourceDayID: day.id,
                sourceDayNameSnapshot: day.name,
                startedAt: started,
                finishedAt: finished,
                accumulatedRestSeconds: durationMinutes * 28,
                notes: notes,
                status: .completed
            )
            context.insert(session)

            for (exIdx, entry) in entries.enumerated() {
                guard let ex = byName[entry.0] else { continue }
                let se = SessionExercise(
                    exerciseID: ex.id,
                    exerciseNameSnapshot: ex.name,
                    muscleGroup: ex.muscleGroup,
                    equipment: ex.equipment,
                    sortOrder: exIdx,
                    restSeconds: ex.defaultRestSeconds,
                    session: session
                )
                context.insert(se)

                for (setIdx, spec) in entry.1.enumerated() {
                    let set = LoggedSet(
                        setNumber: setIdx + 1,
                        setType: spec.2,
                        weightKg: UnitConverter.lbToKg(spec.0),
                        targetReps: spec.1,
                        actualReps: spec.1,
                        isCompleted: true,
                        completedAt: started.addingTimeInterval(Double((exIdx * 4 + setIdx + 1) * 145)),
                        sessionExercise: se
                    )
                    context.insert(set)
                    se.sets.append(set)
                }
                session.exercises.append(se)
            }

            let prior = ((try? context.fetch(FetchDescriptor<WorkoutSession>())) ?? [])
                .filter { $0.id != session.id && $0.status == .completed }
            AnalyticsEngine.evaluateAndStampPRs(for: session, history: prior)
        }

        // 6 weeks of realistic Push / Pull / Legs progression (oldest -> newest so PRs stamp naturally)
        let plan: [(Int, Int, Int, WorkoutDay, String, [(String, [(Double, Int, SetType)])])] = [
            (40, 17, 54, pushDay, "Solid baseline session.", [
                ("Barbell Bench Press", [(135, 8, .warmup), (165, 8, .working), (165, 8, .working), (165, 7, .working)]),
                ("Incline Dumbbell Press", [(55, 10, .working), (55, 10, .working), (55, 9, .working)]),
                ("Overhead Barbell Press", [(95, 8, .working), (95, 7, .working), (95, 7, .working)]),
                ("Dumbbell Lateral Raise", [(20, 12, .working), (20, 12, .working), (20, 12, .working)]),
                ("Tricep Rope Pushdown", [(50, 12, .working), (50, 12, .working), (50, 10, .working)])
            ]),
            (37, 18, 58, pullDay, "", [
                ("Barbell Bent-Over Row", [(155, 8, .working), (155, 8, .working), (155, 8, .working), (155, 7, .working)]),
                ("Lat Pulldown", [(130, 10, .working), (130, 10, .working), (130, 9, .working)]),
                ("Seated Cable Row", [(120, 10, .working), (120, 10, .working), (120, 10, .working)]),
                ("Cable Face Pull", [(40, 15, .working), (40, 15, .working), (40, 15, .working)]),
                ("EZ Bar Curl", [(65, 10, .working), (65, 10, .working), (65, 9, .working)])
            ]),
            (34, 17, 63, legsDay, "Quads felt great.", [
                ("Barbell Back Squat", [(135, 5, .warmup), (205, 6, .working), (205, 6, .working), (205, 6, .working)]),
                ("Romanian Deadlift", [(185, 8, .working), (185, 8, .working), (185, 8, .working)]),
                ("Leg Press", [(360, 10, .working), (360, 10, .working), (360, 10, .working)]),
                ("Seated Leg Curl", [(100, 12, .working), (100, 12, .working), (100, 12, .working)]),
                ("Standing Calf Raise", [(150, 15, .working), (150, 15, .working), (150, 15, .working)])
            ]),
            (29, 7, 52, pushDay, "", [
                ("Barbell Bench Press", [(135, 8, .warmup), (170, 8, .working), (170, 8, .working), (170, 8, .working)]),
                ("Incline Dumbbell Press", [(60, 10, .working), (60, 9, .working), (60, 9, .working)]),
                ("Overhead Barbell Press", [(100, 8, .working), (100, 7, .working), (100, 6, .working)]),
                ("Dumbbell Lateral Raise", [(20, 15, .working), (20, 14, .working), (20, 12, .working)]),
                ("Tricep Rope Pushdown", [(55, 12, .working), (55, 12, .working), (55, 11, .working)])
            ]),
            (26, 18, 56, pullDay, "", [
                ("Barbell Bent-Over Row", [(160, 8, .working), (160, 8, .working), (160, 8, .working), (160, 8, .working)]),
                ("Lat Pulldown", [(135, 10, .working), (135, 10, .working), (135, 10, .working)]),
                ("Seated Cable Row", [(125, 10, .working), (125, 10, .working), (125, 10, .working)]),
                ("Cable Face Pull", [(45, 15, .working), (45, 14, .working), (45, 14, .working)]),
                ("EZ Bar Curl", [(70, 10, .working), (70, 9, .working), (70, 9, .working)])
            ]),
            (22, 16, 61, legsDay, "", [
                ("Barbell Back Squat", [(135, 5, .warmup), (215, 6, .working), (215, 6, .working), (215, 6, .working)]),
                ("Romanian Deadlift", [(195, 8, .working), (195, 8, .working), (195, 8, .working)]),
                ("Leg Press", [(380, 10, .working), (380, 10, .working), (380, 10, .working)]),
                ("Seated Leg Curl", [(105, 12, .working), (105, 12, .working), (105, 11, .working)]),
                ("Standing Calf Raise", [(160, 15, .working), (160, 15, .working), (160, 14, .working)])
            ]),
            (17, 17, 55, pushDay, "Pause reps felt crisp.", [
                ("Barbell Bench Press", [(135, 8, .warmup), (175, 8, .working), (175, 8, .working), (175, 8, .working)]),
                ("Incline Dumbbell Press", [(60, 10, .working), (60, 10, .working), (60, 10, .working)]),
                ("Overhead Barbell Press", [(100, 8, .working), (100, 8, .working), (100, 7, .working)]),
                ("Dumbbell Lateral Raise", [(22.5, 12, .working), (22.5, 12, .working), (22.5, 12, .working)]),
                ("Tricep Rope Pushdown", [(60, 12, .working), (60, 11, .working), (60, 10, .working)])
            ]),
            (14, 18, 57, pullDay, "", [
                ("Barbell Bent-Over Row", [(165, 8, .working), (165, 8, .working), (165, 8, .working), (165, 7, .working)]),
                ("Lat Pulldown", [(140, 10, .working), (140, 10, .working), (140, 9, .working)]),
                ("Seated Cable Row", [(130, 10, .working), (130, 10, .working), (130, 10, .working)]),
                ("Cable Face Pull", [(45, 15, .working), (45, 15, .working), (45, 15, .working)]),
                ("EZ Bar Curl", [(70, 10, .working), (70, 10, .working), (70, 10, .working)])
            ]),
            (10, 17, 64, legsDay, "", [
                ("Barbell Back Squat", [(135, 5, .warmup), (225, 6, .working), (225, 6, .working), (225, 5, .working)]),
                ("Romanian Deadlift", [(205, 8, .working), (205, 8, .working), (205, 8, .working)]),
                ("Leg Press", [(400, 10, .working), (400, 10, .working), (400, 10, .working)]),
                ("Seated Leg Curl", [(110, 12, .working), (110, 12, .working), (110, 12, .working)]),
                ("Standing Calf Raise", [(165, 15, .working), (165, 15, .working), (165, 15, .working)])
            ]),
            (5, 17, 53, pushDay, "New bench PR — felt smooth.", [
                ("Barbell Bench Press", [(135, 8, .warmup), (185, 8, .working), (185, 8, .working), (185, 7, .working)]),
                ("Incline Dumbbell Press", [(65, 10, .working), (65, 9, .working), (65, 9, .working)]),
                ("Overhead Barbell Press", [(105, 8, .working), (105, 7, .working), (105, 7, .working)]),
                ("Dumbbell Lateral Raise", [(22.5, 14, .working), (22.5, 13, .working), (22.5, 12, .working)]),
                ("Tricep Rope Pushdown", [(60, 12, .working), (60, 12, .working), (60, 12, .working)])
            ]),
            (2, 18, 56, pullDay, "Strong back session.", [
                ("Barbell Bent-Over Row", [(170, 8, .working), (170, 8, .working), (170, 8, .working), (170, 8, .working)]),
                ("Lat Pulldown", [(145, 10, .working), (145, 10, .working), (145, 9, .working)]),
                ("Seated Cable Row", [(135, 10, .working), (135, 10, .working), (135, 10, .working)]),
                ("Cable Face Pull", [(50, 15, .working), (50, 14, .working), (50, 14, .working)]),
                ("EZ Bar Curl", [(75, 10, .working), (75, 9, .working), (75, 8, .working)])
            ])
        ]

        for entry in plan {
            makeCompletedSession(
                day: entry.3,
                daysAgo: entry.0,
                hour: entry.1,
                durationMinutes: entry.2,
                notes: entry.4,
                entries: entry.5
            )
        }

        WorkoutSessionService.saveContext(context)
    }
}
#endif
