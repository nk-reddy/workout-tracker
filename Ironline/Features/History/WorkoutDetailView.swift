import SwiftUI
import SwiftData

public struct WorkoutDetailView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @Bindable public var session: WorkoutSession

    @Query private var completedSessions: [WorkoutSession]
    @Query private var preferencesList: [AppPreferences]

    @State private var showDeleteConfirmation = false
    @State private var refreshToken = UUID()
    @State private var hasPendingChanges = false
    @State private var needsPRRecompute = false
    @State private var isDeleting = false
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

    private var headerSubtitle: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEEE, MMM d, yyyy · h:mm a"
        let dateText = formatter.string(from: session.finishedAt ?? session.startedAt)
        if let split = session.sourceSplitNameSnapshot, !split.isEmpty {
            return "\(dateText) · \(split)"
        }
        return dateText
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                headerSection
                    .padding(.horizontal, IronlineTheme.spacingL)
                    .padding(.top, IronlineTheme.spacingS)
                    .padding(.bottom, IronlineTheme.spacingM)

                HairlineDivider()

                summaryStatsRow
                    .padding(.horizontal, IronlineTheme.spacingL)
                    .padding(.vertical, IronlineTheme.spacingM)

                HairlineDivider()

                if let comparison {
                    comparisonSection(comparison)
                    HairlineDivider()
                }

                if !allSessionPRs.isEmpty {
                    prHighlightsSection
                    HairlineDivider()
                }

                notesSection
                    .padding(.horizontal, IronlineTheme.spacingL)
                    .padding(.vertical, IronlineTheme.spacingM)

                HairlineDivider()

                exercisesSection

                HairlineDivider()

                Button(role: .destructive) {
                    HapticsManager.shared.destructive(enabled: preferences.hapticsEnabled)
                    showDeleteConfirmation = true
                } label: {
                    HStack(spacing: IronlineTheme.spacingS) {
                        Image(systemName: "trash")
                            .font(.subheadline.weight(.semibold))
                        Text("Delete Workout")
                            .font(.subheadline.weight(.semibold))
                    }
                    .foregroundStyle(IronlineTheme.danger)
                    .frame(maxWidth: .infinity, minHeight: IronlineTheme.minTouchTarget)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.vertical, IronlineTheme.spacingM)
                .padding(.horizontal, IronlineTheme.spacingL)
            }
            .padding(.bottom, 104)
        }
        .background(IronlineTheme.background.ignoresSafeArea())
        .navigationTitle("Workout")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        #endif
        .hidesActiveMiniBar(true)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") {
                    isInputFocused = false
                    flushPendingChanges()
                }
                .font(.subheadline.weight(.semibold))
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
                        .font(.body.weight(.medium))
                        .foregroundStyle(IronlineTheme.textPrimary)
                }
                .accessibilityLabel("Workout options")
            }
        }
        .onChange(of: isInputFocused) { _, focused in
            if !focused {
                flushPendingChanges()
            }
        }
        .onDisappear {
            if !isDeleting {
                flushPendingChanges()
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

    // MARK: - Header

    private var headerSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            TextField("Workout Name", text: $session.name)
                .font(.title2.weight(.bold))
                .foregroundStyle(IronlineTheme.textPrimary)
                .focused($isInputFocused)
                .submitLabel(.done)
                .onChange(of: session.name) { _, _ in
                    hasPendingChanges = true
                }
                .onSubmit {
                    isInputFocused = false
                    flushPendingChanges()
                }

            Text(headerSubtitle)
                .font(.subheadline)
                .foregroundStyle(IronlineTheme.textSecondary)
        }
    }

    // MARK: - Borderless 4-Stat Summary Row

    private var volumeSummaryValue: String {
        if session.totalVolumeKg > 0 {
            return UnitConverter.formatVolume(session.totalVolumeKg, unit: unit, compact: true)
        } else if session.completedSetCount > 0 {
            return "Bodyweight"
        } else {
            return "No load"
        }
    }

    private var summaryStatsRow: some View {
        let _ = refreshToken
        return HStack(spacing: IronlineTheme.spacingS) {
            statCell(label: "Duration", value: UnitConverter.formatDuration(session.durationSeconds()))
            statCell(label: "Volume", value: volumeSummaryValue)
            statCell(label: "Sets", value: "\(session.completedSetCount)")
            statCell(label: "Reps", value: "\(session.totalReps)")
        }
    }

    private func statCell(label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(value)
                .font(IronlineTheme.metricNumber(20))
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

    // MARK: - Comparison vs Previous Session

    private func comparisonSection(_ comp: SessionComparison) -> some View {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d"
        let prevDateString = formatter.string(from: comp.previousDate)

        let volumeDeltaText: String = {
            let prefix = comp.volumeDeltaKg >= 0 ? "+" : "-"
            let formatted = UnitConverter.formatVolume(abs(comp.volumeDeltaKg), unit: unit, compact: true)
            if let pct = comp.volumeDeltaPercent {
                return "\(prefix)\(formatted) (\(String(format: "%+.0f%%", pct)))"
            }
            return "\(prefix)\(formatted)"
        }()

        let durationDeltaText: String = {
            let prefix = comp.durationDeltaSeconds >= 0 ? "+" : "-"
            return "\(prefix)\(UnitConverter.formatDuration(abs(comp.durationDeltaSeconds)))"
        }()

        let repsDeltaText = "\(comp.repsDelta >= 0 ? "+" : "")\(comp.repsDelta)"
        let setsDeltaText = "\(comp.setsDelta >= 0 ? "+" : "")\(comp.setsDelta)"

        return VStack(alignment: .leading, spacing: IronlineTheme.spacingS) {
            HStack(alignment: .firstTextBaseline) {
                Text("Vs. \(comp.previousSessionName)")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(IronlineTheme.textSecondary)
                    .lineLimit(1)
                Spacer()
                Text(prevDateString)
                    .font(.caption)
                    .foregroundStyle(IronlineTheme.textTertiary)
            }

            HStack(spacing: IronlineTheme.spacingM) {
                inlineDelta(
                    label: "Vol",
                    value: volumeDeltaText,
                    isPositive: comp.volumeDeltaKg > 0,
                    isNeutral: abs(comp.volumeDeltaKg) < 0.01
                )
                inlineDelta(
                    label: "Sets",
                    value: setsDeltaText,
                    isPositive: comp.setsDelta > 0,
                    isNeutral: comp.setsDelta == 0
                )
                inlineDelta(
                    label: "Reps",
                    value: repsDeltaText,
                    isPositive: comp.repsDelta > 0,
                    isNeutral: comp.repsDelta == 0
                )
                inlineDelta(
                    label: "Time",
                    value: durationDeltaText,
                    isPositive: comp.durationDeltaSeconds <= 0,
                    isNeutral: comp.durationDeltaSeconds == 0
                )
            }
        }
        .padding(.horizontal, IronlineTheme.spacingL)
        .padding(.vertical, IronlineTheme.spacingM)
        .background(IronlineTheme.surface)
    }

    private func inlineDelta(label: String, value: String, isPositive: Bool, isNeutral: Bool) -> some View {
        let color: Color = isNeutral
            ? IronlineTheme.textSecondary
            : (isPositive ? IronlineTheme.success : IronlineTheme.warning)

        return VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.caption2)
                .foregroundStyle(IronlineTheme.textTertiary)
            Text(value)
                .font(.caption.weight(.semibold).monospacedDigit())
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - PR Highlights (only when achieved)

    private var prHighlightsSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: "trophy.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(IronlineTheme.accent)
                Text("Personal records")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(IronlineTheme.accent)
            }
            .padding(.horizontal, IronlineTheme.spacingL)
            .padding(.top, IronlineTheme.spacingM)
            .padding(.bottom, IronlineTheme.spacingS)

            ForEach(Array(allSessionPRs.enumerated()), id: \.element.set.id) { index, item in
                HStack(spacing: IronlineTheme.spacingS) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.exerciseName)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(IronlineTheme.textPrimary)
                        Text("\(UnitConverter.formatWeight(item.set.weightKg, unit: unit)) × \(item.set.actualReps)")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(IronlineTheme.textSecondary)
                    }
                    Spacer()
                    Text(item.set.achievedPRTypes.map(shortPRLabel).joined(separator: " · "))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(IronlineTheme.accent)
                }
                .padding(.horizontal, IronlineTheme.spacingL)
                .padding(.vertical, IronlineTheme.spacingS)

                if index < allSessionPRs.count - 1 {
                    HairlineDivider(leadingInset: IronlineTheme.spacingL)
                }
            }
            .padding(.bottom, IronlineTheme.spacingXS)
        }
        .background(IronlineTheme.accentSoft.opacity(0.45))
    }

    // MARK: - Notes

    private var notesSection: some View {
        VStack(alignment: .leading, spacing: IronlineTheme.spacingS) {
            Text("Notes")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(IronlineTheme.textSecondary)

            TextField(
                "Add notes about energy, form, or setup...",
                text: $session.notes,
                axis: .vertical
            )
            .font(.subheadline)
            .foregroundStyle(IronlineTheme.textPrimary)
            .lineLimit(2...6)
            .focused($isInputFocused)
            .padding(IronlineTheme.spacingM)
            .frame(maxWidth: .infinity, minHeight: 56, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusMedium, style: .continuous)
                    .fill(IronlineTheme.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusMedium, style: .continuous)
                    .strokeBorder(
                        isInputFocused ? IronlineTheme.accent.opacity(0.6) : IronlineTheme.border,
                        lineWidth: 1
                    )
            )
            .onChange(of: session.notes) { _, _ in
                hasPendingChanges = true
            }
        }
    }

    // MARK: - Exercises

    private var exercisesSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("Exercises")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(IronlineTheme.textSecondary)
                Spacer()
                Text("Tap values to edit")
                    .font(.caption)
                    .foregroundStyle(IronlineTheme.textTertiary)
            }
            .padding(.horizontal, IronlineTheme.spacingL)
            .padding(.top, IronlineTheme.spacingL)
            .padding(.bottom, IronlineTheme.spacingS)

            ForEach(Array(session.sortedExercises.enumerated()), id: \.element.id) { index, exercise in
                exerciseBlock(exercise)

                if index < session.sortedExercises.count - 1 {
                    HairlineDivider()
                }
            }
        }
    }

    private func exerciseBlock(_ exercise: SessionExercise) -> some View {
        VStack(alignment: .leading, spacing: IronlineTheme.spacingS) {
            HStack(alignment: .top, spacing: IronlineTheme.spacingS) {
                VStack(alignment: .leading, spacing: 2) {
                    NavigationLink {
                        ExerciseProgressView(
                            exerciseID: exercise.exerciseID,
                            exerciseName: exercise.exerciseNameSnapshot
                        )
                    } label: {
                        HStack(spacing: 5) {
                            Text(exercise.exerciseNameSnapshot)
                                .font(.body.weight(.semibold))
                                .foregroundStyle(IronlineTheme.textPrimary)
                                .multilineTextAlignment(.leading)
                            Image(systemName: "chevron.right")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(IronlineTheme.textTertiary)
                        }
                    }
                    .buttonStyle(.plain)

                    Text("\(exercise.muscleGroup.shortName) · \(exercise.equipment.rawValue)")
                        .font(.caption)
                        .foregroundStyle(IronlineTheme.textSecondary)

                    if let sub = exercise.substitutedFromName, !sub.isEmpty {
                        Text("Substituted for \(sub)")
                            .font(.caption)
                            .foregroundStyle(IronlineTheme.info)
                    }
                }

                Spacer()

                Text(UnitConverter.formatVolume(exercise.totalVolumeKg, unit: unit, compact: true))
                    .font(IronlineTheme.tabularBody(.semibold))
                    .foregroundStyle(IronlineTheme.textSecondary)
            }
            .padding(.horizontal, IronlineTheme.spacingL)

            if !exercise.notes.isEmpty || isInputFocused {
                TextField(
                    "Exercise notes...",
                    text: Binding(
                        get: { exercise.notes },
                        set: { newValue in
                            exercise.notes = newValue
                            hasPendingChanges = true
                        }
                    ),
                    axis: .vertical
                )
                .font(.caption)
                .foregroundStyle(IronlineTheme.textSecondary)
                .lineLimit(1...3)
                .focused($isInputFocused)
                .padding(.horizontal, IronlineTheme.spacingL)
            }

            // Table header
            HStack(spacing: 8) {
                Text("Set")
                    .frame(width: 44, alignment: .leading)
                Text(unit.symbol)
                    .frame(maxWidth: .infinity, alignment: .center)
                Text("Reps")
                    .frame(width: 58, alignment: .center)
                Text("Vol")
                    .frame(width: 62, alignment: .trailing)
                Text("")
                    .frame(width: 20, alignment: .trailing)
            }
            .font(.caption.weight(.medium))
            .foregroundStyle(IronlineTheme.textTertiary)
            .padding(.horizontal, IronlineTheme.spacingL)
            .padding(.top, 2)

            VStack(spacing: 0) {
                let sets = exercise.sortedSets
                ForEach(Array(sets.enumerated()), id: \.element.id) { setIndex, set in
                    EditableLoggedSetRow(
                        set: set,
                        equipment: exercise.equipment,
                        unit: unit,
                        isInputFocused: $isInputFocused,
                        onDirty: {
                            hasPendingChanges = true
                            needsPRRecompute = true
                        },
                        onCommit: {
                            flushPendingChanges()
                        }
                    )
                    .padding(.horizontal, IronlineTheme.spacingL)

                    if setIndex < sets.count - 1 {
                        HairlineDivider(leadingInset: IronlineTheme.spacingL)
                    }
                }
            }
        }
        .padding(.vertical, IronlineTheme.spacingM)
    }

    // MARK: - Deferred Save & PR Evaluation

    private func flushPendingChanges() {
        guard hasPendingChanges || needsPRRecompute else { return }
        if needsPRRecompute {
            AnalyticsEngine.evaluateAndStampPRs(for: session, history: completedSessions)
            refreshToken = UUID()
        }
        WorkoutSessionService.saveContext(modelContext)
        hasPendingChanges = false
        needsPRRecompute = false
    }

    private func deleteWorkout() {
        isDeleting = true
        hasPendingChanges = false
        needsPRRecompute = false
        modelContext.delete(session)
        WorkoutSessionService.saveContext(modelContext)
        dismiss()
    }

    private func shortPRLabel(_ pr: PRType) -> String {
        switch pr {
        case .heaviestWeight: return "Weight PR"
        case .estimatedOneRM: return "1RM PR"
        case .maxReps: return "Reps PR"
        case .bestVolume: return "Vol PR"
        }
    }
}

