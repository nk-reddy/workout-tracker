import SwiftData
import SwiftUI

public struct SplitDetailView: View {
    @Bindable public var split: WorkoutSplit
    public var onStartWorkout: (WorkoutDay) -> Void

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \WorkoutSplit.sortOrder) private var allSplits: [WorkoutSplit]
    @Query private var preferencesList: [AppPreferences]

    @State private var isReordering = false
    @State private var showingAddDaySheet = false
    @State private var selectedDayForEditor: WorkoutDay?
    @State private var dayPendingRename: WorkoutDay?
    @State private var renameText = ""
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

    private var activeRotationBinding: Binding<Bool> {
        Binding(
            get: { split.isActive },
            set: { shouldBeActive in
                HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                if shouldBeActive {
                    for existing in allSplits {
                        let active = existing.id == split.id
                        if existing.isActive != active {
                            existing.isActive = active
                            existing.updatedAt = Date()
                        }
                    }
                } else {
                    split.isActive = false
                    split.updatedAt = Date()
                }
                WorkoutSessionService.saveContext(modelContext)
            }
        )
    }

    public var body: some View {
        List {
            // MARK: Split Info & Active Rotation
            Section {
                TextField("Split name", text: $split.name)
                    .font(.title3.weight(.bold))
                    .foregroundStyle(IronlineTheme.textPrimary)
                    .onChange(of: split.name) { _, _ in
                        touchAndSave()
                    }
                    .listRowInsets(EdgeInsets(top: 12, leading: IronlineTheme.spacingL, bottom: 10, trailing: IronlineTheme.spacingL))

                TextField("Description (optional)", text: $split.splitDescription, axis: .vertical)
                    .font(.subheadline)
                    .lineLimit(1...3)
                    .foregroundStyle(IronlineTheme.textSecondary)
                    .onChange(of: split.splitDescription) { _, _ in
                        touchAndSave()
                    }
                    .listRowInsets(EdgeInsets(top: 10, leading: IronlineTheme.spacingL, bottom: 10, trailing: IronlineTheme.spacingL))

                Toggle("Active rotation", isOn: activeRotationBinding)
                    .font(.body)
                    .foregroundStyle(IronlineTheme.textPrimary)
                    .tint(IronlineTheme.accent)
                    .listRowInsets(EdgeInsets(top: 10, leading: IronlineTheme.spacingL, bottom: 10, trailing: IronlineTheme.spacingL))
            }
            .listRowBackground(IronlineTheme.background)
            .listRowSeparatorTint(IronlineTheme.hairline)

            // MARK: Ordered Routines
            Section {
                if sortedDays.isEmpty {
                    EmptyStateView(
                        icon: "list.bullet",
                        title: "No routines yet",
                        message: "Add routines like Push, Pull, and Legs to define your training rotation.",
                        actionTitle: "Add routine",
                        actionIcon: "plus",
                        action: {
                            HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                            showingAddDaySheet = true
                        }
                    )
                    .listRowBackground(IronlineTheme.background)
                    .listRowSeparator(.hidden)
                } else {
                    ForEach(sortedDays) { day in
                        dayRow(day)
                            .listRowInsets(EdgeInsets(top: 6, leading: IronlineTheme.spacingL, bottom: 6, trailing: IronlineTheme.spacingL))
                            .swipeActions(edge: .leading, allowsFullSwipe: false) {
                                Button {
                                    beginRename(day)
                                } label: {
                                    Label("Rename", systemImage: "pencil")
                                }
                                .tint(IronlineTheme.accent)
                            }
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
                            .contextMenu {
                                Button {
                                    HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                                    onStartWorkout(day)
                                } label: {
                                    Label("Start workout", systemImage: "play.fill")
                                }

                                Button {
                                    beginRename(day)
                                } label: {
                                    Label("Rename routine", systemImage: "pencil")
                                }

                                Button {
                                    duplicateDay(day)
                                } label: {
                                    Label("Duplicate routine", systemImage: "doc.on.doc")
                                }

                                Divider()

                                Button(role: .destructive) {
                                    HapticsManager.shared.destructive(enabled: hapticsEnabled)
                                    dayPendingDelete = day
                                } label: {
                                    Label("Delete routine", systemImage: "trash")
                                }
                            }
                            .listRowBackground(IronlineTheme.background)
                            .listRowSeparatorTint(IronlineTheme.hairline)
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
                        HStack(spacing: IronlineTheme.spacingS) {
                            Image(systemName: "plus.circle")
                                .font(.system(size: 16, weight: .medium))
                            Text("Add routine")
                                .font(.subheadline.weight(.medium))
                            Spacer()
                        }
                        .foregroundStyle(IronlineTheme.accent)
                        .frame(minHeight: 36)
                    }
                    .buttonStyle(.plain)
                    .listRowInsets(EdgeInsets(top: 10, leading: IronlineTheme.spacingL, bottom: 10, trailing: IronlineTheme.spacingL))
                    .listRowBackground(IronlineTheme.background)
                    .listRowSeparatorTint(IronlineTheme.hairline)
                }
            } header: {
                HStack {
                    Text("Routines (\(sortedDays.count))")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(IronlineTheme.textSecondary)
                        .textCase(nil)
                    Spacer()
                    if isReordering {
                        Text("Drag to reorder")
                            .font(.caption)
                            .foregroundStyle(IronlineTheme.textTertiary)
                            .textCase(nil)
                    }
                }
                .padding(.top, 12)
            }
            .listSectionSeparator(.hidden)

            // MARK: Manage Split
            Section {
                Button {
                    HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                    _ = WorkoutSessionService.duplicateSplit(split, context: modelContext)
                } label: {
                    Label("Duplicate split", systemImage: "doc.on.doc")
                        .foregroundStyle(IronlineTheme.textPrimary)
                }
                .listRowInsets(EdgeInsets(top: 12, leading: IronlineTheme.spacingL, bottom: 12, trailing: IronlineTheme.spacingL))

                Button(role: .destructive) {
                    HapticsManager.shared.destructive(enabled: hapticsEnabled)
                    showingDeleteSplitConfirm = true
                } label: {
                    Label("Delete split", systemImage: "trash")
                        .foregroundStyle(IronlineTheme.danger)
                }
                .listRowInsets(EdgeInsets(top: 12, leading: IronlineTheme.spacingL, bottom: 12, trailing: IronlineTheme.spacingL))
            } header: {
                Text("Manage")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(IronlineTheme.textSecondary)
                    .textCase(nil)
                    .padding(.top, 12)
            }
            .listRowBackground(IronlineTheme.background)
            .listRowSeparatorTint(IronlineTheme.hairline)
            .listSectionSeparator(.hidden)
        }
        #if os(iOS)
        .listStyle(.plain)
        .environment(\.editMode, .constant(isReordering ? .active : .inactive))
        #endif
        .scrollContentBackground(.hidden)
        .background(IronlineTheme.background.ignoresSafeArea())
        .contentMargins(.bottom, 48, for: .scrollContent)
        .navigationTitle(split.name.isEmpty ? "Split" : split.name)
        .navigationDestination(item: $selectedDayForEditor) { day in
            RoutineDayEditorView(day: day, onStartWorkout: onStartWorkout)
        }
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        #endif
        .hidesActiveMiniBar(true)
        .toolbar {
            if !sortedDays.isEmpty {
                ToolbarItem(placement: .primaryAction) {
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
        .onDisappear {
            let trimmed = split.name.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                split.name = "Workout Split"
            } else if trimmed != split.name {
                split.name = trimmed
            }
            let trimmedDescription = split.splitDescription.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmedDescription != split.splitDescription {
                split.splitDescription = trimmedDescription
            }
            touchAndSave()
        }
        .sheet(isPresented: $showingAddDaySheet) {
            NavigationStack {
                CreateWorkoutDaySheet(hapticsEnabled: hapticsEnabled) { name, notes in
                    addDay(name: name, notes: notes)
                }
            }
            .presentationDetents([.medium])
        }
        .alert(
            "Rename routine",
            isPresented: Binding(
                get: { dayPendingRename != nil },
                set: { if !$0 { dayPendingRename = nil } }
            )
        ) {
            TextField("Routine name", text: $renameText)
            Button("Save") {
                if let day = dayPendingRename {
                    let trimmed = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty {
                        day.name = trimmed
                        day.updatedAt = Date()
                        touchAndSave()
                    }
                }
                dayPendingRename = nil
            }
            Button("Cancel", role: .cancel) {
                dayPendingRename = nil
            }
        }
        .confirmationDialog(
            "Delete routine?",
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
            Text("Past completed workouts logged from this routine stay intact.")
        }
        .confirmationDialog(
            "Delete split?",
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
            Text("Deleting this split removes its routine templates. Past completed workouts will not be affected.")
        }
    }

    // MARK: - Row

    private func dayRow(_ day: WorkoutDay) -> some View {
        let exerciseCount = day.routineExercises.count

        return HStack(spacing: IronlineTheme.spacingM) {
            VStack(alignment: .leading, spacing: 3) {
                Text(day.name)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(IronlineTheme.textPrimary)
                    .lineLimit(1)

                Text("\(exerciseCount) \(exerciseCount == 1 ? "exercise" : "exercises")")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(IronlineTheme.textSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if !isReordering {
                Button {
                    HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                    onStartWorkout(day)
                } label: {
                    Text("Start")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(IronlineTheme.textPrimary)
                        .padding(.horizontal, 14)
                        .frame(height: 32)
                        .background(
                            Capsule(style: .continuous)
                                .fill(IronlineTheme.surfaceElevated)
                        )
                        .frame(minHeight: IronlineTheme.minTouchTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Start \(day.name)")
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            guard !isReordering else { return }
            HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
            selectedDayForEditor = day
        }
    }

    // MARK: - Actions

    private func beginRename(_ day: WorkoutDay) {
        HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
        renameText = day.name
        dayPendingRename = day
    }

    private func addDay(name: String, notes: String) {
        let nextOrder = (split.days.map(\.sortOrder).max() ?? -1) + 1
        let day = WorkoutDay(
            name: name,
            notes: notes,
            sortOrder: nextOrder,
            split: split
        )
        modelContext.insert(day)
        split.days.append(day)
        touchAndSave()
    }

    private func duplicateDay(_ source: WorkoutDay) {
        HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
        let nextOrder = (split.days.map(\.sortOrder).max() ?? -1) + 1
        let copy = WorkoutDay(
            name: "\(source.name) Copy",
            notes: source.notes,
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
        touchAndSave()
    }

    private func moveDays(from source: IndexSet, to destination: Int) {
        var updated = sortedDays
        updated.move(fromOffsets: source, toOffset: destination)
        for (index, day) in updated.enumerated() {
            day.sortOrder = index
        }
        touchAndSave()
    }

    private func deleteDay(_ day: WorkoutDay) {
        HapticsManager.shared.destructive(enabled: hapticsEnabled)
        split.days.removeAll { $0.id == day.id }
        modelContext.delete(day)
        for (index, item) in split.sortedDays.enumerated() {
            item.sortOrder = index
        }
        touchAndSave()
        dayPendingDelete = nil
    }

    private func touchAndSave() {
        split.updatedAt = Date()
        WorkoutSessionService.saveContext(modelContext)
    }
}

// MARK: - Create Workout Day Sheet (Rotation-Only)

private struct CreateWorkoutDaySheet: View {
    let hapticsEnabled: Bool
    let onCreate: (String, String) -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var notes = ""
    @State private var showError = false

    private let dayPresets = ["Push", "Pull", "Legs", "Upper", "Lower", "Full Body"]

    var body: some View {
        ZStack {
            IronlineTheme.background.ignoresSafeArea()

            Form {
                Section {
                    TextField("Routine name (e.g., Push)", text: $name)
                        .foregroundStyle(IronlineTheme.textPrimary)
                        .onChange(of: name) { _, _ in
                            if showError && !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                showError = false
                            }
                        }

                    if showError {
                        Text("Please enter a name for this routine.")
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

                    TextField("Optional note", text: $notes, axis: .vertical)
                        .lineLimit(1...3)
                        .foregroundStyle(IronlineTheme.textPrimary)
                } header: {
                    Text("Routine")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(IronlineTheme.textSecondary)
                        .textCase(nil)
                }
                .listRowBackground(IronlineTheme.surface)
                .listRowSeparatorTint(IronlineTheme.hairline)
            }
            .scrollContentBackground(.hidden)
        }
        .navigationTitle("New routine")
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
                    onCreate(trimmed, notes.trimmingCharacters(in: .whitespacesAndNewlines))
                    dismiss()
                }
                .fontWeight(.bold)
                .tint(IronlineTheme.accent)
            }
        }
    }
}

// MARK: - Split Form Sheet (Shared with RoutinesView)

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

                    if title.lowercased() == "new split" {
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
                        .lineLimit(1...3)
                        .foregroundStyle(IronlineTheme.textPrimary)
                } header: {
                    Text("Split details")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(IronlineTheme.textSecondary)
                        .textCase(nil)
                }
                .listRowBackground(IronlineTheme.surface)
                .listRowSeparatorTint(IronlineTheme.hairline)

                Section {
                    Toggle(isOn: $isActive) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Active rotation")
                                .foregroundStyle(IronlineTheme.textPrimary)
                            Text("Used for your up next workout queue")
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
