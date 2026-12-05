import AppKit
import SwiftUI

/// Diskret chevron i panelets øvre høyre hjørne: toggler full ↔ mini.
/// Sekundærfarge i ro, primærfarge på hover. Synlig i både full og mini.
///
/// Klikkhåndteringen går via `ChevronClickView` (AppKit), IKKE en SwiftUI
/// `Button` — se `ClickCatcherView` for hvorfor (acceptsFirstMouse,
/// mouseUp-innenfor-bounds, drag-vs-klikk-semantikken).
struct ChevronToggle: View {
    @ObservedObject var display: PanelDisplayModel
    @State private var hovering = false

    var body: some View {
        Image(systemName: display.visibleState == .mini ? "chevron.down" : "chevron.up")
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(
                hovering ? DesignTokens.textPrimary : DesignTokens.textSecondary
            )
            // ~24 pt hit-område rundt et ~11 pt glyf — nok å treffe uten å
            // sluke drag-flate.
            .frame(width: 24, height: 24)
            .contentShape(Rectangle())
            .overlay(
                ChevronClickCatcher(
                    action: { display.toggleMini() },
                    onHover: { hovering = $0 }
                )
            )
            .accessibilityLabel(
                display.visibleState == .mini ? "Vis fullt panel" : "Minimer panelet"
            )
    }
}

/// NSViewRepresentable-bro til `ChevronClickView`.
private struct ChevronClickCatcher: NSViewRepresentable {
    let action: () -> Void
    let onHover: (Bool) -> Void

    func makeNSView(context: Context) -> ChevronClickView {
        let view = ChevronClickView()
        view.action = action
        view.onHover = onHover
        view.qaName = "chevron"
        return view
    }

    func updateNSView(_ nsView: ChevronClickView, context: Context) {
        nsView.action = action
        nsView.onHover = onHover
    }
}

/// Klikkfangeren for mini/full-chevronen. MÅ forbli en egen, navngitt type:
/// `PanelController.findChevronView()` og QA-krokene
/// (`MUNDILFARE_QA_CHEVRON_*`) finner den på nettopp typen for å beregne
/// skjermposisjonen til ekte klikk-testing av fokus-invarianten.
/// All oppførsel arves fra `ClickCatcherView`.
final class ChevronClickView: ClickCatcherView {}
