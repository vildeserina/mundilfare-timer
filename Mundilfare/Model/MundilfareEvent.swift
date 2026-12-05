import Foundation

/// Verditype for en kalenderhendelse slik Mundilfare ser den.
/// UI-et og all logikk jobber KUN med denne — aldri `EKEvent` direkte.
struct MundilfareEvent: Identifiable, Equatable, Hashable {
    /// Enkel RGBA-farge så verditypen slipper å dra inn AppKit/CoreGraphics.
    struct CalendarColor: Equatable, Hashable {
        var red: Double
        var green: Double
        var blue: Double
        var alpha: Double = 1
    }

    let id: String
    let title: String
    let start: Date
    let end: Date
    let isAllDay: Bool
    let calendarID: String
    let calendarColor: CalendarColor?
}

/// Ren filtrerings- og sorteringslogikk for hendelseslister.
/// All tid injiseres via `now:` — aldri `Date()` her inne.
enum EventFiltering {
    /// Dagens gjenværende hendelser:
    /// - heldagshendelser ekskluderes
    /// - hendelser som er ferdige (`end <= now`) ekskluderes
    /// - hendelser som starter etter midnatt (i morgen) ekskluderes
    /// - korrupte intervaller (`end <= start`) ekskluderes — de skal aldri nå UI
    /// - pågående og senere-i-dag beholdes, inkl. hendelser som spenner over midnatt
    ///
    /// Sortert stigende på sluttid, stabilt ved lik sluttid.
    static func remainingToday(
        _ events: [MundilfareEvent],
        now: Date,
        calendar: Calendar = .autoupdatingCurrent
    ) -> [MundilfareEvent] {
        guard let midnight = calendar.date(
            byAdding: .day, value: 1, to: calendar.startOfDay(for: now)
        ) else { return [] }

        let kept = events.filter { event in
            !event.isAllDay && event.end > event.start
                && event.end > now && event.start < midnight
        }

        return kept.stableSorted { $0.end < $1.end }
    }

    /// Alle planlagte (tidfestede) hendelser en gitt dag (
    /// dagnavigasjon — brukes for andre dager enn i dag):
    /// - heldagshendelser og korrupte intervaller ekskluderes
    /// - beholder hendelser som OVERLAPPER dagen (`start < dagslutt &&
    ///   end > dagsstart`) — en hendelse over midnatt inn i dagen vises;
    ///   en som slutter nøyaktig ved dagsstart gjør det ikke
    ///
    /// Sortert stigende på STARTTID (dagsplan-rekkefølge), stabilt — i
    /// motsetning til `remainingToday`s sluttid-sortering, som er en
    /// «pågående rader»-semantikk og kun gjelder i dag.
    static func plannedDay(
        _ events: [MundilfareEvent],
        day: Date,
        calendar: Calendar = .autoupdatingCurrent
    ) -> [MundilfareEvent] {
        let dayStart = calendar.startOfDay(for: day)
        guard let dayEnd = calendar.date(byAdding: .day, value: 1, to: dayStart) else {
            return []
        }

        return events
            .filter { event in
                !event.isAllDay && event.end > event.start
                    && event.start < dayEnd && event.end > dayStart
            }
            .stableSorted { $0.start < $1.start }
    }

    /// Pågående akkurat nå: `start <= now < end`. En hendelse som starter
    /// nøyaktig `now` er pågående — aldri «neste» (`UpcomingSelection`).
    ///
    /// Sortert på sluttid SYNKENDE (senest slutt øverst), stabilt — det er
    /// designets radrekkefølge i panelet.
    static func ongoing(_ events: [MundilfareEvent], now: Date) -> [MundilfareEvent] {
        events
            .filter { !$0.isAllDay && $0.end > $0.start && $0.start <= now && $0.end > now }
            .stableSorted { $0.end > $1.end }
    }
}

extension Array {
    /// Stabil sortering: like elementer beholder rekkefølgen sin. Swifts
    /// `sorted` garanterer ikke det, og radrekkefølgen i panelet skal aldri
    /// hoppe mellom to ticks.
    func stableSorted(by areInIncreasingOrder: (Element, Element) -> Bool) -> [Element] {
        enumerated()
            .sorted { a, b in
                if areInIncreasingOrder(a.element, b.element) { return true }
                if areInIncreasingOrder(b.element, a.element) { return false }
                return a.offset < b.offset
            }
            .map(\.element)
    }
}
