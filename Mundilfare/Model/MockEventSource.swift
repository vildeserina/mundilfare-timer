import Foundation
import os

/// Syntetisk kalenderkilde for utvikling, enhetstester og QA uten TCC-samtykke.
/// Aktiveres i appen med miljøvariabelen `MUNDILFARE_USE_MOCK=1`.
final class MockEventSource: EventSource {
    var access: CalendarAccess = .granted
    var onChange: (() -> Void)?

    /// Hendelser som funksjon av et ankertidspunkt, så mock-scenarioet alltid
    /// er relevant for øyeblikket det etterspørres for.
    private let makeEvents: (Date) -> [MundilfareEvent]
    private let mockCalendars: [MundilfareCalendar]

    /// Mock-kalenderne som standardscenarioene bruker (`mock-work`/`mock-personal`).
    static let standardCalendars = [
        MundilfareCalendar(
            id: "mock-work", title: "Jobb",
            color: MundilfareEvent.CalendarColor(
                red: 0x3E / 255.0, green: 0x9B / 255.0, blue: 0x6B / 255.0
            )
        ),
        MundilfareCalendar(
            id: "mock-personal", title: "Personlig",
            color: MundilfareEvent.CalendarColor(
                red: 0x4C / 255.0, green: 0x7F / 255.0, blue: 0xDF / 255.0
            )
        ),
    ]

    init(
        calendars: [MundilfareCalendar] = MockEventSource.standardCalendars,
        makeEvents: @escaping (Date) -> [MundilfareEvent]
    ) {
        self.mockCalendars = calendars
        self.makeEvents = makeEvents
    }

    /// Standardscenario: to pågående (én med lang tittel og uten kalenderfarge —
    /// dekker trunkering og fallback-farge), to kommende, én heldags og én ferdig
    /// hendelse (de to siste skal filtreres bort av `EventFiltering`).
    static func standard() -> MockEventSource {
        MockEventSource { now in
            let green = MundilfareEvent.CalendarColor(red: 0.24, green: 0.61, blue: 0.42)
            let blue = MundilfareEvent.CalendarColor(red: 0.30, green: 0.50, blue: 0.87)
            let cal = Calendar.current
            let startOfDay = cal.startOfDay(for: now)
            return [
                MundilfareEvent(
                    id: "mock-ongoing", title: "Designgjennomgang",
                    start: now.addingTimeInterval(-20 * 60), end: now.addingTimeInterval(25 * 60),
                    isAllDay: false, calendarID: "mock-work", calendarColor: green
                ),
                MundilfareEvent(
                    id: "mock-ongoing-long",
                    title: "Svært lang mock-tittel som må trunkeres pent i stedet for å sprenge radlayouten",
                    start: now.addingTimeInterval(-8 * 60), end: now.addingTimeInterval(2 * 60),
                    isAllDay: false, calendarID: "mock-personal", calendarColor: nil
                ),
                MundilfareEvent(
                    id: "mock-next-1", title: "1:1 med teamleder",
                    start: now.addingTimeInterval(45 * 60), end: now.addingTimeInterval(75 * 60),
                    isAllDay: false, calendarID: "mock-work", calendarColor: blue
                ),
                MundilfareEvent(
                    id: "mock-next-2", title: "Fokus: Mundilfare",
                    start: now.addingTimeInterval(90 * 60), end: now.addingTimeInterval(150 * 60),
                    isAllDay: false, calendarID: "mock-personal", calendarColor: green
                ),
                MundilfareEvent(
                    id: "mock-allday", title: "Ferieplanlegging",
                    start: startOfDay, end: cal.date(byAdding: .day, value: 1, to: startOfDay) ?? now,
                    isAllDay: true, calendarID: "mock-personal", calendarColor: blue
                ),
                MundilfareEvent(
                    id: "mock-done", title: "Standup",
                    start: now.addingTimeInterval(-120 * 60), end: now.addingTimeInterval(-90 * 60),
                    isAllDay: false, calendarID: "mock-work", calendarColor: green
                ),
            ]
        }
    }

    /// Tomt scenario — ingen kalendere, ingen hendelser.
    static func empty() -> MockEventSource {
        MockEventSource(calendars: []) { _ in [] }
    }

