import SwiftUI

/// Én rad per pågående hendelse, layout per fasit:
/// skive til venstre; høyre kolonne med fargeprikk + tittel,
/// tidsrom under, og fremdriftsbar med «X min»-label.
struct EventRowView: View {
    let event: MundilfareEvent
    let now: Date

    /// Kalenderfargen, med dokumentert fallback når hendelsen mangler farge.
    /// KUN identitet — fargeprikken ved tittelen. Tidselementene
    /// (kile, bar, label) er urgency-styrt.
    private var calendarColor: MundilfareEvent.CalendarColor {
        event.calendarColor ?? DesignTokens.fallbackCalendarColor
    }

    private var remainingSeconds: TimeInterval {
        EventProgress.remainingSeconds(end: event.end, now: now)
    }

    private var totalSeconds: TimeInterval {
        event.end.timeIntervalSince(event.start)
    }

    /// Andel gjenstående av total varighet (clampes videre i `UrgencyColor`).
    private var fractionRemaining: Double {
        1 - EventProgress.elapsedFraction(start: event.start, end: event.end, now: now)
    }

    /// Urgency-grunnfargen for kile og bar-fyll akkurat nå.
    private var urgency: MundilfareEvent.CalendarColor {
        UrgencyColor.base(
            fractionRemaining: fractionRemaining, remainingSeconds: remainingSeconds
        )
    }

    var body: some View {
        HStack(alignment: .center, spacing: 17) {
            TimerDialView(
                remainingSeconds: remainingSeconds,
                totalSeconds: totalSeconds,
                wedgeColor: Color(urgency)
            )

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 12) {
                    Circle()
                        .fill(Color(calendarColor))
                        .frame(
                            width: DesignTokens.eventDotSize,
                            height: DesignTokens.eventDotSize
                        )
                    Text(event.title)
                        .font(DesignTokens.titleFont)
                        .foregroundStyle(DesignTokens.textPrimary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }

                Text(timeRange)
                    .font(DesignTokens.timeFont)
                    .monospacedDigit()
                    .foregroundStyle(DesignTokens.textSecondary)
                    .padding(.leading, indent)

                progressRow
                    .padding(.leading, indent)
                    .padding(.top, 8)
            }
        }
    }

    /// Tidsrom og bar venstrejusteres med tittelen (etter prikk + mellomrom).
    private var indent: CGFloat { DesignTokens.eventDotSize + 12 }

    private var timeRange: String {
        TimeFormat.range(event.start, event.end)
    }

    private var progressRow: some View {
        HStack(spacing: 14) {
            ProgressBarView(
                fraction: EventProgress.elapsedFraction(
                    start: event.start, end: event.end, now: now
                ),
                fill: Color(urgency)
            )
            Text(RemainingLabel.format(remaining: remainingSeconds))
                .font(DesignTokens.minLabelFont)
                .monospacedDigit()
                .foregroundStyle(Color(urgency.lightened))
                .fixedSize()
        }
    }
}

/// Fremdriftsbar: fylt andel = forløpt tid, fyll = urgency-fargen,
/// spor `#24262B`, avrundede ender. Ingen animasjon (v1).
struct ProgressBarView: View {
    /// Forløpt andel, 0–1.
    let fraction: Double
    let fill: Color

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(DesignTokens.barTrack)
                if fraction > 0 {
                    Capsule()
                        .fill(fill)
                        .frame(width: max(
                            geo.size.height,
                            geo.size.width * min(max(fraction, 0), 1)
                        ))
                }
            }
        }
        .frame(height: DesignTokens.barHeight)
    }
}
