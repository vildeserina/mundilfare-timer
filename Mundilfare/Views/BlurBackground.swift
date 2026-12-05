import AppKit
import SwiftUI

/// Frosted glass-bakgrunn: `NSVisualEffectView` i `.behindWindow`-
/// modus — innholdet BAK panelet skimtes uskarpt gjennom flaten, som i Apples
/// egne HUD-paneler. Over denne legger `PanelContentView` et mørkt tint-lag
/// (`DesignTokens.panelTint`) som bevarer lesbarheten uansett bakgrunn.
///
/// Valg som ikke er opplagte:
/// - `state = .active`: panelet er non-activating og appen blir i praksis
///   aldri aktiv — default (`.followsWindowActiveState`) ville dermed slått
///   av blur permanent.
/// - `appearance = .darkAqua`: panelet er designet mørkt; materialet skal
///   ikke bytte til lys variant når systemet står i lyst tema.
/// - `maskImage` (ikke layer-maske): den offisielt støttede måten å klippe
///   behind-window-blur på — en layer-cornerRadius kan gi firkantede
///   blur-hjørner fordi formen må kommuniseres til window-serveren.
struct BlurBackground: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        view.appearance = NSAppearance(named: .darkAqua)
        view.maskImage = Self.roundedMask(radius: DesignTokens.panelRadius)
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}

    /// Strekkbart maskebilde med designets KONTINUERLIGE hjørnekurve — samme
    /// `RoundedRectangle(style: .continuous)`-path som tint-laget, så blur og
    /// tint deler nøyaktig form (en sirkulær NSBezierPath ville latt en
    /// hårfin blur-strimmel stikke utenfor tinten i hjørnene).
    ///
    /// Kontinuerlige hjørner blender over ~1.53 × radius; cap-insets på
    /// 1.6 × radius sørger for at bare det helsvarte midtfeltet strekkes.
    private static func roundedMask(radius: CGFloat) -> NSImage {
        let inset = ceil(radius * 1.6)
        let edge = inset * 2 + 1
        let rect = CGRect(x: 0, y: 0, width: edge, height: edge)
        let path = RoundedRectangle(cornerRadius: radius, style: .continuous)
            .path(in: rect)
        let image = NSImage(size: rect.size, flipped: false) { _ in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            ctx.addPath(path.cgPath)
            ctx.setFillColor(CGColor(gray: 0, alpha: 1))
            ctx.fillPath()
            return true
        }
        image.capInsets = NSEdgeInsets(top: inset, left: inset, bottom: inset, right: inset)
        image.resizingMode = .stretch
        return image
    }
}
