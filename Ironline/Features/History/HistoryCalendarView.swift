import SwiftUI

public struct HistoryCalendarView: View {
    public let sessions: [WorkoutSession]
    public let unit: WeightUnit
    public var hapticsEnabled: Bool

    @State private var displayedMonth: Date
    @State private var selectedDate: Date

    private let calendar: Calendar

    public init(
        sessions: [WorkoutSession],
        unit: WeightUnit,
        hapticsEnabled: Bool = true,
        calendar: Calendar = .current
    ) {
        self.sessions = sessions
        self.unit = unit
        self.hapticsEnabled = hapticsEnabled
        self.calendar = calendar

        let today = calendar.startOfDay(for: Date())
        let monthStart = calendar.dateInterval(of: .month, for: today)?.start ?? today
        _displayedMonth = State(initialValue: monthStart)
        _selectedDate = State(initialValue: today)
    }

    private var workoutDayKeys: Set<DateComponents> {
        AnalyticsEngine.workoutDayKeys(from: sessions, calendar: calendar)
    }

    private var sessionCountsByDay: [DateComponents: Int] {
        var counts: [DateComponents: Int] = [:]
        for session in sessions where session.status == .completed {
            let date = session.finishedAt ?? session.startedAt
            let key = calendar.dateComponents([.year, .month, .day], from: date)
            counts[key, default: 0] += 1
        }
        return counts
    }

    private var monthTitle: String {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.dateFormat = "MMMM yyyy"
        return formatter.string(from: displayedMonth)
    }

    private var weekdaySymbols: [String] {
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        let firstWeekdayIndex = max(0, min(6, calendar.firstWeekday - 1))
        return Array(symbols[firstWeekdayIndex...]) + Array(symbols[..<firstWeekdayIndex])
    }

    private var calendarCells: [Date?] {
        guard let monthInterval = calendar.dateInterval(of: .month, for: displayedMonth),
              let daysRange = calendar.range(of: .day, in: .month, for: displayedMonth) else {
            return []
        }

        let firstWeekdayOfMonth = calendar.component(.weekday, from: monthInterval.start)
        let leadingBlanks = (firstWeekdayOfMonth - calendar.firstWeekday + 7) % 7

        var cells: [Date?] = Array(repeating: nil, count: leadingBlanks)
        for day in daysRange {
            if let date = calendar.date(byAdding: .day, value: day - 1, to: monthInterval.start) {
                cells.append(calendar.startOfDay(for: date))
            }
        }

        while cells.count % 7 != 0 {
            cells.append(nil)
        }
        return cells
    }

    private var workoutsThisMonthCount: Int {
        guard let interval = calendar.dateInterval(of: .month, for: displayedMonth) else { return 0 }
        return sessions.filter {
            guard $0.status == .completed else { return false }
            let d = $0.finishedAt ?? $0.startedAt
            return d >= interval.start && d < interval.end
        }.count
    }

    private var selectedDaySessions: [WorkoutSession] {
        sessions
            .filter {
                guard $0.status == .completed else { return false }
                let d = $0.finishedAt ?? $0.startedAt
                return calendar.isDate(d, inSameDayAs: selectedDate)
            }
            .sorted { ($0.finishedAt ?? $0.startedAt) > ($1.finishedAt ?? $1.startedAt) }
    }

    private var selectedDateTitle: String {
        if calendar.isDateInToday(selectedDate) {
            return "Today"
        } else if calendar.isDateInYesterday(selectedDate) {
            return "Yesterday"
        }
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.dateFormat = "EEEE, MMM d"
        return formatter.string(from: selectedDate)
    }

