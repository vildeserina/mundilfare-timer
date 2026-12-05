import SwiftUI

/// «NESTE»-seksjonen per fasit: label (11/600, 0.08em tracking, sekundærfarge)
/// og kommende hendelser som fylte piller (`EventPillView` — delt stilkilde
/// med dagnavigasjonens dagsliste).
///
/// Seksjonen er en accordion. `collapsed` viser de `display.count`
/// første, `expanded` hele resten av dagen. I motsetning til «MÅ GJØRE» viser
/// den rader i BEGGE tilstander — det kollapsede er en kortere liste, ikke en
/// tom en. Chevronen tegnes bare når det faktisk finnes noe å utvide.
struct NextSectionView: View {
    /// Hendelsene som skal vises — allerede beskåret av kallstedet.
    let events: [MundilfareEvent]
    /// Antall kommende i hele resten av dagen (grunnlaget for telleren).
    let total: Int
    @ObservedObject var display: NextDisplayModel
    @State private var hoveringChevron = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header

            VStack(alignment: .leading, spacing: 12) {
                ForEach(events) { event in
                    EventPillView(event: event)
                }
            }
        }
        // Samme verdi-scopede animasjon som må-gjøre og panelets full ↔ mini —
        // tick-oppdateringer animeres ikke.
        .animation(.easeInOut(duration: 0.2), value: display.state)
    }

    private var header: some View {
        HStack(spacing: 6) {
            Text("NESTE")
                .font(DesignTokens.nextHeaderFont)
                .tracking(DesignTokens.nextHeaderTracking)
                .foregroundStyle(DesignTokens.textSecondary)
                .fixedSize()

            if let counter = counterLabel {
                Text(counter)
                    .font(DesignTokens.nextHeaderFont)
                    .tracking(DesignTokens.nextHeaderTracking)
                    .foregroundStyle(DesignTokens.textSecondary)
                    .monospacedDigit()
                    .fixedSize()
            }

            Spacer(minLength: 0)

            // Ingen chevron når alt uansett får plass — en død chevron er
            // verre enn ingen.
            if canExpand {
                Image(
                    systemName: display.state == .collapsed
                        ? "chevron.down" : "chevron.up"
                )
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(
                    hoveringChevron
                        ? DesignTokens.textPrimary : DesignTokens.textSecondary
                )
                // Samme hit-flate-tenkning som må-gjøre og dagnavigasjonen:
                // ~20 pt rundt et ~10 pt glyf.
                .frame(width: 20, height: 20)
                .contentShape(Rectangle())
                .overlay(
                    ClickCatcher(
                        action: { display.toggleCollapsed() },
                        onHover: { hoveringChevron = $0 },
                        qaName: "neste-collapse"
                    )
                )
                .accessibilityLabel(
                    display.state == .collapsed
                        ? "Vis hele dagen" : "Vis bare de neste \(display.count)"
                )
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Er det noe skjult å utvide til? Styrer både chevron og teller.
    private var canExpand: Bool { total > display.count }

    /// «3 av 7» kollapset, «7» utvidet — og ingenting når alt får plass,
    /// for da forteller tallet deg ikke noe listen ikke allerede viser.
    private var counterLabel: String? {
        guard canExpand else { return nil }
        return display.state == .collapsed ? "\(events.count) av \(total)" : "\(total)"
    }
}
