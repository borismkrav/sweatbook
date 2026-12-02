import SwiftUI

/// A month calendar for picking one day. Past days stay pickable, so a workout that already
/// happened can be added, but read muted. The system date pickers can't do that: they either
/// grey a day out and block it, or draw it like any other day.
struct SBCalendar: View {
    let selected: Date?
    let calendar: Calendar
    let now: Date
    let onSelect: (Date) -> Void

    @State private var month: CalendarMonth

    init(selected: Date?, calendar: Calendar = .current, now: Date = .now, onSelect: @escaping (Date) -> Void) {
        self.selected = selected
        self.calendar = calendar
        self.now = now
        self.onSelect = onSelect
        _month = State(initialValue: CalendarMonth(containing: selected ?? now, calendar: calendar))
    }

    var body: some View {
        VStack(spacing: SBSpace.s8) {
            header
            weekdayRow
            grid
        }
        .sensoryFeedback(.selection, trigger: month)
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: SBSpace.s8) {
            Text(month.title(now: now))
                .sbText(.itemTitleStrong)
                .accessibilityAddTraits(.isHeader)
                .frame(maxWidth: .infinity, alignment: .leading)
            SBIconButton(.chevronLeft, label: String(localized: "Previous month")) { step(-1) }
            SBIconButton(.chevronRight, label: String(localized: "Next month")) { step(1) }
        }
    }

    private var weekdayRow: some View {
        HStack(spacing: 0) {
            ForEach(Array(month.weekdaySymbols.enumerated()), id: \.offset) { _, symbol in
                Text(symbol).sbText(.meta).frame(maxWidth: .infinity)
            }
        }
        .accessibilityHidden(true)
    }

    // MARK: Days

    private var grid: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: CalendarMonth.daysPerWeek),
                  spacing: SBSpace.s4) {
            ForEach(month.cells) { cell in
                if let day = cell.day {
                    CalendarDay(day: day,
                                isSelected: selected.map { calendar.isDate($0, inSameDayAs: day) } ?? false,
                                isToday: calendar.isDate(day, inSameDayAs: now),
                                isPast: day < calendar.startOfDay(for: now)) { onSelect(day) }
                } else {
                    Color.clear.frame(height: SBSize.touchTarget)
                }
            }
        }
        // Seven columns of numbers only fit up to the first accessibility size, as in the system calendar.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    private func step(_ months: Int) {
        withAnimation(SBMotion.standard) { month = month.adding(months: months) }
    }
}

private struct CalendarDay: View {
    let day: Date
    let isSelected: Bool
    let isToday: Bool
    let isPast: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(day.formatted(.dateTime.day()))
                .sbText(isSelected || isToday ? .itemTitleStrong : .itemTitle, color: color)
                .frame(width: SBSize.touchTarget, height: SBSize.touchTarget)
                .background { if isSelected { Circle().fill(SBColor.accent) } }
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
        }
        .buttonStyle(SBPressStyle())
        .accessibilityLabel(day.formatted(.dateTime.weekday(.wide).day().month(.wide)))
        .accessibilityValue(isToday ? String(localized: "Today") : "")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var color: Color {
        if isSelected { return SBColor.onAccent }
        if isToday { return SBColor.accent }
        return isPast ? SBColor.textMuted : SBColor.text
    }
}

// MARK: - Month

/// One month laid out as weeks, starting on the calendar's first weekday.
struct CalendarMonth: Equatable {
    struct Cell: Identifiable {
        /// Position in the grid, so cells keep their place as the month changes.
        let id: Int
        /// Nil for the blanks before the 1st and after the last day.
        let day: Date?
    }

    static let daysPerWeek = 7
    /// Six weeks, the most any month spans, so the calendar keeps one height from month to month.
    static let cellCount = 6 * daysPerWeek

    let start: Date
    let calendar: Calendar

    init(containing date: Date, calendar: Calendar) {
        self.calendar = calendar
        start = calendar.dateInterval(of: .month, for: date)?.start ?? calendar.startOfDay(for: date)
    }

    func adding(months: Int) -> CalendarMonth {
        CalendarMonth(containing: calendar.date(byAdding: .month, value: months, to: start) ?? start, calendar: calendar)
    }

    var cells: [Cell] {
        let leading = Weekdays.order(calendar.component(.weekday, from: start), calendar: calendar)
        let dayCount = calendar.range(of: .day, in: .month, for: start)?.count ?? 0
        return (0..<Self.cellCount).map { position in
            let index = position - leading
            let day = (0..<dayCount).contains(index) ? calendar.date(byAdding: .day, value: index, to: start) : nil
            return Cell(id: position, day: day)
        }
    }

    var weekdaySymbols: [String] {
        Weekdays.ordered(calendar: calendar).map { calendar.veryShortStandaloneWeekdaySymbols[$0 - 1] }
    }

    /// "November", with the year when it isn't the current one.
    func title(now: Date) -> String {
        start.formatted(calendar.isDate(start, equalTo: now, toGranularity: .year)
                        ? .dateTime.month(.wide) : .dateTime.month(.wide).year())
    }
}

#if DEBUG
#Preview("Calendar") {
    SBCalendar(selected: .now.addingTimeInterval(-3 * 86_400)) { _ in }
        .padding(SBLayout.sideMargin)
        .background(SBColor.surface)
        .preferredColorScheme(.dark)
}

#Preview("Calendar · nothing picked · largest text") {
    SBCalendar(selected: nil) { _ in }
        .padding(SBLayout.sideMargin)
        .background(SBColor.surface)
        .dynamicTypeSize(.accessibility5)
        .preferredColorScheme(.dark)
}
#endif
