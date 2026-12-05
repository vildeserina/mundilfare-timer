import Combine
import Foundation

/// Ren dagsvindu-logikk: hvilket tidsintervall som skal hentes
/// for en gitt dag. All tid injiseres — aldri `Date()` her inne.
enum DayWindow {
    /// Henteintervallet for `day`:
    /// - i dag (`from != nil`): `[from, neste midnatt)` — «resten av dagen»,
    ///   samme vindu appen alltid har brukt
    /// - annen dag (`from == nil`): `[startOfDay, startOfDay + 1 dag)` — hele
    ///   dagen, for planlagt-visningen
    ///
    /// Alltid `byAdding: .day` — DST-dager er 23/25 timer, aldri `+86400`.
    static func range(
        forDay day: Date,
        from now: Date?,
        calendar: Calendar = .autoupdatingCurrent
    ) -> Range<Date>? {
        let start = calendar.startOfDay(for: day)
        guard let end = calendar.date(byAdding: .day, value: 1, to: start) else {
            return nil
        }
        if let now {
            guard now < end else { return nil }
            return now..<end
        }
        return start..<end
    }

    /// Har døgnet rullet mellom to tidspunkter? (Også sant ved klokkeflytt
    /// bakover til en annen dag — alt som ikke er samme kalenderdag.)
    static func didRollOver(
        from: Date,
        to: Date,
        calendar: Calendar = .autoupdatingCurrent
    ) -> Bool {
        !calendar.isDate(from, inSameDayAs: to)
    }
}

/// Observerbar eier av hvilken dag panelet viser.
///
/// `today` er dagens startOfDay og `offset` antall dager fram/tilbake fra den
/// (0 = i dag). Rullerer døgnet — oppdaget av 1 s-ticken eller en
/// notifikasjon — nullstilles offset: panelet skal aldri bli stående på en
/// dag som stille har byttet betydning.
@MainActor
final class DaySelectionModel: ObservableObject {
    /// Hvor langt det går an å bla: en uke bakover, to uker framover.
    static let offsetRange = -7...14

    /// Dagens startOfDay — flyttes KUN av `update(now:)`.
    @Published private(set) var today: Date
    /// Dager fra `today` (0 = i dag). Endres av chevrons/label og rullering.
    @Published private(set) var offset: Int = 0

    /// Sendes ETTER at en mutasjon er fullført (step/reset/update). Bruk denne
    /// for reaksjoner som leser tilstanden (EventListModel.refresh) — de
    /// `@Published`-egenskapene publiserer ved willSet, så en sink der ser
    /// fortsatt GAMMEL verdi på objektet. Én send per mutasjon, uansett hvor
    /// mange egenskaper den rørte.
    let didChange = PassthroughSubject<Void, Never>()

    private let calendar: Calendar

    init(clock: () -> Date = { Date() }, calendar: Calendar = .autoupdatingCurrent) {
        self.calendar = calendar
        self.today = calendar.startOfDay(for: clock())
    }

    /// Dagen panelet viser.
    var selectedDate: Date {
        calendar.date(byAdding: .day, value: offset, to: today) ?? today
    }

    var isToday: Bool { offset == 0 }

    var canStepBack: Bool { offset > Self.offsetRange.lowerBound }
    var canStepForward: Bool { offset < Self.offsetRange.upperBound }

    /// Chevronene: bla `delta` dager, klemt til `offsetRange`.
    func step(_ delta: Int) {
        let clamped = min(
            max(offset + delta, Self.offsetRange.lowerBound),
            Self.offsetRange.upperBound
        )
        guard clamped != offset else { return }
        offset = clamped
        didChange.send()
    }

    /// Dato-labelen (og mini-bytte): hopp tilbake til i dag.
    func reset() {
        guard offset != 0 else { return }
        offset = 0
        didChange.send()
    }

    /// Døgnsjekken — kalles hvert sekund fra ticken og fra notifikasjons-/
    /// våknehandleren. Billig og stille: publiserer bare ved faktisk
    /// dagsbytte. Returnerer `true` når døgnet rullet (→ kall `refresh()`).
    @discardableResult
    func update(now: Date) -> Bool {
        guard !calendar.isDate(now, inSameDayAs: today) else { return false }
        today = calendar.startOfDay(for: now)
        offset = 0
        didChange.send()
        return true
    }
}
