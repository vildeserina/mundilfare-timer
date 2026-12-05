import XCTest
@testable import Mundilfare

/// Enhetstester for `MustDoDisplayModel` — klone av `PanelDisplayStateTests`
/// mot en ISOLERT UserDefaults-suite som tømmes etter hver test.
@MainActor
final class MustDoDisplayStateTests: XCTestCase {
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

    // MARK: - Default og round-trip

    func testFreshDefaultsGivesExpanded() {
        let model = MustDoDisplayModel(defaults: defaults)
        XCTAssertEqual(model.state, .expanded)
        XCTAssertEqual(model.lastVisible, .expanded)
        XCTAssertTrue(model.isVisible)
    }

    func testCollapsedRoundTrip() {
        let first = MustDoDisplayModel(defaults: defaults)
        first.toggleCollapsed()
        XCTAssertEqual(first.state, .collapsed)

        // Ny instans mot samme suite — som en app-omstart.
        let second = MustDoDisplayModel(defaults: defaults)
        XCTAssertEqual(second.state, .collapsed)
        XCTAssertEqual(second.lastVisible, .collapsed)
    }

    func testHiddenRoundTripRemembersCollapsed() {
        let first = MustDoDisplayModel(defaults: defaults)
        first.toggleCollapsed()
        first.hide()
        XCTAssertEqual(first.state, .hidden)

        let second = MustDoDisplayModel(defaults: defaults)
        XCTAssertEqual(second.state, .hidden)
        XCTAssertFalse(second.isVisible)
        XCTAssertEqual(second.visibleState, .collapsed)
        second.show()
        XCTAssertEqual(second.state, .collapsed)
    }

    func testHiddenFromExpandedRestoresExpanded() {
        let model = MustDoDisplayModel(defaults: defaults)
        model.hide()
        model.show()
        XCTAssertEqual(model.state, .expanded)
    }

    // MARK: - Korrupt innhold → fallback expanded

    func testCorruptStateFallsBackToExpanded() {
        defaults.set("halvveis", forKey: MustDoDisplayModel.stateKey)
        let model = MustDoDisplayModel(defaults: defaults)
        XCTAssertEqual(model.state, .expanded)
        XCTAssertEqual(model.lastVisible, .expanded)
    }

    func testWrongTypeFallsBackToExpanded() {
        defaults.set(["ikke", "en", "streng"], forKey: MustDoDisplayModel.stateKey)
        let model = MustDoDisplayModel(defaults: defaults)
        XCTAssertEqual(model.state, .expanded)
    }

    func testHiddenWithCorruptLastVisibleShowsExpanded() {
        defaults.set("hidden", forKey: MustDoDisplayModel.stateKey)
        defaults.set("hidden", forKey: MustDoDisplayModel.lastVisibleKey)
        let model = MustDoDisplayModel(defaults: defaults)
        XCTAssertEqual(model.state, .hidden)
        model.show()
        XCTAssertEqual(model.state, .expanded, "lastVisible kan aldri være hidden")
    }

    func testHiddenWithMissingLastVisibleShowsExpanded() {
        defaults.set("hidden", forKey: MustDoDisplayModel.stateKey)
        let model = MustDoDisplayModel(defaults: defaults)
        model.show()
        XCTAssertEqual(model.state, .expanded)
    }

    // MARK: - Toggling og kantsemantikk

    func testToggleCollapsedFlipsBothWays() {
        let model = MustDoDisplayModel(defaults: defaults)
        model.toggleCollapsed()
        XCTAssertEqual(model.state, .collapsed)
        model.toggleCollapsed()
        XCTAssertEqual(model.state, .expanded)
    }

    func testToggleCollapsedWhileHiddenIsNoop() {
        let model = MustDoDisplayModel(defaults: defaults)
        model.toggleCollapsed() // collapsed
        model.hide()
        model.toggleCollapsed() // skal ikke røre huskeverdien i det stille
        XCTAssertEqual(model.state, .hidden)
        XCTAssertEqual(model.lastVisible, .collapsed)
    }

    func testShowWhileVisibleAndHideWhileHiddenAreNoops() {
        let model = MustDoDisplayModel(defaults: defaults)
        model.show()
        XCTAssertEqual(model.state, .expanded)
        model.hide()
        model.hide()
        XCTAssertEqual(model.state, .hidden)
    }

    func testSetVisibleFromHiddenBringsSectionBack() {
        let model = MustDoDisplayModel(defaults: defaults)
        model.hide()
        model.setVisible(.collapsed)
        XCTAssertEqual(model.state, .collapsed)
        XCTAssertEqual(model.lastVisible, .collapsed)
    }

    func testSetVisibleRejectsHidden() {
        let model = MustDoDisplayModel(defaults: defaults)
        model.setVisible(.hidden)
        XCTAssertEqual(model.state, .expanded)
    }

    func testVisibleStateReflectsLastVisibleWhenHidden() {
        let model = MustDoDisplayModel(defaults: defaults)
        model.setVisible(.collapsed)
        model.hide()
        XCTAssertEqual(model.visibleState, .collapsed)
    }

    /// Seksjonens tilstand er UAVHENGIG av panelets: å skjule må-gjøre skal
    /// aldri røre `panelDisplayState`, og omvendt.
    func testSectionStateIsIndependentOfPanelState() {
        let panel = PanelDisplayModel(defaults: defaults)
        let section = MustDoDisplayModel(defaults: defaults)
        section.hide()
        XCTAssertEqual(panel.state, .full)
        XCTAssertTrue(panel.isVisible)

        panel.hide()
        XCTAssertEqual(section.state, .hidden)
        XCTAssertEqual(
            defaults.string(forKey: MustDoDisplayModel.stateKey), "hidden"
        )
        XCTAssertEqual(
            defaults.string(forKey: PanelDisplayModel.stateKey), "hidden"
        )
    }

    // MARK: - «Race»: meny og chevron om hverandre (alt MainActor-serielt)

    func testInterleavedMenuAndChevronActionsStayConsistent() {
        let model = MustDoDisplayModel(defaults: defaults)
        model.toggleCollapsed()      // chevron: expanded → collapsed
        model.setVisible(.expanded)  // meny
        model.toggleCollapsed()      // chevron: expanded → collapsed
        model.hide()                 // meny: skjul
        model.toggleCollapsed()      // chevron mens skjult: no-op
        model.toggleHidden()         // meny: vis
        XCTAssertEqual(model.state, .collapsed)

        let restarted = MustDoDisplayModel(defaults: defaults)
        XCTAssertEqual(restarted.state, .collapsed)
    }
}