private struct EditableLoggedSetRow: View {
    @Bindable var set: LoggedSet
    let equipment: Equipment
    let unit: WeightUnit
    var isInputFocused: FocusState<Bool>.Binding
    let onDirty: () -> Void
    let onCommit: () -> Void

    @State private var weightText: String = ""
    @State private var repsText: String = ""
    @State private var hasValidationError = false
    @State private var isSyncing = false

    private var isBodyweightZero: Bool {
        equipment == .bodyweight && set.weightKg <= 0
    }

    var body: some View {
        HStack(spacing: 8) {
            // Set number + compact type badge
            HStack(spacing: 4) {
                Text("\(set.setNumber)")
                    .font(IronlineTheme.tabularBody(.semibold))
                    .foregroundStyle(set.isCompleted ? IronlineTheme.textPrimary : IronlineTheme.textTertiary)
                if let badge = set.setType.badge {
                    Text(badge)
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(setTypeColor(set.setType))
                }
            }
            .frame(width: 44, alignment: .leading)

            // Editable weight
            TextField(isBodyweightZero ? "BW" : "0", text: $weightText)
                #if os(iOS)
                .keyboardType(.decimalPad)
                #endif
                .multilineTextAlignment(.center)
                .font(IronlineTheme.tabularBody(.medium))
                .foregroundStyle(hasValidationError ? IronlineTheme.danger : IronlineTheme.textPrimary)
                .focused(isInputFocused)
                .frame(maxWidth: .infinity, minHeight: 38)
                .background(
                    RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusSmall, style: .continuous)
                        .fill(IronlineTheme.surfaceInput)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusSmall, style: .continuous)
                        .strokeBorder(IronlineTheme.border, lineWidth: 0.5)
                )
                .onChange(of: weightText) { _, newValue in
                    guard !isSyncing else { return }
                    applyWeight(newValue)
                }
                .onSubmit(onCommit)

