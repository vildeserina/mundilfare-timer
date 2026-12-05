import EventKit
import Foundation
import os

/// Ekte kalenderkilde via EventKit. Read-only: bruker kun `events(matching:)` — aldri lagring.
final class EventKitSource: EventSource {
    private let store = EKEventStore()
    private let logger = Logger(subsystem: "app.mundilfare", category: "eventkit")
    private var observer: NSObjectProtocol?

    var onChange: (() -> Void)?

    init() {
        observer = NotificationCenter.default.addObserver(
            forName: .EKEventStoreChanged,
            object: store,
            queue: .main
        ) { [weak self] _ in
            self?.onChange?()
        }
    }

    deinit {
        if let observer { NotificationCenter.default.removeObserver(observer) }
    }

    var access: CalendarAccess {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess:
            return .granted
        case .notDetermined:
            return .notDetermined
        default:
            return .denied
        }
    }

    func requestAccess() async -> CalendarAccess {
        do {
            let granted = try await store.requestFullAccessToEvents()
            return granted ? .granted : .denied
        } catch {
            logger.error("requestFullAccessToEvents feilet: \(error.localizedDescription)")
            return .denied
        }
    }

    /// Ber EventKit synke kontoene sine mot serverne. EventKit throttler selv
    /// («ifNecessary»), så et kall i minuttet er trygt — ikke bygg egen backoff
    /// oppå. Resultatet kommer tilbake via `.EKEventStoreChanged`, ikke herfra.
    func refreshSources() {
        guard access == .granted else { return }
        store.refreshSourcesIfNecessary()
    }

    func calendars() -> [MundilfareCalendar] {
        guard access == .granted else { return [] }
        return store.calendars(for: .event)
            .map { cal in
                MundilfareCalendar(
                    id: cal.calendarIdentifier,
                    title: cal.title,
                    color: Self.calendarColor(cal)
                )
            }
            .sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
    }

    /// EventKit-farge → sRGB-verditype (UI-et jobber aldri med `NSColor`).
    private static func calendarColor(_ calendar: EKCalendar) -> MundilfareEvent.CalendarColor? {
        // Ingen fallback til originalfargen: en mønster-/katalogfarge uten
        // RGB-komponenter kaster NSException på `redComponent`. Uten farge
        // brukes reservefargen i UI-et.
        guard let c = calendar.color?.usingColorSpace(.sRGB) else { return nil }
        return MundilfareEvent.CalendarColor(
            red: c.redComponent, green: c.greenComponent,
            blue: c.blueComponent, alpha: c.alphaComponent
        )
    }

    /// Overlapp-semantikk: `predicateForEvents` returnerer hendelser som
    /// overlapper `[start, end)` — også de som startet før `start`.
    func events(from start: Date, to end: Date) -> [MundilfareEvent] {
        guard access == .granted, start < end else { return [] }

        let predicate = store.predicateForEvents(withStart: start, end: end, calendars: nil)
        return store.events(matching: predicate).map { event in
            MundilfareEvent(
                id: event.eventIdentifier ?? UUID().uuidString,
                title: event.title ?? "(uten tittel)",
                start: event.startDate,
                end: event.endDate,
                isAllDay: event.isAllDay,
                calendarID: event.calendar?.calendarIdentifier ?? "",
                calendarColor: event.calendar.flatMap(Self.calendarColor)
            )
        }
    }
}
