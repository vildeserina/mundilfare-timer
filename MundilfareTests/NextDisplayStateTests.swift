import XCTest
@testable import Mundilfare

/// Enhetstester for `NextDisplayModel` mot en ISOLERT
/// UserDefaults-suite som tømmes etter hver test — samme form som
/// `MustDoDisplayStateTests`.
@MainActor
final class NextDisplayStateTests: XCTestCase {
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

    func testFreshDefaultsGivesCollapsedWithThree() {
        let model = NextDisplayModel(defaults: defaults)
        XCTAssertEqual(model.state, .collapsed)
        XCTAssertEqual(model.count, NextDisplayModel.defaultCount)
        XCTAssertEqual(model.count, 3)
    }

    func testExpandedRoundTrip() {
        let first = NextDisplayModel(defaults: defaults)
        first.toggleCollapsed()
        XCTAssertEqual(first.state, .expanded)

        // Ny instans mot samme suite — som en app-omstart.
        let second = NextDisplayModel(defaults: defaults)
        XCTAssertEqual(second.state, .expanded)
    }

    func testCountRoundTrip() {
        let first = NextDisplayModel(defaults: defaults)
        first.setCount(7)
        let second = NextDisplayModel(defaults: defaults)
        XCTAssertEqual(second.count, 7)
    }

    func testStateAndCountPersistIndependently() {
        let first = NextDisplayModel(defaults: defaults)
        first.setCount(5)
        first.toggleCollapsed()

        let second = NextDisplayModel(defaults: defaults)
        XCTAssertEqual(second.state, .expanded)
        XCTAssertEqual(second.count, 5, "antallet gjelder fortsatt når du kollapser igjen")
        second.toggleCollapsed()
        XCTAssertEqual(second.count, 5)
    }

    // MARK: - Korrupt innhold → trygge defaults

    func testCorruptStateFallsBackToCollapsed() {
        defaults.set("halvveis", forKey: NextDisplayModel.stateKey)
        let model = NextDisplayModel(defaults: defaults)
        XCTAssertEqual(model.state, .collapsed, "panelet skal starte kompakt")
    }

    func testWrongTypeStateFallsBackToCollapsed() {
        defaults.set(["ikke", "en", "streng"], forKey: NextDisplayModel.stateKey)
        let model = NextDisplayModel(defaults: defaults)
        XCTAssertEqual(model.state, .collapsed)
    }

    /// `hidden` finnes ikke for NESTE — en lagret verdi derfra (håndredigert
    /// plist, eller en framtidig utvidelse rullet tilbake) skal ikke gi
    /// en usynlig seksjon.
    func testHiddenIsNotAValidNextState() {
        defaults.set("hidden", forKey: NextDisplayModel.stateKey)
        let model = NextDisplayModel(defaults: defaults)
        XCTAssertEqual(model.state, .collapsed)
    }

    func testMissingCountFallsBackToDefault() {
        let model = NextDisplayModel(defaults: defaults)
        XCTAssertEqual(model.count, NextDisplayModel.defaultCount)
    }

    func testZeroStoredCountFallsBackToLowerBound() {
        // 0 er både «mangler» og en lagret null i UserDefaults-semantikken —
        // begge skal ende på noe brukbart, aldri på en tom seksjon.
        defaults.set(0, forKey: NextDisplayModel.countKey)
        let model = NextDisplayModel(defaults: defaults)
        XCTAssertEqual(model.count, NextDisplayModel.countRange.lowerBound)
    }

    func testWrongTypeCountFallsBackToDefault() {
        defaults.set("tre", forKey: NextDisplayModel.countKey)
        let model = NextDisplayModel(defaults: defaults)
        XCTAssertEqual(model.count, NextDisplayModel.defaultCount)
    }

    func testStoredCountAboveRangeIsClampedOnLoad() {
        defaults.set(999, forKey: NextDisplayModel.countKey)
        let model = NextDisplayModel(defaults: defaults)
        XCTAssertEqual(model.count, NextDisplayModel.countRange.upperBound)
    }

    // MARK: - Clamping av antall

