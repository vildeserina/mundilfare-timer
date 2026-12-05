import Foundation

/// Ren utvalgslogikk for «NESTE»-seksjonen.
/// All tid injiseres via `now:` — aldri `Date()` her inne.
enum UpcomingSelection {
    /// Historisk default for antall NESTE-rader.
    ///
    /// Antallet er ikke lenger denne funksjonens sak — det eies av
    /// `NextDisplayModel.count` (brukerens innstilling), og `PanelContentView`
    /// henter alltid med `limit: Int.max` og beskjærer i view-laget så headeren
    /// kan vise totalen. Konstanten står igjen som parameter-default for
    /// kallsteder og tester som bare vil ha «noen få».
    static let maxCount = 3

    /// Kommende hendelser resten av dagen:
    /// - kun `start > now` — en hendelse som starter nøyaktig `now` er
    ///   PÅGÅENDE (`EventFiltering.ongoing`), aldri «neste»
    /// - kun samme dag (`start < midnatt`)
    /// - heldagshendelser og korrupte intervaller (`end <= start`) ekskluderes
    /// - sortert stigende på starttid, stabilt ved lik starttid
    /// - maks `limit` stykker
    static func upcoming(
        _ events: [MundilfareEvent],
        now: Date,
        calendar: Calendar = .autoupdatingCurrent,
        limit: Int = maxCount
    ) -> [MundilfareEvent] {
        guard let midnight = calendar.date(
            byAdding: .day, value: 1, to: calendar.startOfDay(for: now)
        ) else { return [] }

        let kept = events.filter { event in
            !event.isAllDay && event.end > event.start
                && event.start > now && event.start < midnight
        }

        return Array(kept.stableSorted { $0.start < $1.start }.prefix(max(0, limit)))
    }
}
