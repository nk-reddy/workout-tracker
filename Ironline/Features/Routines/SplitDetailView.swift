import SwiftData
import SwiftUI

public struct SplitDetailView: View {
    @Bindable public var split: WorkoutSplit
    public var onStartWorkout: (WorkoutDay) -> Void

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query private var preferencesList: [AppPreferences]

    @State private var isReordering = false
    @State private var showingEditSplitSheet = false
    @State private var showingAddDaySheet = false
    @State private var dayForWeekdays: WorkoutDay?
    @State private var dayPendingDelete: WorkoutDay?
    @State private var showingDeleteSplitConfirm = false

    public init(
        split: WorkoutSplit,
        onStartWorkout: @escaping (WorkoutDay) -> Void = { _ in }
    ) {
        self.split = split
        self.onStartWorkout = onStartWorkout
    }

    private var hapticsEnabled: Bool {
        preferencesList.first?.hapticsEnabled ?? true
    }

    private var sortedDays: [WorkoutDay] {
        split.sortedDays
    }

    private var totalExercisesCount: Int {
        sortedDays.reduce(0) { $0 + $1.routineExercises.count }
    }

    private var scheduledWeekdaysSet: Set<Weekday> {
        Set(sortedDays.flatMap(\.scheduledWeekdays))
    }

