import XCTest
@testable import Mundilfare

final class RemainingLabelTests: XCTestCase {
    // MARK: - Minuttformat (> 90 s)

    func testWholeHourShowsMinutes() {
        XCTAssertEqual(RemainingLabel.format(remaining: 3600), "60 min")
    }

    func testMinutesRoundUp() {
        // 19:01 gjenstående → «20 min» (samme konvensjon som remainingMinutesLabel).
        XCTAssertEqual(RemainingLabel.format(remaining: 19 * 60 + 1), "20 min")
    }

    func testJustAboveBoundaryShowsTwoMinutes() {
        XCTAssertEqual(RemainingLabel.format(remaining: 91), "2 min")
    }

    func testFractionalJustAboveBoundaryShowsTwoMinutes() {
        XCTAssertEqual(RemainingLabel.format(remaining: 90.4), "2 min")
    }

    // MARK: - Klokkeformat (≤ 90 s)

    func testBoundaryExactlyNinetyShowsClock() {
        XCTAssertEqual(RemainingLabel.format(remaining: 90), "1:30")
    }

    func testFractionalJustBelowBoundaryCeilsToNinety() {
        // 89.6 s → «1:30», ikke «1:29» — og aldri tilbake til «2 min».
        XCTAssertEqual(RemainingLabel.format(remaining: 89.6), "1:30")
    }

    func testEightyNineSeconds() {
        XCTAssertEqual(RemainingLabel.format(remaining: 89), "1:29")
    }

    func testSixtySeconds() {
        XCTAssertEqual(RemainingLabel.format(remaining: 60), "1:00")
    }

    func testSingleDigitSecondsArePadded() {
        XCTAssertEqual(RemainingLabel.format(remaining: 9), "0:09")
    }

    func testOneSecond() {
        XCTAssertEqual(RemainingLabel.format(remaining: 1), "0:01")
    }

    func testFractionalSecondStillShowsOne() {
        // «0:01» står helt til hendelsen faktisk er ferdig.
        XCTAssertEqual(RemainingLabel.format(remaining: 0.4), "0:01")
    }

    // MARK: - Defensivt (raden er uansett filtrert bort)

    func testZeroIsSafe() {
        XCTAssertEqual(RemainingLabel.format(remaining: 0), "0:00")
    }

    func testNegativeIsSafe() {
        XCTAssertEqual(RemainingLabel.format(remaining: -5), "0:00")
        XCTAssertEqual(RemainingLabel.format(remaining: -100_000), "0:00")
    }

    // MARK: - Formatet krysser grensen én gang

    /// En synkende tick-sekvens (0.5 s-steg over grensen) skal bytte fra
    /// «X min» til `m:ss` nøyaktig én gang og aldri hoppe tilbake.
    func testFormatNeverFlipsBackToMinutes() {
        var hasSeenClock = false
        var remaining = 95.3
        while remaining > -1 {
            let label = RemainingLabel.format(remaining: remaining)
            let isClock = label.contains(":")
            if hasSeenClock {
                XCTAssertTrue(isClock, "hoppet tilbake til minuttformat ved \(remaining) s")
            }
            hasSeenClock = hasSeenClock || isClock
            remaining -= 0.5
        }
        XCTAssertTrue(hasSeenClock)
    }
}
