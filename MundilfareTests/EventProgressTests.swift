import XCTest
@testable import Mundilfare

final class EventProgressTests: XCTestCase {
    private let start = Date(timeIntervalSinceReferenceDate: 1_000_000)
    private var end: Date { start.addingTimeInterval(30 * 60) }

    // MARK: - Forløpt andel

    func testFractionAtStartIsZero() {
        XCTAssertEqual(
            EventProgress.elapsedFraction(start: start, end: end, now: start),
            0, accuracy: 0.0001
        )
    }

    func testFractionAtMiddleIsHalf() {
        let mid = start.addingTimeInterval(15 * 60)
        XCTAssertEqual(
            EventProgress.elapsedFraction(start: start, end: end, now: mid),
            0.5, accuracy: 0.0001
        )
    }

    func testFractionAtEndIsOne() {
        XCTAssertEqual(
            EventProgress.elapsedFraction(start: start, end: end, now: end),
            1, accuracy: 0.0001
        )
    }

    func testFractionClampsOutsideRange() {
        XCTAssertEqual(
            EventProgress.elapsedFraction(
                start: start, end: end, now: start.addingTimeInterval(-600)
            ),
            0, accuracy: 0.0001
        )
        XCTAssertEqual(
            EventProgress.elapsedFraction(
                start: start, end: end, now: end.addingTimeInterval(600)
            ),
            1, accuracy: 0.0001
        )
    }

    func testFractionWithCorruptIntervalIsZero() {
        // end <= start skal aldri nå UI, men logikken må ikke dele på null.
        XCTAssertEqual(
            EventProgress.elapsedFraction(start: end, end: start, now: start),
            0, accuracy: 0.0001
        )
    }

    // MARK: - «X min»-label (rundet opp)

    func testNineteenOhOneRemainingShowsTwenty() {
        // 19 min 1 s igjen → «20 min»
        let now = end.addingTimeInterval(-(19 * 60 + 1))
        XCTAssertEqual(EventProgress.remainingMinutesLabel(end: end, now: now), 20)
    }

    func testExactlyTwentyMinutesShowsTwenty() {
        let now = end.addingTimeInterval(-20 * 60)
        XCTAssertEqual(EventProgress.remainingMinutesLabel(end: end, now: now), 20)
    }

    func testSixtySecondsShowsOne() {
        let now = end.addingTimeInterval(-60)
        XCTAssertEqual(EventProgress.remainingMinutesLabel(end: end, now: now), 1)
    }

    func testLessThanOneSecondShowsOne() {
        // Dokumentert valg: alt i (0 s, 60 s] viser «1 min» — aldri «0 min»
        // mens hendelsen fortsatt pågår.
        let now = end.addingTimeInterval(-0.5)
        XCTAssertEqual(EventProgress.remainingMinutesLabel(end: end, now: now), 1)
    }

    func testZeroOrNegativeRemainingShowsZero() {
        XCTAssertEqual(EventProgress.remainingMinutesLabel(end: end, now: end), 0)
        XCTAssertEqual(
            EventProgress.remainingMinutesLabel(end: end, now: end.addingTimeInterval(90)), 0
        )
    }

    // MARK: - Sortering av samtidige hendelser

    func testConcurrentEventsSortByEndTime() {
        let longer = MundilfareEvent(
            id: "longer", title: "Designretninger",
            start: start, end: start.addingTimeInterval(30 * 60),
            isAllDay: false, calendarID: "c", calendarColor: nil
        )
        let shorter = MundilfareEvent(
            id: "shorter", title: "Fokus: planlegge oppgaven",
            start: start, end: start.addingTimeInterval(10 * 60),
            isAllDay: false, calendarID: "c", calendarColor: nil
        )
        let now = start.addingTimeInterval(5 * 60)
        let sorted = EventFiltering.remainingToday([longer, shorter], now: now)
        XCTAssertEqual(sorted.map(\.id), ["shorter", "longer"])
    }

    func testCorruptIntervalIsFilteredOut() {
        let corrupt = MundilfareEvent(
            id: "corrupt", title: "Slutt før start",
            start: start.addingTimeInterval(600), end: start,
            isAllDay: false, calendarID: "c", calendarColor: nil
        )
        let result = EventFiltering.remainingToday([corrupt], now: start.addingTimeInterval(-60))
        XCTAssertTrue(result.isEmpty)
    }
}
