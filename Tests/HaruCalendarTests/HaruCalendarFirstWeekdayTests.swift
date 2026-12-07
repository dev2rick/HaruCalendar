import Testing
import UIKit
@testable import HaruCalendar

@MainActor
private struct WeekdayProbe {
    let calendarView: HaruCalendarView
    let source: SelectionProbeSource
    let delegate: SelectionProbeDelegate
    let window: UIWindow

    init(scope: HaruCalendarScope, calendar: Calendar) {
        source = SelectionProbeSource()
        delegate = SelectionProbeDelegate()
        calendarView = HaruCalendarView(scope: scope)
        calendarView.calendar = calendar
        calendarView.dataSource = source
        calendarView.delegate = delegate
        calendarView.register(SelectionProbeCell.self, forCellWithReuseIdentifier: "probe")

        window = UIWindow(frame: CGRect(x: 0, y: 0, width: 393, height: 852))
        calendarView.frame = CGRect(x: 0, y: 0, width: 393, height: scope == .week ? 94 : 344)
        window.addSubview(calendarView)
        window.makeKeyAndVisible()
        calendarView.reloadCalendar()
        calendarView.layoutIfNeeded()
    }

    /// Dates of the visible cells, left to right.
    var visibleDates: [Date] {
        calendarView.calendarCollectionView.indexPathsForVisibleItems
            .sorted { ($0.section, $0.item) < ($1.section, $1.item) }
            .compactMap { calendarView.date(for: $0) }
    }

    func cell(for date: Date) -> SelectionProbeCell? {
        let collectionView = calendarView.calendarCollectionView
        return collectionView.indexPathsForVisibleItems
            .filter { calendarView.date(for: $0).map { calendarView.calendar.isDate($0, inSameDayAs: date) } ?? false }
            .compactMap { collectionView.cellForItem(at: $0) as? SelectionProbeCell }
            .first
    }

    var headerTitles: [String] {
        (calendarView.weekdayView as? HaruWeekdayView)?.labels.map { $0.text ?? "" } ?? []
    }
}

@MainActor
private func koreanCalendar(firstWeekday: Int) -> Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.locale = Locale(identifier: "ko_KR")
    calendar.timeZone = .current
    calendar.firstWeekday = firstWeekday
    return calendar
}

/// 2026-12-08, a Tuesday.
@MainActor
private func tuesday(in calendar: Calendar) -> Date {
    calendar.date(from: DateComponents(year: 2026, month: 12, day: 8))!
}

@MainActor
@Test func changingFirstWeekdayRedrawsTheWeekAndHeader() {
    let sundayFirst = koreanCalendar(firstWeekday: 1)
    let probe = WeekdayProbe(scope: .week, calendar: sundayFirst)
    let day = tuesday(in: sundayFirst)
    probe.calendarView.select(day, animated: false)
    probe.calendarView.layoutIfNeeded()

    #expect(probe.headerTitles.first == "일")
    #expect(sundayFirst.component(.weekday, from: probe.visibleDates.first!) == 1)

    probe.calendarView.firstWeekday = 2
    probe.calendarView.layoutIfNeeded()

    #expect(probe.calendarView.calendar.firstWeekday == 2)
    #expect(probe.headerTitles == ["월", "화", "수", "목", "금", "토", "일"])
    #expect(probe.visibleDates.count == 7)
    #expect(sundayFirst.component(.weekday, from: probe.visibleDates.first!) == 2)
    #expect(probe.calendarView.currentPage == sundayFirst.date(from: DateComponents(year: 2026, month: 12, day: 7)))
    #expect(probe.cell(for: day)?.isCalendarSelected == true)
    #expect(probe.delegate.pageChanges == 0)
}

@MainActor
@Test func selectedSundayStaysVisibleWhenTheWeekStartsOnMonday() {
    let sundayFirst = koreanCalendar(firstWeekday: 1)
    let probe = WeekdayProbe(scope: .week, calendar: sundayFirst)
    // 2026-12-06 is the Sunday that opens the Sunday-first week.
    let sunday = sundayFirst.date(from: DateComponents(year: 2026, month: 12, day: 6))!
    probe.calendarView.select(sunday, animated: false)
    probe.calendarView.layoutIfNeeded()

    probe.calendarView.firstWeekday = 2
    probe.calendarView.layoutIfNeeded()

    // Monday-first, that Sunday closes the week of Nov 30.
    #expect(probe.calendarView.currentPage == sundayFirst.date(from: DateComponents(year: 2026, month: 11, day: 30)))
    #expect(probe.cell(for: sunday)?.isCalendarSelected == true)
}

@MainActor
@Test func changingFirstWeekdayRedrawsTheMonthGrid() {
    let sundayFirst = koreanCalendar(firstWeekday: 1)
    let probe = WeekdayProbe(scope: .month, calendar: sundayFirst)
    let day = tuesday(in: sundayFirst)
    probe.calendarView.select(day, animated: false)
    probe.calendarView.layoutIfNeeded()

    // December 2026 starts on a Tuesday: two leading days when Sunday-first.
    #expect(probe.calendarView.date(for: IndexPath(item: 0, section: probe.calendarView.indexPath(for: day, scope: .month)!.section))
            == sundayFirst.date(from: DateComponents(year: 2026, month: 11, day: 29)))

    probe.calendarView.firstWeekday = 2
    probe.calendarView.layoutIfNeeded()

    let section = probe.calendarView.indexPath(for: day, scope: .month)!.section
    #expect(probe.calendarView.date(for: IndexPath(item: 0, section: section))
            == sundayFirst.date(from: DateComponents(year: 2026, month: 11, day: 30)))
    #expect(probe.calendarView.currentPage == sundayFirst.date(from: DateComponents(year: 2026, month: 12, day: 1)))
    #expect(probe.cell(for: day)?.isCalendarSelected == true)
}

@MainActor
@Test func assigningACalendarReconfiguresACustomHeader() {
    final class StubHeader: UIView, HaruCalendarWeekdayView {
        var configuredFirstWeekdays: [Int] = []
        func configure(calendar: Calendar) { configuredFirstWeekdays.append(calendar.firstWeekday) }
        var weekdayHeight: CGFloat { 20 }
    }

    let header = StubHeader()
    let calendarView = HaruCalendarView(scope: .week, weekdayView: header)
    calendarView.calendar = koreanCalendar(firstWeekday: 7)

    #expect(header.configuredFirstWeekdays.last == 7)
}

@MainActor
@Test func outOfRangeFirstWeekdayIsIgnored() {
    let calendarView = HaruCalendarView(scope: .week)
    calendarView.firstWeekday = 2
    calendarView.firstWeekday = 0
    calendarView.firstWeekday = 8

    #expect(calendarView.firstWeekday == 2)
}
