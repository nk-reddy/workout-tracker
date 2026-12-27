import SwiftUI
import SwiftData

/// Calm, informational pacing breakdown sheet. Never pressures the user to rush or cut rest.
public struct PacingSheet: View {
    public let session: WorkoutSession
    public let preferences: AppPreferences

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    private let targetPresets: [Int?] = [nil, 30, 45, 60, 75, 90, 120]

    public init(session: WorkoutSession, preferences: AppPreferences) {
        self.session = session
        self.preferences = preferences
    }

    public var body: some View {
        NavigationStack {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                let pacing = PacingEngine.snapshot(
                    for: session,
                    defaultRestSeconds: preferences.defaultRestSeconds,
                    now: context.date
                )

                ScrollView {
                    VStack(spacing: IronlineTheme.spacingL) {
                        calmIntroBanner
                        overviewCard(pacing: pacing, now: context.date)
                        timeBreakdownGrid(pacing: pacing)
                        progressCountsCard(pacing: pacing)
                        targetDurationCard(pacing: pacing)
                    }
                    .padding(IronlineTheme.spacingL)
                }
                .background(IronlineTheme.background.ignoresSafeArea())
            }
            .navigationTitle("Workout Pacing")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .foregroundStyle(IronlineTheme.accent)
                }
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    private var calmIntroBanner: some View {
        HStack(spacing: IronlineTheme.spacingM) {
            Image(systemName: "clock.badge.checkmark")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(IronlineTheme.info)
                .frame(width: 36, height: 36)
                .background(IronlineTheme.infoSoft, in: Circle())

            Text("Take the rest you need. These estimates are purely informational to help plan your session.")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(IronlineTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(IronlineTheme.spacingM)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(IronlineTheme.surface, in: RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusMedium))
        .overlay(
            RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusMedium)
                .stroke(IronlineTheme.border, lineWidth: 1)
        )
    }

