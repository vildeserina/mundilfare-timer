import XCTest
@testable import Mundilfare

/// Enhetstester for `CalendarSettings` — persistens mot en ISOLERT
/// UserDefaults-suite som tømmes etter hver test.
final class CalendarSettingsTests: XCTestCase {
    private var suiteName: String!
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        suiteName = "app.mundilfare.tests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        suiteName = nil
        super.tearDown()
    }

    private func event(id: String, calendarID: String) -> MundilfareEvent {
        let now = Date()
        return MundilfareEvent(
            id: id, title: "Test", start: now, end: now.addingTimeInterval(1800),
            isAllDay: false, calendarID: calendarID, calendarColor: nil
        )
    }

    // MARK: - Default-på (opt-out-semantikk)

    func testUnknownCalendarIsEnabledByDefault() {
        let settings = CalendarSettings(defaults: defaults)
        XCTAssertTrue(settings.isEnabled("aldri-sett-før"))
    }

    func testFreshDefaultsGivesEmptyDisabledSet() {
        let settings = CalendarSettings(defaults: defaults)
        XCTAssertTrue(settings.disabledCalendarIDs.isEmpty)
    }

    // MARK: - Toggling

    func testDisableThenReenable() {
        let settings = CalendarSettings(defaults: defaults)
        settings.setEnabled(false, forCalendar: "cal-a")
        XCTAssertFalse(settings.isEnabled("cal-a"))
        XCTAssertTrue(settings.isEnabled("cal-b"), "Andre kalendere påvirkes ikke")

        settings.setEnabled(true, forCalendar: "cal-a")
        XCTAssertTrue(settings.isEnabled("cal-a"))
    }

    // MARK: - Persistens round-trip

    func testPersistenceRoundTrip() {
        let first = CalendarSettings(defaults: defaults)
        first.setEnabled(false, forCalendar: "cal-a")
        first.setEnabled(false, forCalendar: "cal-b")
        first.setEnabled(true, forCalendar: "cal-a")

        // Ny instans mot samme suite — som en app-omstart.
        let second = CalendarSettings(defaults: defaults)
        XCTAssertTrue(second.isEnabled("cal-a"))
        XCTAssertFalse(second.isEnabled("cal-b"))
        XCTAssertEqual(second.disabledCalendarIDs, ["cal-b"])
    }

    func testCorruptDefaultsContentFallsBackToAllEnabled() {
        // Feil type under nøkkelen (streng, ikke [String]) → alle på, ingen krasj.
        defaults.set("ikke en liste", forKey: CalendarSettings.defaultsKey)
        let settings = CalendarSettings(defaults: defaults)
        XCTAssertTrue(settings.disabledCalendarIDs.isEmpty)
        XCTAssertTrue(settings.isEnabled("cal-a"))
    }

    func testMixedTypeArrayFallsBackToAllEnabled() {
        defaults.set(["cal-a", 42], forKey: CalendarSettings.defaultsKey)
        let settings = CalendarSettings(defaults: defaults)
        XCTAssertTrue(settings.disabledCalendarIDs.isEmpty)
    }

    // MARK: - Filtrering på tvers (pågående OG NESTE)

    func testFilterRemovesEventsFromDisabledCalendar() {
        let settings = CalendarSettings(defaults: defaults)
        settings.setEnabled(false, forCalendar: "cal-off")

        let kept = event(id: "keep", calendarID: "cal-on")
        let dropped = event(id: "drop", calendarID: "cal-off")
        XCTAssertEqual(settings.filter([kept, dropped]), [kept])
    }

    func testDisabledCalendarFiltersBothOngoingAndUpcoming() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Oslo")!
        let now = calendar.date(from: DateComponents(
            year: 2026, month: 7, day: 28, hour: 13, minute: 0
        ))!

        func e(id: String, calendarID: String, startOffset: TimeInterval) -> MundilfareEvent {
            MundilfareEvent(
                id: id, title: "Test",
                start: now.addingTimeInterval(startOffset),
                end: now.addingTimeInterval(startOffset + 1800),
                isAllDay: false, calendarID: calendarID, calendarColor: nil
            )
        }

        let settings = CalendarSettings(defaults: defaults)
        settings.setEnabled(false, forCalendar: "cal-off")

        let events = [
            e(id: "ongoing-on", calendarID: "cal-on", startOffset: -600),
            e(id: "ongoing-off", calendarID: "cal-off", startOffset: -600),
            e(id: "next-on", calendarID: "cal-on", startOffset: 1800),
            e(id: "next-off", calendarID: "cal-off", startOffset: 900),
        ]

        // Samme filtrerte liste mater begge utvalg — som i EventListModel.
        let visible = settings.filter(events)
        XCTAssertEqual(
            EventFiltering.ongoing(visible, now: now).map(\.id), ["ongoing-on"]
        )
        XCTAssertEqual(
            UpcomingSelection.upcoming(visible, now: now, calendar: calendar).map(\.id),
            ["next-on"],
            "Avslått kalender skal også forsvinne fra NESTE — selv om den starter først"
        )
    }

    func testAllCalendarsDisabledGivesEmptyNotCrash() {
        let settings = CalendarSettings(defaults: defaults)
        settings.setEnabled(false, forCalendar: "cal-a")
        settings.setEnabled(false, forCalendar: "cal-b")

        let events = [
            event(id: "1", calendarID: "cal-a"),
            event(id: "2", calendarID: "cal-b"),
        ]
        XCTAssertTrue(settings.filter(events).isEmpty)
    }
}