            // Editable reps
            TextField("0", text: $repsText)
                #if os(iOS)
                .keyboardType(.numberPad)
                #endif
                .multilineTextAlignment(.center)
                .font(IronlineTheme.tabularBody(.medium))
                .foregroundStyle(IronlineTheme.textPrimary)
                .focused(isInputFocused)
                .frame(width: 58)
                .frame(minHeight: 38)
                .background(
                    RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusSmall, style: .continuous)
                        .fill(IronlineTheme.surfaceInput)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusSmall, style: .continuous)
                        .strokeBorder(IronlineTheme.border, lineWidth: 0.5)
                )
                .onChange(of: repsText) { _, newValue in
                    guard !isSyncing else { return }
                    applyReps(newValue)
                }
                .onSubmit(onCommit)

            // Volume
            Text((!set.isCompleted || set.setType == .warmup) ? "—" : UnitConverter.formatVolume(set.volumeKg, unit: unit, compact: true))
                .font(.caption.weight(.medium).monospacedDigit())
                .foregroundStyle(IronlineTheme.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .frame(width: 62, alignment: .trailing)

            // PR icon (only when achieved)
            Group {
                if !set.achievedPRTypes.isEmpty {
                    Image(systemName: "trophy.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(IronlineTheme.accent)
                        .accessibilityLabel(set.achievedPRTypes.map(\.rawValue).joined(separator: ", "))
                } else {
                    Color.clear
                }
            }
            .frame(width: 20, alignment: .trailing)
        }
        .padding(.vertical, 6)
        .onAppear {
            syncTextFromModel()
        }
        .onChange(of: unit) { _, _ in
            syncTextFromModel()
        }
    }

    private func syncTextFromModel() {
        isSyncing = true
        if isBodyweightZero {
            weightText = ""
        } else {
            weightText = UnitConverter.formatWeight(set.weightKg, unit: unit, includeUnit: false)
        }
        repsText = "\(set.actualReps)"
        hasValidationError = false
        isSyncing = false
    }

    private func applyWeight(_ raw: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            hasValidationError = false
            if set.weightKg != 0 {
                set.weightKg = 0
                onDirty()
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
            onDirty()
        }
    }

    private func applyReps(_ raw: String) {
        let digitsOnly = raw.filter(\.isNumber)
        if digitsOnly != raw {
            repsText = digitsOnly
            return
        }
        if digitsOnly.isEmpty {
            if set.actualReps != 0 {
                set.actualReps = 0
                onDirty()
            }
            return
        }
        guard let reps = Int(digitsOnly), reps >= 0, reps <= 500 else { return }
        if reps != set.actualReps {
            set.actualReps = reps
            onDirty()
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
