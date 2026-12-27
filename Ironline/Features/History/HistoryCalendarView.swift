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

    private static let monthFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMMM yyyy"
        return formatter
    }()

    private static let selectedDayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEEE, MMM d"
        return formatter
    }()

    private static let accessibilityDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        return formatter
    }()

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
        if Self.monthFormatter.calendar != calendar {
            Self.monthFormatter.calendar = calendar
        }
        return Self.monthFormatter.string(from: displayedMonth)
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
        if Self.selectedDayFormatter.calendar != calendar {
            Self.selectedDayFormatter.calendar = calendar
        }
        return Self.selectedDayFormatter.string(from: selectedDate)
    }

    private var isDisplayingCurrentMonth: Bool {
        calendar.isDate(displayedMonth, equalTo: Date(), toGranularity: .month)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            calendarGridSection
                .padding(.horizontal, IronlineTheme.spacingL)
                .padding(.top, IronlineTheme.spacingXS)
                .padding(.bottom, IronlineTheme.spacingL)

            HairlineDivider()

            selectedDaySection
        }
    }

    private var calendarGridSection: some View {
        VStack(spacing: IronlineTheme.spacingM) {
            HStack(spacing: IronlineTheme.spacingXS) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(monthTitle)
                        .font(.title3.weight(.bold))
                        .foregroundStyle(IronlineTheme.textPrimary)
                    Text("\(workoutsThisMonthCount) \(workoutsThisMonthCount == 1 ? "workout" : "workouts") this month")
                        .font(.caption)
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
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(IronlineTheme.accent)
                            .padding(.horizontal, 8)
                            .frame(minHeight: IronlineTheme.minTouchTarget)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }

                Button {
                    shiftMonth(by: -1)
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(IronlineTheme.textSecondary)
                        .frame(width: IronlineTheme.minTouchTarget, height: IronlineTheme.minTouchTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Previous month")

                Button {
                    shiftMonth(by: 1)
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(IronlineTheme.textSecondary)
                        .frame(width: IronlineTheme.minTouchTarget, height: IronlineTheme.minTouchTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Next month")
            }

            // Weekday headers
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 7), spacing: 4) {
                ForEach(Array(weekdaySymbols.enumerated()), id: \.offset) { _, symbol in
                    Text(symbol.uppercased())
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(IronlineTheme.textTertiary)
                        .frame(maxWidth: .infinity)
                }
            }

            // Days grid — calm history markers (Burnished Copper dots on trained dates only)
            let dayKeys = workoutDayKeys
            let countsByDay = sessionCountsByDay
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 7), spacing: 6) {
                ForEach(Array(calendarCells.enumerated()), id: \.offset) { _, date in
                    if let date {
                        let key = calendar.dateComponents([.year, .month, .day], from: date)
                        dayCell(
                            for: date,
                            hasWorkout: dayKeys.contains(key),
                            count: countsByDay[key] ?? 0
                        )
                    } else {
                        Color.clear
                            .frame(height: 44)
                    }
                }
            }
        }
    }

    private func dayCell(for date: Date, hasWorkout: Bool, count: Int) -> some View {
        let isSelected = calendar.isDate(date, inSameDayAs: selectedDate)
        let isToday = calendar.isDateInToday(date)
        let dayNumber = calendar.component(.day, from: date)

        return Button {
            HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
            selectedDate = date
        } label: {
            VStack(spacing: 3) {
                Text("\(dayNumber)")
                    .font(.system(size: 15, weight: isSelected || isToday || hasWorkout ? .semibold : .regular, design: .rounded).monospacedDigit())
                    .foregroundStyle(
                        isSelected
                            ? IronlineTheme.accentInk
                            : (isToday ? IronlineTheme.accent : (hasWorkout ? IronlineTheme.textPrimary : IronlineTheme.textSecondary))
                    )
                    .frame(width: 34, height: 34)
                    .background {
                        Circle()
                            .fill(isSelected ? IronlineTheme.accentFill : Color.clear)
                            .overlay {
                                if isToday && !isSelected {
                                    Circle()
                                        .strokeBorder(IronlineTheme.accent.opacity(0.45), lineWidth: 1)
                                }
                            }
                    }

                HStack(spacing: 2.5) {
                    if hasWorkout {
                        let dotCount = min(count, 3)
                        ForEach(0..<dotCount, id: \.self) { _ in
                            Circle()
                                .fill(IronlineTheme.accentFill)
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
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel(for: date, count: count))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var selectedDaySection: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(selectedDateTitle)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(IronlineTheme.textSecondary)
                Spacer()
                Text(
                    selectedDaySessions.isEmpty
                        ? "No workouts"
                        : "\(selectedDaySessions.count) \(selectedDaySessions.count == 1 ? "workout" : "workouts")"
                )
                .font(.caption.monospacedDigit())
                .foregroundStyle(IronlineTheme.textTertiary)
            }
            .padding(.horizontal, IronlineTheme.spacingL)
            .padding(.top, IronlineTheme.spacingL)
            .padding(.bottom, IronlineTheme.spacingS)

            if selectedDaySessions.isEmpty {
                HStack(spacing: IronlineTheme.spacingM) {
                    Image(systemName: "moon.zzz")
                        .font(.body)
                        .foregroundStyle(IronlineTheme.textTertiary)
                    Text("No workouts logged on this day.")
                        .font(.subheadline)
                        .foregroundStyle(IronlineTheme.textSecondary)
                }
                .padding(.horizontal, IronlineTheme.spacingL)
                .padding(.vertical, IronlineTheme.spacingM)
            } else {
                ForEach(Array(selectedDaySessions.enumerated()), id: \.element.id) { index, session in
                    NavigationLink {
                        WorkoutDetailView(session: session)
                    } label: {
                        HistoryWorkoutRow(session: session, unit: unit)
                            .padding(.horizontal, IronlineTheme.spacingL)
                    }
                    .buttonStyle(.plain)

                    if index < selectedDaySessions.count - 1 {
                        HairlineDivider(leadingInset: IronlineTheme.spacingL)
                    }
                }
            }
        }
    }

    private func shiftMonth(by value: Int) {
        HapticsManager.shared.buttonTap(enabled: hapticsEnabled)
        guard let next = calendar.date(byAdding: .month, value: value, to: displayedMonth) else { return }
        withAnimation(.easeInOut(duration: 0.2)) {
            displayedMonth = next
        }
    }

    private func accessibilityLabel(for date: Date, count: Int) -> String {
        let dateString = Self.accessibilityDateFormatter.string(from: date)
        if count > 0 {
            return "\(dateString), \(count) completed \(count == 1 ? "workout" : "workouts")"
        }
        return dateString
    }
}
