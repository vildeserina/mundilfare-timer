import XCTest
@testable import Mundilfare

/// Enhetstester for `DayLabel.format` — dagnavigasjonens dato-label (nb).
final class DayLabelTests: XCTestCase {
    private var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Oslo")!
        return c
    }()

    /// Referansedag: torsdag 2026-07-30.
    private lazy var today: Date = date(2026, 7, 30)

    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day))!
    }

    private func label(_ d: Date) -> String {
        DayLabel.format(date: d, today: today, calendar: calendar)
    }

    func testToday() {
        XCTAssertEqual(label(date(2026, 7, 30)), "I dag")
    }

    func testTomorrow() {
        XCTAssertEqual(label(date(2026, 7, 31)), "I morgen")
    }

    func testYesterday() {
        XCTAssertEqual(label(date(2026, 7, 29)), "I går")
    }

    func testOtherDayIsWeekdayAndDate() {
        // Lørdag 1. august 2026 — nb: liten forbokstav, «d. MMMM».
        XCTAssertEqual(label(date(2026, 8, 1)), "lørdag 1. august")
    }

    func testAcrossNewYear() {
        XCTAssertEqual(label(date(2027, 1, 1)), "fredag 1. januar")
    }
}
