import XCTest
@testable import Mundilfare

/// Skiven er ADAPTIV — full sirkel = hendelsens totale varighet.
final class DialGeometryTests: XCTestCase {
    // MARK: - Adaptiv kilevinkel

    func testHalfRemainingIsHalfCircle() {
        XCTAssertEqual(
            DialGeometry.wedgeDegrees(remainingSeconds: 60 * 60, totalSeconds: 120 * 60),
            180, accuracy: 0.0001
        )
    }

    func testQuarterRemainingIs90Degrees() {
        // 120-min hendelse med 30 min igjen → kvart sirkel.
        XCTAssertEqual(
            DialGeometry.wedgeDegrees(remainingSeconds: 30 * 60, totalSeconds: 120 * 60),
            90, accuracy: 0.0001
        )
    }

    func testFullRemainingIsFullCircleForAnyDuration() {
        for minutes in [5.0, 30, 60, 120, 480] {
            XCTAssertEqual(
                DialGeometry.wedgeDegrees(
                    remainingSeconds: minutes * 60, totalSeconds: minutes * 60
                ),
                360, accuracy: 0.0001,
                "\(minutes) min hendelse ved start skal være full sirkel"
            )
        }
    }

    func testShortEventScalesToOwnDuration() {
        // 30-min hendelse med 15 igjen → halv sirkel (før: 90° på 60-skalaen).
        XCTAssertEqual(
            DialGeometry.wedgeDegrees(remainingSeconds: 15 * 60, totalSeconds: 30 * 60),
            180, accuracy: 0.0001
        )
    }

    func testZeroRemainingIsZeroDegrees() {
        XCTAssertEqual(
            DialGeometry.wedgeDegrees(remainingSeconds: 0, totalSeconds: 3600),
            0, accuracy: 0.0001
        )
    }

    func testNegativeRemainingClampsToZero() {
        XCTAssertEqual(
            DialGeometry.wedgeDegrees(remainingSeconds: -30, totalSeconds: 3600),
            0, accuracy: 0.0001
        )
    }

    func testRemainingBeyondTotalClampsToFullCircle() {
        // Kalenderredigering kan gi remaining > total et øyeblikk.
        XCTAssertEqual(
            DialGeometry.wedgeDegrees(remainingSeconds: 90 * 60, totalSeconds: 60 * 60),
            360, accuracy: 0.0001
        )
    }

    func testInvalidTotalIsZeroDegrees() {
        XCTAssertEqual(DialGeometry.wedgeDegrees(remainingSeconds: 600, totalSeconds: 0), 0)
        XCTAssertEqual(DialGeometry.wedgeDegrees(remainingSeconds: 600, totalSeconds: -60), 0)
    }

    // MARK: - Tallskala (pene steg)

    private func scale(minutes: Double) -> DialGeometry.Scale {
        DialGeometry.scale(totalSeconds: minutes * 60)
    }

    func testSixtyMinutesKeepsClassicScale() {
        // 60-min hendelse skal gjenskape designets skala: 5–55 + 60 øverst.
        let s = scale(minutes: 60)
        XCTAssertEqual(s.stepMinutes, 5)
        XCTAssertEqual(s.markMinutes, [5, 10, 15, 20, 25, 30, 35, 40, 45, 50, 55, 60])
    }

    func testThirtyMinutesUsesTwoStepWithTopThirty() {
        let s = scale(minutes: 30)
        XCTAssertEqual(s.stepMinutes, 2)
        XCTAssertEqual(s.topMinutes, 30)
        XCTAssertEqual(s.markMinutes.count, 15)
    }

    func testFortyFiveMinutesUsesFiveStep() {
        let s = scale(minutes: 45)
        XCTAssertEqual(s.stepMinutes, 5)
        XCTAssertEqual(s.topMinutes, 45)
        XCTAssertEqual(s.markMinutes, [5, 10, 15, 20, 25, 30, 35, 40, 45])
    }

    func testNinetyMinutesUsesTenStep() {
        let s = scale(minutes: 90)
        XCTAssertEqual(s.stepMinutes, 10)
        XCTAssertEqual(s.topMinutes, 90)
    }

    func testHundredTwentyMinutesUsesTenStepTwelveMarks() {
        let s = scale(minutes: 120)
        XCTAssertEqual(s.stepMinutes, 10)
        XCTAssertEqual(s.markMinutes.count, 12)
        XCTAssertEqual(s.topMinutes, 120)
    }

    func testEightHoursUsesSixtyStep() {
        let s = scale(minutes: 480)
        XCTAssertEqual(s.stepMinutes, 60)
        XCTAssertEqual(s.topMinutes, 480)
        XCTAssertEqual(s.markMinutes.count, 8)
    }

    func testVeryShortEventGetsOneMinuteMarks() {
        let s = scale(minutes: 5)
        XCTAssertEqual(s.stepMinutes, 1)
        XCTAssertEqual(s.markMinutes, [1, 2, 3, 4, 5])
    }

    func testCrookedDurationDropsMarkCrowdingTheTop() {
        // 25 min med 2-steg: 24 ville klemt seg inntil topp-tallet → droppes.
        let s = scale(minutes: 25)
        XCTAssertEqual(s.topMinutes, 25)
        XCTAssertFalse(s.markMinutes.contains(24))
        XCTAssertEqual(s.markMinutes.count, 12)
    }

    func testCrookedDurationsAlwaysGiveReadableScales() {
        for minutes in [7.0, 25, 37, 45, 55, 97, 137, 200, 300, 600] {
            let s = scale(minutes: minutes)
            XCTAssertEqual(s.topMinutes, minutes, "toppen skal alltid være totalen")
            XCTAssertEqual(
                s.markMinutes, s.markMinutes.sorted(),
                "merkene skal være stigende (\(minutes) min)"
            )
            XCTAssertEqual(
                Set(s.markMinutes).count, s.markMinutes.count,
                "ingen duplikatmerker (\(minutes) min)"
            )
            XCTAssertGreaterThanOrEqual(s.markMinutes.count, 4, "\(minutes) min: for få merker")
            XCTAssertLessThanOrEqual(s.markMinutes.count, 16, "\(minutes) min: for mange merker")
            if let firstGap = s.markMinutes.first, s.markMinutes.count > 1 {
                XCTAssertEqual(firstGap, s.stepMinutes, accuracy: 0.0001)
            }
        }
    }

    // MARK: - Skivetall-formatering

    func testNumeralTextDropsTrailingZero() {
        XCTAssertEqual(DialGeometry.numeralText(minutes: 30), "30")
        XCTAssertEqual(DialGeometry.numeralText(minutes: 480), "480")
        XCTAssertEqual(DialGeometry.numeralText(minutes: 12.5), "12.5")
    }
}
