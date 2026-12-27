import SwiftUI
import SwiftData
import Charts

public struct ExerciseProgressView: View {
    public let exerciseID: UUID
    public let exerciseName: String

    @Query(
        filter: #Predicate<WorkoutSession> { $0.statusRaw == "completed" },
        sort: \WorkoutSession.startedAt,
        order: .forward
    ) private var completedSessions: [WorkoutSession]

    @Query private var preferencesList: [AppPreferences]

    @State private var selectedMetric: Metric = .estimatedOneRM
    @State private var selectedRange: TimeRange = .threeMonths

    private enum Metric: String, CaseIterable, Identifiable {
        case weight = "Weight"
        case estimatedOneRM = "Est. 1RM"
        case volume = "Volume"
        case reps = "Reps"

        var id: String { rawValue }
    }

    private enum TimeRange: String, CaseIterable, Identifiable {
        case oneMonth = "1M"
        case threeMonths = "3M"
        case sixMonths = "6M"
        case all = "All"

        var id: String { rawValue }

        func startDate(from now: Date = Date(), calendar: Calendar = .current) -> Date? {
            switch self {
            case .oneMonth: return calendar.date(byAdding: .month, value: -1, to: now)
            case .threeMonths: return calendar.date(byAdding: .month, value: -3, to: now)
            case .sixMonths: return calendar.date(byAdding: .month, value: -6, to: now)
            case .all: return nil
            }
        }
    }

    public init(exerciseID: UUID, exerciseName: String) {
        self.exerciseID = exerciseID
        self.exerciseName = exerciseName
    }

    private var unit: WeightUnit {
        preferencesList.first?.weightUnit ?? .lb
    }

    private var hapticsEnabled: Bool {
        preferencesList.first?.hapticsEnabled ?? true
    }

    private var allPoints: [ExerciseHistoryPoint] {
        AnalyticsEngine.exerciseHistory(for: exerciseID, from: completedSessions)
    }

    private func filteredPoints(from points: [ExerciseHistoryPoint]) -> [ExerciseHistoryPoint] {
        guard let start = selectedRange.startDate() else { return points }
        return points.filter { $0.date >= start }
    }

    private func computeSummary() -> ExercisePRSummary? {
        AnalyticsEngine.exercisePRSummary(for: exerciseID, from: completedSessions)
    }

    private func metricValue(for point: ExerciseHistoryPoint) -> Double {
        switch selectedMetric {
        case .weight: return UnitConverter.displayWeight(point.topWeightKg, in: unit)
        case .estimatedOneRM: return UnitConverter.displayWeight(point.bestEstimatedOneRMKg, in: unit)
        case .volume: return UnitConverter.displayWeight(point.totalVolumeKg, in: unit)
        case .reps: return Double(point.maxReps)
        }
    }

    private var metricUnitLabel: String {
        switch selectedMetric {
        case .weight, .estimatedOneRM, .volume: return unit.symbol
        case .reps: return "reps"
        }
    }