    public var body: some View {
        ZStack {
            IronlineTheme.background.ignoresSafeArea()

            List {
                // MARK: Split Overview
                Section {
                    VStack(alignment: .leading, spacing: IronlineTheme.spacingM) {
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 8) {
                                    Text(split.name)
                                        .font(IronlineTheme.sectionTitle)
                                        .foregroundStyle(IronlineTheme.textPrimary)

                                    InlineBadge(
                                        text: split.isActive ? "Active" : "Inactive",
                                        color: split.isActive ? IronlineTheme.accent : IronlineTheme.textTertiary
                                    )
                                }

                                if !split.splitDescription.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                    Text(split.splitDescription)
                                        .font(.subheadline)
                                        .foregroundStyle(IronlineTheme.textSecondary)
                                }
                            }
                            Spacer()
                        }

                        HStack(spacing: IronlineTheme.spacingM) {
                            ChipTag(text: "\(sortedDays.count) \(sortedDays.count == 1 ? "day" : "days")", icon: "calendar")
                            ChipTag(text: "\(totalExercisesCount) exercises", icon: "dumbbell")
                        }

                        WeekdaySummaryRow(activeDays: scheduledWeekdaysSet)

                        HStack(spacing: IronlineTheme.spacingS) {
                            Button {
                                HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                                split.isActive.toggle()
                                split.updatedAt = Date()
                                WorkoutSessionService.saveContext(modelContext)
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: split.isActive ? "checkmark.circle.fill" : "circle")
                                    Text(split.isActive ? "Active Split" : "Set Active")
                                        .font(.subheadline.weight(.semibold))
                                }
                                .foregroundStyle(split.isActive ? IronlineTheme.accentInk : IronlineTheme.textPrimary)
                                .frame(maxWidth: .infinity, minHeight: IronlineTheme.minTouchTarget - 2)
                                .background(
                                    RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusSmall, style: .continuous)
                                        .fill(split.isActive ? IronlineTheme.accentFill : IronlineTheme.surfaceElevated)
                                )
                            }
                            .buttonStyle(.plain)

                            Button {
                                HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                                showingEditSplitSheet = true
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "pencil")
                                    Text("Edit Info")
                                        .font(.subheadline.weight(.semibold))
                                }
                                .foregroundStyle(IronlineTheme.textPrimary)
                                .frame(maxWidth: .infinity, minHeight: IronlineTheme.minTouchTarget - 2)
                                .background(
                                    RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusSmall, style: .continuous)
                                        .fill(IronlineTheme.surfaceElevated)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusSmall, style: .continuous)
                                        .stroke(IronlineTheme.border, lineWidth: 1)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 6)
                    .listRowBackground(IronlineTheme.surface)
                }

                // MARK: Workout Days
                Section {
                    if sortedDays.isEmpty {
                        EmptyStateView(
                            icon: "calendar.badge.plus",
                            title: "No workout days yet",
                            message: "Add training days like Push, Pull, Legs, or Upper A to organize your split.",
                            actionTitle: "Add Workout Day",
                            action: {
                                HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                                showingAddDaySheet = true
                            }
                        )
                        .padding(.vertical, IronlineTheme.spacingS)
                        .listRowBackground(IronlineTheme.surface)
                    } else {
                        ForEach(sortedDays) { day in
                            dayRow(day)
                                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                    Button(role: .destructive) {
                                        HapticsManager.shared.destructive(enabled: hapticsEnabled)
                                        dayPendingDelete = day
                                    } label: {
                                        Label("Delete", systemImage: "trash")
                                    }

                                    Button {
                                        duplicateDay(day)
                                    } label: {
                                        Label("Duplicate", systemImage: "doc.on.doc")
                                    }
                                    .tint(IronlineTheme.info)
                                }
                                .swipeActions(edge: .leading, allowsFullSwipe: false) {
                                    Button {
                                        HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                                        dayForWeekdays = day
                                    } label: {
                                        Label("Schedule", systemImage: "calendar")
                                    }
                                    .tint(IronlineTheme.warning)
                                }
                                .contextMenu {
                                    Button {
                                        onStartWorkout(day)
                                    } label: {
                                        Label("Start Workout", systemImage: "play.fill")
                                    }

                                    Button {
                                        dayForWeekdays = day
                                    } label: {
                                        Label("Assign Weekdays", systemImage: "calendar")
                                    }

                                    Button {
                                        duplicateDay(day)
                                    } label: {
                                        Label("Duplicate Day", systemImage: "doc.on.doc")
                                    }

                                    Button(role: .destructive) {
                                        dayPendingDelete = day
                                    } label: {
                                        Label("Delete Day", systemImage: "trash")
                                    }
                                }
                                .listRowBackground(IronlineTheme.surface)
                                .listRowSeparatorTint(IronlineTheme.border.opacity(0.6))
                        }
                        .onMove(perform: moveDays)
                        .onDelete { offsets in
                            if let index = offsets.first {
                                dayPendingDelete = sortedDays[index]
                            }
                        }

                        Button {
                            HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                            showingAddDaySheet = true
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "plus.circle.fill")
                                    .font(.system(size: 18, weight: .semibold))
                                Text("Add Workout Day")
                                    .font(.subheadline.weight(.semibold))
                                Spacer()
                            }
                            .foregroundStyle(IronlineTheme.accent)
                            .frame(minHeight: IronlineTheme.minTouchTarget - 6)
                        }
                        .buttonStyle(.plain)
                        .listRowBackground(IronlineTheme.surface)
                    }
                } header: {
                    HStack {
                        Text("Workout Days (\(sortedDays.count))")
                            .foregroundStyle(IronlineTheme.textSecondary)
                        Spacer()
                        if !sortedDays.isEmpty {
                            Text("Tap a day to edit exercises")
                                .font(.caption)
                                .foregroundStyle(IronlineTheme.textTertiary)
                        }
                    }
                    .textCase(nil)
                }

                // MARK: Manage Split
                Section {
                    Button {
                        HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                        _ = WorkoutSessionService.duplicateSplit(split, context: modelContext)
                    } label: {
                        Label("Duplicate Split", systemImage: "doc.on.doc")
                            .foregroundStyle(IronlineTheme.textPrimary)
                    }

                    Button(role: .destructive) {
                        HapticsManager.shared.destructive(enabled: hapticsEnabled)
                        showingDeleteSplitConfirm = true
                    } label: {
                        Label("Delete Split", systemImage: "trash")
                            .foregroundStyle(IronlineTheme.danger)
                    }
                } header: {
                    Text("Manage Split")
                        .foregroundStyle(IronlineTheme.textSecondary)
                }
                .listRowBackground(IronlineTheme.surface)
                .listRowSeparatorTint(IronlineTheme.border.opacity(0.6))
            }
            #if os(iOS)
            .listStyle(.insetGrouped)
            .environment(\.editMode, .constant(isReordering ? .active : .inactive))
            #endif
            .scrollContentBackground(.hidden)
        }
        .navigationTitle(split.name)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                if !sortedDays.isEmpty {
                    Button(isReordering ? "Done" : "Reorder") {
                        HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                        withAnimation {
                            isReordering.toggle()
                        }
                    }
                    .tint(IronlineTheme.accent)
                }
            }
        }
        .sheet(isPresented: $showingEditSplitSheet) {
            NavigationStack {
                SplitFormSheet(
                    title: "Edit Split",
                    initialName: split.name,
                    initialDescription: split.splitDescription,
                    initialIsActive: split.isActive,
                    hapticsEnabled: hapticsEnabled
                ) { name, description, isActive in
                    split.name = name
                    split.splitDescription = description
                    split.isActive = isActive
                    split.updatedAt = Date()
                    WorkoutSessionService.saveContext(modelContext)
                }
            }
            .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showingAddDaySheet) {
            NavigationStack {
                CreateWorkoutDaySheet(
                    split: split,
                    hapticsEnabled: hapticsEnabled
                ) { name, notes, durationMinutes, weekdays in
                    addDay(
                        name: name,
                        notes: notes,
                        durationMinutes: durationMinutes,
                        weekdays: weekdays
                    )
                }
            }
            .presentationDetents([.medium, .large])
        }
        .sheet(item: $dayForWeekdays) { day in
            NavigationStack {
                AssignWeekdaysSheet(
                    day: day,
                    hapticsEnabled: hapticsEnabled
                ) {
                    day.updatedAt = Date()
                    split.updatedAt = Date()
                    WorkoutSessionService.saveContext(modelContext)
                }
            }
            .presentationDetents([.medium])
        }
        .confirmationDialog(
            "Delete Workout Day?",
            isPresented: Binding(
                get: { dayPendingDelete != nil },
                set: { if !$0 { dayPendingDelete = nil } }
            ),
            titleVisibility: .visible,
            presenting: dayPendingDelete
        ) { day in
            Button("Delete \"\(day.name)\"", role: .destructive) {
                deleteDay(day)
            }
            Button("Cancel", role: .cancel) {
                dayPendingDelete = nil
            }
        } message: { _ in
            Text("Historical workouts logged from this day will stay intact.")
        }
        .confirmationDialog(
            "Delete Split?",
            isPresented: $showingDeleteSplitConfirm,
            titleVisibility: .visible
        ) {
            Button("Delete \"\(split.name)\"", role: .destructive) {
                HapticsManager.shared.destructive(enabled: hapticsEnabled)
                modelContext.delete(split)
                WorkoutSessionService.saveContext(modelContext)
                dismiss()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Deleting this split removes its workout day templates. Historical completed workouts will not be affected.")
        }
    }

    private func dayRow(_ day: WorkoutDay) -> some View {
        let exerciseList = day.sortedExercises
        let exercisePreview = exerciseList.prefix(3).map(\.exerciseNameSnapshot).joined(separator: " • ")

        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 10) {
                NavigationLink {
                    RoutineDayEditorView(day: day, onStartWorkout: onStartWorkout)
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 8) {
                            Text(day.name)
                                .font(IronlineTheme.cardTitle)
                                .foregroundStyle(IronlineTheme.textPrimary)

                            if let targetMinutes = day.targetDurationMinutes {
                                InlineBadge(text: "\(targetMinutes)m", color: IronlineTheme.info)
                            }
                        }

                        let setCount = exerciseList.reduce(0) { $0 + $1.targetSets }
                        Text("\(exerciseList.count) \(exerciseList.count == 1 ? "exercise" : "exercises") • \(setCount) sets")
                            .font(.caption)
                            .foregroundStyle(IronlineTheme.textSecondary)

                        if !exercisePreview.isEmpty {
                            Text(exercisePreview)
                                .font(.caption)
                                .foregroundStyle(IronlineTheme.textTertiary)
                                .lineLimit(1)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                if !isReordering {
                    Button {
                        HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                        onStartWorkout(day)
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "play.fill")
                                .font(.system(size: 11, weight: .bold))
                            Text("Start")
                                .font(.system(size: 13, weight: .bold))
                        }
                        .foregroundStyle(IronlineTheme.accentInk)
                        .padding(.horizontal, 14)
                        .frame(minHeight: IronlineTheme.minTouchTarget - 6)
                        .background(
                            Capsule()
                                .fill(IronlineTheme.accentFill)
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Start \(day.name)")
                }
            }

            HStack(spacing: 6) {
                ForEach(Weekday.mondayFirst) { weekday in
                    let isScheduled = day.scheduledWeekdays.contains(weekday)
                    Text(weekday.initial)
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(isScheduled ? IronlineTheme.accentInk : IronlineTheme.textTertiary)
                        .frame(width: 24, height: 22)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(isScheduled ? IronlineTheme.accentFill : IronlineTheme.surfaceElevated)
                        )
                }

                Spacer()

                if !isReordering {
                    Button {
                        HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                        dayForWeekdays = day
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "calendar")
                            Text("Days")
                        }
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(IronlineTheme.textSecondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(
                            Capsule().fill(IronlineTheme.surfaceElevated)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.vertical, 6)
    }

    private func addDay(
        name: String,
        notes: String,
        durationMinutes: Int?,
        weekdays: [Weekday]
    ) {
        let nextOrder = (split.days.map(\.sortOrder).max() ?? -1) + 1
        let day = WorkoutDay(
            name: name,
            notes: notes,
            targetDurationMinutes: durationMinutes,
            scheduledWeekdays: weekdays,
            sortOrder: nextOrder,
            split: split
        )
        modelContext.insert(day)
        split.days.append(day)
        split.updatedAt = Date()
        WorkoutSessionService.saveContext(modelContext)
    }

    private func duplicateDay(_ source: WorkoutDay) {
        HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
        let nextOrder = (split.days.map(\.sortOrder).max() ?? -1) + 1
        let copy = WorkoutDay(
            name: "\(source.name) Copy",
            notes: source.notes,
            targetDurationMinutes: source.targetDurationMinutes,
            scheduledWeekdays: [],
            sortOrder: nextOrder,
            split: split
        )
        modelContext.insert(copy)

        for exercise in source.sortedExercises {
            let itemCopy = RoutineExercise(
                exerciseID: exercise.exerciseID,
                exerciseNameSnapshot: exercise.exerciseNameSnapshot,
                muscleGroup: exercise.muscleGroup,
                equipment: exercise.equipment,
                sortOrder: exercise.sortOrder,
                targetSets: exercise.targetSets,
                targetRepsMin: exercise.targetRepsMin,
                targetRepsMax: exercise.targetRepsMax,
                targetWeightKg: exercise.targetWeightKg,
                restSeconds: exercise.restSeconds,
                notes: exercise.notes,
                workoutDay: copy
            )
            modelContext.insert(itemCopy)
            copy.routineExercises.append(itemCopy)
        }

        split.days.append(copy)
        split.updatedAt = Date()
        WorkoutSessionService.saveContext(modelContext)
    }

    private func moveDays(from source: IndexSet, to destination: Int) {
        var updated = sortedDays
        updated.move(fromOffsets: source, toOffset: destination)
        for (index, day) in updated.enumerated() {
            day.sortOrder = index
        }
        split.updatedAt = Date()
        WorkoutSessionService.saveContext(modelContext)
    }

    private func deleteDay(_ day: WorkoutDay) {
        HapticsManager.shared.destructive(enabled: hapticsEnabled)
        split.days.removeAll { $0.id == day.id }
        modelContext.delete(day)
        for (index, item) in split.sortedDays.enumerated() {
            item.sortOrder = index
        }
        split.updatedAt = Date()
        WorkoutSessionService.saveContext(modelContext)
        dayPendingDelete = nil
    }
}

