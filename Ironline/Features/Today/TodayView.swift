import SwiftData
import SwiftUI

public struct TodayView: View {
    public let onOpenSettings: () -> Void
    public let onStartDay: (WorkoutDay) -> Void
    public let onStartEmpty: () -> Void
    public let onResumeActive: (WorkoutSession) -> Void

    @Query(sort: \WorkoutSession.startedAt, order: .reverse) private var allSessions: [WorkoutSession]
    @Query(sort: \WorkoutSplit.sortOrder) private var splits: [WorkoutSplit]
    @Query private var preferencesList: [AppPreferences]

    @State private var rotationRevision = 0

    public init(
        onOpenSettings: @escaping () -> Void = {},
        onStartDay: @escaping (WorkoutDay) -> Void,
        onStartEmpty: @escaping () -> Void,
        onResumeActive: @escaping (WorkoutSession) -> Void
    ) {
        self.onOpenSettings = onOpenSettings
        self.onStartDay = onStartDay
        self.onStartEmpty = onStartEmpty
        self.onResumeActive = onResumeActive
    }

    private var preferences: AppPreferences {
        preferencesList.first ?? AppPreferences()
    }

    private var activeSession: WorkoutSession? {
        WorkoutSessionService.activeSession(from: allSessions)
    }

    private var completedSessions: [WorkoutSession] {
        allSessions.filter { $0.status == .completed }
    }

    private var activeSplit: WorkoutSplit? {
        WorkoutSessionService.activeRotationSplit(from: splits)
    }

    private var rotationDayCount: Int {
        WorkoutSessionService.rotationDays(from: splits).count
    }

    private var nextDay: WorkoutDay? {
        _ = rotationRevision
        let suggested = WorkoutSessionService.nextRotationWorkoutDay(
            from: splits,
            history: completedSessions
        )
        // If the suggested routine is already active, preview the next routine in rotation after it.
        if let active = activeSession,
           let suggested,
           active.sourceDayID == suggested.id {
            let days = WorkoutSessionService.rotationDays(from: splits)
            if days.count > 1,
               let idx = days.firstIndex(where: { $0.id == suggested.id }) {
                return days[(idx + 1) % days.count]
            }
        }
        return suggested
    }

    private var lastCompletedInRotation: (day: WorkoutDay, completedAt: Date)? {
        WorkoutSessionService.lastCompletedDayInRotation(
            from: splits,
            history: completedSessions
        )
    }