    func testSetCountClampsBelowRange() {
        let model = NextDisplayModel(defaults: defaults)
        model.setCount(0)
        XCTAssertEqual(model.count, NextDisplayModel.countRange.lowerBound)
        model.setCount(-5)
        XCTAssertEqual(model.count, NextDisplayModel.countRange.lowerBound)
    }

    func testSetCountClampsAboveRange() {
        let model = NextDisplayModel(defaults: defaults)
        model.setCount(50)
        XCTAssertEqual(model.count, NextDisplayModel.countRange.upperBound)
    }

    func testSetCountAcceptsBothBounds() {
        let model = NextDisplayModel(defaults: defaults)
        model.setCount(NextDisplayModel.countRange.lowerBound)
        XCTAssertEqual(model.count, NextDisplayModel.countRange.lowerBound)
        model.setCount(NextDisplayModel.countRange.upperBound)
        XCTAssertEqual(model.count, NextDisplayModel.countRange.upperBound)
    }

    /// En stepper som treffer taket skal ikke låse seg — clampet verdi
    /// persisteres, så neste steg nedover virker.
    func testClampedCountPersistsAndCanStepBackDown() {
        let first = NextDisplayModel(defaults: defaults)
        first.setCount(999)
        let second = NextDisplayModel(defaults: defaults)
        XCTAssertEqual(second.count, NextDisplayModel.countRange.upperBound)
        second.setCount(second.count - 1)
        XCTAssertEqual(second.count, NextDisplayModel.countRange.upperBound - 1)
    }

    // MARK: - Toggling

    func testToggleFlipsBothWays() {
        let model = NextDisplayModel(defaults: defaults)
        model.toggleCollapsed()
        XCTAssertEqual(model.state, .expanded)
        model.toggleCollapsed()
        XCTAssertEqual(model.state, .collapsed)
    }

    func testSetStateToSameValueIsNoop() {
        let model = NextDisplayModel(defaults: defaults)
        model.setState(.collapsed)
        XCTAssertEqual(model.state, .collapsed)
        XCTAssertNil(
            defaults.string(forKey: NextDisplayModel.stateKey),
            "en no-op skal ikke skrive til disk"
        )
    }

    // MARK: - Uavhengighet fra de andre seksjonene

    /// NESTE, må-gjøre og panelet eier hver sin nøkkel — å endre én skal
    /// aldri røre de andre.
    func testNextStateIsIndependentOfPanelAndMustDo() {
        let panel = PanelDisplayModel(defaults: defaults)
        let mustDo = MustDoDisplayModel(defaults: defaults)
        let neste = NextDisplayModel(defaults: defaults)

        neste.toggleCollapsed()
        neste.setCount(8)

        XCTAssertEqual(panel.state, .full)
        XCTAssertEqual(mustDo.state, .expanded)
        XCTAssertEqual(
            defaults.string(forKey: NextDisplayModel.stateKey), "expanded"
        )
        XCTAssertNil(
            defaults.string(forKey: PanelDisplayModel.stateKey),
            "NESTE skal ikke skrive panelets nøkkel"
        )
        XCTAssertNil(
            defaults.string(forKey: MustDoDisplayModel.stateKey),
            "NESTE skal ikke skrive må-gjøres nøkkel"
        )
    }

    // MARK: - Grensen mot utvalget

    /// Kontrakten `PanelContentView` hviler på: kollapset viser `count`
    /// første, utvidet viser alt. Speiler beskjæringen i view-laget.
    func testCountBoundsThePrefixPanelContentViewTakes() {
        let model = NextDisplayModel(defaults: defaults)
        model.setCount(3)
        let sevenEvents = Array(1...7)

        XCTAssertEqual(Array(sevenEvents.prefix(model.count)), [1, 2, 3])

        model.toggleCollapsed() // expanded
        XCTAssertEqual(model.state, .expanded)
    }

    /// Færre hendelser enn `count` skal aldri gi en kortere liste enn det som
    /// finnes — `prefix` er trygg, men grensen er verdt å låse.
    func testPrefixWithFewerEventsThanCountKeepsAll() {
        let model = NextDisplayModel(defaults: defaults)
        model.setCount(5)
        let twoEvents = [1, 2]
        XCTAssertEqual(Array(twoEvents.prefix(model.count)), [1, 2])
    }
}