// MARK: - Assign Weekdays Sheet

private struct AssignWeekdaysSheet: View {
    @Bindable var day: WorkoutDay
    let hapticsEnabled: Bool
    let onSave: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var selected: Set<Weekday>

    init(day: WorkoutDay, hapticsEnabled: Bool, onSave: @escaping () -> Void) {
        self.day = day
        self.hapticsEnabled = hapticsEnabled
        self.onSave = onSave
        _selected = State(initialValue: Set(day.scheduledWeekdays))
    }

    var body: some View {
        ZStack {
            IronlineTheme.background.ignoresSafeArea()

            VStack(alignment: .leading, spacing: IronlineTheme.spacingL) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Schedule \"\(day.name)\"")
                        .font(IronlineTheme.sectionTitle)
                        .foregroundStyle(IronlineTheme.textPrimary)
                    Text("Pick optional days of the week for this routine day.")
                        .font(.subheadline)
                        .foregroundStyle(IronlineTheme.textSecondary)
                }

                VStack(spacing: 8) {
                    ForEach(Weekday.mondayFirst) { weekday in
                        let isSelected = selected.contains(weekday)
                        Button {
                            HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                            if isSelected {
                                selected.remove(weekday)
                            } else {
                                selected.insert(weekday)
                            }
                        } label: {
                            HStack {
                                Text(weekday.fullName)
                                    .font(IronlineTheme.cardTitle)
                                    .foregroundStyle(isSelected ? IronlineTheme.accent : IronlineTheme.textPrimary)
                                Spacer()
                                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                    .font(.system(size: 22))
                                    .foregroundStyle(isSelected ? IronlineTheme.accent : IronlineTheme.borderStrong)
                            }
                            .padding(.horizontal, 14)
                            .frame(minHeight: IronlineTheme.minTouchTarget)
                            .background(
                                RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusSmall, style: .continuous)
                                    .fill(isSelected ? IronlineTheme.accentSoft : IronlineTheme.surface)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusSmall, style: .continuous)
                                    .stroke(isSelected ? IronlineTheme.accent.opacity(0.6) : IronlineTheme.border, lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }

                if !selected.isEmpty {
                    Button("Clear Schedule") {
                        HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                        selected.removeAll()
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(IronlineTheme.textSecondary)
                    .frame(maxWidth: .infinity)
                }

                Spacer()
            }
            .padding(IronlineTheme.spacingL)
        }
        .navigationTitle("Assign Weekdays")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
                    .foregroundStyle(IronlineTheme.textSecondary)
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                    day.scheduledWeekdays = Array(selected)
                    onSave()
                    dismiss()
                }
                .fontWeight(.bold)
                .tint(IronlineTheme.accent)
            }
        }
    }
}

