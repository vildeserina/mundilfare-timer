import Foundation

/// Urgency-farge for tidselementene (kile, bar-fyll, nedtellingslabel):
/// kontinuerlig grønn → gulgrønn → gul → oransje → rød etter hvor stor andel
/// av hendelsens totale varighet som gjenstår. Ren funksjon — all tid injiseres.
///
/// Regler:
/// - Interpolasjon i **HSB** over stoppene i `DesignTokens.urgencyStops`
///   (aldri naiv RGB-lerp gjennom grumsete brunt). Hue beveger seg monotont
///   mot rød når andelen synker; saturation/brightness følger stoppene og
///   holder alle farger i lyshetsbåndet.
/// - **Rødt gulv:** gjenstående ≤ 5 min → alltid i rød sone, uansett total
///   varighet. Gulvet senker den effektive andelen lineært fra
///   `floorEntryFraction` (ved 5 min) til 0 (ved ≤ 90 s) — ≤ 90 s er dypeste
///   rød (`#E8452F`), også for hendelser som så vidt har startet.
/// - Andel utenfor [0, 1] (klokkedrift, kalenderredigering) clampes.
enum UrgencyColor {
    /// Gulvet slår inn: gjenstående ≤ 300 s er alltid rød sone.
    static let redFloorSeconds: TimeInterval = 300
    /// Dypeste rød: gjenstående ≤ 90 s → nøyaktig rød-endepunktet.
    static let deepRedSeconds: TimeInterval = 90
    /// Effektiv andel ved akkurat 5 min igjen — godt innenfor rød sone
    /// (mellom oransje-stoppet 0.15 og rød 0).
    static let floorEntryFraction: Double = 0.05

    /// Grunnfargen: kile-fill og bar-fill.
    static func base(
        fractionRemaining: Double, remainingSeconds: TimeInterval
    ) -> MundilfareEvent.CalendarColor {
        interpolate(at: effectiveFraction(
            fractionRemaining: fractionRemaining, remainingSeconds: remainingSeconds
        ))
    }

    /// Label-varianten: samme lysning som designets «X min»-label
    /// (`CalendarColor.lightened`) — brukes på nedtellingsteksten.
    static func label(
        fractionRemaining: Double, remainingSeconds: TimeInterval
    ) -> MundilfareEvent.CalendarColor {
        base(fractionRemaining: fractionRemaining, remainingSeconds: remainingSeconds)
            .lightened
    }

    /// Andelen fargen faktisk regnes fra: clampet, og senket av det røde gulvet.
    /// Begge ledd synker monotont med tiden, så fargen glir aldri «tilbake»
    /// mot grønn i løpet av en hendelse.
    static func effectiveFraction(
        fractionRemaining: Double, remainingSeconds: TimeInterval
    ) -> Double {
        let clamped = min(max(fractionRemaining, 0), 1)
        guard remainingSeconds <= redFloorSeconds else { return clamped }
        let aboveDeep = max(remainingSeconds - deepRedSeconds, 0)
        let floorCap = floorEntryFraction * aboveDeep / (redFloorSeconds - deepRedSeconds)
        return min(clamped, floorCap)
    }

    /// Lineær HSB-interpolasjon mellom nabostopp. Alle stopp-huer ligger i
    /// 7°–148° (rød → grønn), så korteste vei er alltid den direkte.
    static func interpolate(at fraction: Double) -> MundilfareEvent.CalendarColor {
        let stops = DesignTokens.urgencyStops
        guard let first = stops.first, let last = stops.last else {
            return DesignTokens.fallbackCalendarColor
        }
        if fraction >= first.fraction { return first.color }
        if fraction <= last.fraction { return last.color }

        for (upper, lower) in zip(stops, stops.dropFirst())
        where fraction <= upper.fraction && fraction >= lower.fraction {
            let span = upper.fraction - lower.fraction
            let t = span > 0 ? (fraction - lower.fraction) / span : 0
            let lo = lower.color.hsb
            let hi = upper.color.hsb
            return .fromHSB(
                hue: lo.hue + (hi.hue - lo.hue) * t,
                saturation: lo.saturation + (hi.saturation - lo.saturation) * t,
                brightness: lo.brightness + (hi.brightness - lo.brightness) * t
            )
        }
        return last.color
    }
}
