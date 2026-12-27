import SwiftData
import SwiftUI

public struct RoutinesView: View {
    public var onStartWorkout: (WorkoutDay) -> Void

    @Environment(\.modelContext) private var modelContext
    @Query(sort: \WorkoutSplit.sortOrder) private var splits: [WorkoutSplit]
    @Query(filter: #Predicate<Exercise> { !$0.isArchived }) private var activeExercises: [Exercise]
    @Query private var preferencesList: [AppPreferences]

    @State private var showingCreateSplitSheet = false
    @State private var editingSplit: WorkoutSplit?
    @State private var splitPendingDelete: WorkoutSplit?

    public init(onStartWorkout: @escaping (WorkoutDay) -> Void = { _ in }) {
        self.onStartWorkout = onStartWorkout
    }

    private var hapticsEnabled: Bool {
        preferencesList.first?.hapticsEnabled ?? true
    }

    private var activeSplits: [WorkoutSplit] {
        splits.filter(\.isActive)
    }

    private var inactiveSplits: [WorkoutSplit] {
        splits.filter { !$0.isActive }
    }

    private var customExerciseCount: Int {
        activeExercises.filter(\.isCustom).count
    }

    public var body: some View {
        NavigationStack {
            ZStack {
                IronlineTheme.background.ignoresSafeArea()

                ScrollView {
                    VStack(alignment: .leading, spacing: IronlineTheme.spacingXL) {
                        exerciseLibraryEntry

                        if splits.isEmpty {
                            EmptyStateView(
                                icon: "list.bullet.rectangle.portrait",
                                title: "No workout splits yet",
                                message: "Create a split like Push / Pull / Legs or Upper / Lower to organize your weekly training.",
                                actionTitle: "Create Split",
                                action: {
                                    HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                                    showingCreateSplitSheet = true
                                }
                            )
                            .padding(.top, IronlineTheme.spacingL)
                        } else {
                            if !activeSplits.isEmpty {
                                VStack(alignment: .leading, spacing: IronlineTheme.spacingM) {
                                    SectionHeader(
                                        title: "Active Splits",
                                        subtitle: "\(activeSplits.count) active"
                                    )

                                    ForEach(activeSplits) { split in
                                        splitCard(split)
                                    }
                                }
                            }

                            if !inactiveSplits.isEmpty {
                                VStack(alignment: .leading, spacing: IronlineTheme.spacingM) {
                                    SectionHeader(
                                        title: "Saved Splits",
                                        subtitle: "\(inactiveSplits.count) inactive"
                                    )

                                    ForEach(inactiveSplits) { split in
                                        splitCard(split)
                                    }
                                }
                            }

                            SecondaryActionButton(title: "Create New Split", icon: "plus") {
                                HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                                showingCreateSplitSheet = true
                            }
                        }
                    }
                    .padding(.horizontal, IronlineTheme.spacingL)
                    .padding(.vertical, IronlineTheme.spacingM)
                    .padding(.bottom, 88)
                }
            }
            .navigationTitle("Routines")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                        showingCreateSplitSheet = true
                    } label: {
                        Label("New Split", systemImage: "plus")
                    }
                    .tint(IronlineTheme.accent)
                    .accessibilityLabel("Create new workout split")
                }
            }
            .sheet(isPresented: $showingCreateSplitSheet) {
                NavigationStack {
                    SplitFormSheet(
                        title: "New Split",
                        hapticsEnabled: hapticsEnabled
                    ) { name, description, isActive in
                        createSplit(name: name, description: description, isActive: isActive)
                    }
                }
                .presentationDetents([.medium, .large])
            }
            .sheet(item: $editingSplit) { split in
                NavigationStack {
                    SplitFormSheet(
                        title: "Rename Split",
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
            .confirmationDialog(
                "Delete Split?",
                isPresented: Binding(
                    get: { splitPendingDelete != nil },
                    set: { if !$0 { splitPendingDelete = nil } }
                ),
                titleVisibility: .visible,
                presenting: splitPendingDelete
            ) { split in
                Button("Delete \"\(split.name)\"", role: .destructive) {
                    deleteSplit(split)
                }
                Button("Cancel", role: .cancel) {
                    splitPendingDelete = nil
                }
            } message: { _ in
                Text("Deleting this split removes its day templates. Past completed workouts stay intact.")
            }
        }
    }

    private var exerciseLibraryEntry: some View {
        NavigationLink {
            ExerciseLibraryView(mode: .browse, hapticsEnabled: hapticsEnabled)
        } label: {
            CardContainer {
                HStack(spacing: IronlineTheme.spacingM) {
                    ZStack {
                        RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusSmall, style: .continuous)
                            .fill(IronlineTheme.accentSoft)
                            .frame(width: 48, height: 48)
                        Image(systemName: "books.vertical.fill")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(IronlineTheme.accent)
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        Text("Exercise Library")
                            .font(IronlineTheme.cardTitle)
                            .foregroundStyle(IronlineTheme.textPrimary)
                        Text("\(activeExercises.count) exercises • \(customExerciseCount) custom")
                            .font(.subheadline)
                            .foregroundStyle(IronlineTheme.textSecondary)
                    }

                    Spacer()

                    Image(systemName: "chevron.right")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(IronlineTheme.textTertiary)
                }
            }
        }
        .buttonStyle(.plain)
    }

