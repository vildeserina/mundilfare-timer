import Foundation

/// Ren geometri for den adaptive skiven.
///
/// Full sirkel = hendelsens **totale varighet**, for alle hendelser: kilen
/// starter full ved start og krymper til null ved slutt.
///
/// Vinkelkonvensjon: 0° = kl. 12 (rett opp), positiv retning = **med klokka**.
/// Kilen tegnes fra toppen og med klokka.
enum DialGeometry {
    /// Kilens utstrekning i grader: `remaining/total × 360°`, clampet [0, 360].
    /// - gjenstående ≥ total (kalenderredigering) → 360° (full skive)
    /// - 0 (eller negativ) gjenstående, eller ugyldig total → 0°
    static func wedgeDegrees(
        remainingSeconds: TimeInterval, totalSeconds: TimeInterval
    ) -> Double {
        guard totalSeconds > 0 else { return 0 }
        let fraction = min(max(remainingSeconds / totalSeconds, 0), 1)
        return fraction * 360
    }

    // MARK: - Tallskala

    /// Skalaen skivetallene tegnes fra: pene merkeverdier i minutter, stigende,
    /// der siste merke ALLTID er totalvarigheten (toppen av skiven).
    struct Scale: Equatable {
        /// Valgt pent steg i minutter.
        let stepMinutes: Double
        /// Merkeverdier i minutter, stigende; siste == totalen.
        let markMinutes: [Double]

        /// Toppen av skiven — totalvarigheten.
        var topMinutes: Double { markMinutes.last ?? 0 }
    }

    /// De pene stegene skalaen kan velge mellom (minutter).
    static let prettySteps: [Double] = [1, 2, 5, 10, 15, 20, 30, 60]

    /// Antall merker skalaen sikter mot (designets 12-merke-følelse).
    static let targetMarkCount = 12

    /// Velg pent steg og merkeverdier for gitt totalvarighet:
    /// - kandidatmerker = multipler av steget under totalen, pluss totalen selv
    /// - siste multippel droppes hvis den ligger nærmere totalen enn ¾ steg
    ///   (ellers kolliderer den visuelt med topp-tallet, f.eks. 24 ved topp 25)
    /// - steget som gir antall merker nærmest 12 vinner; ved likhet velges det
    ///   største steget (færre, luftigere merker — 480 min → 60-steg, ikke 30)
    ///
    /// 10–14 merker er målet, ikke en invariant: 45 min gir 9 merker med
    /// 5-steg (det peneste alternativet), 480 min gir 8 med 60-steg.
    static func scale(totalSeconds: TimeInterval) -> Scale {
        let totalMinutes = max(totalSeconds / 60, prettySteps[0])

        var best: Scale?
        var bestDistance = Int.max
        for step in prettySteps {
            let marks = marks(stepMinutes: step, totalMinutes: totalMinutes)
            let distance = abs(marks.count - targetMarkCount)
            // `<=`: ved likhet vinner senere (større) steg.
            if distance <= bestDistance {
                bestDistance = distance
                best = Scale(stepMinutes: step, markMinutes: marks)
            }
        }
        // prettySteps er aldri tom — fallback kun for kompilatorens skyld.
        return best ?? Scale(stepMinutes: totalMinutes, markMinutes: [totalMinutes])
    }

    private static func marks(stepMinutes: Double, totalMinutes: Double) -> [Double] {
        var values: [Double] = []
        var value = stepMinutes
        while value < totalMinutes - 0.0001 {
            values.append(value)
            value += stepMinutes
        }
        // Dropp siste multippel hvis den klemmer seg inntil topp-tallet.
        if let lastMark = values.last, totalMinutes - lastMark < stepMinutes * 0.75 {
            values.removeLast()
        }
        values.append(totalMinutes)
        return values
    }

    /// Merkeverdi → skivetekst: hele minutter uten desimal («30»),
    /// skjeve verdier med én desimal («12.5»).
    static func numeralText(minutes: Double) -> String {
        let rounded = minutes.rounded()
        if abs(minutes - rounded) < 0.05 {
            return String(Int(rounded))
        }
        return String(format: "%.1f", minutes)
    }
}
