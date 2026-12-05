import XCTest
@testable import Mundilfare

/// Enhetstester for `EventFiltering.remainingToday` — all tid er injisert og deterministisk.
final class EventFilteringTests: XCTestCase {
    // Fast kalender og tidssone så testene er uavhengige av maskinens innstillinger.
    private var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Oslo")!
        return c
    }()

    /// 2026-07-28 kl. 13:00 i Oslo.
    private lazy var now: Date = date(2026, 7, 28, 13, 0)

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int) -> Date {
        calendar.date(from: DateComponents(
            year: year, month: month, day: day, hour: hour, minute: minute
        ))!
    }

    private func event(
        id: String = UUID().uuidString,
        title: String = "Test",
        start: Date,
        end: Date,
        isAllDay: Bool = false
    ) -> MundilfareEvent {
        MundilfareEvent(
            id: id, title: title, start: start, end: end,
            isAllDay: isAllDay, calendarID: "cal-1", calendarColor: nil
        )
    }

    // MARK: - Dagens gjenværende

    func testOngoingEventIsIncluded() {
        let e = event(start: date(2026, 7, 28, 12, 30), end: date(2026, 7, 28, 13, 30))
        let result = EventFiltering.remainingToday([e], now: now, calendar: calendar)
        XCTAssertEqual(result, [e])
    }

    func testEventStartingLaterTodayIsIncluded() {
        let e = event(start: date(2026, 7, 28, 15, 0), end: date(2026, 7, 28, 16, 0))
        let result = EventFiltering.remainingToday([e], now: now, calendar: calendar)
        XCTAssertEqual(result, [e])
    }

    func testEventEndedEarlierTodayIsExcluded() {
        let e = event(start: date(2026, 7, 28, 9, 0), end: date(2026, 7, 28, 10, 0))
        let result = EventFiltering.remainingToday([e], now: now, calendar: calendar)
        XCTAssertTrue(result.isEmpty)
    }

    func testEventStartingTomorrowIsExcluded() {
        let e = event(start: date(2026, 7, 29, 9, 0), end: date(2026, 7, 29, 10, 0))
        let result = EventFiltering.remainingToday([e], now: now, calendar: calendar)
        XCTAssertTrue(result.isEmpty)
    }

    func testEventStartingExactlyNowIsIncluded() {
        let e = event(start: now, end: date(2026, 7, 28, 14, 0))
        let result = EventFiltering.remainingToday([e], now: now, calendar: calendar)
        XCTAssertEqual(result, [e])
    }

    func testEventEndingExactlyNowIsExcluded() {
        let e = event(start: date(2026, 7, 28, 12, 0), end: now)
        let result = EventFiltering.remainingToday([e], now: now, calendar: calendar)
        XCTAssertTrue(result.isEmpty)
    }

    func testEventSpanningMidnightIsIncluded() {
        // Starter i kveld, slutter i morgen tidlig — pågår inn i neste dag, skal med.
        let e = event(start: date(2026, 7, 28, 23, 30), end: date(2026, 7, 29, 0, 30))
        let result = EventFiltering.remainingToday([e], now: now, calendar: calendar)
        XCTAssertEqual(result, [e])
    }

    func testOngoingEventThatStartedYesterdayIsIncluded() {
        let e = event(start: date(2026, 7, 27, 23, 0), end: date(2026, 7, 28, 14, 0))
        let result = EventFiltering.remainingToday([e], now: now, calendar: calendar)
        XCTAssertEqual(result, [e])
    }

    // MARK: - Heldagsfiltrering

    func testAllDayEventIsExcluded() {
        let allDay = event(
            start: date(2026, 7, 28, 0, 0), end: date(2026, 7, 29, 0, 0), isAllDay: true
        )
        let normal = event(start: date(2026, 7, 28, 14, 0), end: date(2026, 7, 28, 15, 0))
        let result = EventFiltering.remainingToday([allDay, normal], now: now, calendar: calendar)
        XCTAssertEqual(result, [normal])
    }

    // MARK: - Sortering

    func testSortedByEndTime() {
        let late = event(id: "late", start: date(2026, 7, 28, 12, 0), end: date(2026, 7, 28, 16, 0))
        let early = event(id: "early", start: date(2026, 7, 28, 12, 45), end: date(2026, 7, 28, 13, 30))
        let mid = event(id: "mid", start: date(2026, 7, 28, 14, 0), end: date(2026, 7, 28, 15, 0))
        let result = EventFiltering.remainingToday([late, early, mid], now: now, calendar: calendar)
        XCTAssertEqual(result.map(\.id), ["early", "mid", "late"])
    }

    func testSortIsStableForEqualEndTimes() {
        let end = date(2026, 7, 28, 15, 0)
        let a = event(id: "a", start: date(2026, 7, 28, 14, 0), end: end)
        let b = event(id: "b", start: date(2026, 7, 28, 14, 30), end: end)
        let c = event(id: "c", start: date(2026, 7, 28, 13, 30), end: end)
        let result = EventFiltering.remainingToday([a, b, c], now: now, calendar: calendar)
        XCTAssertEqual(result.map(\.id), ["a", "b", "c"], "Rekkefølgen inn skal bevares ved lik sluttid")
    }

    // MARK: - Kantcaser

    func testEmptyListGivesEmptyResult() {
        let result = EventFiltering.remainingToday([], now: now, calendar: calendar)
        XCTAssertTrue(result.isEmpty)
    }

    func testMockEventSourceWithoutCalendarsGivesEmptyList() {
        let source = MockEventSource.empty()
        let result = EventFiltering.remainingToday(source.events(now: now), now: now, calendar: calendar)
        XCTAssertTrue(result.isEmpty)
        XCTAssertEqual(source.access, .granted)
    }

    func testStandardMockScenarioFiltersAllDayAndFinished() {
        let source = MockEventSource.standard()
        let result = EventFiltering.remainingToday(source.events(now: now), now: now, calendar: calendar)
        // Stigende på sluttid: lang-tittel-hendelsen slutter først (+2 min).
        XCTAssertEqual(
            result.map(\.id),
            ["mock-ongoing-long", "mock-ongoing", "mock-next-1", "mock-next-2"]
        )
        XCTAssertFalse(result.contains { $0.isAllDay })
    }

    // MARK: - plannedDay (dagnavigasjon)

    func testPlannedDayExcludesAllDayAndCorrupt() {
        let day = date(2026, 7, 29, 0, 0)
        let allDay = event(
            id: "allday", start: date(2026, 7, 29, 0, 0),
            end: date(2026, 7, 30, 0, 0), isAllDay: true
        )
        let corrupt = event(
            id: "corrupt", start: date(2026, 7, 29, 15, 0), end: date(2026, 7, 29, 14, 0)
        )
        let ok = event(id: "ok", start: date(2026, 7, 29, 9, 0), end: date(2026, 7, 29, 10, 0))
        let result = EventFiltering.plannedDay([allDay, corrupt, ok], day: day, calendar: calendar)
        XCTAssertEqual(result.map(\.id), ["ok"])
    }

    func testPlannedDaySortsAscendingByStartStable() {
        let day = date(2026, 7, 29, 12, 0) // vilkårlig klokkeslett — dagen teller
        let late = event(id: "late", start: date(2026, 7, 29, 14, 0), end: date(2026, 7, 29, 15, 0))
        let early = event(id: "early", start: date(2026, 7, 29, 9, 0), end: date(2026, 7, 29, 10, 0))
        let sameStartA = event(id: "a", start: date(2026, 7, 29, 11, 0), end: date(2026, 7, 29, 12, 0))
        let sameStartB = event(id: "b", start: date(2026, 7, 29, 11, 0), end: date(2026, 7, 29, 11, 30))
        let result = EventFiltering.plannedDay(
            [late, sameStartA, sameStartB, early], day: day, calendar: calendar
        )
        XCTAssertEqual(result.map(\.id), ["early", "a", "b", "late"],
                       "stigende på start; rekkefølgen inn bevares ved lik start")
    }

    func testPlannedDayKeepsEventSpanningMidnightIntoDay() {
        let day = date(2026, 7, 29, 0, 0)
        let spans = event(
            id: "spans", start: date(2026, 7, 28, 23, 30), end: date(2026, 7, 29, 0, 45)
        )
        let result = EventFiltering.plannedDay([spans], day: day, calendar: calendar)
        XCTAssertEqual(result.map(\.id), ["spans"],
                       "hendelse inn i dagen over midnatt vises den dagen også")
    }

    func testPlannedDayExcludesEventEndingExactlyAtDayStart() {
        let day = date(2026, 7, 29, 0, 0)
        let endsAtMidnight = event(
            id: "ends", start: date(2026, 7, 28, 23, 0), end: date(2026, 7, 29, 0, 0)
        )
        let result = EventFiltering.plannedDay([endsAtMidnight], day: day, calendar: calendar)
        XCTAssertTrue(result.isEmpty, "slutt nøyaktig ved dagsstart hører til i går")
    }

    func testPlannedDayIncludesFinishedEventsOfThatDay() {
        // I motsetning til remainingToday: en frembladd/tilbakebladd dag viser
        // HELE dagsplanen, også det som (sett fra nå) allerede er ferdig.
        let day = date(2026, 7, 27, 0, 0) // i går relativt til `now`
        let morning = event(id: "m", start: date(2026, 7, 27, 9, 0), end: date(2026, 7, 27, 9, 30))
        let result = EventFiltering.plannedDay([morning], day: day, calendar: calendar)
        XCTAssertEqual(result.map(\.id), ["m"])
    }
}
