import XCTest
@testable import Mundilfare

/// Enhetstester for `UpcomingSelection.upcoming` (NESTE-utvalget)
/// og grensen mot `EventFiltering.ongoing` — all tid er injisert.
final class UpcomingSelectionTests: XCTestCase {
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
        start: Date,
        end: Date,
        isAllDay: Bool = false,
        calendarID: String = "cal-1"
    ) -> MundilfareEvent {
        MundilfareEvent(
            id: id, title: "Test", start: start, end: end,
            isAllDay: isAllDay, calendarID: calendarID, calendarColor: nil
        )
    }

    /// Kommende hendelse nr. `n` i dag: starter 13:00 + n·30 min, varer 30 min.
    private func upcomingEvent(_ n: Int, id: String? = nil) -> MundilfareEvent {
        let start = now.addingTimeInterval(Double(n) * 30 * 60)
        return event(id: id ?? "up-\(n)", start: start, end: start.addingTimeInterval(30 * 60))
    }

    // MARK: - Antall (default 3; kallstedet bestemmer)
    //
    // Nå sender `PanelContentView` alltid `limit: Int.max` og
    // beskjærer i view-laget etter `NextDisplayModel.count`. Testene under
    // dekker fortsatt default-parameteren og at et vilkårlig limit holdes.

    func testZeroUpcomingGivesEmpty() {
        let result = UpcomingSelection.upcoming([], now: now, calendar: calendar)
        XCTAssertTrue(result.isEmpty)
    }

    func testOneUpcomingGivesOne() {
        let result = UpcomingSelection.upcoming([upcomingEvent(1)], now: now, calendar: calendar)
        XCTAssertEqual(result.map(\.id), ["up-1"])
    }

    func testTwoUpcomingGivesTwo() {
        let result = UpcomingSelection.upcoming(
            [upcomingEvent(1), upcomingEvent(2)], now: now, calendar: calendar
        )
        XCTAssertEqual(result.count, 2)
    }

    func testFiveUpcomingGivesTheFirstThree() {
        let events = (1...5).map { upcomingEvent($0) }
        let result = UpcomingSelection.upcoming(events.shuffled(), now: now, calendar: calendar)
        XCTAssertEqual(result.map(\.id), ["up-1", "up-2", "up-3"], "De tre TIDLIGSTE skal vinne")
    }

    func testUnlimitedLimitGivesWholeRestOfDay() {
        // PanelContentView sender ALLTID `limit: Int.max` og
        // beskjærer selv — headeren trenger totalen for «3 av 7».
        let events = (1...5).map { upcomingEvent($0) }
        let result = UpcomingSelection.upcoming(
            events.shuffled(), now: now, calendar: calendar, limit: Int.max
        )
        XCTAssertEqual(result.map(\.id), ["up-1", "up-2", "up-3", "up-4", "up-5"])
    }

    /// Et vilkårlig limit skal respekteres — NESTE-antallet er justerbart
    /// (`NextDisplayModel.countRange`), ikke låst til 3.
    func testArbitraryLimitIsRespected() {
        let events = (1...9).map { upcomingEvent($0) }
        for limit in [1, 2, 5, 7] {
            let result = UpcomingSelection.upcoming(
                events.shuffled(), now: now, calendar: calendar, limit: limit
            )
            XCTAssertEqual(result.count, limit, "limit \(limit)")
            XCTAssertEqual(
                result.map(\.id), (1...limit).map { "up-\($0)" },
                "de \(limit) TIDLIGSTE skal vinne"
            )
        }
    }

    /// Limit større enn antallet tilgjengelige gir bare alle — ingen padding,
    /// ingen krasj. Dekker «færre kommende enn `count`»-tilfellet der headeren
    /// skal droppe teller og chevron.
    func testLimitLargerThanAvailableGivesAll() {
        let events = (1...2).map { upcomingEvent($0) }
        let result = UpcomingSelection.upcoming(
            events, now: now, calendar: calendar, limit: 10
        )
        XCTAssertEqual(result.map(\.id), ["up-1", "up-2"])
    }

    // MARK: - Dagsgrense

    func testEventTomorrowIsExcluded() {
        let tomorrow = event(start: date(2026, 7, 29, 9, 0), end: date(2026, 7, 29, 10, 0))
        let result = UpcomingSelection.upcoming([tomorrow], now: now, calendar: calendar)
        XCTAssertTrue(result.isEmpty)
    }

    func testEventStartingJustBeforeMidnightIsIncluded() {
        let lateTonight = event(
            id: "late", start: date(2026, 7, 28, 23, 45), end: date(2026, 7, 29, 0, 30)
        )
        let result = UpcomingSelection.upcoming([lateTonight], now: now, calendar: calendar)
        XCTAssertEqual(result.map(\.id), ["late"])
    }

    // MARK: - Sortering

    func testSortedByStartTime() {
        let result = UpcomingSelection.upcoming(
            [upcomingEvent(2), upcomingEvent(1)], now: now, calendar: calendar
        )
        XCTAssertEqual(result.map(\.id), ["up-1", "up-2"])
    }

    func testSortIsStableForEqualStartTimes() {
        let start = date(2026, 7, 28, 14, 0)
        let a = event(id: "a", start: start, end: date(2026, 7, 28, 15, 0))
        let b = event(id: "b", start: start, end: date(2026, 7, 28, 14, 30))
        let result = UpcomingSelection.upcoming([a, b], now: now, calendar: calendar)
        XCTAssertEqual(result.map(\.id), ["a", "b"], "Rekkefølgen inn skal bevares ved lik starttid")
    }

    // MARK: - Grensen mot pågående

    func testEventStartingExactlyNowIsOngoingNotUpcoming() {
        let e = event(id: "boundary", start: now, end: date(2026, 7, 28, 14, 0))
        let upcoming = UpcomingSelection.upcoming([e], now: now, calendar: calendar)
        let ongoing = EventFiltering.ongoing([e], now: now)
        XCTAssertTrue(upcoming.isEmpty, "Start nøyaktig `now` skal IKKE være «neste»")
        XCTAssertEqual(ongoing.map(\.id), ["boundary"], "… den er pågående")
    }

    func testOngoingEventIsNotUpcoming() {
        let e = event(start: date(2026, 7, 28, 12, 30), end: date(2026, 7, 28, 13, 30))
        let result = UpcomingSelection.upcoming([e], now: now, calendar: calendar)
        XCTAssertTrue(result.isEmpty)
    }

    // MARK: - Ekskluderinger

    func testAllDayEventIsExcluded() {
        let allDay = event(
            start: date(2026, 7, 28, 0, 0), end: date(2026, 7, 29, 0, 0), isAllDay: true
        )
        let result = UpcomingSelection.upcoming([allDay], now: now, calendar: calendar)
        XCTAssertTrue(result.isEmpty)
    }

    func testCorruptIntervalIsExcluded() {
        let corrupt = event(start: date(2026, 7, 28, 15, 0), end: date(2026, 7, 28, 14, 0))
        let result = UpcomingSelection.upcoming([corrupt], now: now, calendar: calendar)
        XCTAssertTrue(result.isEmpty)
    }

    // MARK: - Ongoing-sortering (fasit: senest slutt øverst)

    func testOngoingSortedByEndDescending() {
        let short = event(id: "short", start: date(2026, 7, 28, 12, 0), end: date(2026, 7, 28, 13, 10))
        let long = event(id: "long", start: date(2026, 7, 28, 12, 0), end: date(2026, 7, 28, 13, 30))
        let result = EventFiltering.ongoing([short, long], now: now)
        XCTAssertEqual(result.map(\.id), ["long", "short"])
    }

    func testOngoingSortIsStableForEqualEndTimes() {
        let end = date(2026, 7, 28, 14, 0)
        let a = event(id: "a", start: date(2026, 7, 28, 12, 0), end: end)
        let b = event(id: "b", start: date(2026, 7, 28, 12, 30), end: end)
        let result = EventFiltering.ongoing([a, b], now: now)
        XCTAssertEqual(result.map(\.id), ["a", "b"])
    }

    // MARK: - Referansescenarioet

    func testReferenceMockGivesTwoOngoingAndTwoUpcoming() {
        // Klokka frosset til 13:10:00 som i MUNDILFARE_MOCK_REFERENCE-kjøringen.
        let frozenNow = calendar.date(
            bySettingHour: 13, minute: 10, second: 0, of: now
        )!
        let events = MockEventSource.reference().events(now: frozenNow)

        let ongoing = EventFiltering.ongoing(events, now: frozenNow)
        XCTAssertEqual(ongoing.map(\.id), ["reference-design", "reference-focus"])

        let upcoming = UpcomingSelection.upcoming(events, now: frozenNow, calendar: calendar)
        XCTAssertEqual(upcoming.map(\.id), ["reference-next-1", "reference-next-2"])
    }
}
