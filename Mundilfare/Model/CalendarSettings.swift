import Combine
import Foundation

/// Hvilke kalendere som vises, persistert i `UserDefaults`.
///
/// Lagres som et OPT-OUT-sett av avslåtte `calendarIdentifier`-e — dermed er
/// nye/ukjente kalendere alltid PÅ som default, uten migrering når kalendere
/// kommer og går. Korrupt/manglende innhold i defaults gir tomt sett = alle på.
final class CalendarSettings: ObservableObject {
    /// UserDefaults-nøkkel: `[String]` med avslåtte calendarIdentifier-e.
    static let defaultsKey = "disabledCalendarIDs"

    @Published private(set) var disabledCalendarIDs: Set<String>

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        // Alt annet enn en ren strengliste (mangler/korrupt) → alle på.
        if let stored = defaults.array(forKey: Self.defaultsKey) as? [String] {
            disabledCalendarIDs = Set(stored)
        } else {
            disabledCalendarIDs = []
        }
    }

    /// Ukjente kalendere er på som default (opt-out-semantikk).
    func isEnabled(_ calendarID: String) -> Bool {
        !disabledCalendarIDs.contains(calendarID)
    }

    func setEnabled(_ enabled: Bool, forCalendar calendarID: String) {
        if enabled {
            disabledCalendarIDs.remove(calendarID)
        } else {
            disabledCalendarIDs.insert(calendarID)
        }
        // Sortert for deterministisk innhold i plist-en.
        defaults.set(disabledCalendarIDs.sorted(), forKey: Self.defaultsKey)
    }

    /// Beholder kun hendelser fra aktiverte kalendere — brukes for både
    /// pågående rader og NESTE, så de aldri kan komme i utakt.
    func filter(_ events: [MundilfareEvent]) -> [MundilfareEvent] {
        events.filter { isEnabled($0.calendarID) }
    }
}
