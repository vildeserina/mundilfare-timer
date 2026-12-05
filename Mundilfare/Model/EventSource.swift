import Foundation

/// Tilgangsstatus for kalenderdata, uavhengig av backend.
enum CalendarAccess: Equatable {
    case notDetermined
    case granted
    case denied
}

/// Abstraksjon over kalender-backenden.
///
/// Finnes i to utgaver: `EventKitSource` (ekte data via EventKit, krever TCC-samtykke)
/// og `MockEventSource` (syntetiske hendelser for utvikling, tester og QA uten TCC).
/// Protokollen gjør at resten av appen aldri vet hvilken den snakker med, og at
/// hele UI-flyten kan verifiseres autonomt der kalendertilgang ikke kan klikkes fram.
///
/// Kontrakt: implementasjoner er READ-ONLY mot kalenderen — de muterer aldri noe.
protocol EventSource: AnyObject {
    /// Nåværende tilgangsstatus.
    var access: CalendarAccess { get }

    /// Be om tilgang (viser systemprompt ved `.notDetermined`). Returnerer ny status.
    func requestAccess() async -> CalendarAccess

    /// Rå hendelser som OVERLAPPER `[start, end)` (uten filtrering utover
    /// vinduet). Overlapp-semantikk — `event.start < end && event.end > start` —
    /// er EventKit-predikatets kontrakt; `MockEventSource` må filtrere likt,
    /// ellers driver kildene fra hverandre. Kalles på nytt ved endringer.
    func events(from start: Date, to end: Date) -> [MundilfareEvent]

    /// Tilgjengelige kalendere (for toggles i menylinja). Re-hentes ved endringer,
    /// så en slettet kalender forsvinner fra lista uten omstart.
    func calendars() -> [MundilfareCalendar]

    /// Kalles av kilden når underliggende data har endret seg (f.eks. `.EKEventStoreChanged`).
    var onChange: (() -> Void)? { get set }

    /// Be backenden hente ferske data fra serverne sine NÅ.
    ///
    /// `.EKEventStoreChanged` fyrer først når den lokale kalenderdatabasen
    /// faktisk har endret seg — for en Google-gruppekalender betyr det etter
    /// macOS' eget CalDAV-pollintervall, ikke ved push. Uten dette kallet
    /// venter panelet passivt på det intervallet, og nye blokker dukker opp
    /// minutter for sent. Kallet er asynkront; ferske
    /// data lander via den vanlige `onChange`-veien.
    func refreshSources()
}

extension EventSource {
    /// Kilder uten server bak seg (mock) har ingenting å hente.
    func refreshSources() {}

    /// Det klassiske «resten av dagen»-vinduet: `now` → neste midnatt.
    /// Bekvemmelighet oppå `events(from:to:)` — beholdt for tester og
    /// kallsteder som ikke bryr seg om dagnavigasjon.
    func events(now: Date, calendar: Calendar = .autoupdatingCurrent) -> [MundilfareEvent] {
        guard let range = DayWindow.range(forDay: now, from: now, calendar: calendar) else {
            return []
        }
        return events(from: range.lowerBound, to: range.upperBound)
    }
}

/// Verditype for en kalender slik Mundilfare ser den — UI-et jobber aldri med `EKCalendar`.
struct MundilfareCalendar: Identifiable, Equatable, Hashable {
    /// `calendarIdentifier` — nøkkelen toggles persisteres på.
    let id: String
    let title: String
    let color: MundilfareEvent.CalendarColor?
}
