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

    private var filteredPoints: [ExerciseHistoryPoint] {
        guard let start = selectedRange.startDate() else { return allPoints }
        return allPoints.filter { $0.date >= start }
    }

    private var summary: ExercisePRSummary? {
        AnalyticsEngine.exercisePRSummaries(from: completedSessions).first { $0.exerciseID == exerciseID }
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
        ScrollView {
            VStack(alignment: .leading, spacing: IronlineTheme.spacingL) {
                if let summary {
                    kpiStrip(summary)
                }

                chartSection

                historySection
            }
            .padding(.top, IronlineTheme.spacingS)
            .padding(.bottom, 104)
        }
        .background(IronlineTheme.background.ignoresSafeArea())
        .navigationTitle(exerciseName)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.large)
        #endif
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
                    value: "\(Int(UnitConverter.displayWeight(summary.bestEstimatedOneRMKg, in: unit).rounded())) \(unit.symbol)"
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

    private var chartSection: some View {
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

            if filteredPoints.isEmpty {
                Text("No sessions logged for this exercise in the selected range.")
                    .font(.subheadline)
                    .foregroundStyle(IronlineTheme.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, IronlineTheme.spacingXL)
            } else {
                Chart(filteredPoints) { point in
                    let value = metricValue(for: point)
                    AreaMark(
                        x: .value("Date", point.date),
                        y: .value(selectedMetric.rawValue, value)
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
                    .symbolSize(28)
                }
                .chartYScale(domain: .automatic(includesZero: false))
                .chartYAxis {
                    AxisMarks(position: .leading) { _ in
                        AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                            .foregroundStyle(IronlineTheme.hairline)
                        AxisValueLabel()
                            .foregroundStyle(IronlineTheme.textTertiary)
                    }
                }
                .chartXAxis {
                    AxisMarks { _ in
                        AxisValueLabel(format: .dateTime.month(.abbreviated).day())
                            .foregroundStyle(IronlineTheme.textSecondary)
                    }
                }
                .frame(height: 220)
            }
        }
        .padding(IronlineTheme.spacingM)
        .background(
            RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusMedium, style: .continuous)
                .fill(IronlineTheme.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusMedium, style: .continuous)
                .strokeBorder(IronlineTheme.border, lineWidth: 0.5)
        )
        .padding(.horizontal, IronlineTheme.spacingL)
    }

    // MARK: - Hairline-Separated Session History

    private var historySection: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Session history")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(IronlineTheme.textPrimary)
                .padding(.horizontal, IronlineTheme.spacingL)
                .padding(.bottom, IronlineTheme.spacingXS)

            if allPoints.isEmpty {
                EmptyStateView(
                    icon: "clock.arrow.circlepath",
                    title: "No Sets Logged",
                    message: "Log this exercise in a workout to see every set and personal record here."
                )
            } else {
                let sortedPoints = allPoints.sorted { $0.date > $1.date }
                ForEach(Array(sortedPoints.enumerated()), id: \.element.id) { index, point in
                    historyPointSection(point)

                    if index < sortedPoints.count - 1 {
                        HairlineDivider()
                    }
                }
            }
        }
    }

    private func historyPointSection(_ point: ExerciseHistoryPoint) -> some View {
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
                ForEach(Array(point.sets.enumerated()), id: \.element.id) { setIndex, set in
                    HStack(spacing: IronlineTheme.spacingM) {
                        Text(set.setType.badge ?? "\(set.setNumber)")
                            .font(.caption.weight(.semibold).monospacedDigit())
                            .foregroundStyle(
                                set.setType == .warmup ? IronlineTheme.warning : IronlineTheme.textTertiary
                            )
                            .frame(width: 24, alignment: .leading)

                        Text("\(UnitConverter.formatWeight(set.weightKg, unit: unit, includeUnit: true)) × \(set.actualReps)")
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
                            Text("e1RM \(Int(UnitConverter.displayWeight(set.estimatedOneRMKg, in: unit).rounded()))")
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
