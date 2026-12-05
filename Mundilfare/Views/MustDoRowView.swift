import SwiftUI

/// Én må-gjøre-rad: checkbox + tekst. HELE raden er klikkflate (`ClickCatcher`
/// — aldri SwiftUI `Button`: panelet er non-aktiverende, og et klikk skal
/// aldri stjele fokus fra appen du skriver i). Drag som starter på raden
/// flytter panelet uten å toggle — `mouseUp`-innenfor-bounds-semantikken i
/// `ClickCatcherView`.
///
/// Fullført punkt: gjennomstreket tekst i sekundærfarge, fylt checkmark.
struct MustDoRowView: View {
    let item: MustDoItem
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: item.done ? "checkmark.square.fill" : "square")
                .font(.system(size: DesignTokens.mustDoCheckSize, weight: .regular))
                .foregroundStyle(checkboxColor)
                // Fast bredde: teksten i alle rader starter på samme x uansett
                // hvilket symbol som er tegnet.
                .frame(width: DesignTokens.mustDoCheckSize + 2, alignment: .leading)

            Text(item.text)
                .font(DesignTokens.mustDoTextFont)
                .foregroundStyle(textColor)
                .strikethrough(item.done, color: DesignTokens.mustDoDone)
                .lineLimit(2)
                .truncationMode(.tail)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .contentShape(Rectangle())
        .overlay(
            ClickCatcher(
                action: action,
                onHover: { hovering = $0 },
                qaName: "mustdo-row-\(item.id)"
            )
        )
        .accessibilityLabel(item.text)
        .accessibilityValue(item.done ? "Fullført" : "Ikke fullført")
    }

    private var checkboxColor: Color {
        if item.done { return DesignTokens.mustDoDone }
        return hovering ? DesignTokens.textPrimary : DesignTokens.mustDoCheckbox
    }

    private var textColor: Color {
        if item.done { return DesignTokens.mustDoDone }
        return hovering ? DesignTokens.textPrimary : DesignTokens.nextText
    }
}
