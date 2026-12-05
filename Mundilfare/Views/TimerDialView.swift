import SwiftUI

/// Adaptiv analog skive (Time Timer-stil): full sirkel = hendelsens totale
/// varighet. Mørk skiveflate, 60 dekorative småticks, hovedticks + tall fra
/// `DialGeometry.scale` (pene steg, toppen = totalvarigheten), urgency-farget
/// kile fra toppen og **med klokka** = gjenstående andel, hvit senternav med
/// rød prikk.
///
/// Vinkelkonvensjon følger `DialGeometry`: 0° = kl. 12, positiv = med klokka.
/// Ren `Canvas`-tegning uten animasjon — re-tegnes én gang per sekund-tick.
struct TimerDialView: View {
    /// Gjenstående tid for hendelsen skiven viser.
    let remainingSeconds: TimeInterval
    /// Hendelsens totale varighet (full sirkel).
    let totalSeconds: TimeInterval
    /// Kilens fyllfarge (urgency-styrt fra `UrgencyColor`).
    let wedgeColor: Color

    var body: some View {
        Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let radius = min(size.width, size.height) / 2
            let scale = DialGeometry.scale(totalSeconds: totalSeconds)

            drawFace(in: &context, center: center, radius: radius)
            drawMinorTicks(in: &context, center: center, radius: radius)
            drawMajorTicks(in: &context, center: center, radius: radius, scale: scale)
            drawNumerals(in: &context, center: center, radius: radius, scale: scale)
            drawWedge(in: &context, center: center, radius: radius)
            drawHub(in: &context, center: center)
        }
        .frame(width: DesignTokens.dialSize, height: DesignTokens.dialSize)
        .accessibilityLabel("\(Int(max(remainingSeconds / 60, 0).rounded(.up))) minutter igjen")
    }

    // MARK: - Geometri

    /// Punkt på sirkelen for gitt skivevinkel (0° = topp, med klokka).
    /// Skjermkoordinater har y ned — da er `angle - 90°` med cos/sin nøyaktig
    /// «fra toppen, med klokka».
    private func point(center: CGPoint, radius: CGFloat, degrees: Double) -> CGPoint {
        let radians = (degrees - 90) * .pi / 180
        return CGPoint(
            x: center.x + radius * cos(radians),
            y: center.y + radius * sin(radians)
        )
    }

    /// Skivevinkel for en merkeverdi: andel av totalen. Toppen (totalen) = 360° = 0°.
    private func degrees(forMinutes minutes: Double, scale: DialGeometry.Scale) -> Double {
        guard scale.topMinutes > 0 else { return 0 }
        return minutes / scale.topMinutes * 360
    }

    // MARK: - Lag

    private func drawFace(in context: inout GraphicsContext, center: CGPoint, radius: CGFloat) {
        let rect = CGRect(
            x: center.x - radius, y: center.y - radius,
            width: radius * 2, height: radius * 2
        )
        context.fill(Path(ellipseIn: rect), with: .color(DesignTokens.dialFace))
    }

    /// 60 jevnt fordelte småticks — ren dekorring (designets tekstur), uavhengig
    /// av skalaen. Hovedticks tegnes over på merkeposisjonene.
    private func drawMinorTicks(in context: inout GraphicsContext, center: CGPoint, radius: CGFloat) {
        let outer = radius - 2.5
        for position in 0..<60 {
            let degrees = Double(position) * 6
            var path = Path()
            path.move(to: point(center: center, radius: outer, degrees: degrees))
            path.addLine(to: point(center: center, radius: outer - 3, degrees: degrees))
            context.stroke(
                path, with: .color(DesignTokens.dialTickMinor),
                style: StrokeStyle(lineWidth: 1, lineCap: .round)
            )
        }
    }

    private func drawMajorTicks(
        in context: inout GraphicsContext, center: CGPoint, radius: CGFloat,
        scale: DialGeometry.Scale
    ) {
        let outer = radius - 2.5
        for minutes in scale.markMinutes {
            let degrees = degrees(forMinutes: minutes, scale: scale)
            var path = Path()
            path.move(to: point(center: center, radius: outer, degrees: degrees))
            path.addLine(to: point(center: center, radius: outer - 6.5, degrees: degrees))
            context.stroke(
                path, with: .color(DesignTokens.dialTickMajor),
                style: StrokeStyle(lineWidth: 1.5, lineCap: .round)
            )
        }
    }

    private func drawNumerals(
        in context: inout GraphicsContext, center: CGPoint, radius: CGFloat,
        scale: DialGeometry.Scale
    ) {
        for minutes in scale.markMinutes {
            let isTop = minutes == scale.topMinutes
            let label = DialGeometry.numeralText(minutes: minutes)
            let degrees = isTop ? 0 : degrees(forMinutes: minutes, scale: scale)
            let position = point(center: center, radius: radius * 0.79, degrees: degrees)

            let text = Text(label)
                .font(DesignTokens.font(size: isTop ? 10 : 9.5, weight: isTop ? .semibold : .regular))
                .foregroundColor(isTop ? DesignTokens.dialNumeralTop : DesignTokens.dialNumeral)
            context.draw(context.resolve(text), at: position, anchor: .center)
        }
    }

    private func drawWedge(in context: inout GraphicsContext, center: CGPoint, radius: CGFloat) {
        let degrees = DialGeometry.wedgeDegrees(
            remainingSeconds: remainingSeconds, totalSeconds: totalSeconds
        )
        guard degrees > 0 else { return }

        let wedgeRadius = radius * 0.70
        var path = Path()
        if degrees >= 360 {
            path.addEllipse(in: CGRect(
                x: center.x - wedgeRadius, y: center.y - wedgeRadius,
                width: wedgeRadius * 2, height: wedgeRadius * 2
            ))
        } else {
            path.move(to: center)
            path.addLine(to: point(center: center, radius: wedgeRadius, degrees: 0))
            path.addArc(
                center: center, radius: wedgeRadius,
                startAngle: .degrees(-90), endAngle: .degrees(-90 + degrees),
                clockwise: false
            )
            path.closeSubpath()
        }
        context.fill(path, with: .color(wedgeColor))
    }

    private func drawHub(in context: inout GraphicsContext, center: CGPoint) {
        let navRadius: CGFloat = 7
        let dotRadius: CGFloat = 3
        context.fill(
            Path(ellipseIn: CGRect(
                x: center.x - navRadius, y: center.y - navRadius,
                width: navRadius * 2, height: navRadius * 2
            )),
            with: .color(.white)
        )
        context.fill(
            Path(ellipseIn: CGRect(
                x: center.x - dotRadius, y: center.y - dotRadius,
                width: dotRadius * 2, height: dotRadius * 2
            )),
            with: .color(DesignTokens.signalRed)
        )
    }
}
