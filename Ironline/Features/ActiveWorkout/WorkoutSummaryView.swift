import SwiftUI
import SwiftData

/// Calm, native-grouped V2 post-workout summary with clean stats, PR highlights, session comparison,
/// hairline-separated exercise list, inline notes, and single-owner Done/Edit/Discard actions.
public struct WorkoutSummaryView: View {
    public let session: WorkoutSession
    public let preferences: AppPreferences
    public let allSessions: [WorkoutSession]
    public let onDone: () -> Void
    public let onEditAgain: () -> Void
    public let onDiscard: () -> Void

    @Environment(\.modelContext) private var modelContext

    @State private var showingDiscardDialog = false
    @State private var showingEditSheet = false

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

    private var achievedPRs: [(exerciseName: String, equipment: Equipment, set: LoggedSet)] {
        var result: [(String, Equipment, LoggedSet)] = []
        for ex in session.sortedExercises {
            for s in ex.sortedSets where s.isCompleted && !s.achievedPRTypes.isEmpty {
                result.append((ex.exerciseNameSnapshot, ex.equipment, s))
            }
        }
        return result
    }

    private var previousSessionComparison: SessionComparison? {
        AnalyticsEngine.compare(session: session, against: allSessions)
    }

    public var body: some View {
        NavigationStack {
            if session.isDeleted || session.modelContext == nil {
                Color.clear
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: IronlineTheme.spacingXL) {
                        headerSection
                        statsRow

                        if !achievedPRs.isEmpty {
                            prSection
                        }

                        if let comparison = previousSessionComparison {
                            comparisonSection(comparison)
                        }

                        exercisesSection
                        notesSection
                        actionsSection
                    }
                    .padding(.horizontal, IronlineTheme.spacingL)
                    .padding(.top, IronlineTheme.spacingM)
                    .padding(.bottom, IronlineTheme.spacingXL)
                }
                .background(IronlineTheme.background.ignoresSafeArea())
                .navigationTitle("Summary")
                #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                #endif
                .sheet(isPresented: $showingEditSheet, onDismiss: {
                    if session.isDeleted || session.modelContext == nil {
                        onDiscard()
                    }
                }) {
                    NavigationStack {
                        WorkoutDetailView(session: session)
                            .toolbar {
                                ToolbarItem(placement: .cancellationAction) {
                                    Button("Done") {
                                        showingEditSheet = false
                                    }
                                    .fontWeight(.semibold)
                                    .foregroundStyle(IronlineTheme.accent)
                                }
                            }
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
    }

    // MARK: - Header

    private var headerSection: some View {
        VStack(spacing: IronlineTheme.spacingS) {
            ZStack {
                Circle()
                    .fill(IronlineTheme.successSoft)
                    .frame(width: 60, height: 60)
                Image(systemName: achievedPRs.isEmpty ? "checkmark" : "trophy.fill")
                    .font(.system(size: achievedPRs.isEmpty ? 26 : 24, weight: .semibold))
                    .foregroundStyle(IronlineTheme.success)
            }
            .padding(.bottom, 2)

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
            .font(.title2.weight(.bold))
            .foregroundStyle(IronlineTheme.textPrimary)
            .multilineTextAlignment(.center)

            Text((session.finishedAt ?? session.startedAt).formatted(date: .abbreviated, time: .shortened))
                .font(.subheadline)
                .foregroundStyle(IronlineTheme.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, IronlineTheme.spacingS)
    }

    // MARK: - 4-Stat Borderless Summary Row

    private var statsRow: some View {
        VStack(spacing: IronlineTheme.spacingM) {
            HairlineDivider()

            HStack(spacing: IronlineTheme.spacingS) {
                statItem(label: "Duration", value: UnitConverter.formatDuration(session.durationSeconds()))
                statItem(
                    label: "Volume",
                    value: UnitConverter.formatVolume(session.totalVolumeKg, unit: preferences.weightUnit, compact: true)
                )
                statItem(label: "Sets", value: "\(session.completedSetCount)")
                statItem(label: "Reps", value: "\(session.totalReps)")
            }

            HairlineDivider()
        }
    }

    private func statItem(label: String, value: String) -> some View {
        VStack(spacing: 3) {
            Text(value)
                .font(IronlineTheme.metricNumber(18))
                .foregroundStyle(IronlineTheme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Text(label)
                .font(.caption.weight(.medium))
                .foregroundStyle(IronlineTheme.textTertiary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    // MARK: - PR Highlights (only when achieved)

    private var prSection: some View {
        VStack(alignment: .leading, spacing: IronlineTheme.spacingS) {
            SectionHeader("Personal records", subtitle: "\(achievedPRs.count) set\(achievedPRs.count == 1 ? "" : "s")")

            VStack(spacing: 0) {
                ForEach(Array(achievedPRs.enumerated()), id: \.offset) { index, item in
                    HStack(alignment: .center, spacing: IronlineTheme.spacingM) {
                        Image(systemName: "trophy.fill")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(IronlineTheme.accent)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.exerciseName)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(IronlineTheme.textPrimary)
                            Text(item.set.achievedPRTypes.map(\.rawValue).joined(separator: " · "))
                                .font(.caption)
                                .foregroundStyle(IronlineTheme.accent)
                        }

                        Spacer(minLength: 8)

                        Text(formatSetSummary(item.set, equipment: item.equipment))
                            .font(.subheadline.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(IronlineTheme.textPrimary)
                    }
                    .padding(.vertical, 12)

                    if index < achievedPRs.count - 1 {
                        HairlineDivider(leadingInset: 28)
                    }
                }
            }
            .padding(.horizontal, IronlineTheme.spacingM)
            .background(IronlineTheme.surface, in: RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusMedium, style: .continuous))
        }
    }

    // MARK: - Previous Session Comparison (only when exists)

    private func comparisonSection(_ comparison: SessionComparison) -> some View {
        VStack(alignment: .leading, spacing: IronlineTheme.spacingS) {
            SectionHeader(
                "vs previous",
                subtitle: comparison.previousDate.formatted(date: .abbreviated, time: .omitted)
            )

            HStack(spacing: IronlineTheme.spacingM) {
                comparisonItem(
                    label: "Volume",
                    value: signedVolume(comparison.volumeDeltaKg),
                    isPositive: comparison.volumeDeltaKg > 0.01
                )
                comparisonItem(
                    label: "Reps",
                    value: signedInt(comparison.repsDelta),
                    isPositive: comparison.repsDelta > 0
                )
                comparisonItem(
                    label: "Sets",
                    value: signedInt(comparison.setsDelta),
                    isPositive: comparison.setsDelta > 0
                )
            }
            .padding(.vertical, 12)
            .padding(.horizontal, IronlineTheme.spacingM)
            .background(IronlineTheme.surface, in: RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusMedium, style: .continuous))
        }
    }

    private func comparisonItem(label: String, value: String, isPositive: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.caption)
                .foregroundStyle(IronlineTheme.textTertiary)
            Text(value)
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(isPositive ? IronlineTheme.success : IronlineTheme.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Hairline-Separated Exercise Summary

    private var exercisesSection: some View {
        VStack(alignment: .leading, spacing: IronlineTheme.spacingS) {
            SectionHeader("Exercises")

            if performedExercises.isEmpty {
                Text("No completed sets recorded.")
                    .font(.subheadline)
                    .foregroundStyle(IronlineTheme.textSecondary)
                    .padding(.vertical, IronlineTheme.spacingS)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(performedExercises.enumerated()), id: \.element.id) { index, ex in
                        let bestSet = ex.sortedSets
                            .filter { $0.isCompleted && $0.setType != .warmup }
                            .max { $0.estimatedOneRMKg < $1.estimatedOneRMKg }
                            ?? ex.sortedSets.first(where: \.isCompleted)

                        HStack(spacing: IronlineTheme.spacingM) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(ex.exerciseNameSnapshot)
                                    .font(.body.weight(.medium))
                                    .foregroundStyle(IronlineTheme.textPrimary)
                                Text("\(ex.completedSetCount) set\(ex.completedSetCount == 1 ? "" : "s") · \(UnitConverter.formatVolume(ex.totalVolumeKg, unit: preferences.weightUnit, compact: true))")
                                    .font(.caption)
                                    .foregroundStyle(IronlineTheme.textSecondary)
                            }
                            Spacer(minLength: 8)
                            if let best = bestSet {
                                Text(formatSetSummary(best, equipment: ex.equipment))
                                    .font(.subheadline.weight(.semibold))
                                    .monospacedDigit()
                                    .foregroundStyle(IronlineTheme.textPrimary)
                            }
                        }
                        .padding(.vertical, 12)

                        if index < performedExercises.count - 1 {
                            HairlineDivider()
                        }
                    }
                }
                .padding(.horizontal, IronlineTheme.spacingM)
                .background(IronlineTheme.surface, in: RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusMedium, style: .continuous))
            }
        }
    }