    private func splitCard(_ split: WorkoutSplit) -> some View {
        let days = split.sortedDays
        let scheduledSet = Set(days.flatMap(\.scheduledWeekdays))

        return CardContainer {
            VStack(alignment: .leading, spacing: IronlineTheme.spacingM) {
                HStack(alignment: .top, spacing: 10) {
                    NavigationLink {
                        SplitDetailView(split: split, onStartWorkout: onStartWorkout)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 8) {
                                Text(split.name)
                                    .font(IronlineTheme.sectionTitle)
                                    .foregroundStyle(IronlineTheme.textPrimary)
                                    .lineLimit(1)

                                InlineBadge(
                                    text: split.isActive ? "Active" : "Inactive",
                                    color: split.isActive ? IronlineTheme.accent : IronlineTheme.textTertiary
                                )
                            }

                            if !split.splitDescription.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                Text(split.splitDescription)
                                    .font(.caption)
                                    .foregroundStyle(IronlineTheme.textSecondary)
                                    .lineLimit(2)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(.plain)

                    Menu {
                        Button {
                            HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                            editingSplit = split
                        } label: {
                            Label("Rename / Edit Info", systemImage: "pencil")
                        }

                        Button {
                            HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                            split.isActive.toggle()
                            split.updatedAt = Date()
                            WorkoutSessionService.saveContext(modelContext)
                        } label: {
                            Label(
                                split.isActive ? "Mark Inactive" : "Set Active",
                                systemImage: split.isActive ? "pause.circle" : "checkmark.circle"
                            )
                        }

                        Button {
                            HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                            _ = WorkoutSessionService.duplicateSplit(split, context: modelContext)
                        } label: {
                            Label("Duplicate Split", systemImage: "doc.on.doc")
                        }

                        Divider()

                        Button(role: .destructive) {
                            HapticsManager.shared.destructive(enabled: hapticsEnabled)
                            splitPendingDelete = split
                        } label: {
                            Label("Delete Split", systemImage: "trash")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(IronlineTheme.textSecondary)
                            .frame(width: 36, height: 36)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel("Options for \(split.name)")
                }

                WeekdaySummaryRow(activeDays: scheduledSet)

                if days.isEmpty {
                    NavigationLink {
                        SplitDetailView(split: split, onStartWorkout: onStartWorkout)
                    } label: {
                        HStack {
                            Image(systemName: "plus.circle.fill")
                                .foregroundStyle(IronlineTheme.accent)
                            Text("Add workout days to this split")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(IronlineTheme.textSecondary)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(IronlineTheme.textTertiary)
                        }
                        .padding(12)
                        .background(
                            RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusSmall, style: .continuous)
                                .fill(IronlineTheme.surfaceElevated)
                        )
                    }
                    .buttonStyle(.plain)
                } else {
                    VStack(spacing: IronlineTheme.spacingS) {
                        ForEach(days) { day in
                            dayQuickCard(day)
                        }
                    }
                }

                Divider().overlay(IronlineTheme.border.opacity(0.6))

                HStack {
                    Toggle(isOn: Binding(
                        get: { split.isActive },
                        set: { newValue in
                            HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                            split.isActive = newValue
                            split.updatedAt = Date()
                            WorkoutSessionService.saveContext(modelContext)
                        }
                    )) {
                        Text(split.isActive ? "Active" : "Inactive")
                            .font(IronlineTheme.captionLabel)
                            .foregroundStyle(IronlineTheme.textSecondary)
                    }
                    .toggleStyle(.switch)
                    .tint(IronlineTheme.accent)
                    .labelsHidden()

                    Text(split.isActive ? "Active" : "Inactive")
                        .font(IronlineTheme.captionLabel)
                        .foregroundStyle(split.isActive ? IronlineTheme.accent : IronlineTheme.textTertiary)

                    Spacer()

                    NavigationLink {
                        SplitDetailView(split: split, onStartWorkout: onStartWorkout)
                    } label: {
                        HStack(spacing: 4) {
                            Text("Manage Split")
                                .font(.subheadline.weight(.semibold))
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.bold))
                        }
                        .foregroundStyle(IronlineTheme.accent)
                        .frame(minHeight: 36)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func dayQuickCard(_ day: WorkoutDay) -> some View {
        let exerciseCount = day.routineExercises.count
        let setCount = day.routineExercises.reduce(0) { $0 + $1.targetSets }
        let weekdays = day.scheduledWeekdays

        return HStack(spacing: IronlineTheme.spacingM) {
            NavigationLink {
                RoutineDayEditorView(day: day, onStartWorkout: onStartWorkout)
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(day.name)
                        .font(IronlineTheme.cardTitle)
                        .foregroundStyle(IronlineTheme.textPrimary)
                        .lineLimit(1)

                    HStack(spacing: 6) {
                        Text("\(exerciseCount) ex • \(setCount) sets")
                            .font(.caption)
                            .foregroundStyle(IronlineTheme.textSecondary)

                        if let duration = day.targetDurationMinutes {
                            Text("•")
                                .foregroundStyle(IronlineTheme.textTertiary)
                            Text("\(duration)m")
                                .font(.caption)
                                .foregroundStyle(IronlineTheme.info)
                        }

                        if !weekdays.isEmpty {
                            Text("•")
                                .foregroundStyle(IronlineTheme.textTertiary)
                            Text(weekdays.map(\.shortName).joined(separator: "/"))
                                .font(.caption)
                                .foregroundStyle(IronlineTheme.accent)
                                .lineLimit(1)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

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
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusSmall, style: .continuous)
                .fill(IronlineTheme.surfaceElevated)
        )
        .overlay(
            RoundedRectangle(cornerRadius: IronlineTheme.cornerRadiusSmall, style: .continuous)
                .stroke(IronlineTheme.border.opacity(0.8), lineWidth: 1)
        )
    }

    private func createSplit(name: String, description: String, isActive: Bool) {
        let nextOrder = (splits.map(\.sortOrder).max() ?? -1) + 1
        let split = WorkoutSplit(
            name: name,
            splitDescription: description,
            isActive: isActive,
            sortOrder: nextOrder
        )
        modelContext.insert(split)
        WorkoutSessionService.saveContext(modelContext)
    }

    private func deleteSplit(_ split: WorkoutSplit) {
        HapticsManager.shared.destructive(enabled: hapticsEnabled)
        modelContext.delete(split)
        WorkoutSessionService.saveContext(modelContext)
        splitPendingDelete = nil
    }
}
