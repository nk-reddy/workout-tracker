import SwiftUI
import SwiftData

/// Post-workout celebratory summary view with PR highlights, comparison vs previous session, and notes editor.
public struct WorkoutSummaryView: View {
    public let session: WorkoutSession
    public let preferences: AppPreferences
    public let allSessions: [WorkoutSession]
    public let onDone: () -> Void
    public let onEditAgain: () -> Void
    public let onDiscard: () -> Void

    @Environment(\.modelContext) private var modelContext

    @State private var showingDiscardDialog = false

    public init(
        session: WorkoutSession,
        preferences: AppPreferences,
        allSessions: [WorkoutSession],
        onDone: @escaping () -> Void,
        onEditAgain: @escaping () -> Void,
        onDiscard: @escaping () -> Void
    ) {
        self.session = session
        self.preferences = preferences
        self.allSessions = allSessions
        self.onDone = onDone
        self.onEditAgain = onEditAgain
        self.onDiscard = onDiscard
    }

    private var performedExercises: [SessionExercise] {
        session.sortedExercises.filter { $0.completedSetCount > 0 }
    }

    private var achievedPRs: [(exerciseName: String, set: LoggedSet)] {
        var result: [(String, LoggedSet)] = []
        for ex in session.sortedExercises {
            for s in ex.sortedSets where s.isCompleted && !s.achievedPRTypes.isEmpty {
                result.append((ex.exerciseNameSnapshot, s))
            }
        }
        return result
    }