    /// Kun kommende hendelser (`MUNDILFARE_MOCK_NEXT_ONLY=1`) — verifiserer at
    /// panelet viser bare NESTE-seksjonen når ingenting pågår.
    static func nextOnly() -> MockEventSource {
        MockEventSource { now in
            let green = MundilfareEvent.CalendarColor(red: 0.24, green: 0.61, blue: 0.42)
            let blue = MundilfareEvent.CalendarColor(red: 0.30, green: 0.50, blue: 0.87)
            return [
                MundilfareEvent(
                    id: "mock-next-only-1", title: "Designgjennomgang",
                    start: now.addingTimeInterval(20 * 60), end: now.addingTimeInterval(50 * 60),
                    isAllDay: false, calendarID: "mock-work", calendarColor: green
                ),
                MundilfareEvent(
                    id: "mock-next-only-2", title: "1:1 med teamleder",
                    start: now.addingTimeInterval(60 * 60), end: now.addingTimeInterval(90 * 60),
                    isAllDay: false, calendarID: "mock-personal", calendarColor: blue
                ),
            ]
        }
    }

    /// Overgangs-scenario (`MUNDILFARE_MOCK_TRANSITION=1`) for live kantcase-QA:
    /// - «Fokus: Mundilfare» pågår og slutter om ~70 s → raden skal forsvinne live
    /// - «Designgjennomgang» pågår stabilt → ankerrad, panelhøyden krymper rundt den
    /// - «1:1 med teamleder» starter om ~70 s → flytter seg fra NESTE til pågående
    /// - to senere hendelser → NESTE rykker opp når 1:1-en starter
    ///
    /// Hendelsene regnes fra prosessens FØRSTE `now` (ikke per kall) — ellers
    /// ville «om 70 s» flyttet seg med klokka og overgangen aldri inntruffet.
    static func transition() -> MockEventSource {
        let anchorBox = OSAllocatedUnfairLock<Date?>(initialState: nil)
        return MockEventSource { now in
            let anchor = anchorBox.withLock { stored -> Date in
                if let stored { return stored }
                stored = now
                return now
            }
            let green = MundilfareEvent.CalendarColor(red: 0.24, green: 0.61, blue: 0.42)
            let blue = MundilfareEvent.CalendarColor(red: 0.30, green: 0.50, blue: 0.87)
            return [
                MundilfareEvent(
                    id: "trans-ends-soon", title: "Fokus: Mundilfare",
                    start: anchor.addingTimeInterval(-10 * 60),
                    end: anchor.addingTimeInterval(70),
                    isAllDay: false, calendarID: "mock-personal", calendarColor: blue
                ),
                MundilfareEvent(
                    id: "trans-stable", title: "Designgjennomgang",
                    start: anchor.addingTimeInterval(-20 * 60),
                    end: anchor.addingTimeInterval(40 * 60),
                    isAllDay: false, calendarID: "mock-work", calendarColor: green
                ),
                MundilfareEvent(
                    id: "trans-starts-soon", title: "1:1 med teamleder",
                    start: anchor.addingTimeInterval(70),
                    end: anchor.addingTimeInterval(35 * 60),
                    isAllDay: false, calendarID: "mock-work", calendarColor: blue
                ),
                MundilfareEvent(
                    id: "trans-later-1", title: "Statusmøte",
                    start: anchor.addingTimeInterval(2 * 3600),
                    end: anchor.addingTimeInterval(2 * 3600 + 1800),
                    isAllDay: false, calendarID: "mock-personal", calendarColor: green
                ),
                MundilfareEvent(
                    id: "trans-later-2", title: "Ukesplanlegging",
                    start: anchor.addingTimeInterval(3 * 3600),
                    end: anchor.addingTimeInterval(3 * 3600 + 1800),
                    isAllDay: false, calendarID: "mock-work", calendarColor: blue
                ),
            ]
        }
    }

