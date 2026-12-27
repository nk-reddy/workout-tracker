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
                    prTilesGrid(summary)
                }

                chartCard

                historySection
            }
            .padding(.horizontal, IronlineTheme.spacingL)
            .padding(.top, IronlineTheme.spacingS)
            .padding(.bottom, 100)
        }
        .background(IronlineTheme.background.ignoresSafeArea())
        .navigationTitle(exerciseName)
        .navigationBarTitleDisplayMode(.large)
    }

    private func prTilesGrid(_ summary: ExercisePRSummary) -> some View {
        LazyVGrid(
            columns: [
                GridItem(.flexible(), spacing: IronlineTheme.spacingM),
                GridItem(.flexible(), spacing: IronlineTheme.spacingM)
            ],
            spacing: IronlineTheme.spacingM
        ) {
            MetricTile(
                label: "Heaviest Weight",
                value: UnitConverter.formatWeight(summary.heaviestWeightKg, unit: unit, includeUnit: true),
                subtitle: summary.heaviestWeightDate.formatted(date: .abbreviated, time: .omitted),
                icon: "trophy.fill",
                tint: IronlineTheme.warning
            )
            MetricTile(
                label: "Best Est. 1RM",
                value: UnitConverter.formatWeight(summary.bestEstimatedOneRMKg, unit: unit, includeUnit: true),
                subtitle: summary.bestEstimatedOneRMDate.formatted(date: .abbreviated, time: .omitted),
                icon: "flame.fill",
                tint: IronlineTheme.accent
            )
            MetricTile(
                label: "Max Reps",
                value: "\(summary.maxReps)",
                subtitle: UnitConverter.formatWeight(summary.maxRepsWeightKg, unit: unit, includeUnit: true),
                icon: "repeat.circle.fill",
                tint: IronlineTheme.info
            )
            MetricTile(
                label: "Best Session Vol.",
                value: UnitConverter.formatVolume(summary.bestSessionVolumeKg, unit: unit, compact: true),
                subtitle: summary.bestSessionVolumeDate.formatted(date: .abbreviated, time: .omitted),
                icon: "chart.bar.fill",
                tint: IronlineTheme.success
            )
        }
    }

    private var chartCard: some View {
        CardContainer {
            VStack(alignment: .leading, spacing: IronlineTheme.spacingM) {
                Picker("Metric", selection: $selectedMetric) {
                    ForEach(Metric.allCases) { metric in
                        Text(metric.rawValue).tag(metric)
                    }
                }
                .pickerStyle(.segmented)

                HStack(spacing: 6) {
                    ForEach(TimeRange.allCases) { range in
                        Button {
                            HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                            selectedRange = range
                        } label: {
                            ChipTag(text: range.rawValue, isSelected: selectedRange == range)
                        }
                        .buttonStyle(.plain)
                    }
                    Spacer()
                    Text(metricUnitLabel)
                        .font(IronlineTheme.captionLabel)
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
                                    IronlineTheme.accentFill.opacity(0.28),
                                    IronlineTheme.accentFill.opacity(0.02)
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
                        .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
                        .interpolationMethod(.catmullRom)

                        PointMark(
                            x: .value("Date", point.date),
                            y: .value(selectedMetric.rawValue, value)
                        )
                        .foregroundStyle(IronlineTheme.accentFill)
                        .symbolSize(40)
                    }
                    .chartYScale(domain: .automatic(includesZero: false))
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
                            AxisValueLabel(format: .dateTime.month(.abbreviated).day())
                                .foregroundStyle(IronlineTheme.textSecondary)
                        }
                    }
                    .frame(height: 220)
                }
            }
        }
    }

    private var historySection: some View {
        VStack(alignment: .leading, spacing: IronlineTheme.spacingS) {
            SectionHeader(title: "Session History")

            if allPoints.isEmpty {
                EmptyStateView(
                    icon: "clock.arrow.circlepath",
                    title: "No Sets Logged",
                    message: "Log this exercise in a workout to see every set and personal record here."
                )
            } else {
                ForEach(allPoints.sorted { $0.date > $1.date }) { (point: ExerciseHistoryPoint) in
                    historyPointCard(point)
                }
            }
        }
    }

    private func historyPointCard(_ point: ExerciseHistoryPoint) -> some View {
        CardContainer {
            VStack(alignment: .leading, spacing: IronlineTheme.spacingS) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(point.sessionName)
                            .font(IronlineTheme.cardTitle)
                            .foregroundStyle(IronlineTheme.textPrimary)
                        Text(point.date.formatted(date: .abbreviated, time: .shortened))
                            .font(.caption)
                            .foregroundStyle(IronlineTheme.textSecondary)
                    }
                    Spacer()
                    Text(UnitConverter.formatVolume(point.totalVolumeKg, unit: unit, compact: true))
                        .font(IronlineTheme.tabularBody(.semibold))
                        .foregroundStyle(IronlineTheme.accent)
                }

                Divider().overlay(IronlineTheme.border)

                ForEach(point.sets) { (set: ExerciseHistoryPoint.SetRecord) in
                    HStack(spacing: IronlineTheme.spacingM) {
                        Text(set.setType.badge ?? "\(set.setNumber)")
                            .font(IronlineTheme.captionLabel.monospacedDigit())
                            .foregroundStyle(
                                set.setType == .warmup ? IronlineTheme.info : IronlineTheme.textSecondary
                            )
                            .frame(width: 24, alignment: .leading)

                        Text("\(UnitConverter.formatWeight(set.weightKg, unit: unit, includeUnit: true)) × \(set.actualReps)")
                            .font(IronlineTheme.tabularBody(.medium))
                            .foregroundStyle(IronlineTheme.textPrimary)

                        Spacer()

                        if !set.achievedPRTypes.isEmpty {
                            InlineBadge(text: "PR", tint: IronlineTheme.warning)
                        } else if set.setType != .warmup && set.estimatedOneRMKg > 0 {
                            Text("e1RM \(UnitConverter.formatWeight(set.estimatedOneRMKg, unit: unit, includeUnit: false))")
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(IronlineTheme.textTertiary)
                        }
                    }
                }
            }
        }
    }
}