    // MARK: - Inline Notes

    private var notesSection: some View {
        VStack(alignment: .leading, spacing: IronlineTheme.spacingS) {
            SectionHeader("Notes")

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
            .font(.subheadline)
            .foregroundStyle(IronlineTheme.textPrimary)
            .padding(IronlineTheme.spacingM)
            .background(IronlineTheme.surface, in: RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusMedium, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusMedium, style: .continuous)
                    .strokeBorder(IronlineTheme.border, lineWidth: 0.75)
            )
        }
    }

    // MARK: - Bottom Actions

    private var actionsSection: some View {
        VStack(spacing: IronlineTheme.spacingS) {
            PrimaryActionButton("Done") {
                saveAndDone()
            }
            .accessibilityIdentifier("summary.saveDone")

            Button {
                HapticsManager.shared.buttonTap(enabled: preferences.hapticsEnabled)
                showingEditSheet = true
            } label: {
                Text("Edit workout")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(IronlineTheme.textPrimary)
                    .frame(maxWidth: .infinity, minHeight: 46)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button {
                showingDiscardDialog = true
            } label: {
                Text("Discard workout")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(IronlineTheme.danger)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.top, IronlineTheme.spacingM)
        }
    }

    private func saveAndDone() {
        HapticsManager.shared.setCompleted(enabled: preferences.hapticsEnabled)
        WorkoutSessionService.saveContext(modelContext)
        LiveActivityService.shared.end()
        NotificationService.shared.cancelRestTimerNotifications()
        onDone()
    }

    private func formatSetSummary(_ set: LoggedSet, equipment: Equipment) -> String {
        if set.weightKg <= 0 && equipment == .bodyweight {
            return "BW × \(set.actualReps)"
        }
        return "\(UnitConverter.formatWeight(set.weightKg, unit: preferences.weightUnit, includeUnit: true)) × \(set.actualReps)"
    }

    private func signedInt(_ value: Int) -> String {
        value > 0 ? "+\(value)" : "\(value)"
    }

    private func signedVolume(_ deltaKg: Double) -> String {
        if abs(deltaKg) <= 0.01 {
            return UnitConverter.formatVolume(0, unit: preferences.weightUnit, compact: true)
        }
        let prefix = deltaKg > 0 ? "+" : "−"
        let formatted = UnitConverter.formatVolume(abs(deltaKg), unit: preferences.weightUnit, compact: true)
        return "\(prefix)\(formatted)"
    }
}
