import XCTest
@testable import Mundilfare

/// `refreshSources()`-veien. Bakgrunnen: nye kalenderblokker dukket opp i
/// panelet minutter for sent.
///
/// `.EKEventStoreChanged` fyrer først når den LOKALE kalenderdatabasen har
/// endret seg, og for en Google-gruppekalender skjer det etter macOS' eget
/// CalDAV-pollintervall. Uten et aktivt `refreshSourcesIfNecessary()` venter
/// panelet passivt på det intervallet. Disse testene låser at kallet faktisk
/// når kilden, og at det ikke drar med seg en fetch på egen hånd.
@MainActor
final class RefreshSourcesTests: XCTestCase {
    /// Spion som teller kallene og skiller dem fra hverandre.
    private final class SpySource: EventSource {
        var onChange: (() -> Void)?
        var access: CalendarAccess = .granted

        private(set) var refreshSourcesCallCount = 0
        private(set) var eventsCallCount = 0

        func requestAccess() async -> CalendarAccess { access }

        func refreshSources() {
            refreshSourcesCallCount += 1
        }

        func events(from start: Date, to end: Date) -> [MundilfareEvent] {
            eventsCallCount += 1
            return []
        }

        func calendars() -> [MundilfareCalendar] { [] }
    }

    private var suiteName: String!
    private var defaults: UserDefaults!
    private var clock: Date!

    override func setUp() {
        super.setUp()
        suiteName = "app.mundilfare.tests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Oslo")!
        clock = c.date(from: DateComponents(
            year: 2026, month: 8, day: 5, hour: 13, minute: 0
        ))!
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        suiteName = nil
        super.tearDown()
    }

    private func makeModel(_ source: SpySource) -> EventListModel {
        let now = clock!
        return EventListModel(
            source: source,
            settings: CalendarSettings(defaults: defaults),
            daySelection: DaySelectionModel(clock: { now }),
            clock: { now }
        )
    }

    func testRefreshSourcesReachesTheSource() {
        let source = SpySource()
        let model = makeModel(source)
        XCTAssertEqual(source.refreshSourcesCallCount, 0)

        model.refreshSources()
        XCTAssertEqual(source.refreshSourcesCallCount, 1)
    }

    /// Kallet ber bare kilden synke — det henter ingenting selv. Ferske data
    /// kommer via `onChange` → `refresh()`, som er den eneste fetch-veien.
    func testRefreshSourcesDoesNotFetch() {
        let source = SpySource()
        let model = makeModel(source)
        let before = source.eventsCallCount

        model.refreshSources()
        XCTAssertEqual(
            source.eventsCallCount, before,
            "refreshSources skal ikke hente — det er onChange sin jobb"
        )
    }

    /// Når kilden melder at data har landet, skal modellen faktisk hente.
    /// Det er denne koblingen som gjør et sync-kall synlig i panelet.
    func testOnChangeFromSourceTriggersFetch() {
        let source = SpySource()
        let model = makeModel(source)
        model.refresh()
        let before = source.eventsCallCount

        source.onChange?()

        // `onChange` hopper via `Task { @MainActor in … }` — la løkka løpe.
        let done = expectation(description: "refresh etter onChange")
        Task { @MainActor in done.fulfill() }
        wait(for: [done], timeout: 1)

        XCTAssertGreaterThan(
            source.eventsCallCount, before,
            "en endringsmelding fra kilden skal gi ny fetch"
        )
    }

    /// Kilder uten server bak seg (mock, tester) arver en no-op — protokollen
    /// skal ikke tvinge alle implementasjoner til å bry seg.
    func testMockSourceInheritsNoOpRefresh() {
        let mock = MockEventSource.standard()
        mock.refreshSources() // skal ikke krasje
    }
}