    public var body: some View {
        let points = allPoints
        let currentSummary = computeSummary()
        let rangedPoints = filteredPoints(from: points)

        ScrollView {
            VStack(alignment: .leading, spacing: IronlineTheme.spacingL) {
                if let currentSummary {
                    kpiStrip(currentSummary)
                }

                chartSection(points: rangedPoints)

                historySection(points: points, equipment: currentSummary?.equipment)
            }
            .padding(.top, IronlineTheme.spacingS)
            .padding(.bottom, 48)
        }
        .background(IronlineTheme.background.ignoresSafeArea())
        .navigationTitle(exerciseName)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.large)
        .toolbar(.hidden, for: .tabBar)
        #endif
        .hidesActiveMiniBar(true)
    }

    // MARK: - Calm Borderless KPI Row

    private func kpiStrip(_ summary: ExercisePRSummary) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: IronlineTheme.spacingS) {
                kpiCell(
                    label: "Best",
                    value: UnitConverter.formatWeight(summary.heaviestWeightKg, unit: unit, includeUnit: true)
                )
                kpiCell(
                    label: "Est. 1RM",
                    value: UnitConverter.formatVolume(summary.bestEstimatedOneRMKg, unit: unit, compact: true)
                )
                kpiCell(
                    label: "Max reps",
                    value: "\(summary.maxReps)"
                )
                kpiCell(
                    label: "Best vol",
                    value: UnitConverter.formatVolume(summary.bestSessionVolumeKg, unit: unit, compact: true)
                )
            }
            .padding(.horizontal, IronlineTheme.spacingL)
            .padding(.bottom, IronlineTheme.spacingM)

            HairlineDivider()
        }
    }

    private func kpiCell(label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(value)
                .font(IronlineTheme.metricNumber(19))
                .foregroundStyle(IronlineTheme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(label)
                .font(.caption.weight(.medium))
                .foregroundStyle(IronlineTheme.textSecondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    // MARK: - Burnished Copper Progression Chart

    private func chartSection(points: [ExerciseHistoryPoint]) -> some View {
        let isSinglePoint = points.count == 1
        return VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: IronlineTheme.spacingM) {
                Picker("Metric", selection: $selectedMetric) {
                    ForEach(Metric.allCases) { metric in
                        Text(metric.rawValue).tag(metric)
                    }
                }
                .pickerStyle(.segmented)

                HStack(spacing: 4) {
                    ForEach(TimeRange.allCases) { range in
                        Button {
                            HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                            selectedRange = range
                        } label: {
                            Text(range.rawValue)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(selectedRange == range ? IronlineTheme.accent : IronlineTheme.textSecondary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(
                                    Capsule(style: .continuous)
                                        .fill(selectedRange == range ? IronlineTheme.accentSoft : Color.clear)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                    Spacer()
                    Text(metricUnitLabel)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(IronlineTheme.textTertiary)
                }

                if points.isEmpty {
                    Text("No sessions logged for this exercise in the selected range.")
                        .font(.subheadline)
                        .foregroundStyle(IronlineTheme.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, IronlineTheme.spacingXL)
                } else {
                    let values = points.map { metricValue(for: $0) }
                    let rawMin = values.min() ?? 0
                    let rawMax = values.max() ?? 1
                    let spread = max(rawMax - rawMin, selectedMetric == .reps ? 2 : 10)
                    let pad = max(selectedMetric == .reps ? 1 : 5, spread * 0.25)
                    let step: Double = selectedMetric == .reps ? 1 : 5
                    let yLower = max(0, (floor((rawMin - pad) / step) * step))
                    let yUpper = max(yLower + step, ceil((rawMax + pad) / step) * step)

                    VStack(spacing: IronlineTheme.spacingS) {
                        Chart(points) { point in
                            let value = metricValue(for: point)
                            AreaMark(
                                x: .value("Date", point.date),
                                yStart: .value("Base", yLower),
                                yEnd: .value(selectedMetric.rawValue, value)
                            )
                            .foregroundStyle(
                                LinearGradient(
                                    colors: [
                                        IronlineTheme.accentFill.opacity(0.18),
                                        IronlineTheme.accentFill.opacity(0.01)
                                    ],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                            .interpolationMethod(.catmullRom)

                            LineMark(
                                x: .value("Date", point.date),
                                y: .value(selectedMetric.rawValue, value)
                            )
                            .foregroundStyle(IronlineTheme.accentFill)
                            .lineStyle(StrokeStyle(lineWidth: 2.25, lineCap: .round))
                            .interpolationMethod(.catmullRom)

                            PointMark(
                                x: .value("Date", point.date),
                                y: .value(selectedMetric.rawValue, value)
                            )
                            .foregroundStyle(IronlineTheme.accentFill)
                            .symbolSize(isSinglePoint ? 56 : 28)
                        }
                        .chartYScale(domain: yLower...yUpper)
                        .chartPlotStyle { plot in
                            plot
                                .padding(.leading, 4)
                                .padding(.trailing, 14)
                        }
                        .chartYAxis {
                            AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { _ in
                                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                                    .foregroundStyle(IronlineTheme.hairline)
                                AxisValueLabel()
                                    .foregroundStyle(IronlineTheme.textTertiary)
                            }
                        }
                        .chartXAxis {
                            if isSinglePoint, let onlyPoint = points.first {
                                AxisMarks(values: [onlyPoint.date]) { _ in
                                    AxisValueLabel(format: .dateTime.month(.abbreviated).day())
                                        .foregroundStyle(IronlineTheme.textSecondary)
                                }
                            } else {
                                AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                                    AxisValueLabel(
                                        format: .dateTime.month(.abbreviated).day(),
                                        collisionResolution: .greedy
                                    )
                                    .foregroundStyle(IronlineTheme.textSecondary)
                                }
                            }
                        }
                        .frame(height: 220)

                        if isSinglePoint, let onlyPoint = points.first {
                            HStack(spacing: IronlineTheme.spacingXS) {
                                Text(onlyPoint.date.formatted(date: .abbreviated, time: .omitted))
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(IronlineTheme.textSecondary)
                                Text("·")
                                    .font(.caption)
                                    .foregroundStyle(IronlineTheme.textTertiary)
                                Text("Log another session to chart your trend")
                                    .font(.caption)
                                    .foregroundStyle(IronlineTheme.textTertiary)
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, IronlineTheme.spacingL)
            .padding(.bottom, IronlineTheme.spacingL)

            HairlineDivider()
        }
    }

    // MARK: - Hairline-Separated Session History

    private func historySection(points: [ExerciseHistoryPoint], equipment: Equipment?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Session history")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(IronlineTheme.textPrimary)
                .padding(.horizontal, IronlineTheme.spacingL)
                .padding(.bottom, IronlineTheme.spacingXS)

            if points.isEmpty {
                EmptyStateView(
                    icon: "clock.arrow.circlepath",
                    title: "No Sets Logged",
                    message: "Log this exercise in a workout to see every set and personal record here."
                )
            } else {
                let sortedPoints = points.sorted { $0.date > $1.date }
                ForEach(Array(sortedPoints.enumerated()), id: \.element.id) { index, point in
                    historyPointSection(point, equipment: equipment)

                    if index < sortedPoints.count - 1 {
                        HairlineDivider()
                    }
                }
            }
        }
    }

    private func historyPointSection(_ point: ExerciseHistoryPoint, equipment: Equipment?) -> some View {
        VStack(alignment: .leading, spacing: IronlineTheme.spacingS) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(point.sessionName)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(IronlineTheme.textPrimary)
                    Text(point.date.formatted(date: .abbreviated, time: .shortened))
                        .font(.caption)
                        .foregroundStyle(IronlineTheme.textSecondary)
                }
                Spacer()
                Text(UnitConverter.formatVolume(point.totalVolumeKg, unit: unit, compact: true))
                    .font(IronlineTheme.tabularBody(.semibold))
                    .foregroundStyle(IronlineTheme.textPrimary)
            }
            .padding(.horizontal, IronlineTheme.spacingL)

            VStack(spacing: 0) {
                let ordinals: [UUID: Int] = {
                    var map: [UUID: Int] = [:]
                    var count = 0
                    for s in point.sets where s.setType != .warmup {
                        count += 1
                        map[s.id] = count
                    }
                    return map
                }()
                ForEach(Array(point.sets.enumerated()), id: \.element.id) { setIndex, set in
                    let loadLabel: String = {
                        if equipment == .bodyweight && set.weightKg <= 0 {
                            return "BW"
                        }
                        return UnitConverter.formatWeight(set.weightKg, unit: unit, includeUnit: true)
                    }()

                    HStack(spacing: IronlineTheme.spacingM) {
                        Text(set.setType.badge ?? "\(ordinals[set.id] ?? set.setNumber)")
                            .font(.caption.weight(.semibold).monospacedDigit())
                            .foregroundStyle(
                                set.setType == .warmup ? IronlineTheme.warning : IronlineTheme.textTertiary
                            )
                            .frame(width: 24, alignment: .leading)

                        Text("\(loadLabel) × \(set.actualReps)")
                            .font(IronlineTheme.tabularBody(.medium))
                            .foregroundStyle(IronlineTheme.textPrimary)

                        Spacer()

                        if !set.achievedPRTypes.isEmpty {
                            HStack(spacing: 3) {
                                Image(systemName: "trophy.fill")
                                    .font(.caption2.weight(.semibold))
                                Text("PR")
                                    .font(.caption.weight(.semibold))
                            }
                            .foregroundStyle(IronlineTheme.accent)
                        } else if set.setType != .warmup && set.estimatedOneRMKg > 0 {
                            Text("e1RM \(UnitConverter.formatVolume(set.estimatedOneRMKg, unit: unit, compact: true))")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(IronlineTheme.textTertiary)
                        }
                    }
                    .padding(.horizontal, IronlineTheme.spacingL)
                    .padding(.vertical, 7)

                    if setIndex < point.sets.count - 1 {
                        HairlineDivider(leadingInset: IronlineTheme.spacingL + 36)
                    }
                }
            }
        }
        .padding(.vertical, IronlineTheme.spacingM)
    }
}
