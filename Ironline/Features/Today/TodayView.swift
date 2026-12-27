import SwiftData
import SwiftUI

public struct TodayView: View {
    public let onOpenSettings: () -> Void
    public let onStartDay: (WorkoutDay) -> Void
    public let onStartEmpty: () -> Void
    public let onResumeActive: (WorkoutSession) -> Void
    public let onOpenRoutines: () -> Void

    @Environment(\.modelContext) private var modelContext
    @Query(sort: \WorkoutSession.startedAt, order: .reverse) private var allSessions: [WorkoutSession]
    @Query(sort: \WorkoutSplit.sortOrder) private var splits: [WorkoutSplit]
    @Query private var preferencesList: [AppPreferences]

    @State private var rotationRevision = 0

    public init(
        onOpenSettings: @escaping () -> Void = {},
        onStartDay: @escaping (WorkoutDay) -> Void,
        onStartEmpty: @escaping () -> Void,
        onResumeActive: @escaping (WorkoutSession) -> Void,
        onOpenRoutines: @escaping () -> Void = {}
    ) {
        self.onOpenSettings = onOpenSettings
        self.onStartDay = onStartDay
        self.onStartEmpty = onStartEmpty
        self.onResumeActive = onResumeActive
        self.onOpenRoutines = onOpenRoutines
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

    private var primarySplit: WorkoutSplit? {
        if let activeSplit, !activeSplit.sortedDays.isEmpty {
            return activeSplit
        }
        return splits
            .filter { !$0.sortedDays.isEmpty }
            .sorted { lhs, rhs in
                if lhs.isActive != rhs.isActive { return lhs.isActive && !rhs.isActive }
                if lhs.sortOrder != rhs.sortOrder { return lhs.sortOrder < rhs.sortOrder }
                return lhs.createdAt < rhs.createdAt
            }
            .first
    }

    private var nonEmptySplits: [WorkoutSplit] {
        splits
            .filter { !$0.sortedDays.isEmpty }
            .sorted { lhs, rhs in
                if lhs.isActive != rhs.isActive { return lhs.isActive && !rhs.isActive }
                if lhs.sortOrder != rhs.sortOrder { return lhs.sortOrder < rhs.sortOrder }
                return lhs.createdAt < rhs.createdAt
            }
    }

    private var primaryDays: [WorkoutDay] {
        primarySplit?.sortedDays ?? []
    }

    private var otherSplits: [WorkoutSplit] {
        let primaryID = primarySplit?.id
        return splits
            .filter { $0.id != primaryID && !$0.sortedDays.isEmpty }
            .sorted { lhs, rhs in
                if lhs.sortOrder != rhs.sortOrder { return lhs.sortOrder < rhs.sortOrder }
                return lhs.createdAt < rhs.createdAt
            }
    }

    private var hasRoutinesListContent: Bool {
        !primaryDays.isEmpty || !otherSplits.isEmpty
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: IronlineTheme.spacingXL) {
                if let activeSession {
                    activeWorkoutCard(activeSession)
                } else {
                    upNextFocalCard
                }

                routinesSection
            }
            .padding(.horizontal, IronlineTheme.spacingL)
            .padding(.top, IronlineTheme.spacingS)
            .padding(.bottom, 112)
        }
        .background(IronlineTheme.background.ignoresSafeArea())
        .navigationTitle("Workout")
        .navigationBarTitleDisplayMode(.large)
    }

    // MARK: - Active Workout Card

    private func activeWorkoutCard(_ session: WorkoutSession) -> some View {
        let shape = RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusLarge, style: .continuous)

        return TimelineView(.periodic(from: .now, by: 1)) { context in
            let now = context.date
            let elapsed = session.durationSeconds(at: now)
            let timer = RestTimerEngine.snapshot(for: session, now: now)
            let totalSets = session.totalSetCount
            let completedSets = session.completedSetCount
            let progress = totalSets > 0 ? Double(completedSets) / Double(totalSets) : 0

            VStack(alignment: .leading, spacing: IronlineTheme.spacingM) {
                HStack(spacing: IronlineTheme.spacingS) {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(IronlineTheme.accent)
                            .frame(width: 7, height: 7)
                        Text("In progress")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(IronlineTheme.accent)
                    }

                    Spacer(minLength: IronlineTheme.spacingS)

                    if timer.status == .running {
                        Text("Rest \(UnitConverter.formatCountdown(timer.remainingSeconds))")
                            .font(.subheadline.weight(.medium).monospacedDigit())
                            .foregroundStyle(IronlineTheme.accent)
                    } else if timer.status == .paused {
                        Text("Paused \(UnitConverter.formatCountdown(timer.remainingSeconds))")
                            .font(.subheadline.weight(.medium).monospacedDigit())
                            .foregroundStyle(IronlineTheme.warning)
                    } else if timer.status == .finished {
                        Text("Rest done")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(IronlineTheme.success)
                    }
                }

                VStack(alignment: .leading, spacing: 5) {
                    Text(session.name.isEmpty ? "In progress" : session.name)
                        .font(.title2.weight(.bold))
                        .foregroundStyle(IronlineTheme.textPrimary)
                        .lineLimit(1)

                    Text("\(UnitConverter.formatDuration(elapsed)) · \(completedSets) of \(totalSets) sets")
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(IronlineTheme.textSecondary)
                }

                ProgressBarView(
                    progress: progress,
                    height: 3,
                    tint: IronlineTheme.accentFill,
                    trackColor: IronlineTheme.border
                )

                PrimaryActionButton("Resume Workout", icon: "play.fill") {
                    HapticsManager.shared.buttonTap(enabled: preferences.hapticsEnabled)
                    onResumeActive(session)
                }
                .accessibilityIdentifier("workout.resumeActive")
                .padding(.top, 2)
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(shape.fill(IronlineTheme.surface))
            .overlay(shape.strokeBorder(IronlineTheme.accent.opacity(0.35), lineWidth: 0.75))
            .contentShape(shape)
            .onTapGesture {
                HapticsManager.shared.buttonTap(enabled: preferences.hapticsEnabled)
                onResumeActive(session)
            }
        }
    }

    // MARK: - Next Up Focal Card (Idle State)

    @ViewBuilder
    private var upNextFocalCard: some View {
        let shape = RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusLarge, style: .continuous)

        if let day = nextDay {
            let splitName = day.split?.name ?? activeSplit?.name

            VStack(alignment: .leading, spacing: IronlineTheme.spacingM) {
                HStack(alignment: .center, spacing: IronlineTheme.spacingS) {
                    eyebrowText(splitName: splitName)
                        .font(.subheadline.weight(.medium))
                        .lineLimit(1)

                    Spacer(minLength: IronlineTheme.spacingS)

                    if rotationDayCount > 1 {
                        Button {
                            HapticsManager.shared.buttonTap(enabled: preferences.hapticsEnabled)
                            WorkoutSessionService.skipRotationDay(day, in: splits)
                            withAnimation(.easeOut(duration: 0.18)) {
                                rotationRevision += 1
                            }
                        } label: {
                            Text("Skip")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(IronlineTheme.textSecondary)
                                .padding(.vertical, 6)
                                .padding(.leading, 8)
                                .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("workout.skipRotation")
                    }
                }

                VStack(alignment: .leading, spacing: 5) {
                    Text(day.name)
                        .font(.title2.weight(.bold))
                        .foregroundStyle(IronlineTheme.textPrimary)
                        .lineLimit(1)

                    Text(routineStatsLabel(for: day))
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(IronlineTheme.textSecondary)
                        .lineLimit(1)
                }

                PrimaryActionButton("Start \(day.name)", icon: "play.fill") {
                    HapticsManager.shared.buttonTap(enabled: preferences.hapticsEnabled)
                    onStartDay(day)
                }
                .accessibilityIdentifier("workout.startNext")
                .padding(.top, 4)
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(shape.fill(IronlineTheme.surface))
            .overlay(shape.strokeBorder(IronlineTheme.border, lineWidth: 1))
            .contentShape(shape)
            .onTapGesture {
                HapticsManager.shared.buttonTap(enabled: preferences.hapticsEnabled)
                onStartDay(day)
            }
        } else {
            EmptyStateView(
                icon: "figure.strengthtraining.traditional",
                title: "Ready to train",
                message: "Start an empty workout now or add a routine in the Routines tab.",
                actionTitle: "Empty workout",
                actionIcon: "plus"
            ) {
                HapticsManager.shared.buttonTap(enabled: preferences.hapticsEnabled)
                onStartEmpty()
            }
            .background(shape.fill(IronlineTheme.surface))
            .overlay(shape.strokeBorder(IronlineTheme.border, lineWidth: 1))
        }
    }

    @ViewBuilder
    private func eyebrowText(splitName: String?) -> some View {
        if let splitName, !splitName.isEmpty, splitName != primarySplit?.name {
            HStack(spacing: 5) {
                Text(splitName)
                    .foregroundStyle(IronlineTheme.textSecondary)
                    .lineLimit(1)
                Text("·")
                    .foregroundStyle(IronlineTheme.textTertiary)
                    .layoutPriority(1)
                Text("Next")
                    .foregroundStyle(IronlineTheme.accent)
                    .layoutPriority(1)
            }
        } else {
            Text("Next")
                .foregroundStyle(IronlineTheme.accent)
        }
    }

    // MARK: - Routines Section

    @ViewBuilder
    private var routinesSection: some View {
        if hasRoutinesListContent || nextDay != nil || activeSession != nil {
            VStack(alignment: .leading, spacing: 0) {
                if !primaryDays.isEmpty, let split = primarySplit {
                    splitHeader(split)
                }

                HairlineDivider()

                ForEach(primaryDays) { day in
                    routineRow(day)
                    HairlineDivider()
                }

                if !otherSplits.isEmpty {
                    otherSplitsRow
                    HairlineDivider()
                }

                if nextDay != nil || activeSession != nil {
                    emptyWorkoutRow
                    HairlineDivider()
                }
            }
        }
    }

    @ViewBuilder
    private func splitHeader(_ split: WorkoutSplit) -> some View {
        if nonEmptySplits.count > 1 {
            Menu {
                ForEach(nonEmptySplits) { candidate in
                    Button {
                        switchActiveSplit(to: candidate)
                    } label: {
                        if candidate.id == split.id {
                            Label(candidate.name, systemImage: "checkmark")
                        } else {
                            Text(candidate.name)
                        }
                    }
                }

                Divider()

                Button {
                    HapticsManager.shared.buttonTap(enabled: preferences.hapticsEnabled)
                    onOpenRoutines()
                } label: {
                    Label("Manage splits", systemImage: "slider.horizontal.3")
                }
            } label: {
                HStack(spacing: 5) {
                    Text(split.name)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.caption2.weight(.semibold))
                }
                .font(.subheadline.weight(.medium))
                .foregroundStyle(IronlineTheme.textSecondary)
                .padding(.bottom, IronlineTheme.spacingS)
                .contentShape(Rectangle())
            }
        } else {
            Text(split.name)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(IronlineTheme.textSecondary)
                .padding(.bottom, IronlineTheme.spacingS)
        }
    }

    private func routineRow(_ day: WorkoutDay) -> some View {
        let exerciseCount = day.sortedExercises.count
        let countText = exerciseCount == 1 ? "1 exercise" : "\(exerciseCount) exercises"
        let isInProgress = activeSession?.sourceDayID == day.id
        let isNext = activeSession == nil && !isInProgress && nextDay?.id == day.id
        let statusText: String? = isInProgress ? "In progress" : (isNext ? "Next" : nil)
        let accessibilityText = statusText.map { "\(day.name), \($0), \(countText)" } ?? "\(day.name), \(countText)"

        return Button {
            HapticsManager.shared.buttonTap(enabled: preferences.hapticsEnabled)
            if let active = activeSession, active.sourceDayID == day.id {
                onResumeActive(active)
            } else {
                onStartDay(day)
            }
        } label: {
            HStack(spacing: IronlineTheme.spacingM) {
                HStack(spacing: IronlineTheme.spacingS) {
                    Text(day.name)
                        .font(.body.weight(.medium))
                        .foregroundStyle(IronlineTheme.textPrimary)
                        .lineLimit(1)

                    if let statusText {
                        Text(statusText)
                            .font(IronlineTheme.captionLabel)
                            .foregroundStyle(IronlineTheme.accent)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(
                                Capsule().fill(IronlineTheme.accentSoft)
                            )
                            .layoutPriority(1)
                    }
                }

                Spacer(minLength: IronlineTheme.spacingS)

                Text(countText)
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(IronlineTheme.textSecondary)

                Image(systemName: "play.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle((isNext || isInProgress) ? IronlineTheme.accent : IronlineTheme.textTertiary)
            }
            .padding(.vertical, 14)
            .frame(minHeight: 50)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityText)
        .accessibilityIdentifier("workout.routine.\(day.name)")
    }

    private var otherSplitsRow: some View {
        let names = otherSplits.map(\.name).joined(separator: ", ")

        return Button {
            HapticsManager.shared.buttonTap(enabled: preferences.hapticsEnabled)
            onOpenRoutines()
        } label: {
            HStack(spacing: IronlineTheme.spacingM) {
                HStack(spacing: 5) {
                    Text("Other splits")
                        .foregroundStyle(IronlineTheme.textSecondary)
                        .layoutPriority(1)
                    Text("·")
                        .foregroundStyle(IronlineTheme.textTertiary)
                        .layoutPriority(1)
                    Text(names)
                        .foregroundStyle(IronlineTheme.textTertiary)
                        .lineLimit(1)
                }
                .font(.subheadline)
                .lineLimit(1)

                Spacer(minLength: IronlineTheme.spacingS)

                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(IronlineTheme.textTertiary)
            }
            .padding(.vertical, 14)
            .frame(minHeight: 50)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Other splits, \(names)")
    }

    private var emptyWorkoutRow: some View {
        Button {
            HapticsManager.shared.buttonTap(enabled: preferences.hapticsEnabled)
            onStartEmpty()
        } label: {
            HStack(spacing: IronlineTheme.spacingM) {
                Image(systemName: "plus")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(IronlineTheme.textSecondary)

                Text("Empty workout")
                    .font(.body.weight(.medium))
                    .foregroundStyle(IronlineTheme.textPrimary)

                Spacer()
            }
            .padding(.vertical, 14)
            .frame(minHeight: 50)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Helpers

    private func switchActiveSplit(to selectedSplit: WorkoutSplit) {
        HapticsManager.shared.buttonTap(enabled: preferences.hapticsEnabled)
        for existing in splits {
            let shouldBeActive = existing.id == selectedSplit.id
            if existing.isActive != shouldBeActive {
                existing.isActive = shouldBeActive
                existing.updatedAt = Date()
            }
        }
        WorkoutSessionService.saveContext(modelContext)
        withAnimation(.easeOut(duration: 0.18)) {
            rotationRevision += 1
        }
    }

    private func routineStatsLabel(for day: WorkoutDay) -> String {
        let exercises = day.sortedExercises
        let exerciseCount = exercises.count
        guard exerciseCount > 0 else { return "No exercises yet" }
        let totalSets = exercises.reduce(0) { $0 + $1.targetSets }
        let exLabel = exerciseCount == 1 ? "1 exercise" : "\(exerciseCount) exercises"
        let setLabel = totalSets == 1 ? "1 set" : "\(totalSets) sets"
        return "\(exLabel) · \(setLabel)"
    }
}
