import SwiftUI
import SwiftData
import Charts

public struct IronlineProgressView: View {
    @Query(
        filter: #Predicate<WorkoutSession> { $0.statusRaw == "completed" },
        sort: \WorkoutSession.startedAt,
        order: .reverse
    ) private var completedSessions: [WorkoutSession]

    @Query private var preferencesList: [AppPreferences]

    @State private var consistencyMode: ConsistencyMode = .weekly
    @State private var muscleRange: MuscleRange = .thirtyDays
    @State private var searchText: String = ""

    private enum ConsistencyMode: String, CaseIterable, Identifiable {
        case weekly = "Weekly"
        case monthly = "Monthly"
        var id: String { rawValue }
    }

    private enum MuscleRange: String, CaseIterable, Identifiable {
        case sevenDays = "7D"
        case thirtyDays = "30D"
        case ninetyDays = "90D"
        case all = "All"

        var id: String { rawValue }

        func startDate(from now: Date = Date(), calendar: Calendar = .current) -> Date? {
            switch self {
            case .sevenDays: return calendar.date(byAdding: .day, value: -7, to: now)
            case .thirtyDays: return calendar.date(byAdding: .day, value: -30, to: now)
            case .ninetyDays: return calendar.date(byAdding: .day, value: -90, to: now)
            case .all: return nil
            }
        }
    }

    public init() {}

    private var preferences: AppPreferences {
        preferencesList.first ?? AppPreferences()
    }

    private var unit: WeightUnit {
        preferences.weightUnit
    }

    private var prSummaries: [ExercisePRSummary] {
        AnalyticsEngine.exercisePRSummaries(from: completedSessions)
    }

