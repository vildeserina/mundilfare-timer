import SwiftUI

/// Mini-tilstanden: én kompakt rad med den mest presserende
/// hendelsen — fargeprikk (kalenderfarge = identitet) + trunkert tittel +
/// nedtelling i urgency-farge (`RemainingLabel`-format). Ingen pågående →
/// neste kommende, tydelig markert med «Neste:»-prefiks og starttid i
/// sekundærfarge (kommende har ingen urgency). Tom dag → samme rolige
/// tomtekst som full visning, i kompakt form.
///
/// Raden ligger på samme blur-flate og radius som full visning — mini skal
/// føles som samme panel som har pustet ut, ikke som et nytt widget.
/// Vertikal padding settes av `PanelContentView` (~36–40 pt totalhøyde).
struct MiniRowView: View {
    let events: [MundilfareEvent]
    let now: Date

    var body: some View {
        switch MostPressing.select(events, now: now) {
        case .ongoing(let event):
            row(for: event, prefix: nil, trailing: countdown(for: event))
        case .upcoming(let event):
            row(
                for: event,
                prefix: "Neste:",
                trailing: (
                    TimeFormat.time(event.start),
                    DesignTokens.textSecondary
                )
            )
        case nil:
            Text("Ingen flere hendelser i dag")
                .font(DesignTokens.timeFont)
                .foregroundStyle(DesignTokens.textSecondary)
                .frame(height: 19)
        }
    }

    /// Nedtelling for pågående: samme format og urgency-label-farge som
    /// «X min»-labelen i full visning — én kilde til sannhet for begge.
    private func countdown(for event: MundilfareEvent) -> (String, Color) {
        let remaining = EventProgress.remainingSeconds(end: event.end, now: now)
        let fraction = 1 - EventProgress.elapsedFraction(
            start: event.start, end: event.end, now: now
        )
        let color = UrgencyColor.label(
            fractionRemaining: fraction, remainingSeconds: remaining
        )
        return (RemainingLabel.format(remaining: remaining), Color(color))
    }

    private func row(
        for event: MundilfareEvent,
        prefix: String?,
        trailing: (text: String, color: Color)
    ) -> some View {
        HStack(spacing: 12) {
            Circle()
                .fill(Color(event.calendarColor ?? DesignTokens.fallbackCalendarColor))
                .frame(
                    width: DesignTokens.eventDotSize,
                    height: DesignTokens.eventDotSize
                )

            titleText(for: event, prefix: prefix)
                .font(DesignTokens.titleFont)
                .lineLimit(1)
                .truncationMode(.tail)

            Spacer(minLength: 12)

            Text(trailing.text)
                .font(DesignTokens.minLabelFont)
                .monospacedDigit()
                .foregroundStyle(trailing.color)
                .fixedSize()
        }
    }

    private func titleText(for event: MundilfareEvent, prefix: String?) -> Text {
        guard let prefix else {
            return Text(event.title).foregroundStyle(DesignTokens.textPrimary)
        }
        return Text("\(prefix) ").foregroundStyle(DesignTokens.textSecondary)
            + Text(event.title).foregroundStyle(DesignTokens.textPrimary)
    }
}
