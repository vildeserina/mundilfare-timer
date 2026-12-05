import Combine
import Foundation
import os

/// Observerbar modell som binder en `EventSource` til SwiftUI.
/// Ber om tilgang ved oppstart og re-fetcher når kilden melder endring.
///
/// Kalender-toggles (`CalendarSettings`) refiltrerer den CACHEDE rålista —
/// en toggle trigger aldri ny fetch (unødig; dataene er uendret).
///
/// Modellen følger `DaySelectionModel` — i dag hentes og filtreres
/// som «resten av dagen» (`remainingToday`), andre dager som hele dagens
/// planlagte hendelser (`plannedDay`). Dagsbytte (chevrons, label, midnatts-
/// rullering) trigger re-fetch via sink på `$offset`/`$today`.
@MainActor
final class EventListModel: ObservableObject {
    @Published private(set) var access: CalendarAccess
    /// Valgt dags hendelser fra AKTIVERTE kalendere — i dag: gjenværende
    /// (grunnlag for pågående rader og NESTE); andre dager: alle planlagte.
    @Published private(set) var events: [MundilfareEvent] = []
    /// Tilgjengelige kalendere (for menylinje-toggles). Oppdateres ved
    /// `.EKEventStoreChanged`, så slettede kalendere forsvinner fra lista.
    @Published private(set) var calendars: [MundilfareCalendar] = []

    private var rawEvents: [MundilfareEvent] = []
    private let source: EventSource
    private let settings: CalendarSettings
    private let daySelection: DaySelectionModel
    private let clock: () -> Date
    private let calendar: Calendar
    private var settingsSubscription: AnyCancellable?
    private var daySubscriptions = Set<AnyCancellable>()
    private let logger = Logger(subsystem: "app.mundilfare", category: "events")

    init(
        source: EventSource,
        settings: CalendarSettings,
        daySelection: DaySelectionModel,
        clock: @escaping () -> Date = { Date() },
        calendar: Calendar = .autoupdatingCurrent
    ) {
        self.source = source
        self.settings = settings
        self.daySelection = daySelection
        self.clock = clock
        self.calendar = calendar
        self.access = source.access
        source.onChange = { [weak self] in
            Task { @MainActor in self?.refresh() }
        }
        // Toggle-endring → umiddelbar refiltrering av cachet råliste.
        // (`$disabledCalendarIDs` publiserer den NYE verdien ved willSet.)
        settingsSubscription = settings.$disabledCalendarIDs
            .dropFirst()
            .sink { [weak self] disabled in
                self?.applyFilter(disabled: disabled)
            }
        // Dagsbytte (blaing eller midnattsrullering) → ny fetch for den nye
        // dagens vindu. `didChange` (ikke `$offset`/`$today`): de publiserer
        // ved willSet, så en refresh derfra ville lese GAMMEL dag.
        daySelection.didChange
            .sink { [weak self] in self?.refresh() }
            .store(in: &daySubscriptions)
    }

    func start() {
        Task {
            access = await source.requestAccess()
            refresh()
        }
    }

    /// Be kilden hente ferske data fra serverne. Ingen ny fetch her og nå —
    /// når dataene lander, kommer de inn via `source.onChange` → `refresh()`.
    func refreshSources() {
        source.refreshSources()
    }

    func refresh() {
        let now = clock()
        guard let range = DayWindow.range(
            forDay: daySelection.selectedDate,
            from: daySelection.isToday ? now : nil,
            calendar: calendar
        ) else {
            rawEvents = []
            calendars = source.calendars()
            applyFilter(disabled: settings.disabledCalendarIDs)
            return
        }

        let raw = source.events(from: range.lowerBound, to: range.upperBound)
        let corrupt = raw.filter { $0.end <= $0.start && !$0.isAllDay }
        if !corrupt.isEmpty {
            logger.error("Hopper over \(corrupt.count) hendelse(r) med slutt <= start")
        }
        rawEvents = raw
        calendars = source.calendars()
        applyFilter(disabled: settings.disabledCalendarIDs)
    }

    private func applyFilter(disabled: Set<String>) {
        let visible = rawEvents.filter { !disabled.contains($0.calendarID) }
        events = daySelection.isToday
            ? EventFiltering.remainingToday(visible, now: clock(), calendar: calendar)
            : EventFiltering.plannedDay(
                visible, day: daySelection.selectedDate, calendar: calendar
            )
    }
}
