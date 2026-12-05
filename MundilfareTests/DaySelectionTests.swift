import XCTest
@testable import Mundilfare

/// Enhetstester for `DayWindow` (hentevinduet) og `DaySelectionModel`
/// (dagvalg + midnattsrullering) — all tid er injisert og deterministisk.
final class DaySelectionTests: XCTestCase {
    // Fast kalender og tidssone så testene er uavhengige av maskinens innstillinger.
    private var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Oslo")!
        return c
    }()

    private func date(
        _ year: Int, _ month: Int, _ day: Int,
        _ hour: Int = 0, _ minute: Int = 0, _ second: Int = 0
    ) -> Date {
        calendar.date(from: DateComponents(
            year: year, month: month, day: day,
            hour: hour, minute: minute, second: second
        ))!
    }

    // MARK: - DayWindow.range

    func testRangeForTodayIsNowToNextMidnight() {
        let now = date(2026, 7, 28, 13, 0)
        let range = DayWindow.range(forDay: now, from: now, calendar: calendar)
        XCTAssertEqual(range?.lowerBound, now)
        XCTAssertEqual(range?.upperBound, date(2026, 7, 29))
    }

    func testRangeForOtherDayIsWholeDay() {
        let day = date(2026, 7, 30, 15, 45) // klokkeslettet skal ikke telle
        let range = DayWindow.range(forDay: day, from: nil, calendar: calendar)
        XCTAssertEqual(range?.lowerBound, date(2026, 7, 30))
        XCTAssertEqual(range?.upperBound, date(2026, 7, 31))
    }

    func testRangeAcrossSpringDSTIs23Hours() {
        // 2026-03-29: Oslo hopper 02:00 → 03:00, dagen er 23 timer.
        let range = DayWindow.range(
            forDay: date(2026, 3, 29, 12, 0), from: nil, calendar: calendar
        )
        XCTAssertEqual(
            range.map { $0.upperBound.timeIntervalSince($0.lowerBound) },
            23 * 3600
        )
    }

    func testRangeAcrossAutumnDSTIs25Hours() {
        // 2026-10-25: Oslo stiller tilbake, dagen er 25 timer.
        let range = DayWindow.range(
            forDay: date(2026, 10, 25, 12, 0), from: nil, calendar: calendar
        )
        XCTAssertEqual(
            range.map { $0.upperBound.timeIntervalSince($0.lowerBound) },
            25 * 3600
        )
    }

    // MARK: - DayWindow.didRollOver

    func testDidRollOverAcrossMidnight() {
        XCTAssertTrue(DayWindow.didRollOver(
            from: date(2026, 7, 28, 23, 59, 59),
            to: date(2026, 7, 29, 0, 0, 1),
            calendar: calendar
        ))
    }

    func testDidRollOverIsFalseWithinSameDay() {
        XCTAssertFalse(DayWindow.didRollOver(
            from: date(2026, 7, 28, 0, 0, 1),
            to: date(2026, 7, 28, 23, 59, 59),
            calendar: calendar
        ))
    }

    func testDidRollOverBackwardsCountsAsRollOver() {
        // Klokkeflytt bakover over midnatt er også et dagsbytte.
        XCTAssertTrue(DayWindow.didRollOver(
            from: date(2026, 7, 29, 0, 30),
            to: date(2026, 7, 28, 23, 30),
            calendar: calendar
        ))
    }

    // MARK: - DaySelectionModel

    @MainActor
    func testStepClampsToOffsetRange() {
        let model = DaySelectionModel(
            clock: { self.date(2026, 7, 28, 13, 0) }, calendar: calendar
        )
        model.step(-100)
        XCTAssertEqual(model.offset, DaySelectionModel.offsetRange.lowerBound)
        XCTAssertFalse(model.canStepBack)
        XCTAssertTrue(model.canStepForward)

        model.step(200)
        XCTAssertEqual(model.offset, DaySelectionModel.offsetRange.upperBound)
        XCTAssertFalse(model.canStepForward)
        XCTAssertTrue(model.canStepBack)
    }

    @MainActor
    func testSelectedDateFollowsOffset() {
        let model = DaySelectionModel(
            clock: { self.date(2026, 7, 28, 13, 0) }, calendar: calendar
        )
        XCTAssertTrue(model.isToday)
        model.step(2)
        XCTAssertFalse(model.isToday)
        XCTAssertEqual(model.selectedDate, date(2026, 7, 30))
        model.reset()
        XCTAssertTrue(model.isToday)
        XCTAssertEqual(model.selectedDate, date(2026, 7, 28))
    }

    @MainActor
    func testUpdateIsNoOpWithinSameDay() {
        let model = DaySelectionModel(
            clock: { self.date(2026, 7, 28, 13, 0) }, calendar: calendar
        )
        model.step(3)
        XCTAssertFalse(model.update(now: date(2026, 7, 28, 23, 59, 59)))
        XCTAssertEqual(model.offset, 3, "ingen rullering → offset urørt")
    }

    @MainActor
    func testUpdateRollsOverAndResetsOffset() {
        let model = DaySelectionModel(
            clock: { self.date(2026, 7, 28, 23, 59) }, calendar: calendar
        )
        model.step(5)
        XCTAssertTrue(model.update(now: date(2026, 7, 29, 0, 0, 1)))
        XCTAssertEqual(model.today, date(2026, 7, 29))
        XCTAssertEqual(model.offset, 0, "midnattsrullering nullstiller dagvalget")
        XCTAssertTrue(model.isToday)
    }

    @MainActor
    func testUpdateAcrossTimeZoneStyleJumpRollsOver() {
        // Klokkeflytt (NSSystemClockDidChange) til en annen dag → rullering.
        let model = DaySelectionModel(
            clock: { self.date(2026, 7, 28, 13, 0) }, calendar: calendar
        )
        XCTAssertTrue(model.update(now: date(2026, 8, 3, 9, 0)))
        XCTAssertEqual(model.today, date(2026, 8, 3))
    }
}
