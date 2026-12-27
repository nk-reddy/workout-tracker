import SwiftUI
import SwiftData
import Charts

public struct IronlineProgressView: View {
    public let embedded: Bool
    private let externalSearchText: Binding<String>?

    @Query(
        filter: #Predicate<WorkoutSession> { $0.statusRaw == "completed" },
        sort: \WorkoutSession.startedAt,
        order: .reverse
    ) private var completedSessions: [WorkoutSession]

    @Query private var preferencesList: [AppPreferences]

    @State private var consistencyMode: ConsistencyMode = .weekly
    @State private var muscleRange: MuscleRange = .thirtyDays
    @State private var internalSearchText: String = ""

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

    public init(embedded: Bool = false, externalSearchText: Binding<String>? = nil) {
        self.embedded = embedded
        self.externalSearchText = externalSearchText
    }

    private var activeSearchText: String {
        externalSearchText?.wrappedValue ?? internalSearchText
    }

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
        let query = activeSearchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return prSummaries }
        return prSummaries.filter {
            $0.exerciseName.localizedCaseInsensitiveContains(query) ||
            $0.muscleGroup.rawValue.localizedCaseInsensitiveContains(query) ||
            $0.equipment.rawValue.localizedCaseInsensitiveContains(query)
        }
    }

    private var recentPRs: [ExercisePRSummary] {
        Array(
            prSummaries
                .sorted { $0.heaviestWeightDate > $1.heaviestWeightDate }
                .prefix(6)
        )
    }

    private var totalPRCount: Int {
        completedSessions.reduce(0) { sessionTotal, session in
            sessionTotal + session.exercises.reduce(0) { exTotal, exercise in
                exTotal + exercise.sets.reduce(0) { $0 + $1.achievedPRTypes.count }
            }
        }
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

    public var body: some View {
        let scrollContent = ScrollView {
            VStack(alignment: .leading, spacing: IronlineTheme.spacingL) {
                if completedSessions.isEmpty {
                    emptyState
                } else {
                    summaryStrip

                    consistencyChartSection

                    muscleGroupChartSection

                    if !recentPRs.isEmpty {
                        personalRecordsSection
                    }

                    exerciseDirectorySection
                }
            }
            .padding(.top, embedded ? IronlineTheme.spacingXS : IronlineTheme.spacingS)
            .padding(.bottom, 100)
        }
        .background(IronlineTheme.background.ignoresSafeArea())

        if embedded {
            scrollContent
        } else {
            scrollContent
                .navigationTitle("Progress")
                #if os(iOS)
                .navigationBarTitleDisplayMode(.large)
                #endif
                .searchable(text: $internalSearchText, prompt: "Search exercises")
        }
    }

    private var emptyState: some View {
        EmptyStateView(
            icon: "chart.line.uptrend.xyaxis",
            title: "No Progress Data Yet",
            message: "Complete your first workout to unlock progression charts, personal records, muscle volume, and weekly consistency."
        )
        .padding(.top, 56)
    }

    // MARK: - Top Summary Strip (Borderless 3-metric row)

    private var summaryStrip: some View {
        VStack(spacing: 0) {
            HStack(spacing: IronlineTheme.spacingM) {
                summaryMetric(
                    label: "Workouts",
                    value: "\(completedSessions.count)"
                )
                summaryDivider
                summaryMetric(
                    label: "This Week",
                    value: "\(completedThisWeek)",
                    tint: completedThisWeek > 0 ? IronlineTheme.accent : IronlineTheme.textPrimary
                )
                summaryDivider
                summaryMetric(
                    label: "Records",
                    value: "\(prSummaries.count)",
                    tint: prSummaries.isEmpty ? IronlineTheme.textPrimary : IronlineTheme.accent
                )
            }
            .padding(.horizontal, IronlineTheme.spacingL)
            .padding(.bottom, IronlineTheme.spacingM)

            HairlineDivider()
        }
    }

    private var summaryDivider: some View {
        Rectangle()
            .fill(IronlineTheme.hairline)
            .frame(width: 0.5, height: 32)
    }

    private func summaryMetric(
        label: String,
        value: String,
        tint: Color = IronlineTheme.textPrimary
    ) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label.uppercased())
                .font(.caption2.weight(.semibold))
                .tracking(0.5)
                .foregroundStyle(IronlineTheme.textTertiary)
                .lineLimit(1)
            Text(value)
                .font(IronlineTheme.metricNumber(24))
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    // MARK: - Weekly / Monthly Consistency Chart

    private var consistencyChartSection: some View {
        VStack(alignment: .leading, spacing: IronlineTheme.spacingS) {
            HStack(alignment: .center) {
                Text("CONSISTENCY")
                    .font(.caption.weight(.semibold))
                    .tracking(0.6)
                    .foregroundStyle(IronlineTheme.textSecondary)
                Spacer()
                Picker("Period", selection: $consistencyMode) {
                    ForEach(ConsistencyMode.allCases) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 164)
            }
            .padding(.horizontal, IronlineTheme.spacingL)

            VStack(alignment: .leading, spacing: IronlineTheme.spacingS) {
                Chart(consistencyPoints) { point in
                    BarMark(
                        x: .value("Period", point.label),
                        y: .value("Workouts", point.workoutCount)
                    )
                    .foregroundStyle(
                        point.workoutCount > 0 ? IronlineTheme.accentFill : IronlineTheme.surfaceElevated
                    )
                    .cornerRadius(4)
                }
                .chartYAxis {
                    AxisMarks(position: .leading) { _ in
                        AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                            .foregroundStyle(IronlineTheme.hairline)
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
                .frame(height: 170)
                .accessibilityLabel("\(consistencyMode.rawValue) workout consistency chart")
            }
            .padding(IronlineTheme.spacingM)
            .background(
                RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusMedium, style: .continuous)
                    .fill(IronlineTheme.surface)
            )
            .padding(.horizontal, IronlineTheme.spacingL)
        }
    }

    // MARK: - Sets by Muscle Chart

    private var muscleGroupChartSection: some View {
        VStack(alignment: .leading, spacing: IronlineTheme.spacingS) {
            HStack(alignment: .center) {
                Text("SETS BY MUSCLE")
                    .font(.caption.weight(.semibold))
                    .tracking(0.6)
                    .foregroundStyle(IronlineTheme.textSecondary)
                Spacer()
                HStack(spacing: 4) {
                    ForEach(MuscleRange.allCases) { range in
                        Button {
                            HapticsManager.shared.buttonTap(enabled: preferences.hapticsEnabled)
                            muscleRange = range
                        } label: {
                            Text(range.rawValue)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(muscleRange == range ? IronlineTheme.accentInk : IronlineTheme.textSecondary)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .background(
                                    Capsule(style: .continuous)
                                        .fill(muscleRange == range ? IronlineTheme.accentFill : Color.clear)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.horizontal, IronlineTheme.spacingL)

            Group {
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
                            y: .value("Muscle", item.muscleGroup.shortName),
                            height: .fixed(22)
                        )
                        .foregroundStyle(IronlineTheme.accentFill)
                        .cornerRadius(4)
                        .annotation(position: .trailing) {
                            Text("\(item.totalSets)")
                                .font(.caption.weight(.semibold).monospacedDigit())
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
                    .frame(height: CGFloat(max(112, min(8, muscleVolumes.count) * 32)))
                }
            }
            .padding(IronlineTheme.spacingM)
            .background(
                RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusMedium, style: .continuous)
                    .fill(IronlineTheme.surface)
            )
            .padding(.horizontal, IronlineTheme.spacingL)
        }
    }

    // MARK: - Personal Records Hairline List

    private var personalRecordsSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("PERSONAL RECORDS")
                .font(.caption.weight(.semibold))
                .tracking(0.6)
                .foregroundStyle(IronlineTheme.textSecondary)
                .padding(.horizontal, IronlineTheme.spacingL)
                .padding(.bottom, IronlineTheme.spacingXS)

            ForEach(Array(recentPRs.enumerated()), id: \.element.id) { index, summary in
                NavigationLink {
                    ExerciseProgressView(exerciseID: summary.exerciseID, exerciseName: summary.exerciseName)
                } label: {
                    HStack(spacing: IronlineTheme.spacingM) {
                        Image(systemName: "trophy.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(IronlineTheme.accent)
                            .frame(width: 18)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(summary.exerciseName)
                                .font(.body.weight(.semibold))
                                .foregroundStyle(IronlineTheme.textPrimary)
                                .lineLimit(1)
                            Text(summary.muscleGroup.shortName)
                                .font(.caption)
                                .foregroundStyle(IronlineTheme.textSecondary)
                        }

                        Spacer(minLength: IronlineTheme.spacingS)

                        VStack(alignment: .trailing, spacing: 2) {
                            Text(UnitConverter.formatWeight(summary.heaviestWeightKg, unit: unit, includeUnit: true))
                                .font(IronlineTheme.tabularBody(.semibold))
                                .foregroundStyle(IronlineTheme.textPrimary)
                            Text("e1RM \(UnitConverter.formatWeight(summary.bestEstimatedOneRMKg, unit: unit, includeUnit: true))")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(IronlineTheme.textTertiary)
                        }

                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(IronlineTheme.textTertiary)
                    }
                    .padding(.horizontal, IronlineTheme.spacingL)
                    .padding(.vertical, IronlineTheme.spacingM)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if index < recentPRs.count - 1 {
                    HairlineDivider(leadingInset: IronlineTheme.spacingL + 30)
                }
            }

            HairlineDivider()
        }
    }

    // MARK: - Exercise Progression Hairline List

    private var exerciseDirectorySection: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("EXERCISE PROGRESSION")
                .font(.caption.weight(.semibold))
                .tracking(0.6)
                .foregroundStyle(IronlineTheme.textSecondary)
                .padding(.horizontal, IronlineTheme.spacingL)
                .padding(.bottom, IronlineTheme.spacingXS)

            if embedded && externalSearchText == nil {
                HStack(spacing: IronlineTheme.spacingS) {
                    Image(systemName: "magnifyingglass")
                        .font(.subheadline)
                        .foregroundStyle(IronlineTheme.textTertiary)
                    TextField("Search exercises", text: $internalSearchText)
                        .font(.subheadline)
                        .foregroundStyle(IronlineTheme.textPrimary)
                        .autocorrectionDisabled()
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        #endif
                    if !internalSearchText.isEmpty {
                        Button {
                            internalSearchText = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(IronlineTheme.textTertiary)
                                .frame(minWidth: 32, minHeight: 32)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Clear search")
                    }
                }
                .padding(.horizontal, IronlineTheme.spacingM)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusSmall, style: .continuous)
                        .fill(IronlineTheme.surfaceInput)
                )
                .padding(.horizontal, IronlineTheme.spacingL)
                .padding(.vertical, IronlineTheme.spacingS)
            }

            if filteredExercises.isEmpty {
                Text("No exercises match \"\(activeSearchText)\".")
                    .font(.subheadline)
                    .foregroundStyle(IronlineTheme.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, IronlineTheme.spacingL)
                    .padding(.horizontal, IronlineTheme.spacingL)
            } else {
                ForEach(Array(filteredExercises.enumerated()), id: \.element.id) { index, summary in
                    NavigationLink {
                        ExerciseProgressView(exerciseID: summary.exerciseID, exerciseName: summary.exerciseName)
                    } label: {
                        HStack(spacing: IronlineTheme.spacingM) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(summary.exerciseName)
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(IronlineTheme.textPrimary)
                                    .lineLimit(1)
                                Text("\(summary.muscleGroup.shortName) · \(summary.equipment.rawValue) · \(summary.totalCompletedSets) sets")
                                    .font(.caption)
                                    .foregroundStyle(IronlineTheme.textSecondary)
                                    .lineLimit(1)
                            }

                            Spacer(minLength: IronlineTheme.spacingS)

                            Text(UnitConverter.formatWeight(summary.heaviestWeightKg, unit: unit, includeUnit: true))
                                .font(IronlineTheme.tabularBody(.semibold))
                                .foregroundStyle(IronlineTheme.textPrimary)

                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(IronlineTheme.textTertiary)
                        }
                        .padding(.horizontal, IronlineTheme.spacingL)
                        .padding(.vertical, IronlineTheme.spacingM)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if index < filteredExercises.count - 1 {
                        HairlineDivider(leadingInset: IronlineTheme.spacingL)
                    }
                }
            }
        }
    }
}