    private var previousSessionComparison: SessionComparison? {
        return AnalyticsEngine.compare(session: session, against: allSessions)
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: IronlineTheme.spacingL) {
                    heroBanner
                    metricsGrid

                    if !achievedPRs.isEmpty {
                        prShowcaseCard
                    }

                    if let comparison = previousSessionComparison {
                        comparisonCard(comparison)
                    }

                    exerciseBreakdownCard
                    notesCard
                    actionButtons
                }
                .padding(IronlineTheme.spacingL)
            }
            .background(IronlineTheme.background.ignoresSafeArea())
            .navigationTitle("Summary")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        saveAndDone()
                    }
                    .fontWeight(.bold)
                    .foregroundStyle(IronlineTheme.accent)
                }
            }
            .confirmationDialog(
                "Discard Workout?",
                isPresented: $showingDiscardDialog,
                titleVisibility: .visible
            ) {
                Button("Discard Workout", role: .destructive) {
                    HapticsManager.shared.destructive(enabled: preferences.hapticsEnabled)
                    WorkoutSessionService.discardWorkout(session, context: modelContext)
                    LiveActivityService.shared.end()
                    NotificationService.shared.cancelRestTimerNotifications()
                    onDiscard()
                }
                Button("Keep Workout", role: .cancel) {}
            } message: {
                Text("This permanently deletes this workout and all logged sets.")
            }
        }
    }

    private var heroBanner: some View {
        VStack(spacing: IronlineTheme.spacingM) {
            ZStack {
                Circle()
                    .fill(IronlineTheme.accentSoft)
                    .frame(width: 72, height: 72)
                Image(systemName: achievedPRs.isEmpty ? "checkmark.seal.fill" : "trophy.fill")
                    .font(.system(size: 32, weight: .bold))
                    .foregroundStyle(IronlineTheme.accent)
            }

            VStack(spacing: 4) {
                Text("WORKOUT COMPLETE")
                    .font(.system(size: 11, weight: .bold))
                    .tracking(1.2)
                    .foregroundStyle(IronlineTheme.accent)

                TextField(
                    "Workout name",
                    text: Binding(
                        get: { session.name },
                        set: {
                            session.name = $0
                            WorkoutSessionService.saveContext(modelContext)
                        }
                    )
                )
                .font(IronlineTheme.screenTitle)
                .foregroundStyle(IronlineTheme.textPrimary)
                .multilineTextAlignment(.center)

                Text((session.finishedAt ?? session.startedAt).formatted(date: .abbreviated, time: .shortened))
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(IronlineTheme.textSecondary)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, IronlineTheme.spacingL)
        .background(IronlineTheme.surface, in: RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusLarge))
        .overlay(
            RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusLarge)
                .stroke(IronlineTheme.accent.opacity(0.28), lineWidth: 1)
        )
    }

    private var metricsGrid: some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: IronlineTheme.spacingM) {
            MetricTile(
                title: "Duration",
                value: UnitConverter.formatDuration(session.durationSeconds()),
                icon: "stopwatch.fill",
                tint: IronlineTheme.accent
            )
            MetricTile(
                title: "Total Volume",
                value: UnitConverter.formatVolume(session.totalVolumeKg, unit: preferences.weightUnit, compact: true),
                icon: "scalemass.fill",
                tint: IronlineTheme.info
            )
            MetricTile(
                title: "Sets Completed",
                value: "\(session.completedSetCount)",
                subtitle: "\(performedExercises.count) exercises",
                icon: "checkmark.circle.fill",
                tint: IronlineTheme.success
            )
            MetricTile(
                title: "Total Reps",
                value: "\(session.totalReps)",
                subtitle: achievedPRs.isEmpty ? nil : "\(achievedPRs.count) PR set\(achievedPRs.count == 1 ? "" : "s")",
                icon: "repeat.circle.fill",
                tint: IronlineTheme.warning
            )
        }
    }

    private var prShowcaseCard: some View {
        VStack(alignment: .leading, spacing: IronlineTheme.spacingM) {
            HStack(spacing: 8) {
                Image(systemName: "trophy.fill")
                    .foregroundStyle(IronlineTheme.accent)
                Text("Personal Records")
                    .font(IronlineTheme.sectionTitle)
                    .foregroundStyle(IronlineTheme.textPrimary)
                Spacer()
                InlineBadge(text: "\(achievedPRs.count)", tint: IronlineTheme.accent)
            }

            VStack(spacing: IronlineTheme.spacingS) {
                ForEach(Array(achievedPRs.enumerated()), id: \.offset) { _, item in
                    HStack(alignment: .top, spacing: IronlineTheme.spacingM) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(item.exerciseName)
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(IronlineTheme.textPrimary)

                            Text("\(UnitConverter.formatWeight(item.set.weightKg, unit: preferences.weightUnit, includeUnit: true)) × \(item.set.actualReps) reps")
                                .font(.system(size: 13, weight: .medium, design: .rounded).monospacedDigit())
                                .foregroundStyle(IronlineTheme.textSecondary)

                            FlowPRTags(types: item.set.achievedPRTypes)
                        }
                        Spacer()
                        Image(systemName: "sparkles")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(IronlineTheme.accent)
                    }
                    .padding(IronlineTheme.spacingM)
                    .background(IronlineTheme.accentSoft.opacity(0.6), in: RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusSmall))
                }
            }
        }
        .padding(IronlineTheme.spacingL)
        .background(IronlineTheme.surface, in: RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusLarge))
        .overlay(
            RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusLarge)
                .stroke(IronlineTheme.accent.opacity(0.35), lineWidth: 1)
        )
    }

    private func comparisonCard(_ comparison: SessionComparison) -> some View {
        VStack(alignment: .leading, spacing: IronlineTheme.spacingM) {
            HStack {
                Text("vs Previous Session")
                    .font(IronlineTheme.sectionTitle)
                    .foregroundStyle(IronlineTheme.textPrimary)
                Spacer()
                Text(comparison.previousDate.formatted(date: .abbreviated, time: .omitted))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(IronlineTheme.textSecondary)
            }

            HStack(spacing: IronlineTheme.spacingS) {
                deltaChip(
                    label: "Volume",
                    value: signedVolume(comparison.volumeDeltaKg),
                    isPositive: comparison.volumeDeltaKg >= 0
                )
                deltaChip(
                    label: "Reps",
                    value: signedInt(comparison.repsDelta),
                    isPositive: comparison.repsDelta >= 0
                )
                deltaChip(
                    label: "Sets",
                    value: signedInt(comparison.setsDelta),
                    isPositive: comparison.setsDelta >= 0
                )
            }
        }
        .padding(IronlineTheme.spacingL)
        .background(IronlineTheme.surface, in: RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusMedium))
        .overlay(
            RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusMedium)
                .stroke(IronlineTheme.border, lineWidth: 1)
        )
    }

    private func deltaChip(label: String, value: String, isPositive: Bool) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.system(size: 14, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(isPositive ? IronlineTheme.success : IronlineTheme.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(label)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(IronlineTheme.textTertiary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(
            isPositive ? IronlineTheme.successSoft.opacity(0.6) : IronlineTheme.surfaceElevated,
            in: RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusSmall)
        )
    }

    private var exerciseBreakdownCard: some View {
        VStack(alignment: .leading, spacing: IronlineTheme.spacingM) {
            Text("Exercises")
                .font(IronlineTheme.sectionTitle)
                .foregroundStyle(IronlineTheme.textPrimary)

            if performedExercises.isEmpty {
                Text("No completed sets recorded.")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(IronlineTheme.textSecondary)
            } else {
                VStack(spacing: IronlineTheme.spacingS) {
                    ForEach(performedExercises, id: \.id) { ex in
                        let bestSet = ex.sortedSets
                            .filter { $0.isCompleted && $0.setType != .warmup }
                            .max { $0.estimatedOneRMKg < $1.estimatedOneRMKg }
                            ?? ex.sortedSets.first(where: \.isCompleted)

                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(ex.exerciseNameSnapshot)
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(IronlineTheme.textPrimary)
                                Text("\(ex.completedSetCount) set\(ex.completedSetCount == 1 ? "" : "s") · \(UnitConverter.formatVolume(ex.totalVolumeKg, unit: preferences.weightUnit, compact: true))")
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(IronlineTheme.textSecondary)
                            }
                            Spacer()
                            if let best = bestSet {
                                Text("\(UnitConverter.formatWeight(best.weightKg, unit: preferences.weightUnit, includeUnit: true)) × \(best.actualReps)")
                                    .font(.system(size: 13, weight: .bold, design: .rounded).monospacedDigit())
                                    .foregroundStyle(IronlineTheme.textPrimary)
                            }
                        }
                        .padding(.vertical, 6)

                        if ex.id != performedExercises.last?.id {
                            Rectangle()
                                .fill(IronlineTheme.border.opacity(0.6))
                                .frame(height: 0.5)
                        }
                    }
                }
            }
        }
        .padding(IronlineTheme.spacingL)
        .background(IronlineTheme.surface, in: RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusMedium))
        .overlay(
            RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusMedium)
                .stroke(IronlineTheme.border, lineWidth: 1)
        )
    }

    private var notesCard: some View {
        VStack(alignment: .leading, spacing: IronlineTheme.spacingS) {
            Text("Workout Notes")
                .font(IronlineTheme.cardTitle)
                .foregroundStyle(IronlineTheme.textPrimary)

            TextField(
                "How did the session feel?",
                text: Binding(
                    get: { session.notes },
                    set: {
                        session.notes = $0
                        WorkoutSessionService.saveContext(modelContext)
                    }
                ),
                axis: .vertical
            )
            .lineLimit(3...6)
            .font(.system(size: 14))
            .foregroundStyle(IronlineTheme.textPrimary)
            .padding(IronlineTheme.spacingM)
            .background(IronlineTheme.surfaceInput, in: RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusSmall))
            .overlay(
                RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusSmall)
                    .stroke(IronlineTheme.border, lineWidth: 1)
            )
        }
        .padding(IronlineTheme.spacingL)
        .background(IronlineTheme.surface, in: RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusMedium))
        .overlay(
            RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusMedium)
                .stroke(IronlineTheme.border, lineWidth: 1)
        )
    }

    private var actionButtons: some View {
        VStack(spacing: IronlineTheme.spacingM) {
            PrimaryActionButton(title: "Save & Done", icon: "checkmark.circle.fill") {
                saveAndDone()
            }

            SecondaryActionButton(title: "Edit Workout", icon: "pencil") {
                HapticsManager.shared.buttonTap(enabled: preferences.hapticsEnabled)
                session.status = .active
                session.finishedAt = nil
                WorkoutSessionService.saveContext(modelContext)
                onEditAgain()
            }

            Button {
                showingDiscardDialog = true
            } label: {
                Text("Discard Workout")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(IronlineTheme.danger)
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
            }
            .buttonStyle(.plain)
        }
        .padding(.bottom, IronlineTheme.spacingL)
    }

    private func saveAndDone() {
        HapticsManager.shared.setCompleted(enabled: preferences.hapticsEnabled)
        WorkoutSessionService.saveContext(modelContext)
        LiveActivityService.shared.end()
        NotificationService.shared.cancelRestTimerNotifications()
        onDone()
    }

    private func signedInt(_ value: Int) -> String {
        value > 0 ? "+\(value)" : "\(value)"
    }

    private func signedVolume(_ deltaKg: Double) -> String {
        let prefix = deltaKg > 0 ? "+" : (deltaKg < 0 ? "-" : "")
        let formatted = UnitConverter.formatVolume(abs(deltaKg), unit: preferences.weightUnit, compact: true)
        return "\(prefix)\(formatted)"
    }
}

private struct FlowPRTags: View {
    let types: [PRType]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
                ForEach(types) { type in
                    HStack(spacing: 3) {
                        Image(systemName: type.iconName)
                            .font(.system(size: 9, weight: .bold))
                        Text(type.rawValue)
                            .font(.system(size: 10, weight: .bold))
                    }
                    .foregroundStyle(IronlineTheme.accentInk)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(IronlineTheme.accentFill, in: Capsule())
                }
            }
        }
    }
}
