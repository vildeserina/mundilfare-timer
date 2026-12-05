import Foundation

/// Utvalget til mini-raden: den mest presserende hendelsen.
/// Ren funksjon — all tid injiseres via `now:`, aldri `Date()` her inne.
enum MostPressing {
    /// Skiller pågående fra kommende, så mini-raden kan markere «Neste:»
    /// tydelig — en kommende hendelse skal aldri se ut som noe som pågår.
    enum Selection: Equatable {
        case ongoing(MundilfareEvent)
        case upcoming(MundilfareEvent)

        var event: MundilfareEvent {
            switch self {
            case .ongoing(let event), .upcoming(let event): event
            }
        }
    }

    /// Mest presserende:
    /// 1. Pågående med TIDLIGST slutt (den det haster mest med) — stabil ved
    ///    lik sluttid (første i lista vinner).
    /// 2. Ingen pågående → første kommende i dag (`UpcomingSelection`).
    /// 3. Helt tom dag → `nil` (mini viser kompakt tomtekst).
    ///
    /// Heldagshendelser og korrupte intervaller (`end <= start`) deltar aldri
    /// — samme regler som `EventFiltering`/`UpcomingSelection`.
    static func select(
        _ events: [MundilfareEvent],
        now: Date,
        calendar: Calendar = .autoupdatingCurrent
    ) -> Selection? {
        let ongoing = events.enumerated().filter {
            !$0.element.isAllDay && $0.element.end > $0.element.start
                && $0.element.start <= now && $0.element.end > now
        }
        if let best = ongoing.min(by: { a, b in
            if a.element.end != b.element.end {
                return a.element.end < b.element.end
            }
            return a.offset < b.offset
        }) {
            return .ongoing(best.element)
        }
        if let next = UpcomingSelection.upcoming(
            events, now: now, calendar: calendar, limit: 1
        ).first {
            return .upcoming(next)
        }
        return nil
    }
}