    private var filteredExercises: [ExercisePRSummary] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return prSummaries }
        return prSummaries.filter {
            $0.exerciseName.localizedCaseInsensitiveContains(query) ||
            $0.muscleGroup.rawValue.localizedCaseInsensitiveContains(query) ||
            $0.equipment.rawValue.localizedCaseInsensitiveContains(query)
        }
    }

    private var topPRs: [ExercisePRSummary] {
        Array(
            prSummaries
                .sorted { $0.heaviestWeightDate > $1.heaviestWeightDate }
                .prefix(4)
        )
    }

    private var consistencyPoints: [PeriodConsistencyPoint] {
        switch consistencyMode {
        case .weekly:
            return AnalyticsEngine.weeklyConsistency(from: completedSessions, weeks: 8)
        case .monthly:
            return AnalyticsEngine.monthlyConsistency(from: completedSessions, months: 6)
        }
    }

    private var muscleVolumes: [MuscleGroupVolume] {
        AnalyticsEngine.muscleGroupSets(from: completedSessions, since: muscleRange.startDate())
    }

    private var completedThisWeek: Int {
        AnalyticsEngine.completedThisWeek(from: completedSessions)
    }

    private var streakWeeks: Int {
        AnalyticsEngine.currentStreakWeeks(
            from: completedSessions,
            weeklyGoal: preferences.weeklyWorkoutGoal
        )
    }

    private var totalVolumeKg: Double {
        completedSessions.reduce(0) { $0 + $1.totalVolumeKg }
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: IronlineTheme.spacingL) {
                    if completedSessions.isEmpty {
                        emptyState
                    } else {
                        consistencyHeroRow
                        consistencyChartCard
                        muscleGroupChartCard
                        if !topPRs.isEmpty {
                            personalRecordsSection
                        }
                        exerciseDirectorySection
                    }
                }
                .padding(.horizontal, IronlineTheme.spacingL)
                .padding(.top, IronlineTheme.spacingS)
                .padding(.bottom, 100)
            }
            .background(IronlineTheme.background.ignoresSafeArea())
            .navigationTitle("Progress")
            .searchable(text: $searchText, prompt: "Search exercises")
        }
    }

    private var emptyState: some View {
        EmptyStateView(
            icon: "chart.line.uptrend.xyaxis",
            title: "No Progress Data Yet",
            message: "Complete your first workout to unlock progression charts, personal records, muscle volume, and weekly consistency streaks."
        )
        .padding(.top, 60)
    }

    // MARK: - Consistency Hero

    private var consistencyHeroRow: some View {
        VStack(spacing: IronlineTheme.spacingM) {
            HStack(spacing: IronlineTheme.spacingM) {
                MetricTile(
                    label: "This Week",
                    value: "\(completedThisWeek)/\(preferences.weeklyWorkoutGoal)",
                    subtitle: "Goal progress",
                    icon: "checkmark.circle.fill",
                    tint: completedThisWeek >= preferences.weeklyWorkoutGoal ? IronlineTheme.success : IronlineTheme.accent
                )
                MetricTile(
                    label: "Streak",
                    value: "\(streakWeeks)",
                    subtitle: streakWeeks == 1 ? "week" : "weeks",
                    icon: "flame.fill",
                    tint: IronlineTheme.warning
                )
            }

            HStack(spacing: IronlineTheme.spacingM) {
                MetricTile(
                    label: "Workouts",
                    value: "\(completedSessions.count)",
                    subtitle: "Completed",
                    icon: "dumbbell.fill",
                    tint: IronlineTheme.info
                )
                MetricTile(
                    label: "Lifetime Vol.",
                    value: UnitConverter.formatVolume(totalVolumeKg, unit: unit, compact: true),
                    subtitle: "Working sets",
                    icon: "scalemass.fill",
                    tint: IronlineTheme.accent
                )
            }
        }
    }

    // MARK: - Consistency Chart

    private var consistencyChartCard: some View {
        CardContainer {
            VStack(alignment: .leading, spacing: IronlineTheme.spacingM) {
                HStack {
                    Text("Consistency")
                        .font(IronlineTheme.sectionTitle)
                        .foregroundStyle(IronlineTheme.textPrimary)
                    Spacer()
                    Picker("Period", selection: $consistencyMode) {
                        ForEach(ConsistencyMode.allCases) { mode in
                            Text(mode.rawValue).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 170)
                }

                Chart(consistencyPoints) { point in
                    BarMark(
                        x: .value("Period", point.label),
                        y: .value("Workouts", point.workoutCount)
                    )
                    .foregroundStyle(
                        point.workoutCount > 0 ? IronlineTheme.accentFill : IronlineTheme.surfaceElevated
                    )
                    .cornerRadius(6)

                    if consistencyMode == .weekly {
                        RuleMark(y: .value("Goal", preferences.weeklyWorkoutGoal))
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                            .foregroundStyle(IronlineTheme.textTertiary)
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading) { _ in
                        AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                            .foregroundStyle(IronlineTheme.border)
                        AxisValueLabel()
                            .foregroundStyle(IronlineTheme.textSecondary)
                    }
                }
                .chartXAxis {
                    AxisMarks { _ in
                        AxisValueLabel()
                            .foregroundStyle(IronlineTheme.textSecondary)
                    }
                }
                .frame(height: 190)

                if consistencyMode == .weekly {
                    Text("Dashed line marks your weekly goal (\(preferences.weeklyWorkoutGoal) workouts).")
                        .font(.caption)
                        .foregroundStyle(IronlineTheme.textSecondary)
                }
            }
        }
    }

    // MARK: - Muscle Group Volume Chart

    private var muscleGroupChartCard: some View {
        CardContainer {
            VStack(alignment: .leading, spacing: IronlineTheme.spacingM) {
                HStack {
                    Text("Sets by Muscle")
                        .font(IronlineTheme.sectionTitle)
                        .foregroundStyle(IronlineTheme.textPrimary)
                    Spacer()
                    HStack(spacing: 6) {
                        ForEach(MuscleRange.allCases) { range in
                            Button {
                                HapticsManager.shared.buttonTap(enabled: preferences.hapticsEnabled)
                                muscleRange = range
                            } label: {
                                ChipTag(text: range.rawValue, isSelected: muscleRange == range)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                if muscleVolumes.isEmpty {
                    Text("No completed working sets in this range.")
                        .font(.subheadline)
                        .foregroundStyle(IronlineTheme.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, IronlineTheme.spacingL)
                } else {
                    Chart(muscleVolumes.prefix(8)) { item in
                        BarMark(
                            x: .value("Sets", item.totalSets),
                            y: .value("Muscle", item.muscleGroup.shortName)
                        )
                        .foregroundStyle(IronlineTheme.accentFill)
                        .cornerRadius(5)
                        .annotation(position: .trailing) {
                            Text("\(item.totalSets)")
                                .font(IronlineTheme.captionLabel.monospacedDigit())
                                .foregroundStyle(IronlineTheme.textSecondary)
                        }
                    }
                    .chartXAxis(.hidden)
                    .chartYAxis {
                        AxisMarks { _ in
                            AxisValueLabel()
                                .foregroundStyle(IronlineTheme.textPrimary)
                        }
                    }
                    .frame(height: CGFloat(max(120, min(8, muscleVolumes.count) * 34)))
                }
            }
        }
    }

    // MARK: - Personal Records Showcase

    private var personalRecordsSection: some View {
        VStack(alignment: .leading, spacing: IronlineTheme.spacingS) {
            SectionHeader(title: "Personal Records")

            LazyVGrid(
                columns: [
                    GridItem(.flexible(), spacing: IronlineTheme.spacingM),
                    GridItem(.flexible(), spacing: IronlineTheme.spacingM)
                ],
                spacing: IronlineTheme.spacingM
            ) {
                ForEach(topPRs) { summary in
                    NavigationLink {
                        ExerciseProgressView(exerciseID: summary.exerciseID, exerciseName: summary.exerciseName)
                    } label: {
                        CardContainer {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Image(systemName: "trophy.fill")
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(IronlineTheme.warning)
                                    Text(summary.muscleGroup.shortName)
                                        .font(IronlineTheme.captionLabel)
                                        .foregroundStyle(IronlineTheme.textSecondary)
                                    Spacer()
                                }
                                Text(summary.exerciseName)
                                    .font(IronlineTheme.cardTitle)
                                    .foregroundStyle(IronlineTheme.textPrimary)
                                    .lineLimit(1)
                                Text(UnitConverter.formatWeight(summary.heaviestWeightKg, unit: unit, includeUnit: true))
                                    .font(IronlineTheme.metricNumber(20))
                                    .foregroundStyle(IronlineTheme.accent)
                                Text("Est. 1RM \(UnitConverter.formatWeight(summary.bestEstimatedOneRMKg, unit: unit, includeUnit: true))")
                                    .font(.caption)
                                    .foregroundStyle(IronlineTheme.textSecondary)
                                    .monospacedDigit()
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - Exercise Progression Directory

    private var exerciseDirectorySection: some View {
        VStack(alignment: .leading, spacing: IronlineTheme.spacingS) {
            SectionHeader(title: "Exercise Progression")

            if filteredExercises.isEmpty {
                CardContainer {
                    Text("No exercises match \"\(searchText)\".")
                        .font(.subheadline)
                        .foregroundStyle(IronlineTheme.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, IronlineTheme.spacingM)
                }
            } else {
                VStack(spacing: IronlineTheme.spacingS) {
                    ForEach(filteredExercises) { summary in
                        NavigationLink {
                            ExerciseProgressView(exerciseID: summary.exerciseID, exerciseName: summary.exerciseName)
                        } label: {
                            CardContainer {
                                HStack(spacing: IronlineTheme.spacingM) {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(summary.exerciseName)
                                            .font(IronlineTheme.cardTitle)
                                            .foregroundStyle(IronlineTheme.textPrimary)
                                        HStack(spacing: 8) {
                                            Text(summary.muscleGroup.rawValue)
                                            Text("•")
                                            Text(summary.equipment.rawValue)
                                            Text("•")
                                            Text("\(summary.totalCompletedSets) sets")
                                        }
                                        .font(.caption)
                                        .foregroundStyle(IronlineTheme.textSecondary)
                                    }
                                    Spacer()
                                    VStack(alignment: .trailing, spacing: 2) {
                                        Text(UnitConverter.formatWeight(summary.heaviestWeightKg, unit: unit, includeUnit: true))
                                            .font(IronlineTheme.tabularBody(.bold))
                                            .foregroundStyle(IronlineTheme.textPrimary)
                                        Text("Best weight")
                                            .font(.caption2)
                                            .foregroundStyle(IronlineTheme.textTertiary)
                                    }
                                    Image(systemName: "chevron.right")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(IronlineTheme.textTertiary)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }
}
