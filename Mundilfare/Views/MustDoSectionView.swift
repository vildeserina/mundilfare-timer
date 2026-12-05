import SwiftUI

/// «MÅ GJØRE»-seksjonen: dagens 3 (maks 5) må-gjøre-punkter med
/// avkryssing, nederst i full visning og bare for i dag.
///
/// - **expanded:** header i NESTE-typografi + teller «2/3» + rader.
/// - **collapsed:** én linje — «MÅ GJØRE · 2 av 3 igjen».
///
/// Collapse-chevronen er en `ClickCatcher` (samme fokus-invariant som
/// panelets mini-chevron og dagnavigasjonen). Seksjonen tegnes aldri tom:
/// `PanelContentView` viser den kun når det finnes punkter.
struct MustDoSectionView: View {
    @ObservedObject var model: MustDoModel
    @ObservedObject var display: MustDoDisplayModel
    @State private var hoveringChevron = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            if display.state == .expanded {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(model.visibleItems) { item in
                        MustDoRowView(item: item) { model.toggle(id: item.id) }
                    }
                }
            }
        }
        // Samme verdi-scopede animasjon som panelets accordion — tick-
        // oppdateringer animeres ikke.
        .animation(.easeInOut(duration: 0.2), value: display.state)
    }

    private var header: some View {
        HStack(spacing: 6) {
            Text(display.state == .collapsed ? collapsedLabel : "MÅ GJØRE")
                .font(DesignTokens.nextHeaderFont)
                .tracking(DesignTokens.nextHeaderTracking)
                .foregroundStyle(DesignTokens.textSecondary)
                .lineLimit(1)
                .fixedSize()

            if display.state != .collapsed {
                Text(counterLabel)
                    .font(DesignTokens.nextHeaderFont)
                    .tracking(DesignTokens.nextHeaderTracking)
                    .foregroundStyle(DesignTokens.mustDoDone)
                    .monospacedDigit()
                    .fixedSize()
            }

            Spacer(minLength: 0)

            Image(
                systemName: display.state == .collapsed
                    ? "chevron.down" : "chevron.up"
            )
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(
                hoveringChevron
                    ? DesignTokens.textPrimary : DesignTokens.textSecondary
            )
            // Samme hit-flate-tenkning som dagnavigasjonen: ~20 pt rundt et
            // ~10 pt glyf.
            .frame(width: 20, height: 20)
            .contentShape(Rectangle())
            .overlay(
                ClickCatcher(
                    action: { display.toggleCollapsed() },
                    onHover: { hoveringChevron = $0 },
                    qaName: "mustdo-collapse"
                )
            )
            .accessibilityLabel(
                display.state == .collapsed
                    ? "Vis må-gjøre-punktene" : "Skjul må-gjøre-punktene"
            )
        }
        // Mini-chevronen bor i øvre høyre hjørne, men seksjonen ligger langt
        // nede — full bredde er trygt her.
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// «2/3» — antall fullførte av viste punkter.
    private var counterLabel: String { "\(model.doneCount)/\(model.total)" }

    /// «MÅ GJØRE · 2 av 3 igjen» / «… · alt er gjort».
    private var collapsedLabel: String {
        model.remaining == 0
            ? "MÅ GJØRE · alt er gjort"
            : "MÅ GJØRE · \(model.remaining) av \(model.total) igjen"
    }
}
