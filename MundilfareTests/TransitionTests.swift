import XCTest
@testable import Mundilfare

/// Overgangs- og tom-tilstand-logikk. Alt kjøres mot injisert
/// klokke — samme `now` mater både `EventFiltering.ongoing` og
/// `UpcomingSelection.upcoming`, akkurat som `ticker.now` gjør i UI-et.
final class TransitionTests: XCTestCase {
    private let calendar = Calendar.current
    private var now: Date!

    override func setUp() {
        super.setUp()
        // Fast midt-på-dagen-tidspunkt så midnattsgrensen ligger trygt unna
        // der testen ikke handler om den.
        now = calendar.date(
            bySettingHour: 13, minute: 0, second: 0, of: Date()
        )
    }

    private func event(
        id: String = "e",
        start: TimeInterval,
        end: TimeInterval,
        allDay: Bool = false
    ) -> MundilfareEvent {
        MundilfareEvent(
            id: id, title: id,
            start: now.addingTimeInterval(start),
            end: now.addingTimeInterval(end),
            isAllDay: allDay, calendarID: "cal", calendarColor: nil
        )
    }

    // MARK: - Hendelse slutter

    func testEventEndingExactlyNowLeavesOngoing() {
        let e = event(start: -1800, end: 0)
        XCTAssertTrue(EventFiltering.ongoing([e], now: now).isEmpty,
                      "end == now er ferdig — ut av pågående")
    }

    func testEventEndingOneSecondFromNowIsStillOngoing() {
        let e = event(start: -1800, end: 1)
        XCTAssertEqual(EventFiltering.ongoing([e], now: now).map(\.id), ["e"])
    }

    func testRowDisappearsBetweenTicks() {
        // Samme liste, to tick: raden er der ved t og borte ved t+1 s —
        // det er nøyaktig det PanelContentView gjør per tick.
        let e = event(start: -1800, end: 0.5)
        XCTAssertEqual(EventFiltering.ongoing([e], now: now).count, 1)
        XCTAssertEqual(
            EventFiltering.ongoing([e], now: now.addingTimeInterval(1)).count, 0
        )
    }

    // MARK: - Hendelse starter

    func testEventStartingExactlyNowIsOngoingNotUpcoming() {
        let e = event(start: 0, end: 1800)
        XCTAssertEqual(EventFiltering.ongoing([e], now: now).map(\.id), ["e"])
        XCTAssertTrue(UpcomingSelection.upcoming([e], now: now).isEmpty,
                      "start == now er pågående — aldri NESTE")
    }

    func testEventMovesFromUpcomingToOngoingWhenItStarts() {
        let e = event(start: 60, end: 1800)
        // Før start: NESTE, ikke pågående.
        XCTAssertEqual(UpcomingSelection.upcoming([e], now: now).map(\.id), ["e"])
        XCTAssertTrue(EventFiltering.ongoing([e], now: now).isEmpty)
        // Ved start: pågående, ikke NESTE — samme liste, senere tick.
        let atStart = now.addingTimeInterval(60)
        XCTAssertEqual(EventFiltering.ongoing([e], now: atStart).map(\.id), ["e"])
        XCTAssertTrue(UpcomingSelection.upcoming([e], now: atStart).isEmpty)
    }

    func testNextMovesUpWhenFirstUpcomingStarts() {
        let a = event(id: "a", start: 60, end: 1800)
        let b = event(id: "b", start: 3600, end: 5400)
        let c = event(id: "c", start: 7200, end: 9000)
        let d = event(id: "d", start: 10800, end: 12600)
        let events = [a, b, c, d]
        XCTAssertEqual(UpcomingSelection.upcoming(events, now: now).map(\.id),
                       ["a", "b", "c"], "maks 3: d venter utenfor lista")
        let later = now.addingTimeInterval(61)
        XCTAssertEqual(UpcomingSelection.upcoming(events, now: later).map(\.id),
                       ["b", "c", "d"], "a startet → NESTE rykker opp og d kommer inn")
        XCTAssertEqual(EventFiltering.ongoing(events, now: later).map(\.id), ["a"])
    }

    // MARK: - Samtidig slutt og start (samme minutt)

    func testOneEndsAndAnotherStartsInSameMinute() {
        let ending = event(id: "ending", start: -1800, end: 30)
        let starting = event(id: "starting", start: 30, end: 3600)
        let events = [ending, starting]

        // Før minuttet: ending pågår, starting er NESTE.
        XCTAssertEqual(EventFiltering.ongoing(events, now: now).map(\.id), ["ending"])
        XCTAssertEqual(UpcomingSelection.upcoming(events, now: now).map(\.id), ["starting"])

        // Nøyaktig ved byttet (t+30): ending ute (end == now), starting inne (start == now).
        let flip = now.addingTimeInterval(30)
        XCTAssertEqual(EventFiltering.ongoing(events, now: flip).map(\.id), ["starting"])
        XCTAssertTrue(UpcomingSelection.upcoming(events, now: flip).isEmpty)
    }

    // MARK: - Tom tilstand

