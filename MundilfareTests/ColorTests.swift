import XCTest
@testable import Mundilfare

final class ColorTests: XCTestCase {
    private func color(_ hex: UInt32) -> MundilfareEvent.CalendarColor {
        MundilfareEvent.CalendarColor(
            red: Double((hex >> 16) & 0xFF) / 255.0,
            green: Double((hex >> 8) & 0xFF) / 255.0,
            blue: Double(hex & 0xFF) / 255.0
        )
    }

    /// Fasit: grønn `#3E9B6B` skal lysnes til noe nær `#57B282`.
    func testGreenLightensTowardReferenceLabelColor() {
        let lightened = color(0x3E9B6B).lightened
        let target = color(0x57B282)
        let tolerance = 0.03 // ± ~8 av 255 per kanal
        XCTAssertEqual(lightened.red, target.red, accuracy: tolerance)
        XCTAssertEqual(lightened.green, target.green, accuracy: tolerance)
        XCTAssertEqual(lightened.blue, target.blue, accuracy: tolerance)
    }

    /// Lysning skal gjøre fargen lysere og mindre mettet — også for blå.
    func testLighteningIncreasesBrightnessAndReducesSaturation() {
        let original = color(0x4C7FDF)
        let lightened = original.lightened
        XCTAssertGreaterThan(lightened.hsb.brightness, original.hsb.brightness - 0.0001)
        XCTAssertLessThan(lightened.hsb.saturation, original.hsb.saturation)
        // Fargetonen skal bevares.
        XCTAssertEqual(lightened.hsb.hue, original.hsb.hue, accuracy: 0.01)
    }

    /// HSB-rundturen skal være tapsfri innen numerisk presisjon.
    func testHSBRoundTrip() {
        for hex: UInt32 in [0x3E9B6B, 0x4C7FDF, 0xE8452F, 0x111214, 0xF5F6F7] {
            let original = color(hex)
            let (h, s, b) = original.hsb
            let roundTripped = MundilfareEvent.CalendarColor.fromHSB(
                hue: h, saturation: s, brightness: b
            )
            XCTAssertEqual(roundTripped.red, original.red, accuracy: 0.0001)
            XCTAssertEqual(roundTripped.green, original.green, accuracy: 0.0001)
            XCTAssertEqual(roundTripped.blue, original.blue, accuracy: 0.0001)
        }
    }

    /// Gråtoner (metning 0) skal ikke krasje eller endre fargetone.
    func testGrayscaleLightening() {
        let gray = MundilfareEvent.CalendarColor(red: 0.5, green: 0.5, blue: 0.5)
        let lightened = gray.lightened
        XCTAssertEqual(lightened.red, lightened.green, accuracy: 0.0001)
        XCTAssertEqual(lightened.green, lightened.blue, accuracy: 0.0001)
        XCTAssertGreaterThan(lightened.red, gray.red)
    }
}