    private var groupedRoutineSplits: [WorkoutSplit] {
        splits
            .filter { !$0.sortedDays.isEmpty }
            .sorted { lhs, rhs in
                if lhs.isActive != rhs.isActive { return lhs.isActive && !rhs.isActive }
                if lhs.sortOrder != rhs.sortOrder { return lhs.sortOrder < rhs.sortOrder }
                return lhs.createdAt < rhs.createdAt
            }
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: IronlineTheme.spacingXL) {
                if let activeSession {
                    activeWorkoutCard(activeSession)
                }

                upNextSection

                if !groupedRoutineSplits.isEmpty {
                    savedRoutinesSection
                }

                if nextDay != nil || !groupedRoutineSplits.isEmpty {
                    emptyWorkoutRow
                }
            }
            .padding(.horizontal, IronlineTheme.spacingL)
            .padding(.top, IronlineTheme.spacingS)
            .padding(.bottom, 96)
        }
        .background(IronlineTheme.background.ignoresSafeArea())
        .navigationTitle("Workout")
        .navigationBarTitleDisplayMode(.large)
    }

    // MARK: - Active Workout Focal Surface

    private func activeWorkoutCard(_ session: WorkoutSession) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let now = context.date
            let elapsed = session.durationSeconds(at: now)
            let timer = RestTimerEngine.snapshot(for: session, now: now)
            let totalSets = session.totalSetCount
            let completedSets = session.completedSetCount
            let progress = totalSets > 0 ? Double(completedSets) / Double(totalSets) : 0

            CardContainer(
                padding: IronlineTheme.spacingL,
                fillColor: IronlineTheme.accentSoft
            ) {
                VStack(alignment: .leading, spacing: IronlineTheme.spacingM) {
                    HStack(spacing: IronlineTheme.spacingS) {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(IronlineTheme.accent)
                                .frame(width: 7, height: 7)
                            Text("IN PROGRESS")
                                .font(.caption2.weight(.bold))
                                .tracking(0.6)
                                .foregroundStyle(IronlineTheme.accent)
                        }

                        Spacer()

                        if timer.status == .running {
                            Text("REST \(UnitConverter.formatCountdown(timer.remainingSeconds))")
                                .font(.caption.weight(.bold).monospacedDigit())
                                .foregroundStyle(IronlineTheme.accent)
                        } else if timer.status == .paused {
                            Text("PAUSED \(UnitConverter.formatCountdown(timer.remainingSeconds))")
                                .font(.caption.weight(.bold).monospacedDigit())
                                .foregroundStyle(IronlineTheme.warning)
                        } else if timer.status == .finished {
                            Text("REST DONE")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(IronlineTheme.success)
                        }
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text(session.name.isEmpty ? "Active Workout" : session.name)
                            .font(.title2.weight(.bold))
                            .foregroundStyle(IronlineTheme.textPrimary)
                            .lineLimit(1)

                        HStack(spacing: IronlineTheme.spacingS) {
                            Text(UnitConverter.formatDuration(elapsed))
                                .font(IronlineTheme.tabularBody(.semibold))
                                .foregroundStyle(IronlineTheme.textSecondary)

                            Text("·")
                                .foregroundStyle(IronlineTheme.textTertiary)

                            Text("\(completedSets)/\(totalSets) sets")
                                .font(IronlineTheme.tabularBody(.medium))
                                .foregroundStyle(IronlineTheme.textSecondary)
                        }
                    }

                    ProgressBarView(
                        progress: progress,
                        height: 3,
                        tint: IronlineTheme.accentFill,
                        trackColor: IronlineTheme.accent.opacity(0.18)
                    )

                    PrimaryActionButton("Resume Workout", icon: "play.fill") {
                        HapticsManager.shared.buttonTap(enabled: preferences.hapticsEnabled)
                        onResumeActive(session)
                    }
                    .accessibilityIdentifier("workout.resumeActive")
                    .padding(.top, 2)
                }
            }
        }
    }

    // MARK: - Up Next in Rotation

    @ViewBuilder
    private var upNextSection: some View {
        if let day = nextDay {
            let splitName = day.split?.name ?? activeSplit?.name
            let eyebrow = activeSession == nil
                ? [splitName, "Next"].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
                : "Next After This"

            CardContainer(padding: IronlineTheme.spacingL) {
                VStack(alignment: .leading, spacing: IronlineTheme.spacingM) {
                    Text(eyebrow.uppercased())
                        .font(.caption.weight(.semibold))
                        .tracking(0.5)
                        .foregroundStyle(activeSession == nil ? IronlineTheme.accent : IronlineTheme.textSecondary)

                    VStack(alignment: .leading, spacing: 5) {
                        Text(day.name)
                            .font(.title2.weight(.bold))
                            .foregroundStyle(IronlineTheme.textPrimary)
                            .lineLimit(1)

                        let preview = exercisePreview(for: day)
                        if !preview.isEmpty {
                            Text(preview)
                                .font(.subheadline)
                                .foregroundStyle(IronlineTheme.textSecondary)
                                .lineLimit(1)
                        }
                    }

                    if activeSession == nil {
                        PrimaryActionButton("Start Workout", icon: "play.fill") {
                            HapticsManager.shared.buttonTap(enabled: preferences.hapticsEnabled)
                            onStartDay(day)
                        }
                        .accessibilityIdentifier("workout.startNext")
                        .padding(.top, 2)
                    } else {
                        SecondaryActionButton("Start \(day.name) Instead", icon: "play.fill") {
                            HapticsManager.shared.buttonTap(enabled: preferences.hapticsEnabled)
                            onStartDay(day)
                        }
                        .padding(.top, 2)
                    }

                    rotationControls(currentDay: day)
                }
            }
        } else if activeSession == nil {
            CardContainer(padding: IronlineTheme.spacingL) {
                EmptyStateView(
                    icon: "figure.strengthtraining.traditional",
                    title: "Ready to train",
                    message: "Start an empty workout now or add a routine in the Routines tab.",
                    actionTitle: "Start Empty Workout",
                    actionIcon: "plus"
                ) {
                    HapticsManager.shared.buttonTap(enabled: preferences.hapticsEnabled)
                    onStartEmpty()
                }
            }
        }
    }

    @ViewBuilder
    private func rotationControls(currentDay: WorkoutDay) -> some View {
        let canSkip = rotationDayCount > 1
        let repeatableDay: WorkoutDay? = {
            guard let last = lastCompletedInRotation, last.day.id != currentDay.id else {
                return nil
            }
            return last.day
        }()

        if canSkip || repeatableDay != nil {
            HStack(spacing: IronlineTheme.spacingL) {
                if canSkip {
                    Button {
                        HapticsManager.shared.buttonTap(enabled: preferences.hapticsEnabled)
                        WorkoutSessionService.skipRotationDay(currentDay, in: splits)
                        withAnimation(.easeOut(duration: 0.18)) {
                            rotationRevision += 1
                        }
                    } label: {
                        Label("Skip", systemImage: "forward.end")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(IronlineTheme.textSecondary)
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("workout.skipRotation")
                }

                if let repeatable = repeatableDay {
                    Button {
                        HapticsManager.shared.buttonTap(enabled: preferences.hapticsEnabled)
                        onStartDay(repeatable)
                    } label: {
                        Label("Repeat \(repeatable.name)", systemImage: "arrow.counterclockwise")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(IronlineTheme.textSecondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("workout.skipRotation")
                }

                Spacer(minLength: 0)
            }
        }
    }

    // MARK: - Saved Routines (Flat Hairline List)

    private var savedRoutinesSection: some View {
        let showSplitHeaders = groupedRoutineSplits.count > 1

        return VStack(alignment: .leading, spacing: IronlineTheme.spacingL) {
            if !showSplitHeaders, let split = groupedRoutineSplits.first {
                VStack(alignment: .leading, spacing: 0) {
                    SectionHeader(split.name)
                        .padding(.bottom, IronlineTheme.spacingS)
                    routineRows(for: split.sortedDays)
                }
            } else {
                VStack(alignment: .leading, spacing: IronlineTheme.spacingL) {
                    ForEach(groupedRoutineSplits) { split in
                        VStack(alignment: .leading, spacing: 0) {
                            SectionHeader(split.name)
                                .padding(.bottom, IronlineTheme.spacingS)
                            routineRows(for: split.sortedDays)
                        }
                    }
                }
            }
        }
    }

    private func routineRows(for days: [WorkoutDay]) -> some View {
        VStack(spacing: 0) {
            HairlineDivider()

            ForEach(Array(days.enumerated()), id: \.element.id) { index, day in
                let isUpNext = day.id == nextDay?.id

                Button {
                    HapticsManager.shared.buttonTap(enabled: preferences.hapticsEnabled)
                    onStartDay(day)
                } label: {
                    HStack(spacing: IronlineTheme.spacingM) {
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 7) {
                                Text(day.name)
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(IronlineTheme.textPrimary)
                                    .lineLimit(1)

                                if isUpNext {
                                    Circle()
                                        .fill(IronlineTheme.accentFill)
                                        .frame(width: 6, height: 6)
                                        .accessibilityLabel("Up Next")
                                }
                            }

                            let preview = exercisePreview(for: day)
                            Text(preview.isEmpty ? dayCountLabel(for: day) : preview)
                                .font(.subheadline)
                                .foregroundStyle(IronlineTheme.textSecondary)
                                .lineLimit(1)
                        }

                        Spacer(minLength: IronlineTheme.spacingS)

                        Image(systemName: "play.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(isUpNext ? IronlineTheme.accent : IronlineTheme.textTertiary)
                    }
                    .padding(.vertical, 13)
                    .frame(minHeight: 54)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isUpNext ? "\(day.name), Up Next" : day.name)
                .accessibilityIdentifier("workout.routine.\(day.name)")

                if index < days.count - 1 {
                    HairlineDivider()
                }
            }

            HairlineDivider()
        }
    }

    // MARK: - Start Empty Workout Row

    private var emptyWorkoutRow: some View {
        VStack(spacing: 0) {
            HairlineDivider()

            Button {
                HapticsManager.shared.buttonTap(enabled: preferences.hapticsEnabled)
                onStartEmpty()
            } label: {
                HStack(spacing: IronlineTheme.spacingM) {
                    Image(systemName: "plus.circle")
                        .font(.body.weight(.medium))
                        .foregroundStyle(IronlineTheme.accent)

                    Text("Start Empty Workout")
                        .font(.body.weight(.medium))
                        .foregroundStyle(IronlineTheme.textPrimary)

                    Spacer()

                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(IronlineTheme.textTertiary)
                }
                .padding(.vertical, 14)
                .frame(minHeight: 52)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            HairlineDivider()
        }
    }

    // MARK: - Helpers

    private func exercisePreview(for day: WorkoutDay) -> String {
        let names = day.sortedExercises.map(\.exerciseNameSnapshot).filter { !$0.isEmpty }
        guard !names.isEmpty else { return "" }
        if names.count <= 4 {
            return names.joined(separator: ", ")
        }
        return names.prefix(4).joined(separator: ", ") + "…"
    }

    private func dayCountLabel(for day: WorkoutDay) -> String {
        let count = day.sortedExercises.count
        return count == 0 ? "No exercises yet" : "\(count) \(count == 1 ? "exercise" : "exercises")"
    }
}