    private func overviewCard(pacing: WorkoutPacingSnapshot, now: Date) -> some View {
        let finishDate = now.addingTimeInterval(TimeInterval(max(0, pacing.estimatedRemainingSeconds)))
        let percent = Int((min(max(pacing.progressFraction, 0), 1) * 100).rounded())

        return VStack(alignment: .leading, spacing: IronlineTheme.spacingM) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("ESTIMATED REMAINING")
                        .font(.system(size: 11, weight: .bold))
                        .tracking(0.8)
                        .foregroundStyle(IronlineTheme.textTertiary)
                    Text(pacing.remainingSets == 0 ? "All sets done" : UnitConverter.formatDuration(pacing.estimatedRemainingSeconds))
                        .font(IronlineTheme.heroNumber(36))
                        .foregroundStyle(IronlineTheme.textPrimary)
                        .contentTransition(.numericText())
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 4) {
                    Text("EST. FINISH")
                        .font(.system(size: 11, weight: .bold))
                        .tracking(0.8)
                        .foregroundStyle(IronlineTheme.textTertiary)
                    Text(pacing.remainingSets == 0 ? "Now" : finishDate.formatted(date: .omitted, time: .shortened))
                        .font(IronlineTheme.metricNumber(22))
                        .foregroundStyle(IronlineTheme.accent)
                }
            }

            ProgressBarView(
                progress: pacing.progressFraction,
                height: 8,
                tint: IronlineTheme.accentFill
            )

            HStack {
                Text("\(pacing.completedSets) of \(pacing.totalSets) sets completed")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(IronlineTheme.textSecondary)
                Spacer()
                Text("\(percent)%")
                    .font(.system(size: 13, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(IronlineTheme.textPrimary)
            }
        }
        .padding(IronlineTheme.spacingL)
        .background(IronlineTheme.surface, in: RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusLarge))
        .overlay(
            RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusLarge)
                .stroke(IronlineTheme.border, lineWidth: 1)
        )
    }

    private func timeBreakdownGrid(pacing: WorkoutPacingSnapshot) -> some View {
        VStack(alignment: .leading, spacing: IronlineTheme.spacingS) {
            Text("TIME BREAKDOWN")
                .font(.system(size: 11, weight: .bold))
                .tracking(0.8)
                .foregroundStyle(IronlineTheme.textTertiary)
                .padding(.horizontal, 4)

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: IronlineTheme.spacingM) {
                MetricTile(
                    title: "Total Elapsed",
                    value: UnitConverter.formatDuration(pacing.elapsedSeconds),
                    icon: "stopwatch.fill",
                    tint: IronlineTheme.textPrimary
                )
                MetricTile(
                    title: "Total Rest",
                    value: UnitConverter.formatDuration(pacing.totalRestSeconds),
                    icon: "timer",
                    tint: IronlineTheme.info
                )
                MetricTile(
                    title: "Active Lifting",
                    value: UnitConverter.formatDuration(pacing.activeTimeSeconds),
                    icon: "figure.strengthtraining.traditional",
                    tint: IronlineTheme.accent
                )
                MetricTile(
                    title: "Avg Set Cycle",
                    value: pacing.averageSetCycleSeconds > 0 ? UnitConverter.formatDuration(pacing.averageSetCycleSeconds) : "—",
                    icon: "arrow.triangle.2.circlepath",
                    tint: IronlineTheme.textSecondary
                )
            }
        }
    }

    private func progressCountsCard(pacing: WorkoutPacingSnapshot) -> some View {
        HStack(spacing: 0) {
            countColumn(value: "\(pacing.completedSets)", label: "Sets Done")
            divider
            countColumn(value: "\(pacing.remainingSets)", label: "Sets Left")
            divider
            countColumn(value: "\(pacing.completedExercises)/\(pacing.totalExercises)", label: "Exercises")
        }
        .padding(.vertical, IronlineTheme.spacingL)
        .background(IronlineTheme.surface, in: RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusMedium))
        .overlay(
            RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusMedium)
                .stroke(IronlineTheme.border, lineWidth: 1)
        )
    }

    private var divider: some View {
        Rectangle()
            .fill(IronlineTheme.border)
            .frame(width: 1, height: 34)
    }

    private func countColumn(value: String, label: String) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .font(IronlineTheme.metricNumber(22))
                .foregroundStyle(IronlineTheme.textPrimary)
            Text(label)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(IronlineTheme.textSecondary)
        }
        .frame(maxWidth: .infinity)
    }

    private func targetDurationCard(pacing: WorkoutPacingSnapshot) -> some View {
        VStack(alignment: .leading, spacing: IronlineTheme.spacingM) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Optional Target Duration")
                        .font(IronlineTheme.cardTitle)
                        .foregroundStyle(IronlineTheme.textPrimary)
                    Text("Compare your estimated finish neutrally against a planned window.")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(IronlineTheme.textSecondary)
                }
                Spacer()
                if let targetMinutes = session.targetDurationMinutes {
                    Text("\(targetMinutes)m")
                        .font(IronlineTheme.tabularBody(.bold))
                        .foregroundStyle(IronlineTheme.accent)
                }
            }

            // Preset chips
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: IronlineTheme.spacingS) {
                    ForEach(targetPresets, id: \.self) { preset in
                        let isSelected = session.targetDurationMinutes == preset
                        Button {
                            HapticsManager.shared.lightImpact(enabled: preferences.hapticsEnabled)
                            session.targetDurationMinutes = preset
                            WorkoutSessionService.saveContext(modelContext)
                        } label: {
                            Text(preset.map { "\($0)m" } ?? "None")
                                .font(.system(size: 13, weight: .semibold, design: .rounded))
                                .foregroundStyle(isSelected ? IronlineTheme.accentInk : IronlineTheme.textPrimary)
                                .padding(.horizontal, 14)
                                .frame(height: 38)
                                .background(
                                    isSelected ? IronlineTheme.accentFill : IronlineTheme.surfaceElevated,
                                    in: Capsule()
                                )
                                .overlay(
                                    Capsule()
                                        .stroke(isSelected ? Color.clear : IronlineTheme.border, lineWidth: 1)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            if let targetMinutes = session.targetDurationMinutes {
                Stepper(
                    value: Binding(
                        get: { targetMinutes },
                        set: { newVal in
                            session.targetDurationMinutes = max(10, min(240, newVal))
                            WorkoutSessionService.saveContext(modelContext)
                        }
                    ),
                    in: 10...240,
                    step: 5
                ) {
                    Text("Custom target: \(targetMinutes) min")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(IronlineTheme.textSecondary)
                }
                .tint(IronlineTheme.accent)
            }

            if let delta = pacing.deltaFromTargetSeconds {
                targetDeltaBanner(deltaSeconds: delta)
            }
        }
        .padding(IronlineTheme.spacingL)
        .background(IronlineTheme.surface, in: RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusMedium))
        .overlay(
            RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusMedium)
                .stroke(IronlineTheme.border, lineWidth: 1)
        )
    }

    private func targetDeltaBanner(deltaSeconds: Int) -> some View {
        let absDelta = abs(deltaSeconds)
        let message: String
        let icon: String
        let tint: Color
        let bg: Color

        if absDelta < 60 {
            message = "Projected right around your target window"
            icon = "equal.circle.fill"
            tint = IronlineTheme.info
            bg = IronlineTheme.infoSoft
        } else if deltaSeconds > 0 {
            message = "Projected \(UnitConverter.formatDuration(absDelta)) ahead of your target"
            icon = "clock.fill"
            tint = IronlineTheme.success
            bg = IronlineTheme.successSoft
        } else {
            message = "Projected \(UnitConverter.formatDuration(absDelta)) past your target — no rush"
            icon = "clock.fill"
            tint = IronlineTheme.textSecondary
            bg = IronlineTheme.surfaceElevated
        }

        return HStack(spacing: IronlineTheme.spacingS) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(tint)
            Text(message)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(IronlineTheme.textPrimary)
            Spacer(minLength: 0)
        }
        .padding(IronlineTheme.spacingM)
        .background(bg, in: RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusSmall))
    }
}
