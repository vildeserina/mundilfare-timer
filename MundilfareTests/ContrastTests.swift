import XCTest
@testable import Mundilfare

/// Blurbakgrunnen fjernet den heldekkende panelfargen — lesbarheten
/// hviler nå på tint-laget. Disse testene låser kalibreringen: tinten over en
/// HELT HVIT bakgrunn (verste fall — blurmaterialet regnes som null bidrag)
/// skal fortsatt gi WCAG AA-kontrast for tekstfargene.
final class ContrastTests: XCTestCase {
    /// WCAG 2.x: sRGB-kanal → lineær komponent.
    private func linear(_ channel: Double) -> Double {
        channel <= 0.03928 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
    }

    /// WCAG 2.x relativ luminans.
    private func luminance(red: Double, green: Double, blue: Double) -> Double {
        0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }

    private func contrastRatio(_ l1: Double, _ l2: Double) -> Double {
        (max(l1, l2) + 0.05) / (min(l1, l2) + 0.05)
    }

    /// Effektiv flate i verste fall: tinten alfa-blandet over ren hvit.
    private var worstCaseSurfaceLuminance: Double {
        let a = DesignTokens.panelTintOpacity
        let tint = DesignTokens.panelTintRGB
        return luminance(
            red: a * tint.red + (1 - a),
            green: a * tint.green + (1 - a),
            blue: a * tint.blue + (1 - a)
        )
    }

    func testTintOpacityWithinApprovedRange() {
        // Designbeslutning 28.07: 65–80 % — utenfor dette er en ny beslutning.
        XCTAssertGreaterThanOrEqual(DesignTokens.panelTintOpacity, 0.65)
        XCTAssertLessThanOrEqual(DesignTokens.panelTintOpacity, 0.80)
    }

    /// Primærtekst `#F5F6F7` ≥ 4.5:1 mot verste-fall-flaten.
    func testPrimaryTextKeepsAAContrastOverWhite() {
        let text = luminance(red: 0xF5 / 255.0, green: 0xF6 / 255.0, blue: 0xF7 / 255.0)
        let ratio = contrastRatio(text, worstCaseSurfaceLuminance)
        XCTAssertGreaterThanOrEqual(ratio, 4.5, "primærtekst målt til \(ratio):1")
    }

    /// Sekundærtekst `#8E939B` ≥ 3:1 mot verste-fall-flaten.
    func testSecondaryTextKeepsContrastOverWhite() {
        let text = luminance(red: 0x8E / 255.0, green: 0x93 / 255.0, blue: 0x9B / 255.0)
        let ratio = contrastRatio(text, worstCaseSurfaceLuminance)
        XCTAssertGreaterThanOrEqual(ratio, 3.0, "sekundærtekst målt til \(ratio):1")
    }

    // MARK: - Kalenderfarge-prikken

    /// Pilleflaten `#17181C` er opak — prikken ligger rett på den, uten
    /// blur- eller tint-lag imellom, så dette er den faktiske bakgrunnen.
    private var pillSurfaceLuminance: Double {
        luminance(red: 0x17 / 255.0, green: 0x18 / 255.0, blue: 0x1C / 255.0)
    }

    private func luminance(of color: MundilfareEvent.CalendarColor) -> Double {
        luminance(red: color.red, green: color.green, blue: color.blue)
    }

    /// WCAG 1.4.11 «Non-text Contrast»: et grafisk objekt du må kunne skille
    /// for å forstå UI-et krever 3:1. Prikken ER informasjonen — skiller den
    /// seg ikke fra flaten, forteller den deg ingenting.
    func testCalendarDotsKeepNonTextContrastOnPill() {
        // Designets to kalenderfarger + fallbacken for kalendere uten farge.
        let cases: [(String, MundilfareEvent.CalendarColor)] = [
            ("fasit-grønn", MundilfareEvent.CalendarColor(red: 0.24, green: 0.61, blue: 0.42)),
            ("fasit-blå", MundilfareEvent.CalendarColor(red: 0.30, green: 0.50, blue: 0.87)),
            ("fallback", DesignTokens.fallbackCalendarColor),
        ]
        for (name, raw) in cases {
            let ratio = contrastRatio(luminance(of: raw.lightened), pillSurfaceLuminance)
            XCTAssertGreaterThanOrEqual(
                ratio, 3.0, "\(name) som prikk målt til \(ratio):1 mot pilleflaten"
            )
        }
    }

    /// `lightened` skal alltid løfte fargen — den er korreksjonen som gjør
    /// EventKits hvitbakgrunn-kalibrerte farger lesbare på mørkt.
    func testLightenedRaisesLuminance() {
        let cases: [MundilfareEvent.CalendarColor] = [
            MundilfareEvent.CalendarColor(red: 0.24, green: 0.61, blue: 0.42),
            MundilfareEvent.CalendarColor(red: 0.30, green: 0.50, blue: 0.87),
            MundilfareEvent.CalendarColor(hex: 0x7B3FA0), // mørk lilla, typisk kalenderfarge
            DesignTokens.fallbackCalendarColor,
        ]
        for raw in cases {
            XCTAssertGreaterThan(
                luminance(of: raw.lightened), luminance(of: raw),
                "lightened skal løfte, ikke senke"
            )
        }
    }

    /// Kjent grense, låst med vilje: `lightened` skalerer lysstyrken
    /// multiplikativt, så en nesten svart kalenderfarge blir fortsatt nesten
    /// svart. Ingen realistisk Google-palettfarge ligger der, men om noen en
    /// dag setter en, er dette stedet som forklarer hvorfor prikken forsvant.
    func testVeryDarkCalendarColorStaysBelowContrastFloor() {
        let nearBlack = MundilfareEvent.CalendarColor(hex: 0x0A0A0A)
        let ratio = contrastRatio(luminance(of: nearBlack.lightened), pillSurfaceLuminance)
        XCTAssertLessThan(ratio, 3.0, "dokumentert grense, ikke en regresjon")
    }
}
