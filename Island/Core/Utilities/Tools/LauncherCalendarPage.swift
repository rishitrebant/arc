import SwiftUI
import EventKit

/// What's planned, from your Calendar: today, this week, or a month with
/// the selected day's events beside it. Uses the same Calendar access ARC
/// already asks for to warn you about meetings.
@MainActor
final class CalendarAgenda: ObservableObject {

    struct Item: Identifiable {
        let id: String
        let title: String
        let start: Date
        let end: Date
        let isAllDay: Bool
        let color: Color
        let location: String?
    }

    enum Access {
        case granted
        case denied
        case undetermined
    }

    @Published private(set) var access: Access
    @Published private(set) var items: [Item] = []

    private let store = EKEventStore()
    private var range: DateInterval?
    private var observer: NSObjectProtocol?

    init() {

        access = Self.currentAccess()

        observer = NotificationCenter.default.addObserver(
            forName: .EKEventStoreChanged, object: store, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self, let range = self.range else { return }
                self.load(range)
            }
        }
    }

    deinit {
        if let observer { NotificationCenter.default.removeObserver(observer) }
    }

    private static func currentAccess() -> Access {

        switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess, .authorized: return .granted
        case .notDetermined: return .undetermined
        default: return .denied
        }
    }

    func requestAccess() {

        Task {
            _ = try? await store.requestFullAccessToEvents()
            access = Self.currentAccess()
            if let range { load(range) }
        }
    }

    func load(_ interval: DateInterval) {

        range = interval

        guard access == .granted else {
            items = []
            return
        }

        let predicate = store.predicateForEvents(
            withStart: interval.start,
            end: interval.end,
            calendars: nil
        )

        items = store.events(matching: predicate)
            .sorted { $0.startDate < $1.startDate }
            .map { event in
                Item(
                    id: event.eventIdentifier ?? UUID().uuidString + "\(event.startDate.timeIntervalSince1970)",
                    title: event.title ?? "Event",
                    start: event.startDate,
                    end: event.endDate,
                    isAllDay: event.isAllDay,
                    color: Color(nsColor: NSColor(cgColor: event.calendar.cgColor) ?? .systemRed),
                    location: event.location
                )
            }
    }

    func items(on day: Date, calendar: Calendar) -> [Item] {
        items.filter { item in
            let dayStart = calendar.startOfDay(for: day)
            let dayEnd = calendar.date(byAdding: .day, value: 1, to: dayStart) ?? dayStart
            // Overlaps the day (multi-day and all-day events included).
            return item.start < dayEnd && item.end > dayStart
        }
    }
}

struct LauncherCalendarPage: View {

    let onBack: () -> Void

    init(onBack: @escaping () -> Void) {

        self.onBack = onBack

        // Opens on the view chosen in Settings (month unless changed).
        switch AppSettings.calendarDefaultView {
        case "day": _mode = State(initialValue: .day)
        case "week": _mode = State(initialValue: .week)
        default: _mode = State(initialValue: .month)
        }
    }

    private enum Mode: String, CaseIterable, Identifiable {
        case day = "Day"
        case week = "Week"
        case month = "Month"
        var id: String { rawValue }
    }

    @StateObject private var agenda = CalendarAgenda()

    @State private var mode: Mode
    @State private var offset = 0
    @State private var selected = Date()

    private let calendar = Calendar.current
    private let accent = DesignTokens.Color.calendarAccent