    /// Panelets tom-tilstand-logikk: tom når BÅDE pågående og NESTE er tomme
    /// (samme uttrykk som `PanelContentView` bruker).
    private func isEmptyState(_ events: [MundilfareEvent], now: Date) -> Bool {
        EventFiltering.ongoing(events, now: now).isEmpty
            && UpcomingSelection.upcoming(events, now: now).isEmpty
    }

    func testNoEventsGivesEmptyState() {
        XCTAssertTrue(isEmptyState([], now: now))
    }

    func testOnlyFinishedAndAllDayEventsGivesEmptyState() {
        let done = event(id: "done", start: -3600, end: -1800)
        let allDay = event(id: "allday", start: -3600, end: 36000, allDay: true)
        XCTAssertTrue(isEmptyState([done, allDay], now: now))
    }

    func testOnlyUpcomingIsNotEmptyState() {
        let e = event(start: 600, end: 1800)
        XCTAssertFalse(isEmptyState([e], now: now))
        XCTAssertTrue(EventFiltering.ongoing([e], now: now).isEmpty,
                      "kun NESTE-visning: ingen pågående rader")
    }

    func testDayBecomesEmptyWhenLastEventEnds() {
        let e = event(start: -1800, end: 60)
        XCTAssertFalse(isEmptyState([e], now: now))
        XCTAssertTrue(isEmptyState([e], now: now.addingTimeInterval(60)),
                      "siste hendelse slutter → tom tilstand, panelet består")
    }

    // MARK: - Midnattsgrensen

    func testUpcomingAfterMidnightIsExcludedWhileOngoingSpanningMidnightIsKept() {
        let calendar = Calendar.current
        // 23:30 i kveld.
        let lateNow = calendar.date(
            bySettingHour: 23, minute: 30, second: 0, of: Date()
        )!
        let spansMidnight = MundilfareEvent(
            id: "spans", title: "spans",
            start: lateNow.addingTimeInterval(-600),
            end: lateNow.addingTimeInterval(3600),
            isAllDay: false, calendarID: "cal", calendarColor: nil
        )
        let tomorrow = MundilfareEvent(
            id: "tomorrow", title: "tomorrow",
            start: lateNow.addingTimeInterval(3600), // 00:30 i morgen
            end: lateNow.addingTimeInterval(5400),
            isAllDay: false, calendarID: "cal", calendarColor: nil
        )
        let kept = EventFiltering.remainingToday([spansMidnight, tomorrow], now: lateNow)
        XCTAssertEqual(kept.map(\.id), ["spans"],
                       "pågående over midnatt beholdes; morgendagens ekskluderes")
        XCTAssertTrue(
            UpcomingSelection.upcoming([spansMidnight, tomorrow], now: lateNow).isEmpty
        )
    }

    // MARK: - Re-fetch vs tick (race)

    @MainActor
    func testRefreshAndLaterTickStayConsistent() {
        // Kalenderendring midt i tick-løpet: modellen re-fetcher med klokka t,
        // ticken evaluerer med t+30 s. Utvalgene skal være konsistente med
        // TICKENS now — en hendelse som slutter mellom t og t+30 skal ikke vises.
        var modelNow = now!
        let source = MockEventSource { fetchNow in
            [
                MundilfareEvent(
                    id: "ends-soon", title: "ends-soon",
                    start: fetchNow.addingTimeInterval(-600),
                    end: fetchNow.addingTimeInterval(10),
                    isAllDay: false, calendarID: "mock-work", calendarColor: nil
                ),
                MundilfareEvent(
                    id: "stable", title: "stable",
                    start: fetchNow.addingTimeInterval(-600),
                    end: fetchNow.addingTimeInterval(3600),
                    isAllDay: false, calendarID: "mock-work", calendarColor: nil
                ),
            ]
        }
        let settings = CalendarSettings(
            defaults: UserDefaults(suiteName: "app.mundilfare.tests.\(UUID().uuidString)")!
        )
        let daySelection = DaySelectionModel(clock: { modelNow }, calendar: calendar)
        let model = EventListModel(
            source: source, settings: settings, daySelection: daySelection,
            clock: { modelNow }, calendar: calendar
        )
        model.refresh()
        XCTAssertEqual(model.events.map(\.id), ["ends-soon", "stable"])

        // Tick 30 s senere, UTEN ny fetch: pågående-utvalget bruker tickens now.
        let tickNow = now.addingTimeInterval(30)
        XCTAssertEqual(
            EventFiltering.ongoing(model.events, now: tickNow).map(\.id), ["stable"],
            "hendelsen som sluttet mellom fetch og tick er ute av pågående"
        )

        // Så kommer re-fetchen (EKEventStoreChanged) med ny klokke — kilden
        // genererer hendelsene relativt til NY now, og utvalget følger med
        // (sortert på sluttid synkende: stable øverst).
        modelNow = tickNow
        model.refresh()
        XCTAssertEqual(
            EventFiltering.ongoing(model.events, now: tickNow).map(\.id),
            ["stable", "ends-soon"]
        )
    }
}
