import SwiftUI

/// Dagnavigasjonen: ‹ dato-label › øverst i full visning.
/// Chevronene blar én dag, labelen hopper tilbake til i dag. Alle tre er
/// `ClickCatcher`-flater — SwiftUI `Button` ville krevd app-aktivering
/// (se `ClickCatcherView`). Chevronene dimmes ved clamp-grensene.
struct DayNavBarView: View {
    @ObservedObject var daySelection: DaySelectionModel
    @State private var hoveringBack = false
    @State private var hoveringForward = false
    @State private var hoveringLabel = false

    var body: some View {
        HStack(spacing: 6) {
            chevron(
                "chevron.left",
                enabled: daySelection.canStepBack,
                hovering: hoveringBack,
                label: "Forrige dag",
                qaName: "daynav-back",
                action: { daySelection.step(-1) },
                onHover: { hoveringBack = $0 }
            )

            Text(DayLabel.format(
                date: daySelection.selectedDate, today: daySelection.today
            ))
            .font(DesignTokens.nextHeaderFont)
            .tracking(DesignTokens.nextHeaderTracking)
            .foregroundStyle(
                labelColor
            )
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 2)
            .contentShape(Rectangle())
            .overlay(
                ClickCatcher(
                    action: { daySelection.reset() },
                    onHover: { hoveringLabel = $0 },
                    qaName: "daynav-label"
                )
            )
            .accessibilityLabel("Gå til i dag")

            chevron(
                "chevron.right",
                enabled: daySelection.canStepForward,
                hovering: hoveringForward,
                label: "Neste dag",
                qaName: "daynav-forward",
                action: { daySelection.step(1) },
                onHover: { hoveringForward = $0 }
            )
        }
    }

    /// Labelen inviterer bare til klikk når den GJØR noe (annen dag valgt).
    private var labelColor: Color {
        if daySelection.isToday { return DesignTokens.textSecondary }
        return hoveringLabel ? DesignTokens.textPrimary : DesignTokens.textSecondary
    }

    private func chevron(
        _ symbol: String,
        enabled: Bool,
        hovering: Bool,
        label: String,
        qaName: String,
        action: @escaping () -> Void,
        onHover: @escaping (Bool) -> Void
    ) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(
                enabled
                    ? (hovering ? DesignTokens.textPrimary : DesignTokens.textSecondary)
                    : DesignTokens.textSecondary.opacity(0.35)
            )
            // Samme hit-flate-tenkning som mini-chevronen: ~20 pt rundt et
            // ~10 pt glyf — treffbart uten å spise dragflate.
            .frame(width: 20, height: 20)
            .contentShape(Rectangle())
            .overlay(
                ClickCatcher(
                    action: { if enabled { action() } },
                    onHover: onHover,
                    qaName: qaName
                )
            )
            .accessibilityLabel(label)
    }
}
