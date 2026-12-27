import SwiftUI
import SwiftData

public struct WorkoutDetailView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @Bindable public var session: WorkoutSession

    @Query private var completedSessions: [WorkoutSession]
    @Query private var preferencesList: [AppPreferences]

    @State private var showDeleteConfirmation = false
    @State private var editingNotes = false
    @State private var refreshToken = UUID()
    @FocusState private var isInputFocused: Bool

    public init(session: WorkoutSession) {
        self.session = session
        let completedRaw = SessionStatus.completed.rawValue
        _completedSessions = Query(
            filter: #Predicate<WorkoutSession> { $0.statusRaw == completedRaw },
            sort: \WorkoutSession.startedAt,
            order: .reverse
        )
    }

    private var preferences: AppPreferences {
        preferencesList.first ?? AppPreferences()
    }

    private var unit: WeightUnit {
        preferences.weightUnit
    }

    private var comparison: SessionComparison? {
        _ = refreshToken
        return AnalyticsEngine.compare(session: session, against: completedSessions)
    }

    private var allSessionPRs: [(exerciseName: String, set: LoggedSet)] {
        _ = refreshToken
        var items: [(String, LoggedSet)] = []
        for exercise in session.sortedExercises {
            for set in exercise.sortedSets where !set.achievedPRTypes.isEmpty {
                items.append((exercise.exerciseNameSnapshot, set))
            }
        }
        return items
    }

    private var dateRangeText: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEEE, MMM d, yyyy · h:mm a"
        return formatter.string(from: session.finishedAt ?? session.startedAt)
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: IronlineTheme.spacingL) {
                headerSection

                metricsGrid

                if let comparison {
                    comparisonCard(comparison)
                }

                if !allSessionPRs.isEmpty {
                    prHighlightsCard
                }

                notesCard

                VStack(alignment: .leading, spacing: IronlineTheme.spacingM) {
                    SectionHeader(
                        "Exercises",
                        subtitle: "Tap any weight or rep value to edit inline"
                    )

                    ForEach(session.sortedExercises, id: \.id) { exercise in
                        exerciseCard(exercise)
                    }
                }

                SecondaryActionButton(
                    "Delete Workout",
                    icon: "trash",
                    role: .destructive
                ) {
                    HapticsManager.shared.destructive(enabled: preferences.hapticsEnabled)
                    showDeleteConfirmation = true
                }
                .padding(.top, IronlineTheme.spacingS)
            }
            .padding(.horizontal, IronlineTheme.spacingL)
            .padding(.top, IronlineTheme.spacingS)
            .padding(.bottom, IronlineTheme.spacingXL + 48)
        }
        .background(IronlineTheme.background.ignoresSafeArea())
        .navigationTitle("Workout Details")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") {
                    isInputFocused = false
                }
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(IronlineTheme.accent)
            }
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button(role: .destructive) {
                        HapticsManager.shared.destructive(enabled: preferences.hapticsEnabled)
                        showDeleteConfirmation = true
                    } label: {
                        Label("Delete Workout", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(IronlineTheme.textPrimary)
                }
            }
        }
        .confirmationDialog(
            "Delete this workout?",
            isPresented: $showDeleteConfirmation,
            titleVisibility: .visible
        ) {
            Button("Delete Workout", role: .destructive) {
                deleteWorkout()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This will permanently remove \"\(session.name)\" and all of its logged sets from your history.")
        }
    }

    private var headerSection: some View {
        VStack(alignment: .leading, spacing: IronlineTheme.spacingS) {
            TextField("Workout Name", text: $session.name)
                .font(.system(size: 26, weight: .bold))
                .foregroundStyle(IronlineTheme.textPrimary)
                .focused($isInputFocused)
                .onChange(of: session.name) { _, _ in
                    saveChanges(recomputePRs: false)
                }

            Text(dateRangeText)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(IronlineTheme.textSecondary)

            HStack(spacing: IronlineTheme.spacingS) {
                if let split = session.sourceSplitNameSnapshot, !split.isEmpty {
                    ChipTag(split, icon: "list.bullet.rectangle", color: IronlineTheme.textSecondary)
                }
                if session.accumulatedRestSeconds > 0 {
                    ChipTag(
                        "Rest \(UnitConverter.formatDuration(session.accumulatedRestSeconds))",
                        icon: "timer",
                        color: IronlineTheme.textSecondary
                    )
                }
                if !allSessionPRs.isEmpty {
                    let count = allSessionPRs.reduce(0) { $0 + $1.set.achievedPRTypes.count }
                    InlineBadge(
                        "\(count) PR\(count == 1 ? "" : "s")",
                        icon: "trophy.fill",
                        foreground: IronlineTheme.accentInk,
                        background: IronlineTheme.accentFill
                    )
                }
            }
        }
    }

    private var metricsGrid: some View {
        let _ = refreshToken
        return LazyVGrid(
            columns: [GridItem(.flexible(), spacing: IronlineTheme.spacingM), GridItem(.flexible(), spacing: IronlineTheme.spacingM)],
            spacing: IronlineTheme.spacingM
        ) {
            MetricTile(
                title: "Duration",
                value: UnitConverter.formatDuration(session.durationSeconds()),
                icon: "clock.fill",
                tint: IronlineTheme.textPrimary
            )
            MetricTile(
                title: "Volume",
                value: UnitConverter.formatVolume(session.totalVolumeKg, unit: unit, compact: true),
                subtitle: UnitConverter.formatVolume(session.totalVolumeKg, unit: unit, compact: false),
                icon: "scalemass.fill",
                tint: IronlineTheme.accent
            )
            MetricTile(
                title: "Sets",
                value: "\(session.completedSetCount)",
                subtitle: "\(session.exercises.filter { $0.completedSetCount > 0 }.count) exercises",
                icon: "checkmark.circle.fill",
                tint: IronlineTheme.textPrimary
            )
            MetricTile(
                title: "Reps",
                value: "\(session.totalReps)",
                subtitle: "Working + completed",
                icon: "repeat",
                tint: IronlineTheme.textPrimary
            )
        }
    }

    private func comparisonCard(_ comp: SessionComparison) -> some View {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d"
        let prevDateString = formatter.string(from: comp.previousDate)

        let volumeDeltaText: String = {
            let prefix = comp.volumeDeltaKg >= 0 ? "+" : "-"
            let formatted = UnitConverter.formatVolume(abs(comp.volumeDeltaKg), unit: unit, compact: true)
            if let pct = comp.volumeDeltaPercent {
                let pctText = String(format: "%+.1f%%", pct)
                return "\(prefix)\(formatted) (\(pctText))"
            }
            return "\(prefix)\(formatted)"
        }()

        let durationDeltaText: String = {
            let absSec = abs(comp.durationDeltaSeconds)
            let prefix = comp.durationDeltaSeconds >= 0 ? "+" : "-"
            return "\(prefix)\(UnitConverter.formatDuration(absSec))"
        }()

        let repsDeltaText = "\(comp.repsDelta >= 0 ? "+" : "")\(comp.repsDelta) reps"
        let setsDeltaText = "\(comp.setsDelta >= 0 ? "+" : "")\(comp.setsDelta) sets"

        return CardContainer(padding: IronlineTheme.spacingM + 2, isElevated: false) {
            VStack(alignment: .leading, spacing: IronlineTheme.spacingS + 2) {
                HStack {
                    Image(systemName: "arrow.left.arrow.right")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(IronlineTheme.accent)
                    Text("vs. Previous \(comp.previousSessionName)")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(IronlineTheme.textPrimary)
                        .lineLimit(1)
                    Spacer()
                    Text(prevDateString)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(IronlineTheme.textTertiary)
                }

                HStack(spacing: IronlineTheme.spacingS) {
                    deltaPill(
                        label: "Volume",
                        value: volumeDeltaText,
                        isPositive: comp.volumeDeltaKg > 0,
                        isNeutral: abs(comp.volumeDeltaKg) < 0.01
                    )
                    deltaPill(
                        label: "Reps",
                        value: repsDeltaText,
                        isPositive: comp.repsDelta > 0,
                        isNeutral: comp.repsDelta == 0
                    )
                }

                HStack(spacing: IronlineTheme.spacingS) {
                    deltaPill(
                        label: "Sets",
                        value: setsDeltaText,
                        isPositive: comp.setsDelta > 0,
                        isNeutral: comp.setsDelta == 0
                    )
                    deltaPill(
                        label: "Duration",
                        value: durationDeltaText,
                        isPositive: comp.durationDeltaSeconds <= 0,
                        isNeutral: comp.durationDeltaSeconds == 0
                    )
                }
            }
        }
    }

    private func deltaPill(label: String, value: String, isPositive: Bool, isNeutral: Bool) -> some View {
        let fg: Color = isNeutral ? IronlineTheme.textSecondary : (isPositive ? IronlineTheme.success : IronlineTheme.warning)
        let bg: Color = isNeutral ? IronlineTheme.surfaceElevated : (isPositive ? IronlineTheme.successSoft : IronlineTheme.warningSoft)

        return VStack(alignment: .leading, spacing: 2) {
            Text(label.uppercased())
                .font(.system(size: 10, weight: .bold))
                .tracking(0.4)
                .foregroundStyle(IronlineTheme.textTertiary)
            Text(value)
                .font(.system(size: 13, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(fg)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusSmall, style: .continuous)
                .fill(bg)
        )
    }

    private var prHighlightsCard: some View {
        CardContainer(
            padding: IronlineTheme.spacingM + 2,
            borderColor: IronlineTheme.accent.opacity(0.35),
            fillColor: IronlineTheme.accentSoft.opacity(0.45)
        ) {
            VStack(alignment: .leading, spacing: IronlineTheme.spacingS) {
                HStack(spacing: 6) {
                    Image(systemName: "trophy.fill")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(IronlineTheme.accent)
                    Text("Personal Records Achieved")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(IronlineTheme.textPrimary)
                }

                ForEach(allSessionPRs, id: \.set.id) { item in
                    HStack(alignment: .center, spacing: IronlineTheme.spacingS) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.exerciseName)
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(IronlineTheme.textPrimary)
                            Text("\(UnitConverter.formatWeight(item.set.weightKg, unit: unit)) × \(item.set.actualReps)")
                                .font(.system(size: 12, weight: .semibold, design: .rounded).monospacedDigit())
                                .foregroundStyle(IronlineTheme.textSecondary)
                        }
                        Spacer()
                        HStack(spacing: 4) {
                            ForEach(item.set.achievedPRTypes) { pr in
                                InlineBadge(
                                    shortPRLabel(pr),
                                    icon: pr.iconName,
                                    foreground: IronlineTheme.accentInk,
                                    background: IronlineTheme.accentFill
                                )
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
    }

    private var notesCard: some View {
        CardContainer(padding: IronlineTheme.spacingM + 2) {
            VStack(alignment: .leading, spacing: IronlineTheme.spacingS) {
                HStack {
                    Label("Workout Notes", systemImage: "note.text")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(IronlineTheme.textPrimary)
                    Spacer()
                }

                TextField(
                    "Add notes about energy, form, or setup...",
                    text: $session.notes,
                    axis: .vertical
                )
                .font(.system(size: 14))
                .foregroundStyle(IronlineTheme.textPrimary)
                .lineLimit(2...6)
                .focused($isInputFocused)
                .onChange(of: session.notes) { _, _ in
                    saveChanges(recomputePRs: false)
                }
            }
        }
    }

    private func exerciseCard(_ exercise: SessionExercise) -> some View {
        CardContainer(padding: IronlineTheme.spacingM + 2) {
            VStack(alignment: .leading, spacing: IronlineTheme.spacingM) {
                HStack(alignment: .top, spacing: IronlineTheme.spacingS) {
                    VStack(alignment: .leading, spacing: 4) {
                        NavigationLink {
                            ExerciseProgressView(
                                exerciseID: exercise.exerciseID,
                                exerciseName: exercise.exerciseNameSnapshot
                            )
                        } label: {
                            HStack(spacing: 4) {
                                Text(exercise.exerciseNameSnapshot)
                                    .font(.system(size: 16, weight: .bold))
                                    .foregroundStyle(IronlineTheme.textPrimary)
                                    .multilineTextAlignment(.leading)
                                Image(systemName: "chart.line.uptrend.xyaxis")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(IronlineTheme.accent)
                            }
                        }
                        .buttonStyle(.plain)

                        HStack(spacing: 6) {
                            ChipTag(exercise.muscleGroup.shortName, color: IronlineTheme.textSecondary)
                            ChipTag(exercise.equipment.rawValue, color: IronlineTheme.textTertiary)
                        }

                        if let sub = exercise.substitutedFromName, !sub.isEmpty {
                            Text("Substituted for \(sub)")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(IronlineTheme.info)
                        }
                    }

                    Spacer()

                    Text(UnitConverter.formatVolume(exercise.totalVolumeKg, unit: unit, compact: true))
                        .font(.system(size: 13, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(IronlineTheme.textSecondary)
                }

                // Inline exercise notes
                TextField(
                    "Exercise notes...",
                    text: Binding(
                        get: { exercise.notes },
                        set: { newValue in
                            exercise.notes = newValue
                            saveChanges(recomputePRs: false)
                        }
                    ),
                    axis: .vertical
                )
                .font(.system(size: 13))
                .foregroundStyle(IronlineTheme.textSecondary)
                .lineLimit(1...3)
                .focused($isInputFocused)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusSmall, style: .continuous)
                        .fill(IronlineTheme.surfaceInput)
                )

                // Table header
                HStack(spacing: 6) {
                    Text("SET")
                        .frame(width: 44, alignment: .leading)
                    Text(unit.symbol.uppercased())
                        .frame(maxWidth: .infinity, alignment: .center)
                    Text("REPS")
                        .frame(width: 58, alignment: .center)
                    Text("VOL")
                        .frame(width: 64, alignment: .trailing)
                    Text("PR")
                        .frame(width: 28, alignment: .trailing)
                }
                .font(.system(size: 10, weight: .bold))
                .tracking(0.5)
                .foregroundStyle(IronlineTheme.textTertiary)
                .padding(.horizontal, 4)

                VStack(spacing: 6) {
                    ForEach(exercise.sortedSets, id: \.id) { set in
                        EditableLoggedSetRow(
                            set: set,
                            equipment: exercise.equipment,
                            unit: unit,
                            isInputFocused: $isInputFocused
                        ) {
                            saveChanges(recomputePRs: true)
                        }
                    }
                }
            }
        }
    }

    private func saveChanges(recomputePRs: Bool) {
        if recomputePRs {
            AnalyticsEngine.evaluateAndStampPRs(for: session, history: completedSessions)
            refreshToken = UUID()
        }
        WorkoutSessionService.saveContext(modelContext)
    }

    private func deleteWorkout() {
        modelContext.delete(session)
        WorkoutSessionService.saveContext(modelContext)
        dismiss()
    }

    private func shortPRLabel(_ pr: PRType) -> String {
        switch pr {
        case .heaviestWeight: return "Weight"
        case .estimatedOneRM: return "1RM"
        case .maxReps: return "Reps"
        case .bestVolume: return "Vol"
        }
    }
}

private struct EditableLoggedSetRow: View {
    @Bindable var set: LoggedSet
    let equipment: Equipment
    let unit: WeightUnit
    var isInputFocused: FocusState<Bool>.Binding
    let onCommit: () -> Void

    @State private var weightText: String = ""
    @State private var repsText: String = ""
    @State private var hasValidationError = false

    private var isBodyweightZero: Bool {
        equipment == .bodyweight && set.weightKg <= 0
    }

    var body: some View {
        HStack(spacing: 6) {
            // Set number + type badge
            HStack(spacing: 4) {
                Text("\(set.setNumber)")
                    .font(.system(size: 14, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(set.isCompleted ? IronlineTheme.textPrimary : IronlineTheme.textTertiary)
                if let badge = set.setType.badge {
                    Text(badge)
                        .font(.system(size: 10, weight: .heavy))
                        .foregroundStyle(setTypeColor(set.setType))
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1)
                        .background(
                            Capsule().fill(setTypeColor(set.setType).opacity(0.18))
                        )
                }
            }
            .frame(width: 44, alignment: .leading)

            // Editable weight
            TextField(isBodyweightZero ? "BW" : "0", text: $weightText)
                #if os(iOS)
                .keyboardType(.decimalPad)
                #endif
                .multilineTextAlignment(.center)
                .font(.system(size: 14, weight: .semibold, design: .rounded).monospacedDigit())
                .foregroundStyle(IronlineTheme.textPrimary)
                .focused(isInputFocused)
                .frame(maxWidth: .infinity, minHeight: 38)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(IronlineTheme.surfaceInput)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(hasValidationError ? IronlineTheme.danger : IronlineTheme.border, lineWidth: 1)
                        )
                )
                .onChange(of: weightText) { _, newValue in
                    commitWeight(newValue)
                }

            // Editable reps
            TextField("0", text: $repsText)
                #if os(iOS)
                .keyboardType(.numberPad)
                #endif
                .multilineTextAlignment(.center)
                .font(.system(size: 14, weight: .semibold, design: .rounded).monospacedDigit())
                .foregroundStyle(IronlineTheme.textPrimary)
                .focused(isInputFocused)
                .frame(width: 58)
                .frame(minHeight: 38)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(IronlineTheme.surfaceInput)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(IronlineTheme.border, lineWidth: 1)
                        )
                )
                .onChange(of: repsText) { _, newValue in
                    commitReps(newValue)
                }

            // Volume
            Text(set.setType == .warmup ? "—" : UnitConverter.formatVolume(set.volumeKg, unit: unit, compact: true))
                .font(.system(size: 12, weight: .semibold, design: .rounded).monospacedDigit())
                .foregroundStyle(IronlineTheme.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .frame(width: 64, alignment: .trailing)

            // PR icon
            Group {
                if !set.achievedPRTypes.isEmpty {
                    Image(systemName: "trophy.fill")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(IronlineTheme.accent)
                        .accessibilityLabel(set.achievedPRTypes.map(\.rawValue).joined(separator: ", "))
                } else {
                    Color.clear
                }
            }
            .frame(width: 28, alignment: .trailing)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .background(
            RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusSmall, style: .continuous)
                .fill(set.isCompleted ? IronlineTheme.surfaceElevated.opacity(0.6) : Color.clear)
        )
        .onAppear {
            syncTextFromModel()
        }
        .onChange(of: unit) { _, _ in
            syncTextFromModel()
        }
    }

    private func syncTextFromModel() {
        if isBodyweightZero {
            weightText = ""
        } else {
            weightText = UnitConverter.formatWeight(set.weightKg, unit: unit, includeUnit: false)
        }
        repsText = "\(set.actualReps)"
        hasValidationError = false
    }

    private func commitWeight(_ raw: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            hasValidationError = false
            if set.weightKg != 0 {
                set.weightKg = 0
                onCommit()
            }
            return
        }
        let normalized = trimmed.replacingOccurrences(of: ",", with: ".")
        guard let value = Double(normalized), value.isFinite, value >= 0, value <= 5000 else {
            hasValidationError = true
            return
        }
        hasValidationError = false
        let newKg = UnitConverter.storageKg(value, from: unit)
        if abs(newKg - set.weightKg) > 0.0001 {
            set.weightKg = newKg
            onCommit()
        }
    }

    private func commitReps(_ raw: String) {
        let digitsOnly = raw.filter(\.isNumber)
        if digitsOnly != raw {
            repsText = digitsOnly
            return
        }
        if digitsOnly.isEmpty {
            if set.actualReps != 0 {
                set.actualReps = 0
                onCommit()
            }
            return
        }
        guard let reps = Int(digitsOnly), reps >= 0, reps <= 500 else { return }
        if reps != set.actualReps {
            set.actualReps = reps
            onCommit()
        }
    }

    private func setTypeColor(_ type: SetType) -> Color {
        switch type {
        case .working: return IronlineTheme.textSecondary
        case .warmup: return IronlineTheme.warning
        case .dropSet: return IronlineTheme.info
        case .failure: return IronlineTheme.danger
        }
    }
}
