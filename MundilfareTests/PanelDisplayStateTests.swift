import XCTest
@testable import Mundilfare

/// Enhetstester for `PanelDisplayModel` — persistens mot en ISOLERT
/// UserDefaults-suite som tømmes etter hver test (mønster fra
/// `CalendarSettingsTests`).
@MainActor
final class PanelDisplayStateTests: XCTestCase {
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

    func testFreshDefaultsGivesFull() {
        let model = PanelDisplayModel(defaults: defaults)
        XCTAssertEqual(model.state, .full)
        XCTAssertEqual(model.lastVisible, .full)
        XCTAssertTrue(model.isVisible)
    }

    func testMiniRoundTrip() {
        let first = PanelDisplayModel(defaults: defaults)
        first.toggleMini()
        XCTAssertEqual(first.state, .mini)

        // Ny instans mot samme suite — som en app-omstart.
        let second = PanelDisplayModel(defaults: defaults)
        XCTAssertEqual(second.state, .mini)
        XCTAssertEqual(second.lastVisible, .mini)
    }

    func testHiddenRoundTripRemembersMini() {
        let first = PanelDisplayModel(defaults: defaults)
        first.toggleMini()
        first.hide()
        XCTAssertEqual(first.state, .hidden)

        // Omstart mens skjult: forblir skjult, og «Vis» gjenoppretter mini.
        let second = PanelDisplayModel(defaults: defaults)
        XCTAssertEqual(second.state, .hidden)
        XCTAssertFalse(second.isVisible)
        XCTAssertEqual(second.visibleState, .mini)
        second.show()
        XCTAssertEqual(second.state, .mini)
    }

    func testHiddenFromFullRestoresFull() {
        let model = PanelDisplayModel(defaults: defaults)
        model.hide()
        model.show()
        XCTAssertEqual(model.state, .full)
    }

    // MARK: - Korrupt innhold → fallback full

    func testCorruptStateFallsBackToFull() {
        defaults.set("gigantisk", forKey: PanelDisplayModel.stateKey)
        let model = PanelDisplayModel(defaults: defaults)
        XCTAssertEqual(model.state, .full)
        XCTAssertEqual(model.lastVisible, .full)
    }

    func testWrongTypeFallsBackToFull() {
        defaults.set(42, forKey: PanelDisplayModel.stateKey)
        let model = PanelDisplayModel(defaults: defaults)
        XCTAssertEqual(model.state, .full)
    }

    func testHiddenWithCorruptLastVisibleShowsFull() {
        defaults.set("hidden", forKey: PanelDisplayModel.stateKey)
        defaults.set("hidden", forKey: PanelDisplayModel.lastVisibleKey)
        let model = PanelDisplayModel(defaults: defaults)
        XCTAssertEqual(model.state, .hidden)
        model.show()
        XCTAssertEqual(model.state, .full, "lastVisible kan aldri være hidden")
    }

    func testHiddenWithMissingLastVisibleShowsFull() {
        defaults.set("hidden", forKey: PanelDisplayModel.stateKey)
        let model = PanelDisplayModel(defaults: defaults)
        model.show()
        XCTAssertEqual(model.state, .full)
    }

    // MARK: - Toggling og kantsemantikk

    func testToggleMiniFlipsBothWays() {
        let model = PanelDisplayModel(defaults: defaults)
        model.toggleMini()
        XCTAssertEqual(model.state, .mini)
        model.toggleMini()
        XCTAssertEqual(model.state, .full)
    }

    func testToggleMiniWhileHiddenIsNoop() {
        let model = PanelDisplayModel(defaults: defaults)
        model.toggleMini() // mini
        model.hide()
        model.toggleMini() // skal ikke røre huskeverdien i det stille
        XCTAssertEqual(model.state, .hidden)
        XCTAssertEqual(model.lastVisible, .mini)
    }

    func testShowWhileVisibleAndHideWhileHiddenAreNoops() {
        let model = PanelDisplayModel(defaults: defaults)
        model.show()
        XCTAssertEqual(model.state, .full)
        model.hide()
        model.hide()
        XCTAssertEqual(model.state, .hidden)
    }

    func testSetVisibleFromHiddenBringsPanelBackInChosenState() {
        let model = PanelDisplayModel(defaults: defaults)
        model.hide()
        model.setVisible(.mini)
        XCTAssertEqual(model.state, .mini)
        XCTAssertEqual(model.lastVisible, .mini)
    }

    func testSetVisibleRejectsHidden() {
        let model = PanelDisplayModel(defaults: defaults)
        model.setVisible(.hidden)
        XCTAssertEqual(model.state, .full)
    }

    func testVisibleStateReflectsLastVisibleWhenHidden() {
        let model = PanelDisplayModel(defaults: defaults)
        model.setVisible(.mini)
        model.hide()
        XCTAssertEqual(model.visibleState, .mini)
    }

    // MARK: - «Race»: meny og chevron om hverandre (alt MainActor-serielt)

    func testInterleavedMenuAndChevronActionsStayConsistent() {
        let model = PanelDisplayModel(defaults: defaults)
        model.toggleMini()      // chevron: full → mini
        model.setVisible(.full) // meny: full
        model.toggleMini()      // chevron: full → mini
        model.hide()            // meny: skjul
        model.toggleMini()      // chevron mens skjult: no-op
        model.toggleHidden()    // meny: vis
        XCTAssertEqual(model.state, .mini)

        let restarted = PanelDisplayModel(defaults: defaults)
        XCTAssertEqual(restarted.state, .mini)
    }
}
