import AppKit
import SwiftUI

/// Alle designtokens. Én kilde til sannhet — views gjenoppfinner aldri
/// farger, typografi eller mål selv.
enum DesignTokens {
    // MARK: - Flater

    /// Panelgrunnfargen. Brukt som TINT-lag over blurbakgrunnen
    /// (`BlurBackground`), ikke lenger som heldekkende fill.
    static let panelBackground = Color(hex: 0x111214)
    /// Tintens rå sRGB-komponenter (= `panelBackground`, `#111214`) — eksponert
    /// som tall fordi `Color` ikke kan leses tilbake rent i kontrasttestene.
    static let panelTintRGB: (red: Double, green: Double, blue: Double) =
        (0x11 / 255.0, 0x12 / 255.0, 0x14 / 255.0)
    /// Tintens opasitet over blurlaget. Kalibrert til 0.80 (toppen av godkjent
    /// 65–80 %): i VERSTE FALL — helt hvit skjerm bak panelet og null bidrag
    /// fra blurmaterialet — blir komposittflaten ≈ `#414143`, som gir
    /// primærtekst ≈ 9.4:1 og sekundærtekst ≈ 3.3:1 (krav: 4.5:1 / 3:1).
    /// I praksis mørkner `.hudWindow`-materialet flaten ytterligere.
    /// Verifisert i `ContrastTests`.
    static let panelTintOpacity: Double = 0.80
    /// Tint-laget slik det legges over `BlurBackground`.
    static var panelTint: Color { panelBackground.opacity(panelTintOpacity) }
    /// Hjørneradius på panelet.
    static let panelRadius: CGFloat = 24
    /// Padding fra panelkant til innhold.
    static let panelPadding: CGFloat = 22
    /// Panelets faste bredde (designet er 400 pt bred).
    static let panelWidth: CGFloat = 400
    /// Skiveflate (urskiven).
    static let dialFace = Color(hex: 0x1B1D21)
    /// Skillelinjer mellom rader.
    static let divider = Color(hex: 0x23262B)
    /// Flate bak «Neste»-rader.
    static let nextSurface = Color(hex: 0x17181C)

    // MARK: - Tekstfarger

    /// Primærtekst (titler).
    static let textPrimary = Color(hex: 0xF5F6F7)
    /// Sekundærtekst (tidsrom, statustekst).
    static let textSecondary = Color(hex: 0x8E939B)
    /// Tekst i «Neste»-rader.
    static let nextText = Color(hex: 0xC6CAD1)

    // MARK: - Signal og bar

    /// Signalrød: kilen og senterprikken i skiven.
    static let signalRed = Color(hex: 0xE8452F)
    /// Sporet (ufylt del) av fremdriftsbaren.
    static let barTrack = Color(hex: 0x24262B)
    /// Fremdriftsbarens høyde.
    static let barHeight: CGFloat = 8

    // MARK: - Urgency

    /// Stoppfarger for urgency-interpolasjonen (kile, bar-fyll, nedtellingslabel).
    /// Interpoleres i HSB på **andel gjenstående** av total varighet — se
    /// `UrgencyColor`. Alle stopp ligger i et lyshetsbånd som gir ≥ 3:1
    /// (flater) og ≥ 4.5:1 (lightened label) mot `urgencyReferenceSurfaceRGB`;
    /// låst i `UrgencyColorTests`.
    ///
    /// - 100 % igjen → grønn `#57B282` (samme lyshetsklasse som designets
    ///   lightened grønn)
    /// - 50 % → gulgrønn `#A5C24E`
    /// - 30 % → gul `#DBBC3D`
    /// - 15 % → oransje `#E67D33`
    /// - 0 % → signalrød `#E8452F` (== `signalRed`)
    static let urgencyStops: [(fraction: Double, color: MundilfareEvent.CalendarColor)] = [
        (1.00, .init(hex: 0x57B282)),
        (0.50, .init(hex: 0xA5C24E)),
        (0.30, .init(hex: 0xDBBC3D)),
        (0.15, .init(hex: 0xE67D33)),
        (0.00, .init(hex: 0xE8452F)),
    ]

    /// Referanseflaten urgency-kontrasten måles mot: `#212123` — panelflaten
    /// slik den faktisk komponeres (tint @ 0.80 over `.hudWindow`-materialet,
    /// målt over ren hvit). Skivens flate (`#1B1D21`) og den rene
    /// tinten er mørkere, så dette er den strengeste av de reelle flatene.
    /// NB: mot det ANALYTISKE verste fall (tint alene over hvit, `#414143`,
    /// null materialbidrag) klarer ikke signalrød `#E8452F` 3:1 (2.6:1) — det
    /// endepunktet er låst av design, så kravflaten er den målte kompositten.
    static let urgencyReferenceSurfaceRGB: (red: Double, green: Double, blue: Double) =
        (0x21 / 255.0, 0x21 / 255.0, 0x23 / 255.0)

    // MARK: - Skiven

    /// Skivens diameter.
    static let dialSize: CGFloat = 108
    /// Småticks (minuttmarkeringer).
    static let dialTickMinor = Color(hex: 0x3D4147)
    /// Hovedticks (5-minuttsmarkeringer).
    static let dialTickMajor = Color(hex: 0x7A8087)
    /// Minuttall 5–55.
    static let dialNumeral = Color(hex: 0x8E939B)
    /// «60» øverst — fremhevet.
    static let dialNumeralTop = Color(hex: 0xF5F6F7)

    // MARK: - Diverse mål

    /// Fargeprikken foran tittelen.
    static let eventDotSize: CGFloat = 10
    /// Fallback når hendelsen mangler kalenderfarge — dempet grå, samme som sekundærtekst.
    static let fallbackCalendarColor = MundilfareEvent.CalendarColor(
        red: 0x8E / 255.0, green: 0x93 / 255.0, blue: 0x9B / 255.0
    )

