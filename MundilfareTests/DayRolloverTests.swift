import XCTest
@testable import Mundilfare

/// REGRESJONSTESTEN for midnattsbuggen: panelet viste «Ingen flere
/// hendelser i dag» med full kalender fordi ingenting re-fetchet hendelsene
/// ved dagsbytte — `rawEvents` sto igjen med gårsdagens vindu.
///
/// Testene kjører hele kjeden `DaySelectionModel` → `EventListModel` med
/// injisert, muterbar klokke — akkurat slik ticken/notifikasjonene driver den
/// i appen.
final class DayRolloverTests: XCTestCase {
    private var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Oslo")!
        return c
    }()

    private func date(
        _ year: Int, _ month: Int, _ day: Int,
        _ hour: Int = 0, _ minute: Int = 0, _ second: Int = 0
    ) -> Date {
        calendar.date(from: DateComponents(
            year: year, month: month, day: day,
            hour: hour, minute: minute, second: second
        ))!
    }

    private func event(id: String, start: Date, end: Date) -> MundilfareEvent {
        MundilfareEvent(
            id: id, title: id, start: start, end: end,
            isAllDay: false, calendarID: "mock-work", calendarColor: nil
        )
    }

    private func freshSettings() -> CalendarSettings {
        CalendarSettings(
            defaults: UserDefaults(suiteName: "app.mundilfare.tests.\(UUID().uuidString)")!
        )
    }

    /// Kilde med FASTE hendelser (uavhengig av anker): et møte i går (27.),
    /// dagens ferdige møte (28.) og morgendagens to møter (29.) — som en
    /// ekte kalender rundt midnatt.
    private func fixedSource() -> MockEventSource {
        let events = [
            event(
                id: "day-before-meeting",
                start: date(2026, 7, 27, 11, 0), end: date(2026, 7, 27, 12, 0)
            ),
            event(
                id: "todays-finished-meeting",
                start: date(2026, 7, 28, 14, 0), end: date(2026, 7, 28, 15, 0)
            ),
            event(
                id: "new-day-standup",
                start: date(2026, 7, 29, 9, 0), end: date(2026, 7, 29, 9, 15)
            ),
            event(
                id: "new-day-workshop",
                start: date(2026, 7, 29, 10, 0), end: date(2026, 7, 29, 11, 30)
            ),
        ]
        return MockEventSource { _ in events }
    }

    @MainActor
    func testMidnightRolloverFetchesNewDaysEvents() {
        // 23:59 den 28.: dagens hendelser er ferdige → tom liste (buggens utgangspunkt).
        var now = date(2026, 7, 28, 23, 59)
        let daySelection = DaySelectionModel(clock: { now }, calendar: calendar)
        let model = EventListModel(
            source: fixedSource(), settings: freshSettings(),
            daySelection: daySelection, clock: { now }, calendar: calendar
        )
        model.refresh()
        XCTAssertTrue(model.events.isEmpty, "kl. 23:59 er dagen tom — korrekt")

        // Midnatt passerer. FØR fixen: ingenting skjedde — lista forble tom
        // hele den nye dagen. MED fixen: tick-sjekken ser dagsbyttet …
        now = date(2026, 7, 29, 0, 0, 30)
        XCTAssertTrue(daySelection.update(now: now), "døgnet skal rulle")

        // … og sink-en på $today har allerede trigget refresh; den nye
        // dagens hendelser er hentet.
        XCTAssertEqual(
            model.events.map(\.id), ["new-day-standup", "new-day-workshop"],
            "den nye dagens hendelser vises uten våkning/kalenderendring"
        )
    }

    @MainActor
    func testRolloverResetsActiveBrowsingToNewToday() {
        var now = date(2026, 7, 28, 23, 59)
        let daySelection = DaySelectionModel(clock: { now }, calendar: calendar)
        let model = EventListModel(
            source: fixedSource(), settings: freshSettings(),
            daySelection: daySelection, clock: { now }, calendar: calendar
        )
        model.refresh()

        // Brukeren står og blar i +3 når midnatt passerer.
        daySelection.step(3)
        XCTAssertFalse(daySelection.isToday)

        now = date(2026, 7, 29, 0, 1)
        XCTAssertTrue(daySelection.update(now: now))
        XCTAssertTrue(daySelection.isToday, "rullering hopper hjem til (ny) i dag")
        XCTAssertEqual(model.events.map(\.id), ["new-day-standup", "new-day-workshop"])
    }

    @MainActor
    func testBrowsingOtherDayShowsWholePlannedDay() {
        // Kl. 23:59 den 28.: bla til i morgen → HELE morgendagen vises
        // (plannedDay), stigende på start.
        let now = date(2026, 7, 28, 23, 59)
        let daySelection = DaySelectionModel(clock: { now }, calendar: calendar)
        let model = EventListModel(
            source: fixedSource(), settings: freshSettings(),
            daySelection: daySelection, clock: { now }, calendar: calendar
        )
        model.refresh()
        XCTAssertTrue(model.events.isEmpty)

        daySelection.step(1)
        XCTAssertEqual(model.events.map(\.id), ["new-day-standup", "new-day-workshop"])

        // Og i går (27.): viser gårsdagens (ferdige) møte — dagsplan, ikke
        // «gjenværende».
        daySelection.step(-2)
        XCTAssertEqual(model.events.map(\.id), ["day-before-meeting"])

        // Tilbake til i dag: gjenværende-semantikken igjen (tom kl. 23:59).
        daySelection.reset()
        XCTAssertTrue(model.events.isEmpty)
    }
}
