import XCTest
@testable import Mundilfare

/// Enhetstester for `MostPressing` — utvalget til mini-raden.
final class MostPressingTests: XCTestCase {
    private var calendar: Calendar!
    private var now: Date!

    override func setUp() {
        super.setUp()
        calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Oslo")!
        now = calendar.date(from: DateComponents(
            year: 2026, month: 7, day: 28, hour: 13, minute: 0
        ))!
    }

    private func event(
        id: String,
        startOffsetMinutes: Double,
        endOffsetMinutes: Double,
        isAllDay: Bool = false
    ) -> MundilfareEvent {
        MundilfareEvent(
            id: id, title: "Test",
            start: now.addingTimeInterval(startOffsetMinutes * 60),
            end: now.addingTimeInterval(endOffsetMinutes * 60),
            isAllDay: isAllDay, calendarID: "cal", calendarColor: nil
        )
    }

    // MARK: - Pågående-prioritet

    func testTwoOngoingEarliestEndWins() {
        let late = event(id: "late", startOffsetMinutes: -30, endOffsetMinutes: 60)
        let soon = event(id: "soon", startOffsetMinutes: -10, endOffsetMinutes: 5)
        XCTAssertEqual(
            MostPressing.select([late, soon], now: now, calendar: calendar),
            .ongoing(soon)
        )
    }

    func testOngoingAlwaysBeatsUpcomingEvenWhenUpcomingStartsSooner() {
        // Pågående slutter om 55 min; kommende starter allerede om 2 min —
        // pågående vinner likevel: det som pågår er alltid mest presserende.
        let ongoing = event(id: "ongoing", startOffsetMinutes: -5, endOffsetMinutes: 55)
        let upcoming = event(id: "upcoming", startOffsetMinutes: 2, endOffsetMinutes: 30)
        XCTAssertEqual(
            MostPressing.select([upcoming, ongoing], now: now, calendar: calendar),
            .ongoing(ongoing)
        )
    }

    func testTieOnEndIsStableFirstInListWins() {
        let a = event(id: "a", startOffsetMinutes: -20, endOffsetMinutes: 10)
        let b = event(id: "b", startOffsetMinutes: -10, endOffsetMinutes: 10)
        XCTAssertEqual(
            MostPressing.select([a, b], now: now, calendar: calendar),
            .ongoing(a)
        )
        XCTAssertEqual(
            MostPressing.select([b, a], now: now, calendar: calendar),
            .ongoing(b)
        )
    }

    func testEventStartingExactlyNowIsOngoing() {
        let event = event(id: "starts-now", startOffsetMinutes: 0, endOffsetMinutes: 30)
        XCTAssertEqual(
            MostPressing.select([event], now: now, calendar: calendar),
            .ongoing(event)
        )
    }

    // MARK: - Fallback til neste

    func testNoOngoingGivesFirstUpcoming() {
        let second = event(id: "second", startOffsetMinutes: 60, endOffsetMinutes: 90)
        let first = event(id: "first", startOffsetMinutes: 20, endOffsetMinutes: 50)
        XCTAssertEqual(
            MostPressing.select([second, first], now: now, calendar: calendar),
            .upcoming(first)
        )
    }

    func testUpcomingTomorrowIsIgnored() {
        // Starter etter midnatt → ikke «neste» i dag (samme regel som NESTE).
        let tomorrow = event(
            id: "tomorrow", startOffsetMinutes: 12 * 60, endOffsetMinutes: 13 * 60
        )
        XCTAssertNil(MostPressing.select([tomorrow], now: now, calendar: calendar))
    }

    // MARK: - Tom / ekskluderinger

    func testEmptyGivesNil() {
        XCTAssertNil(MostPressing.select([], now: now, calendar: calendar))
    }

    func testAllDayNeverParticipates() {
        let allDay = event(
            id: "all-day", startOffsetMinutes: -13 * 60, endOffsetMinutes: 11 * 60,
            isAllDay: true
        )
        XCTAssertNil(MostPressing.select([allDay], now: now, calendar: calendar))
    }

    func testCorruptIntervalNeverParticipates() {
        let corrupt = event(id: "corrupt", startOffsetMinutes: -10, endOffsetMinutes: -10)
        let inverted = event(id: "inverted", startOffsetMinutes: 10, endOffsetMinutes: -10)
        XCTAssertNil(
            MostPressing.select([corrupt, inverted], now: now, calendar: calendar)
        )
    }

    func testFinishedEventNeverParticipates() {
        let done = event(id: "done", startOffsetMinutes: -60, endOffsetMinutes: -30)
        XCTAssertNil(MostPressing.select([done], now: now, calendar: calendar))
    }
}