    // MARK: - Må-gjøre

    /// Checkbox-glyfens punktstørrelse (`square` / `checkmark.square.fill`).
    static let mustDoCheckSize: CGFloat = 15
    /// Checkboxen i ro (ikke fullført): litt lysere enn sekundærteksten, så
    /// den leses som en handling og ikke som dempet metadata.
    static let mustDoCheckbox = Color(hex: 0x7A8087)
    /// Fullført punkt: dempet sekundærfarge på både glyf, tekst og
    /// gjennomstreking — samme dempingsklasse som tidsrommene i radene.
    static let mustDoDone = textSecondary

    // MARK: - Typografi

    /// Inter der den finnes, ellers SF Pro (system) — samme størrelser og vekter.
    /// Designet er tegnet i Inter; SF Pro er godkjent fallback (implementation-v1).
    static func font(size: CGFloat, weight: Font.Weight) -> Font {
        if interIsAvailable {
            return .custom("Inter", size: size).weight(weight)
        }
        return .system(size: size, weight: weight)
    }

    /// Hendelsestittel: 15/600.
    static var titleFont: Font { font(size: 15, weight: .semibold) }
    /// Tidsrom: 13/400 — brukes med `.monospacedDigit()` for tabulære tall.
    static var timeFont: Font { font(size: 13, weight: .regular) }
    /// «X min»-label: 13/600.
    static var minLabelFont: Font { font(size: 13, weight: .semibold) }
    /// «NESTE»-overskrift: 11/600 med 0.08em tracking.
    static var nextHeaderFont: Font { font(size: 11, weight: .semibold) }
    /// Tracking for «NESTE» (0.08em ved 11 px).
    static let nextHeaderTracking: CGFloat = 11 * 0.08
    /// Tekst i NESTE-piller: 13/400 (tid bruker `.monospacedDigit()`) —
    /// samme størrelse som tidsrommene i radene; 14 ga trunkert fasit-tittel.
    static var nextPillFont: Font { font(size: 13, weight: .regular) }
    /// Hjørneradius på NESTE-pillene.
    static let nextPillRadius: CGFloat = 10
    /// Må-gjøre-tekst: 13/400 — samme lesestørrelse som NESTE-pillene.
    static var mustDoTextFont: Font { font(size: 13, weight: .regular) }

    private static let interIsAvailable: Bool = NSFont(name: "Inter", size: 13) != nil
}

// MARK: - Ren fargelogikk (testbar uten UI)

extension MundilfareEvent.CalendarColor {
    /// `CalendarColor(hex: 0xE8452F)` — sRGB, alfa 1.
    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255.0,
            green: Double((hex >> 8) & 0xFF) / 255.0,
            blue: Double(hex & 0xFF) / 255.0
        )
    }

    /// Lysere label-variant av kalenderfargen, til «X min»-labelen.
    ///
    /// Fasit-referanse: grønn `#3E9B6B` → `#57B282`. Formelen (HSB: metning × 0.85,
    /// lysstyrke × 1.15, begge clampet) treffer den referansen tilnærmet eksakt.
    var lightened: MundilfareEvent.CalendarColor {
        let (h, s, b) = hsb
        return Self.fromHSB(
            hue: h,
            saturation: min(1, max(0, s * 0.85)),
            brightness: min(1, b * 1.15),
            alpha: alpha
        )
    }

    /// RGB → HSB (alle komponenter 0–1).
    var hsb: (hue: Double, saturation: Double, brightness: Double) {
        let maxC = max(red, green, blue)
        let minC = min(red, green, blue)
        let delta = maxC - minC

        let brightness = maxC
        let saturation = maxC == 0 ? 0 : delta / maxC

        var hue: Double = 0
        if delta > 0 {
            if maxC == red {
                hue = (green - blue) / delta
            } else if maxC == green {
                hue = 2 + (blue - red) / delta
            } else {
                hue = 4 + (red - green) / delta
            }
            hue /= 6
            if hue < 0 { hue += 1 }
        }
        return (hue, saturation, brightness)
    }

    /// HSB → RGB (alle komponenter 0–1).
    static func fromHSB(
        hue: Double, saturation: Double, brightness: Double, alpha: Double = 1
    ) -> Self {
        guard saturation > 0 else {
            return Self(red: brightness, green: brightness, blue: brightness, alpha: alpha)
        }
        let h = (hue.truncatingRemainder(dividingBy: 1) + 1)
            .truncatingRemainder(dividingBy: 1) * 6
        let i = Int(h)
        let f = h - Double(i)
        let p = brightness * (1 - saturation)
        let q = brightness * (1 - saturation * f)
        let t = brightness * (1 - saturation * (1 - f))

        let (r, g, b): (Double, Double, Double) = switch i {
        case 0: (brightness, t, p)
        case 1: (q, brightness, p)
        case 2: (p, brightness, t)
        case 3: (p, q, brightness)
        case 4: (t, p, brightness)
        default: (brightness, p, q)
        }
        return Self(red: r, green: g, blue: b, alpha: alpha)
    }
}

// MARK: - SwiftUI-hjelpere

extension Color {
    /// `Color(hex: 0x111214)` — sRGB, alfa 1.
    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255.0,
            green: Double((hex >> 8) & 0xFF) / 255.0,
            blue: Double(hex & 0xFF) / 255.0,
            opacity: 1
        )
    }

    init(_ calendarColor: MundilfareEvent.CalendarColor) {
        self.init(
            .sRGB,
            red: calendarColor.red,
            green: calendarColor.green,
            blue: calendarColor.blue,
            opacity: calendarColor.alpha
        )
    }
}
