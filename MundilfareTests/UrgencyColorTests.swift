import XCTest
@testable import Mundilfare

/// Urgency-fargen for kile/bar/label. Låser endepunktene, det røde
/// gulvet, monotoni mot rød og lyshetsbåndet (kontrast mot referanseflaten).
final class UrgencyColorTests: XCTestCase {
    private typealias CalColor = MundilfareEvent.CalendarColor

    /// Stor nok gjenstående tid til at det røde gulvet aldri slår inn.
    private let farFromFloor: TimeInterval = 10 * 3600

    private func assertEqualColor(
        _ actual: CalColor, hex: UInt32, accuracy: Double = 1.0 / 255.0,
        _ message: String = "", file: StaticString = #filePath, line: UInt = #line
    ) {
        let expected = CalColor(hex: hex)
        XCTAssertEqual(actual.red, expected.red, accuracy: accuracy, message, file: file, line: line)
        XCTAssertEqual(actual.green, expected.green, accuracy: accuracy, message, file: file, line: line)
        XCTAssertEqual(actual.blue, expected.blue, accuracy: accuracy, message, file: file, line: line)
    }

    // MARK: - Endepunkter og stopp

    func testFullFractionIsGreenStop() {
        let color = UrgencyColor.base(fractionRemaining: 1.0, remainingSeconds: farFromFloor)
        assertEqualColor(color, hex: 0x57B282)
    }

    func testZeroFractionIsSignalRed() {
        let color = UrgencyColor.base(fractionRemaining: 0, remainingSeconds: 0)
        assertEqualColor(color, hex: 0xE8452F)
    }

    func testIntermediateStopsAreHitExactly() {
        assertEqualColor(
            UrgencyColor.base(fractionRemaining: 0.50, remainingSeconds: farFromFloor),
            hex: 0xA5C24E, "50 % → gulgrønn"
        )
        assertEqualColor(
            UrgencyColor.base(fractionRemaining: 0.30, remainingSeconds: farFromFloor),
            hex: 0xDBBC3D, "30 % → gul"
        )
        assertEqualColor(
            UrgencyColor.base(fractionRemaining: 0.15, remainingSeconds: farFromFloor),
            hex: 0xE67D33, "15 % → oransje"
        )
    }

    func testFractionOutsideRangeClamps() {
        assertEqualColor(
            UrgencyColor.base(fractionRemaining: 1.4, remainingSeconds: farFromFloor),
            hex: 0x57B282, "over 1 clamper til grønn"
        )
        assertEqualColor(
            UrgencyColor.base(fractionRemaining: -0.2, remainingSeconds: farFromFloor),
            hex: 0xE8452F, "under 0 clamper til rød"
        )
    }

    // MARK: - Monotoni

    func testHueMovesMonotonicallyTowardRedAsFractionShrinks() {
        var previousHue = Double.infinity
        for step in 0...200 {
            let fraction = 1.0 - Double(step) / 200.0
            let hue = UrgencyColor.base(
                fractionRemaining: fraction, remainingSeconds: farFromFloor
            ).hsb.hue
            XCTAssertLessThanOrEqual(
                hue, previousHue + 0.0001,
                "hue skal aldri gli tilbake mot grønn (fraction \(fraction))"
            )
            previousHue = hue
        }
    }

    func testColorNeverMovesBackTowardGreenDuringAnEvent() {
        // 61-min hendelse fulgt sekund for sekund gjennom gulvet: hue synker hele veien.
        let total: TimeInterval = 61 * 60
        var previousHue = Double.infinity
        for elapsed in stride(from: 0.0, through: total, by: 10) {
            let remaining = total - elapsed
            let hue = UrgencyColor.base(
                fractionRemaining: remaining / total, remainingSeconds: remaining
            ).hsb.hue
            XCTAssertLessThanOrEqual(hue, previousHue + 0.0001, "ved \(Int(remaining)) s igjen")
            previousHue = hue
        }
    }

    // MARK: - Rødt gulv

    /// Hue-grensen for «rød sone»: godt under oransje-stoppet (~25°).
    private let redZoneMaxHue = 15.0 / 360.0

    func testFourMinutesLeftIsRedRegardlessOfDuration() {
        // 61-min hendelse: andel ≈ 6.6 % — uten gulv ville den vært oransjerød.
        let hourEvent = UrgencyColor.base(
            fractionRemaining: 240 / (61 * 60), remainingSeconds: 240
        )
        XCTAssertLessThan(hourEvent.hsb.hue, redZoneMaxHue, "61-min hendelse, 4 min igjen")

        // 3-timers hendelse: andel ≈ 2.2 % — også rød.
        let longEvent = UrgencyColor.base(
            fractionRemaining: 240 / (180 * 60), remainingSeconds: 240
        )
        XCTAssertLessThan(longEvent.hsb.hue, redZoneMaxHue, "180-min hendelse, 4 min igjen")
    }

