import SwiftUI

/// Fylt hendelsespille (fasit: `#17181C`-flate, tid i sekundærfarge, tittel i
/// `#C6CAD1`). Trukket ut av `NextSectionView` så NESTE og
/// dagnavigasjonens dagsliste deler ÉN stilkilde.
///
/// Fargeprikk for kalenderen først i raden. Forslag, trening og
/// ligger blandet med ekte møter i lista — prikken gjør det til ett blikk å se
/// hva som faktisk er en avtale med andre mennesker. Samme
/// visuelle språk som fargeprikkene i menylinjas kalenderliste.
struct EventPillView: View {
    let event: MundilfareEvent

    var body: some View {
        HStack(spacing: 10) {
            // 7 pt mot menylinjas 9 — pillene er tettere enn menyradene.
            Circle()
                .fill(Color(dotColor))
                .frame(width: 7, height: 7)

            Text(timeRange)
                .font(DesignTokens.nextPillFont)
                .monospacedDigit()
                .foregroundStyle(DesignTokens.textSecondary)
                .fixedSize()
                .padding(.trailing, 6)
            Text(event.title)
                .font(DesignTokens.nextPillFont)
                .foregroundStyle(DesignTokens.nextText)
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .padding(.horizontal, 15)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: DesignTokens.nextPillRadius, style: .continuous)
                .fill(DesignTokens.nextSurface)
        )
    }

    /// Rå EventKit-farger er kalibrert for hvit bakgrunn og forsvinner mot
    /// pilleflaten (`#17181C`) — `lightened` er den samme korreksjonen de
    /// pågående radenes «X min»-label bruker.
    private var dotColor: MundilfareEvent.CalendarColor {
        (event.calendarColor ?? DesignTokens.fallbackCalendarColor).lightened
    }

    private var timeRange: String {
        TimeFormat.range(event.start, event.end)
    }
}