    /// Referansescenarioet for visuell QA:
    /// - «Designretninger» 13:00–13:30, grønn `#3E9B6B` → 20 min igjen
    /// - «Fokus: planlegge oppgaven» 13:00–13:15, blå `#4C7FDF` → 5 min igjen (rødt gulv)
    ///
    /// Brukes med klokke frosset til 13:10:00 (`MUNDILFARE_MOCK_REFERENCE=1`).
    static func reference() -> MockEventSource {
        MockEventSource { now in
            let green = MundilfareEvent.CalendarColor(
                red: 0x3E / 255.0, green: 0x9B / 255.0, blue: 0x6B / 255.0
            )
            let blue = MundilfareEvent.CalendarColor(
                red: 0x4C / 255.0, green: 0x7F / 255.0, blue: 0xDF / 255.0
            )
            let cal = Calendar.current
            func at(_ hour: Int, _ minute: Int, _ second: Int = 0) -> Date {
                cal.date(
                    bySettingHour: hour, minute: minute, second: second, of: now
                ) ?? now
            }
            return [
                MundilfareEvent(
                    id: "reference-design", title: "Designretninger",
                    start: at(13, 0), end: at(13, 30),
                    isAllDay: false, calendarID: "mock-work", calendarColor: green
                ),
                MundilfareEvent(
                    id: "reference-focus", title: "Fokus: planlegge oppgaven",
                    start: at(13, 0), end: at(13, 15),
                    isAllDay: false, calendarID: "mock-personal", calendarColor: blue
                ),
                // NESTE-seksjonen i designet:
                MundilfareEvent(
                    id: "reference-next-1", title: "Forberedelse til statusmøte",
                    start: at(13, 30), end: at(14, 0),
                    isAllDay: false, calendarID: "mock-work", calendarColor: green
                ),
                MundilfareEvent(
                    id: "reference-next-2", title: "Statusmøte",
                    start: at(14, 0), end: at(14, 30),
                    isAllDay: false, calendarID: "mock-personal", calendarColor: blue
                ),
            ]
        }
    }

    /// Urgency-scenario (`MUNDILFARE_MOCK_URGENCY=1`): fire pågående
    /// hendelser i ulike faser — grønn/gulgrønn-gul/oransje/rød samtidig — med
    /// ulike totalvarigheter, så både fargeprogresjonen og den adaptive
    /// tallskalaen kan verifiseres i ett skjermbilde:
    /// - «Fokus: skriving» 30 min, nettopp startet (~97 % igjen) → grønn, nesten full skive, topp 30
    /// - «Designgjennomgang» 120 min, halvveis → gulgrønn, halv skive, topp 120
    /// - «Statusmøte» 60 min, 15 min igjen (25 %) → oransje-gul, kvart skive, topp 60
    /// - «1:1 med teamleder» 45 min, 4 min igjen → rød (gulvet), tynn kile, topp 45
    static func urgency() -> MockEventSource {
        MockEventSource { now in
            let green = MundilfareEvent.CalendarColor(red: 0.24, green: 0.61, blue: 0.42)
            let blue = MundilfareEvent.CalendarColor(red: 0.30, green: 0.50, blue: 0.87)
            func event(
                _ id: String, _ title: String,
                totalMinutes: Double, remainingMinutes: Double,
                color: MundilfareEvent.CalendarColor
            ) -> MundilfareEvent {
                MundilfareEvent(
                    id: id, title: title,
                    start: now.addingTimeInterval(-(totalMinutes - remainingMinutes) * 60),
                    end: now.addingTimeInterval(remainingMinutes * 60),
                    isAllDay: false,
                    calendarID: "mock-work", calendarColor: color
                )
            }
            return [
                event("urg-green", "Fokus: skriving",
                      totalMinutes: 30, remainingMinutes: 29, color: blue),
                event("urg-half", "Designgjennomgang",
                      totalMinutes: 120, remainingMinutes: 60, color: green),
                event("urg-quarter", "Statusmøte",
                      totalMinutes: 60, remainingMinutes: 15, color: blue),
                event("urg-red", "1:1 med teamleder",
                      totalMinutes: 45, remainingMinutes: 4, color: green),
            ]
        }
    }

    func requestAccess() async -> CalendarAccess { access }

    /// Samme overlapp-filter som EventKit-predikatet (se `EventSource`-dok).
    /// Scenarioet forankres i VINDUETS start: for dagens vindu er det `now`
    /// (identisk med gammel `events(now:)`-semantikk); blar du til en annen
    /// dag, regenereres scenarioet forankret ved den dagens midnatt — hver
    /// mock-dag ser ut som en fersk utgave av scenarioet.
    func events(from start: Date, to end: Date) -> [MundilfareEvent] {
        makeEvents(start).filter { $0.start < end && $0.end > start }
    }

    func calendars() -> [MundilfareCalendar] { mockCalendars }
}