    func testFloorAppliesEvenWhenFractionIsHigh() {
        // 6-min hendelse med 4 min igjen: andel 67 % (grønnsonen) — gulvet vinner.
        let color = UrgencyColor.base(fractionRemaining: 4.0 / 6.0, remainingSeconds: 240)
        XCTAssertLessThan(color.hsb.hue, redZoneMaxHue)
    }

    func testNinetySecondsOrLessIsDeepestRed() {
        for remaining in [90.0, 45, 10, 1] {
            let color = UrgencyColor.base(fractionRemaining: 0.5, remainingSeconds: remaining)
            assertEqualColor(color, hex: 0xE8452F, "\(remaining) s igjen skal være dypeste rød")
        }
    }

    func testJustAboveFloorIsNotForcedRed() {
        // 301 s igjen av en lang hendelse med 50 % igjen → fortsatt gulgrønn.
        let color = UrgencyColor.base(fractionRemaining: 0.5, remainingSeconds: 301)
        assertEqualColor(color, hex: 0xA5C24E)
    }

    // MARK: - Lyshetsbånd (kontrast mot referanseflaten)

    /// WCAG 2.x: sRGB-kanal → lineær komponent.
    private func linear(_ channel: Double) -> Double {
        channel <= 0.03928 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
    }

    private func luminance(_ color: CalColor) -> Double {
        0.2126 * linear(color.red) + 0.7152 * linear(color.green) + 0.0722 * linear(color.blue)
    }

    private func contrast(_ color: CalColor, againstLuminance surface: Double) -> Double {
        let l = luminance(color)
        return (max(l, surface) + 0.05) / (min(l, surface) + 0.05)
    }

    private var referenceSurfaceLuminance: Double {
        let s = DesignTokens.urgencyReferenceSurfaceRGB
        return 0.2126 * linear(s.red) + 0.7152 * linear(s.green) + 0.0722 * linear(s.blue)
    }

    func testBaseColorsKeepThreeToOneAcrossTheWholeRange() {
        let surface = referenceSurfaceLuminance
        for step in 0...100 {
            let fraction = Double(step) / 100.0
            let color = UrgencyColor.base(
                fractionRemaining: fraction, remainingSeconds: farFromFloor
            )
            let ratio = contrast(color, againstLuminance: surface)
            XCTAssertGreaterThanOrEqual(
                ratio, 3.0, "base ved fraction \(fraction) målt til \(ratio):1"
            )
        }
    }

    func testLabelColorsKeepFourPointFiveToOneAcrossTheWholeRange() {
        let surface = referenceSurfaceLuminance
        for step in 0...100 {
            let fraction = Double(step) / 100.0
            let color = UrgencyColor.label(
                fractionRemaining: fraction, remainingSeconds: farFromFloor
            )
            let ratio = contrast(color, againstLuminance: surface)
            XCTAssertGreaterThanOrEqual(
                ratio, 4.5, "label ved fraction \(fraction) målt til \(ratio):1"
            )
        }
    }

    func testFloorColorsAlsoKeepContrast() {
        let surface = referenceSurfaceLuminance
        for remaining in stride(from: 0.0, through: 300, by: 15) {
            let base = UrgencyColor.base(fractionRemaining: 0.5, remainingSeconds: remaining)
            let label = UrgencyColor.label(fractionRemaining: 0.5, remainingSeconds: remaining)
            XCTAssertGreaterThanOrEqual(contrast(base, againstLuminance: surface), 3.0)
            XCTAssertGreaterThanOrEqual(contrast(label, againstLuminance: surface), 4.5)
        }
    }

    // MARK: - Label-variant

    func testLabelIsLightenedBase() {
        let base = UrgencyColor.base(fractionRemaining: 0.4, remainingSeconds: farFromFloor)
        let label = UrgencyColor.label(fractionRemaining: 0.4, remainingSeconds: farFromFloor)
        let expected = base.lightened
        XCTAssertEqual(label.red, expected.red, accuracy: 0.0001)
        XCTAssertEqual(label.green, expected.green, accuracy: 0.0001)
        XCTAssertEqual(label.blue, expected.blue, accuracy: 0.0001)
    }
}