    var body: some View {

        VStack(spacing: 8) {

            header

            Group {
                switch agenda.access {
                case .granted:
                    content
                case .undetermined:
                    permission(
                        "ARC can show your plans here.",
                        button: "Allow Calendar Access"
                    ) { agenda.requestAccess() }
                case .denied:
                    permission(
                        "Calendar access is off for ARC.",
                        button: "Open Settings"
                    ) {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                }
            }
            .frame(maxHeight: .infinity, alignment: .top)
        }
        .animation(.smooth(duration: 0.25), value: mode)
        .onAppear(perform: reload)
        .onChange(of: mode) { offset = 0; selected = Date(); reload() }
        .onChange(of: offset) { reload() }
        .onChange(of: agenda.access) { reload() }
    }

    // MARK: - Header

    private var header: some View {

        HStack(spacing: 6) {

            Button(action: onBack) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(DesignTokens.Color.primaryText)
                    .frame(width: 28, height: 28)
                    .background(Circle().fill(DesignTokens.Color.deviceIconBackground))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Back")

            Text(title)
                .font(.system(size: 14.5, weight: .semibold))
                .foregroundStyle(DesignTokens.Color.primaryText)
                .lineLimit(1)
                .fixedSize()
                .padding(.leading, 2)

            HStack(spacing: 0) {
                step("chevron.left", by: -1)
                step("chevron.right", by: 1)
            }

            Spacer(minLength: 4)

            modeSwitch
        }
    }

    /// Day | Week | Month: three fixed-width segments, so nothing around
    /// it has to guess its size.
    private var modeSwitch: some View {

        HStack(spacing: 0) {

            ForEach(Mode.allCases) { option in

                Button {
                    withAnimation(.smooth(duration: 0.2)) { mode = option }
                } label: {
                    Text(option.rawValue)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(mode == option ? DesignTokens.Color.primaryText : DesignTokens.Color.secondaryText)
                        .frame(width: 46, height: 24)
                        .background {
                            if mode == option {
                                Capsule().fill(DesignTokens.Color.deviceIconBackground)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(2)
        .background(Capsule().fill(Color.white.opacity(0.07)))
    }

    private func step(_ symbol: String, by amount: Int) -> some View {

        Button {
            offset += amount
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(DesignTokens.Color.secondaryText)
                .frame(width: 22, height: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var component: Calendar.Component {
        switch mode {
        case .day: return .day
        case .week: return .weekOfYear
        case .month: return .month
        }
    }

    private var anchorDate: Date {
        calendar.date(byAdding: component, value: offset, to: Date()) ?? Date()
    }

    private var title: String {

        switch mode {

        case .day:
            if calendar.isDateInToday(anchorDate) { return "Today" }
            return anchorDate.formatted(.dateTime.weekday(.wide).month(.abbreviated).day())

        case .week:
            guard let week = calendar.dateInterval(of: .weekOfYear, for: anchorDate) else { return "" }
            let last = calendar.date(byAdding: .day, value: 6, to: week.start) ?? week.end
            return "\(week.start.formatted(.dateTime.month(.abbreviated).day())) – \(last.formatted(.dateTime.month(.abbreviated).day()))"

        case .month:
            return anchorDate.formatted(.dateTime.month(.wide).year())
        }
    }

    // MARK: - Loading

    private func reload() {

        guard agenda.access == .granted else { return }

        switch mode {

        case .day:
            let start = calendar.startOfDay(for: anchorDate)
            agenda.load(DateInterval(start: start, end: calendar.date(byAdding: .day, value: 1, to: start) ?? start))

        case .week:
            if let week = calendar.dateInterval(of: .weekOfYear, for: anchorDate) { agenda.load(week) }

        case .month:
            if let grid = monthGridInterval() { agenda.load(grid) }
        }
    }

    // MARK: - Content

    @ViewBuilder
    private var content: some View {

        switch mode {
        case .day: dayList
        case .week: weekAgenda
        case .month: monthView
        }
    }

    private func permission(_ message: String, button: String, action: @escaping () -> Void) -> some View {

        VStack(spacing: 10) {

            Spacer(minLength: 0)

            Text(message)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(DesignTokens.Color.secondaryText)

            Button(action: action) {
                Text(button)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.black)
                    .padding(.horizontal, 14)
                    .frame(height: 30)
                    .background(Capsule().fill(accent))
            }
            .buttonStyle(.plain)

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Day

    private var dayList: some View {
        eventList(agenda.items(on: anchorDate, calendar: calendar), empty: "Nothing planned")
    }

    private func eventList(_ items: [CalendarAgenda.Item], empty: String) -> some View {

        Group {
            if items.isEmpty {
                Text(empty)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(DesignTokens.Color.secondaryText)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(spacing: 6) {
                        ForEach(items) { row($0) }
                    }
                }
                .scrollIndicators(.hidden)
            }
        }
    }

    private func row(_ item: CalendarAgenda.Item) -> some View {

        let isPast = item.end < Date()

        return HStack(spacing: 10) {

            Capsule()
                .fill(item.color)
                .frame(width: 4)

            VStack(alignment: .leading, spacing: 1) {

                Text(item.title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(DesignTokens.Color.primaryText)
                    .lineLimit(1)

                Text(timeText(item))
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(DesignTokens.Color.secondaryText)
                    .lineLimit(1)
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(DesignTokens.Color.deviceIconBackground)
        )
        .opacity(isPast ? 0.5 : 1)
    }

    private func timeText(_ item: CalendarAgenda.Item) -> String {

        if item.isAllDay { return "All day" }

        let start = item.start.formatted(date: .omitted, time: .shortened)
        let end = item.end.formatted(date: .omitted, time: .shortened)

        return "\(start) – \(end)"
    }

    // MARK: - Week

    private var weekAgenda: some View {

        let days = weekDays()

        let withEvents = days.filter { !agenda.items(on: $0, calendar: calendar).isEmpty }

        return Group {

            if withEvents.isEmpty {
                Text("Nothing planned this week")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(DesignTokens.Color.secondaryText)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(withEvents, id: \.self) { day in

                            let isToday = calendar.isDateInToday(day)

                            Text(day.formatted(.dateTime.weekday(.wide).day()))
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(isToday ? accent : DesignTokens.Color.secondaryText)
                                .padding(.leading, 2)

                            ForEach(agenda.items(on: day, calendar: calendar)) { row($0) }
                        }
                    }
                }
                .scrollIndicators(.hidden)
            }
        }
    }

    private func weekDays() -> [Date] {

        guard let week = calendar.dateInterval(of: .weekOfYear, for: anchorDate) else { return [] }

        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: week.start) }
    }

    // MARK: - Month

    private var monthView: some View {

        HStack(alignment: .top, spacing: 14) {

            monthGrid
                .frame(width: 214)

            VStack(alignment: .leading, spacing: 6) {

                Text(selected.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(calendar.isDateInToday(selected) ? accent : DesignTokens.Color.secondaryText)

                eventList(agenda.items(on: selected, calendar: calendar), empty: "Nothing planned")
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private var weekdayLetters: [String] {

        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        let first = calendar.firstWeekday - 1

        return (0..<7).map { symbols[(first + $0) % 7] }
    }

    private var monthGrid: some View {

        let days = monthDays()

        return VStack(spacing: 2) {

            HStack(spacing: 0) {
                ForEach(Array(weekdayLetters.enumerated()), id: \.offset) { _, letter in
                    Text(letter)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(DesignTokens.Color.secondaryText)
                        .frame(maxWidth: .infinity)
                }
            }

            ForEach(0..<(days.count / 7), id: \.self) { row in
                HStack(spacing: 0) {
                    ForEach(0..<7, id: \.self) { column in
                        dayCell(days[row * 7 + column])
                    }
                }
            }
        }
    }

    private struct Day {
        let date: Date
        let inMonth: Bool
    }

    private func monthGridInterval() -> DateInterval? {

        guard
            let month = calendar.dateInterval(of: .month, for: anchorDate),
            let firstWeek = calendar.dateInterval(of: .weekOfYear, for: month.start)
        else { return nil }

        let lastDay = calendar.date(byAdding: .day, value: -1, to: month.end) ?? month.end
        let end = calendar.dateInterval(of: .weekOfYear, for: lastDay)?.end ?? month.end

        return DateInterval(start: firstWeek.start, end: end)
    }

    private func monthDays() -> [Day] {

        guard
            let grid = monthGridInterval(),
            let month = calendar.dateInterval(of: .month, for: anchorDate)
        else { return [] }

        var days: [Day] = []
        var date = grid.start

        while date < grid.end {
            days.append(Day(date: date, inMonth: calendar.isDate(date, equalTo: month.start, toGranularity: .month)))
            date = calendar.date(byAdding: .day, value: 1, to: date) ?? grid.end
        }

        return days
    }

    private func dayCell(_ day: Day) -> some View {

        let isToday = calendar.isDateInToday(day.date)
        let isSelected = calendar.isDate(day.date, inSameDayAs: selected)
        let hasEvents = !agenda.items(on: day.date, calendar: calendar).isEmpty

        return Button {
            withAnimation(.smooth(duration: 0.2)) { selected = day.date }
        } label: {

            VStack(spacing: 1) {

                Text("\(calendar.component(.day, from: day.date))")
                    .font(.system(size: 12.5, weight: isToday ? .bold : .medium))
                    .monospacedDigit()
                    .foregroundStyle(
                        isToday ? Color.white
                            : day.inMonth ? DesignTokens.Color.primaryText
                            : DesignTokens.Color.secondaryText.opacity(0.45)
                    )
                    .frame(width: 24, height: 24)
                    .background {
                        if isToday {
                            Circle().fill(accent)
                        } else if isSelected {
                            Circle().fill(DesignTokens.Color.deviceIconBackground)
                        }
                    }

                Circle()
                    .fill(hasEvents ? DesignTokens.Color.secondaryText : Color.clear)
                    .frame(width: 3, height: 3)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