// MARK: - Create Workout Day Sheet

private struct CreateWorkoutDaySheet: View {
    let split: WorkoutSplit
    let hapticsEnabled: Bool
    let onCreate: (String, String, Int?, [Weekday]) -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var notes = ""
    @State private var hasTargetDuration = false
    @State private var targetDurationMinutes = 60
    @State private var selectedWeekdays: Set<Weekday> = []
    @State private var showError = false

    private let dayPresets = ["Push", "Pull", "Legs", "Upper", "Lower", "Full Body"]

    var body: some View {
        ZStack {
            IronlineTheme.background.ignoresSafeArea()

            Form {
                Section {
                    TextField("Day name (e.g., Push A)", text: $name)
                        .foregroundStyle(IronlineTheme.textPrimary)
                        .onChange(of: name) { _, _ in
                            if showError && !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                showError = false
                            }
                        }

                    if showError {
                        Text("Please enter a name for this workout day.")
                            .font(.caption)
                            .foregroundStyle(IronlineTheme.danger)
                    }

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(dayPresets, id: \.self) { preset in
                                Button {
                                    HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                                    name = preset
                                } label: {
                                    Text(preset)
                                        .font(IronlineTheme.captionLabel)
                                        .foregroundStyle(IronlineTheme.textSecondary)
                                        .padding(.horizontal, 10)
                                        .frame(minHeight: 30)
                                        .background(
                                            Capsule().fill(IronlineTheme.surfaceElevated)
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    TextField("Optional notes", text: $notes, axis: .vertical)
                        .lineLimit(2...4)
                        .foregroundStyle(IronlineTheme.textPrimary)
                } header: {
                    Text("Day Info")
                }
                .listRowBackground(IronlineTheme.surface)

                Section {
                    Toggle("Target Duration", isOn: $hasTargetDuration)
                        .tint(IronlineTheme.accent)
                    if hasTargetDuration {
                        Stepper("\(targetDurationMinutes) min", value: $targetDurationMinutes, in: 15...180, step: 5)
                            .font(IronlineTheme.tabularBody(.medium))
                    }
                } header: {
                    Text("Pacing Goal (Optional)")
                }
                .listRowBackground(IronlineTheme.surface)

                Section {
                    HStack(spacing: 6) {
                        ForEach(Weekday.mondayFirst) { weekday in
                            let isSelected = selectedWeekdays.contains(weekday)
                            Button {
                                HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                                if isSelected {
                                    selectedWeekdays.remove(weekday)
                                } else {
                                    selectedWeekdays.insert(weekday)
                                }
                            } label: {
                                Text(weekday.shortName)
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(isSelected ? IronlineTheme.accentInk : IronlineTheme.textSecondary)
                                    .frame(maxWidth: .infinity, minHeight: 38)
                                    .background(
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .fill(isSelected ? IronlineTheme.accentFill : IronlineTheme.surfaceElevated)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                } header: {
                    Text("Schedule (Optional)")
                }
                .listRowBackground(IronlineTheme.surface)
            }
            .scrollContentBackground(.hidden)
        }
        .navigationTitle("New Workout Day")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
                    .foregroundStyle(IronlineTheme.textSecondary)
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Add") {
                    let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !trimmed.isEmpty else {
                        showError = true
                        return
                    }
                    HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                    onCreate(
                        trimmed,
                        notes.trimmingCharacters(in: .whitespacesAndNewlines),
                        hasTargetDuration ? targetDurationMinutes : nil,
                        Array(selectedWeekdays).sorted()
                    )
                    dismiss()
                }
                .fontWeight(.bold)
                .tint(IronlineTheme.accent)
            }
        }
    }
}

// MARK: - Shared Helper Views for Routines

struct WeekdaySummaryRow: View {
    let activeDays: Set<Weekday>

    var body: some View {
        HStack(spacing: 6) {
            ForEach(Weekday.mondayFirst) { weekday in
                let isActive = activeDays.contains(weekday)
                Text(weekday.initial)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(isActive ? IronlineTheme.accentInk : IronlineTheme.textTertiary)
                    .frame(maxWidth: .infinity, minHeight: 26)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(isActive ? IronlineTheme.accentFill : IronlineTheme.surfaceElevated)
                    )
                    .accessibilityLabel("\(weekday.fullName): \(isActive ? "Scheduled" : "Rest")")
            }
        }
    }
}

struct SplitFormSheet: View {
    let title: String
    let hapticsEnabled: Bool
    let onSave: (String, String, Bool) -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var name: String
    @State private var splitDescription: String
    @State private var isActive: Bool
    @State private var showError = false

    private let splitPresets = ["Push / Pull / Legs", "Upper / Lower", "Full Body", "Bro Split"]

    init(
        title: String,
        initialName: String = "",
        initialDescription: String = "",
        initialIsActive: Bool = true,
        hapticsEnabled: Bool = true,
        onSave: @escaping (String, String, Bool) -> Void
    ) {
        self.title = title
        self.hapticsEnabled = hapticsEnabled
        self.onSave = onSave
        _name = State(initialValue: initialName)
        _splitDescription = State(initialValue: initialDescription)
        _isActive = State(initialValue: initialIsActive)
    }

    var body: some View {
        ZStack {
            IronlineTheme.background.ignoresSafeArea()

            Form {
                Section {
                    TextField("Split name (e.g., Push / Pull / Legs)", text: $name)
                        .foregroundStyle(IronlineTheme.textPrimary)
                        .onChange(of: name) { _, _ in
                            if showError && !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                showError = false
                            }
                        }

                    if showError {
                        Text("Please enter a split name.")
                            .font(.caption)
                            .foregroundStyle(IronlineTheme.danger)
                    }

                    if title == "New Split" {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(splitPresets, id: \.self) { preset in
                                    Button {
                                        HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                                        name = preset
                                    } label: {
                                        Text(preset)
                                            .font(IronlineTheme.captionLabel)
                                            .foregroundStyle(IronlineTheme.textSecondary)
                                            .padding(.horizontal, 10)
                                            .frame(minHeight: 30)
                                            .background(
                                                Capsule().fill(IronlineTheme.surfaceElevated)
                                            )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }

                    TextField("Description (optional)", text: $splitDescription, axis: .vertical)
                        .lineLimit(2...4)
                        .foregroundStyle(IronlineTheme.textPrimary)
                } header: {
                    Text("Split Details")
                }
                .listRowBackground(IronlineTheme.surface)

                Section {
                    Toggle(isOn: $isActive) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Active Split")
                                .foregroundStyle(IronlineTheme.textPrimary)
                            Text("Shown at the top of Routines and Today suggestions")
                                .font(.caption)
                                .foregroundStyle(IronlineTheme.textTertiary)
                        }
                    }
                    .tint(IronlineTheme.accent)
                }
                .listRowBackground(IronlineTheme.surface)
            }
            .scrollContentBackground(.hidden)
        }
        .navigationTitle(title)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
                    .foregroundStyle(IronlineTheme.textSecondary)
            }

            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !trimmed.isEmpty else {
                        showError = true
                        return
                    }
                    HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                    onSave(
                        trimmed,
                        splitDescription.trimmingCharacters(in: .whitespacesAndNewlines),
                        isActive
                    )
                    dismiss()
                }
                .fontWeight(.bold)
                .tint(IronlineTheme.accent)
            }
        }
    }
}
