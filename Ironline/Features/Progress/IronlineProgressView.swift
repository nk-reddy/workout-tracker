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

    private func filteredExercises(from summaries: [ExercisePRSummary]) -> [ExercisePRSummary] {
        let query = activeSearchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return summaries }
        return summaries.filter {
            $0.exerciseName.localizedCaseInsensitiveContains(query) ||
            $0.muscleGroup.rawValue.localizedCaseInsensitiveContains(query) ||
            $0.equipment.rawValue.localizedCaseInsensitiveContains(query)
        }
    }

    private func recentPRs(from summaries: [ExercisePRSummary]) -> [ExercisePRSummary] {
        Array(
            summaries
                .sorted { $0.heaviestWeightDate > $1.heaviestWeightDate }
                .prefix(6)
        )
    }

    private var totalPRCount: Int {
        completedSessions.reduce(0) { sessionTotal, session in
            sessionTotal + session.exercises.reduce(0) { exTotal, exercise in
                exTotal + exercise.sets.filter { !$0.achievedPRTypes.isEmpty }.count
            }
        }
    }

    private var prExerciseIDs: Set<UUID> {
        var ids: Set<UUID> = []
        for session in completedSessions {
            for exercise in session.exercises {
                if exercise.sets.contains(where: { !$0.achievedPRTypes.isEmpty }) {
                    ids.insert(exercise.exerciseID)
                }
            }
        }
        return ids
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
        let summaries = completedSessions.isEmpty ? [] : AnalyticsEngine.exercisePRSummaries(from: completedSessions)
        let recent = recentPRs(from: summaries)
        let achievedPRExerciseIDs = completedSessions.isEmpty ? Set<UUID>() : prExerciseIDs

        let scrollContent = ScrollView {
            VStack(alignment: .leading, spacing: IronlineTheme.spacingL) {
                if completedSessions.isEmpty {
                    emptyState
                } else {
                    summaryStrip

                    consistencyChartSection

                    muscleGroupChartSection

                    if summaries.count > 1 && !recent.isEmpty {
                        personalRecordsSection(recent: recent)
                    }

                    exerciseDirectorySection(
                        summaries: summaries,
                        showInlinePRDetail: summaries.count == 1,
                        achievedPRExerciseIDs: achievedPRExerciseIDs
                    )
                }
            }
            .padding(.top, embedded ? IronlineTheme.spacingXS : IronlineTheme.spacingS)
            .padding(.bottom, 112)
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
                    label: "This week",
                    value: "\(completedThisWeek)"
                )
                summaryDivider
                summaryMetric(
                    label: "Records",
                    value: "\(totalPRCount)"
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
            .frame(width: 0.5, height: 34)
    }

    private func summaryMetric(
        label: String,
        value: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(value)
                .font(IronlineTheme.metricNumber(24))
                .foregroundStyle(IronlineTheme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Text(label)
                .font(.caption.weight(.medium))
                .foregroundStyle(IronlineTheme.textSecondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    // MARK: - Weekly / Monthly Consistency Chart

    private var consistencyChartSection: some View {
        let maxCount = max(1, consistencyPoints.map(\.workoutCount).max() ?? 1)
        let yUpperBound = max(2, maxCount)
        let yAxisValues: [Int] = {
            if yUpperBound <= 4 {
                return Array(0...yUpperBound)
            }
            let step = max(1, Int(ceil(Double(yUpperBound) / 3.0)))
            return Array(stride(from: 0, through: yUpperBound, by: step))
        }()

        return VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: IronlineTheme.spacingS) {
                HStack(alignment: .center) {
                    Text("Consistency")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(IronlineTheme.textPrimary)
                    Spacer()
                    Menu {
                        Picker("Period", selection: $consistencyMode) {
                            ForEach(ConsistencyMode.allCases) { mode in
                                Text(mode.rawValue).tag(mode)
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text(consistencyMode.rawValue)
                                .font(.subheadline.weight(.medium))
                            Image(systemName: "chevron.down")
                                .font(.caption2.weight(.semibold))
                        }
                        .foregroundStyle(IronlineTheme.accent)
                        .padding(.vertical, 6)
                        .padding(.leading, 12)
                        .contentShape(Rectangle())
                    }
                    .accessibilityLabel("Consistency period")
                    .accessibilityValue(consistencyMode.rawValue)
                }

                Chart {
                    RuleMark(y: .value("Baseline", 0))
                        .lineStyle(StrokeStyle(lineWidth: 0.5))
                        .foregroundStyle(IronlineTheme.hairline)

                    ForEach(consistencyPoints) { point in
                        if point.workoutCount > 0 {
                            BarMark(
                                x: .value("Period", point.label),
                                y: .value("Workouts", point.workoutCount),
                                width: .fixed(20)
                            )
                            .foregroundStyle(IronlineTheme.accentFill)
                            .cornerRadius(5, style: .continuous)
                        } else {
                            RectangleMark(
                                x: .value("Period", point.label),
                                y: .value("Workouts", 0),
                                width: .fixed(14),
                                height: .fixed(2)
                            )
                            .foregroundStyle(IronlineTheme.borderStrong)
                            .cornerRadius(1)
                        }
                    }
                }
                .chartYScale(domain: 0...yUpperBound)
                .chartYAxis {
                    AxisMarks(position: .leading, values: yAxisValues) { _ in
                        AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                            .foregroundStyle(IronlineTheme.hairline)
                        AxisValueLabel()
                            .foregroundStyle(IronlineTheme.textTertiary)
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
            .padding(.horizontal, IronlineTheme.spacingL)
            .padding(.bottom, IronlineTheme.spacingL)

            HairlineDivider()
        }
        .onChange(of: consistencyMode) { _, _ in
            HapticsManager.shared.buttonTap(enabled: preferences.hapticsEnabled)
        }
    }

    // MARK: - Sets by Muscle Chart

    private var muscleGroupChartSection: some View {
        let visibleMuscles = Array(muscleVolumes.prefix(8))
        let maxSets = visibleMuscles.map(\.totalSets).max() ?? 0
        let scaleMax = max(10, maxSets)

        return VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: IronlineTheme.spacingM) {
                HStack(alignment: .center) {
                    Text("Sets by muscle")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(IronlineTheme.textPrimary)
                    Spacer()
                    Menu {
                        Picker("Range", selection: $muscleRange) {
                            ForEach(MuscleRange.allCases) { range in
                                Text(range.rawValue).tag(range)
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text(muscleRange.rawValue)
                                .font(.subheadline.weight(.medium))
                            Image(systemName: "chevron.down")
                                .font(.caption2.weight(.semibold))
                        }
                        .foregroundStyle(IronlineTheme.accent)
                        .padding(.vertical, 6)
                        .padding(.leading, 12)
                        .contentShape(Rectangle())
                    }
                    .accessibilityLabel("Muscle volume time range")
                    .accessibilityValue(muscleRange.rawValue)
                }

                if visibleMuscles.isEmpty {
                    Text("No completed working sets in this range.")
                        .font(.subheadline)
                        .foregroundStyle(IronlineTheme.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, IronlineTheme.spacingL)
                } else {
                    VStack(spacing: IronlineTheme.spacingM) {
                        ForEach(visibleMuscles) { item in
                            muscleBarRow(item: item, maxSets: scaleMax)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
            .padding(.horizontal, IronlineTheme.spacingL)
            .padding(.bottom, IronlineTheme.spacingL)

            HairlineDivider()
        }
        .onChange(of: muscleRange) { _, _ in
            HapticsManager.shared.buttonTap(enabled: preferences.hapticsEnabled)
        }
    }

    private func muscleBarRow(item: MuscleGroupVolume, maxSets: Int) -> some View {
        let ratio = maxSets > 0 ? min(max(Double(item.totalSets) / Double(maxSets), 0), 1) : 0
        let setText = item.totalSets == 1 ? "1 set" : "\(item.totalSets) sets"

        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(item.muscleGroup.shortName)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(IronlineTheme.textPrimary)
                Spacer()
                Text(setText)
                    .font(.caption.weight(.medium).monospacedDigit())
                    .foregroundStyle(IronlineTheme.textSecondary)
            }

            GeometryReader { proxy in
                let width = proxy.size.width
                ZStack(alignment: .leading) {
                    Capsule(style: .continuous)
                        .fill(IronlineTheme.surfaceElevated)
                    if item.totalSets > 0 {
                        Capsule(style: .continuous)
                            .fill(IronlineTheme.accentFill)
                            .frame(width: max(9, width * ratio))
                    }
                }
            }
            .frame(height: 9)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(item.muscleGroup.shortName)
        .accessibilityValue(setText)
    }

    // MARK: - Personal Records Hairline List

    private func personalRecordsSection(recent: [ExercisePRSummary]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Personal records")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(IronlineTheme.textPrimary)
                .padding(.horizontal, IronlineTheme.spacingL)
                .padding(.bottom, IronlineTheme.spacingXS)

            ForEach(Array(recent.enumerated()), id: \.element.id) { index, summary in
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
                            Text("e1RM \(UnitConverter.formatVolume(summary.bestEstimatedOneRMKg, unit: unit, compact: true))")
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

                if index < recent.count - 1 {
                    HairlineDivider(leadingInset: IronlineTheme.spacingL + 30)
                }
            }

            HairlineDivider()
        }
    }

    // MARK: - Exercise Progression Hairline List

    private func exerciseDirectorySection(
        summaries: [ExercisePRSummary],
        showInlinePRDetail: Bool,
        achievedPRExerciseIDs: Set<UUID>
    ) -> some View {
        let filtered = filteredExercises(from: summaries)

        return VStack(alignment: .leading, spacing: 0) {
            Text("Exercise progression")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(IronlineTheme.textPrimary)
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

            if filtered.isEmpty {
                Text("No exercises match \"\(activeSearchText)\".")
                    .font(.subheadline)
                    .foregroundStyle(IronlineTheme.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, IronlineTheme.spacingL)
                    .padding(.horizontal, IronlineTheme.spacingL)
            } else {
                ForEach(Array(filtered.enumerated()), id: \.element.id) { index, summary in
                    NavigationLink {
                        ExerciseProgressView(exerciseID: summary.exerciseID, exerciseName: summary.exerciseName)
                    } label: {
                        HStack(spacing: IronlineTheme.spacingM) {
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text(summary.exerciseName)
                                        .font(.body.weight(.semibold))
                                        .foregroundStyle(IronlineTheme.textPrimary)
                                        .lineLimit(1)
                                    if showInlinePRDetail && achievedPRExerciseIDs.contains(summary.exerciseID) {
                                        Image(systemName: "trophy.fill")
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(IronlineTheme.accent)
                                    }
                                }
                                Text("\(summary.muscleGroup.shortName) · \(summary.equipment.rawValue) · \(summary.totalCompletedSets) sets")
                                    .font(.caption)
                                    .foregroundStyle(IronlineTheme.textSecondary)
                                    .lineLimit(1)
                            }

                            Spacer(minLength: IronlineTheme.spacingS)

                            VStack(alignment: .trailing, spacing: 2) {
                                Text(UnitConverter.formatWeight(summary.heaviestWeightKg, unit: unit, includeUnit: true))
                                    .font(IronlineTheme.tabularBody(.semibold))
                                    .foregroundStyle(IronlineTheme.textPrimary)
                                if showInlinePRDetail && summary.bestEstimatedOneRMKg > 0 {
                                    Text("e1RM \(UnitConverter.formatVolume(summary.bestEstimatedOneRMKg, unit: unit, compact: true))")
                                        .font(.caption.monospacedDigit())
                                        .foregroundStyle(IronlineTheme.textTertiary)
                                }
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

                    if index < filtered.count - 1 {
                        HairlineDivider(leadingInset: IronlineTheme.spacingL)
                    }
                }
            }
        }
    }
}