    private var isDisplayingCurrentMonth: Bool {
        calendar.isDate(displayedMonth, equalTo: Date(), toGranularity: .month)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: IronlineTheme.spacingL) {
            calendarCard

            VStack(alignment: .leading, spacing: IronlineTheme.spacingS) {
                SectionHeader(
                    selectedDateTitle,
                    subtitle: selectedDaySessions.isEmpty
                        ? "Rest day"
                        : "\(selectedDaySessions.count) \(selectedDaySessions.count == 1 ? "workout" : "workouts") logged"
                )

                if selectedDaySessions.isEmpty {
                    CardContainer(padding: IronlineTheme.spacingL) {
                        HStack(spacing: IronlineTheme.spacingM) {
                            ZStack {
                                Circle()
                                    .fill(IronlineTheme.surfaceElevated)
                                    .frame(width: 40, height: 40)
                                Image(systemName: "bed.double.fill")
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundStyle(IronlineTheme.textTertiary)
                            }
                            VStack(alignment: .leading, spacing: 2) {
                                Text("No workouts logged")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(IronlineTheme.textPrimary)
                                Text("Select a highlighted day to inspect a completed session.")
                                    .font(.system(size: 13))
                                    .foregroundStyle(IronlineTheme.textSecondary)
                            }
                        }
                    }
                } else {
                    ForEach(selectedDaySessions, id: \.id) { session in
                        NavigationLink {
                            WorkoutDetailView(session: session)
                        } label: {
                            HistoryWorkoutRowCard(session: session, unit: unit)
                        }
                        .buttonStyle(IronlinePressStyle(pressedScale: 0.985))
                    }
                }
            }
        }
    }

    private var calendarCard: some View {
        CardContainer(padding: IronlineTheme.spacingM + 2, cornerRadius: IronlineTheme.cornerRadiusLarge) {
            VStack(spacing: IronlineTheme.spacingM) {
                HStack(spacing: IronlineTheme.spacingS) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(monthTitle)
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(IronlineTheme.textPrimary)
                        Text("\(workoutsThisMonthCount) \(workoutsThisMonthCount == 1 ? "workout" : "workouts") this month")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(IronlineTheme.textSecondary)
                    }

                    Spacer()

                    if !isDisplayingCurrentMonth || !calendar.isDateInToday(selectedDate) {
                        Button {
                            HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
                            let today = calendar.startOfDay(for: Date())
                            withAnimation(.easeInOut(duration: 0.2)) {
                                displayedMonth = calendar.dateInterval(of: .month, for: today)?.start ?? today
                                selectedDate = today
                            }
                        } label: {
                            Text("Today")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(IronlineTheme.accent)
                                .padding(.horizontal, 10)
                                .frame(minHeight: 34)
                                .background(
                                    Capsule(style: .continuous)
                                        .fill(IronlineTheme.accentSoft)
                                )
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }

                    Button {
                        shiftMonth(by: -1)
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(IronlineTheme.textPrimary)
                            .frame(width: IronlineTheme.minTouchTarget, height: IronlineTheme.minTouchTarget)
                            .background(Circle().fill(IronlineTheme.surfaceElevated))
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Previous month")

                    Button {
                        shiftMonth(by: 1)
                    } label: {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(IronlineTheme.textPrimary)
                            .frame(width: IronlineTheme.minTouchTarget, height: IronlineTheme.minTouchTarget)
                            .background(Circle().fill(IronlineTheme.surfaceElevated))
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Next month")
                }

                // Weekday headers
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 6) {
                    ForEach(Array(weekdaySymbols.enumerated()), id: \.offset) { _, symbol in
                        Text(symbol.uppercased())
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(IronlineTheme.textTertiary)
                            .frame(maxWidth: .infinity)
                    }
                }

                // Days grid
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 6) {
                    ForEach(Array(calendarCells.enumerated()), id: \.offset) { _, date in
                        if let date {
                            dayCell(for: date)
                        } else {
                            Color.clear
                                .frame(height: 44)
                        }
                    }
                }
            }
        }
    }

    private func dayCell(for date: Date) -> some View {
        let key = calendar.dateComponents([.year, .month, .day], from: date)
        let hasWorkout = workoutDayKeys.contains(key)
        let count = sessionCountsByDay[key] ?? 0
        let isSelected = calendar.isDate(date, inSameDayAs: selectedDate)
        let isToday = calendar.isDateInToday(date)
        let dayNumber = calendar.component(.day, from: date)

        return Button {
            HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
            selectedDate = date
        } label: {
            VStack(spacing: 3) {
                Text("\(dayNumber)")
                    .font(.system(size: 15, weight: isSelected || isToday || hasWorkout ? .bold : .medium, design: .rounded).monospacedDigit())
                    .foregroundStyle(
                        isSelected
                            ? IronlineTheme.accentInk
                            : (isToday ? IronlineTheme.accent : (hasWorkout ? IronlineTheme.textPrimary : IronlineTheme.textSecondary))
                    )

                HStack(spacing: 2) {
                    if hasWorkout {
                        let dotCount = min(count, 3)
                        ForEach(0..<dotCount, id: \.self) { _ in
                            Circle()
                                .fill(isSelected ? IronlineTheme.accentInk : IronlineTheme.accentFill)
                                .frame(width: 4, height: 4)
                        }
                    } else {
                        Circle()
                            .fill(Color.clear)
                            .frame(width: 4, height: 4)
                    }
                }
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .background {
                Circle()
                    .fill(isSelected ? IronlineTheme.accentFill : (hasWorkout ? IronlineTheme.accentSoft : Color.clear))
                    .overlay {
                        if hasWorkout && !isSelected {
                            Circle()
                                .strokeBorder(IronlineTheme.accent.opacity(0.65), lineWidth: 1.25)
                        } else if isToday && !isSelected {
                            Circle()
                                .strokeBorder(IronlineTheme.borderStrong, lineWidth: 1.25)
                        }
                    }
                    .frame(width: 40, height: 40)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel(for: date, count: count))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func shiftMonth(by value: Int) {
        HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
        guard let next = calendar.date(byAdding: .month, value: value, to: displayedMonth) else { return }
        withAnimation(.easeInOut(duration: 0.2)) {
            displayedMonth = next
        }
    }

    private func accessibilityLabel(for date: Date, count: Int) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        let dateString = formatter.string(from: date)
        if count > 0 {
            return "\(dateString), \(count) completed \(count == 1 ? "workout" : "workouts")"
        }
        return dateString
    }
}
