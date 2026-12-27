import SwiftData
import SwiftUI

public struct RoutinesView: View {
    public var onStartWorkout: (WorkoutDay) -> Void

    @Environment(\.modelContext) private var modelContext
    @Query(sort: \WorkoutSplit.sortOrder) private var splits: [WorkoutSplit]
    @Query(filter: #Predicate<Exercise> { !$0.isArchived }) private var activeExercises: [Exercise]
    @Query(sort: \WorkoutSession.startedAt, order: .reverse) private var allSessions: [WorkoutSession]
    @Query private var preferencesList: [AppPreferences]

    @State private var showingCreateSplitSheet = false
    @State private var splitPendingDelete: WorkoutSplit?
    @State private var selectedDayForEditor: WorkoutDay?

    public init(onStartWorkout: @escaping (WorkoutDay) -> Void = { _ in }) {
        self.onStartWorkout = onStartWorkout
    }

    private var hapticsEnabled: Bool {
        preferencesList.first?.hapticsEnabled ?? true
    }

    private var completedSessions: [WorkoutSession] {
        allSessions.filter { $0.status == .completed }
    }

    private var nextUpDayID: UUID? {
        WorkoutSessionService.nextRotationWorkoutDay(
            from: splits,
            history: completedSessions
        )?.id
    }

    private var activeSplits: [WorkoutSplit] {
        let explicit = splits.filter(\.isActive)
        if !explicit.isEmpty {
            return explicit
        }
        if let fallback = splits
            .filter({ !$0.sortedDays.isEmpty })
            .sorted(by: { lhs, rhs in
                if lhs.sortOrder != rhs.sortOrder { return lhs.sortOrder < rhs.sortOrder }
                return lhs.createdAt < rhs.createdAt
            })
            .first {
            return [fallback]
        }
        return []
    }

    private var otherSplits: [WorkoutSplit] {
        let activeIDs = Set(activeSplits.map(\.id))
        return splits.filter { !activeIDs.contains($0.id) }
    }

    public var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if splits.isEmpty {
                    EmptyStateView(
                        icon: "list.bullet.rectangle.portrait",
                        title: "No splits yet",
                        message: "Create a rotation like Push / Pull / Legs or Upper / Lower to start training.",
                        actionTitle: "Create split",
                        actionIcon: "plus",
                        action: {
                            HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                            showingCreateSplitSheet = true
                        }
                    )
                    .padding(.top, 24)
                } else {
                    ForEach(Array(activeSplits.enumerated()), id: \.element.id) { index, split in
                        activeSplitSection(split)
                            .padding(.top, index == 0 ? 8 : 28)
                    }

                    if !otherSplits.isEmpty {
                        otherSplitsSection
                            .padding(.top, 28)
                    }
                }

                exerciseLibrarySection
                    .padding(.top, 28)
            }
            .padding(.bottom, 112)
        }
        .background(IronlineTheme.background.ignoresSafeArea())
        .navigationTitle("Routines")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .navigationDestination(item: $selectedDayForEditor) { day in
            RoutineDayEditorView(day: day, onStartWorkout: onStartWorkout)
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                    showingCreateSplitSheet = true
                } label: {
                    Label("New split", systemImage: "plus")
                }
                .tint(IronlineTheme.accent)
                .accessibilityLabel("Create new workout split")
                .accessibilityIdentifier("routines.createSplit")
            }
        }
        .sheet(isPresented: $showingCreateSplitSheet) {
            NavigationStack {
                SplitFormSheet(
                    title: "New split",
                    hapticsEnabled: hapticsEnabled
                ) { name, description, isActive in
                    createSplit(name: name, description: description, isActive: isActive)
                }
            }
            .presentationDetents([.medium, .large])
        }
        .confirmationDialog(
            "Delete split?",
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
            Text("Deleting this split removes its routine templates. Past completed workouts stay intact.")
        }
    }

    // MARK: - Active Split Ledger

    private func activeSplitSection(_ split: WorkoutSplit) -> some View {
        let days = split.sortedDays
        let upNextID = nextUpDayID

        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: IronlineTheme.spacingS) {
                Text(split.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(IronlineTheme.textSecondary)
                    .lineLimit(1)

                Spacer(minLength: IronlineTheme.spacingS)

                NavigationLink {
                    SplitDetailView(split: split, onStartWorkout: onStartWorkout)
                } label: {
                    Text("Edit split")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(IronlineTheme.accent)
                        .frame(minHeight: IronlineTheme.minTouchTarget)
                        .contentShape(Rectangle())
                }
            }
            .padding(.horizontal, IronlineTheme.spacingL)

            HairlineDivider(leadingInset: IronlineTheme.spacingL)

            if days.isEmpty {
                NavigationLink {
                    SplitDetailView(split: split, onStartWorkout: onStartWorkout)
                } label: {
                    HStack(spacing: IronlineTheme.spacingS) {
                        Image(systemName: "plus.circle")
                            .foregroundStyle(IronlineTheme.accent)
                        Text("Add routines")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(IronlineTheme.textSecondary)
                        Spacer()
                    }
                    .padding(.horizontal, IronlineTheme.spacingL)
                    .padding(.vertical, 14)
                    .frame(minHeight: 50)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                HairlineDivider(leadingInset: IronlineTheme.spacingL)
            } else {
                ForEach(days) { day in
                    rotationDayRow(day, isUpNext: day.id == upNextID)
                        .contextMenu {
                            Button {
                                HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                                onStartWorkout(day)
                            } label: {
                                Label("Start workout", systemImage: "play.fill")
                            }

                            Button {
                                selectedDayForEditor = day
                            } label: {
                                Label("Edit routine", systemImage: "pencil")
                            }
                        }

                    HairlineDivider(leadingInset: IronlineTheme.spacingL)
                }
            }
        }
    }

    private func rotationDayRow(_ day: WorkoutDay, isUpNext: Bool) -> some View {
        let sorted = day.sortedExercises
        let setCount = sorted.reduce(0) { $0 + $1.targetSets }
        let setLabel = setCount == 1 ? "set" : "sets"
        let exerciseLabel = sorted.count == 1 ? "1 exercise" : "\(sorted.count) exercises"
        let muscleSummary: String = {
            var seen: Set<MuscleGroup> = []
            var ordered: [String] = []
            for ex in sorted where seen.insert(ex.muscleGroup).inserted {
                ordered.append(ex.muscleGroup.rawValue)
                if ordered.count == 3 { break }
            }
            return ordered.isEmpty ? exerciseLabel : ordered.joined(separator: ", ")
        }()

        return HStack(spacing: IronlineTheme.spacingM) {
            NavigationLink {
                RoutineDayEditorView(day: day, onStartWorkout: onStartWorkout)
            } label: {
                VStack(alignment: .leading, spacing: 3) {
                    Text(day.name)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(IronlineTheme.textPrimary)
                        .lineLimit(1)

                    if sorted.isEmpty {
                        HStack(spacing: 0) {
                            if isUpNext {
                                Text("Next · ")
                                    .foregroundStyle(IronlineTheme.accent)
                                    .layoutPriority(1)
                            }
                            Text("No exercises yet")
                                .foregroundStyle(IronlineTheme.textTertiary)
                        }
                        .font(.subheadline)
                        .lineLimit(1)
                    } else {
                        HStack(spacing: 0) {
                            if isUpNext {
                                Text("Next · ")
                                    .foregroundStyle(IronlineTheme.accent)
                                    .layoutPriority(1)
                            }
                            Text(muscleSummary)
                                .foregroundStyle(IronlineTheme.textSecondary)
                                .lineLimit(1)
                                .truncationMode(.tail)
                            Text(" · \(setCount) \(setLabel)")
                                .foregroundStyle(IronlineTheme.textSecondary)
                                .monospacedDigit()
                                .layoutPriority(1)
                        }
                        .font(.subheadline)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button {
                HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                onStartWorkout(day)
            } label: {
                Text("Start")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(isUpNext ? IronlineTheme.accent : IronlineTheme.textPrimary)
                    .padding(.horizontal, 14)
                    .frame(height: 32)
                    .background(
                        Capsule(style: .continuous)
                            .fill(isUpNext ? IronlineTheme.accentSoft : IronlineTheme.surfaceElevated)
                    )
                    .frame(minHeight: IronlineTheme.minTouchTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(IronlinePressStyle(pressedScale: 0.96))
            .accessibilityLabel("Start \(day.name)")
        }
        .padding(.horizontal, IronlineTheme.spacingL)
        .padding(.vertical, 6)
    }

    // MARK: - Other Splits

    private var otherSplitsSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Other splits")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(IronlineTheme.textSecondary)
                .padding(.horizontal, IronlineTheme.spacingL)
                .padding(.bottom, IronlineTheme.spacingS)

            HairlineDivider(leadingInset: IronlineTheme.spacingL)

            ForEach(otherSplits) { split in
                otherSplitRow(split)
                    .contextMenu {
                        Button {
                            activateSplit(split)
                        } label: {
                            Label("Set as active rotation", systemImage: "checkmark.circle")
                        }

                        Button {
                            HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                            _ = WorkoutSessionService.duplicateSplit(split, context: modelContext)
                        } label: {
                            Label("Duplicate split", systemImage: "doc.on.doc")
                        }

                        Divider()

                        Button(role: .destructive) {
                            HapticsManager.shared.destructive(enabled: hapticsEnabled)
                            splitPendingDelete = split
                        } label: {
                            Label("Delete split", systemImage: "trash")
                        }
                    }

                HairlineDivider(leadingInset: IronlineTheme.spacingL)
            }
        }
    }

    private func otherSplitRow(_ split: WorkoutSplit) -> some View {
        let routineCount = split.days.count
        let exerciseCount = split.days.reduce(0) { $0 + $1.routineExercises.count }
        let routineLabel = routineCount == 1 ? "routine" : "routines"
        let exerciseLabel = exerciseCount == 1 ? "exercise" : "exercises"

        return NavigationLink {
            SplitDetailView(split: split, onStartWorkout: onStartWorkout)
        } label: {
            HStack(spacing: IronlineTheme.spacingM) {
                HStack(spacing: 5) {
                    Text(split.name)
                        .font(.body.weight(.medium))
                        .foregroundStyle(IronlineTheme.textPrimary)
                        .lineLimit(1)
                    Text("·")
                        .foregroundStyle(IronlineTheme.textTertiary)
                        .layoutPriority(1)
                    Text("\(routineCount) \(routineLabel) · \(exerciseCount) \(exerciseLabel)")
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(IronlineTheme.textSecondary)
                        .lineLimit(1)
                }

                Spacer(minLength: IronlineTheme.spacingS)

                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(IronlineTheme.textTertiary)
            }
            .padding(.horizontal, IronlineTheme.spacingL)
            .padding(.vertical, 14)
            .frame(minHeight: 50)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Exercise Library Link

    private var exerciseLibrarySection: some View {
        VStack(alignment: .leading, spacing: 0) {
            HairlineDivider(leadingInset: IronlineTheme.spacingL)

            NavigationLink {
                ExerciseLibraryView(mode: .browse, hapticsEnabled: hapticsEnabled)
            } label: {
                HStack(spacing: IronlineTheme.spacingM) {
                    Image(systemName: "books.vertical")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(IronlineTheme.textSecondary)
                        .frame(width: 24)

                    Text("Exercise Library")
                        .font(.body.weight(.medium))
                        .foregroundStyle(IronlineTheme.textPrimary)

                    Spacer()

                    Text("\(activeExercises.count)")
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(IronlineTheme.textTertiary)

                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(IronlineTheme.textTertiary)
                }
                .padding(.horizontal, IronlineTheme.spacingL)
                .padding(.vertical, 14)
                .frame(minHeight: 50)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            HairlineDivider(leadingInset: IronlineTheme.spacingL)
        }
    }

    // MARK: - Actions

    private func createSplit(name: String, description: String, isActive: Bool) {
        if isActive {
            for existing in splits where existing.isActive {
                existing.isActive = false
                existing.updatedAt = Date()
            }
        }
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

    private func activateSplit(_ split: WorkoutSplit) {
        HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
        for existing in splits {
            let shouldBeActive = existing.id == split.id
            if existing.isActive != shouldBeActive {
                existing.isActive = shouldBeActive
                existing.updatedAt = Date()
            }
        }
        WorkoutSessionService.saveContext(modelContext)
    }

    private func deleteSplit(_ split: WorkoutSplit) {
        HapticsManager.shared.destructive(enabled: hapticsEnabled)
        modelContext.delete(split)
        WorkoutSessionService.saveContext(modelContext)
        splitPendingDelete = nil
    }
}
