import XCTest
@testable import Mundilfare

/// Enhetstester for `MustDoModel` mot en TEMP-katalog — den ekte mappen
/// røres aldri. Fil-watcheren (kqueue) testes IKKE her: timingen er flaky i
/// testmiljø. Den verifiseres med appen kjørende.
/// Alt under `reload`/`reloadIfChanged`/`toggle` er derimot dekket her.
@MainActor
final class MustDoModelTests: XCTestCase {
    private var root: URL!
    private let day = MustDoStore.fileDateFormatter.date(from: "2026-07-30")!
    private let nextDay = MustDoStore.fileDateFormatter.date(from: "2026-07-31")!

    override func setUpWithError() throws {
        try super.setUpWithError()
        root = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("mustdo-model-\(UUID().uuidString)")
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
        root = nil
        try super.tearDownWithError()
    }

    // MARK: - Hjelpere

    private func makeModel(day: Date? = nil) -> MustDoModel {
        MustDoModel(root: root, day: day ?? self.day, clock: { self.day })
    }

    @discardableResult
    private func writeFile(
        _ items: [MustDoItem], on date: Date? = nil
    ) throws -> URL {
        try MustDoStore.write(
            MustDoDay(items: items), root: root, date: date ?? day
        )
    }

    /// Leser fila som BYTES og dekoder på nytt — modelltilstand teller ikke
    /// som bevis for at noe ble persistert.
    private func readFromDisk(on date: Date? = nil) throws -> MustDoDay {
        let url = MustDoStore.url(root: root, date: date ?? day)
        return try JSONDecoder().decode(
            MustDoDay.self, from: Data(contentsOf: url)
        )
    }

    // MARK: - Rot-oppslag

    func testEnvironmentOverridesEverything() {
        let defaults = UserDefaults(suiteName: "mustdo-root-\(UUID().uuidString)")!
        defaults.set("/tmp/fra-defaults", forKey: MustDoModel.rootKey)
        let url = MustDoModel.resolveRoot(
            environment: [MustDoModel.rootEnvKey: "/tmp/fra-env"],
            defaults: defaults
        )
        XCTAssertEqual(url.path, "/tmp/fra-env")
    }

    func testUserDefaultsRootWhenNoEnvironment() {
        let defaults = UserDefaults(suiteName: "mustdo-root-\(UUID().uuidString)")!
        defaults.set("~/et-sted", forKey: MustDoModel.rootKey)
        let url = MustDoModel.resolveRoot(environment: [:], defaults: defaults)
        XCTAssertEqual(
            url.path, ("~/et-sted" as NSString).expandingTildeInPath,
            "tilde skal ekspanderes"
        )
    }

    func testDefaultRootIsApplicationSupport() {
        let defaults = UserDefaults(suiteName: "mustdo-root-\(UUID().uuidString)")!
        let url = MustDoModel.resolveRoot(environment: [:], defaults: defaults)
        XCTAssertTrue(url.path.hasSuffix("/Application Support/Mundilfare/mustdo"))
        XCTAssertFalse(url.path.hasPrefix("~"))
    }

    // MARK: - Lesing

    func testReloadReadsItems() throws {
        try writeFile([
            MustDoItem(id: "a", text: "Skriv tilbud"),
            MustDoItem(id: "b", text: "Ring tannlegen", done: true, doneAt: "x"),
        ])
        let model = makeModel()
        model.reload()

        XCTAssertEqual(model.items.map(\.id), ["a", "b"])
        XCTAssertEqual(model.total, 2)
        XCTAssertEqual(model.remaining, 1)
        XCTAssertEqual(model.doneCount, 1)
    }

    func testMissingFileGivesEmptyModel() {
        let model = makeModel()
        model.reload()
        XCTAssertTrue(model.items.isEmpty)
        XCTAssertEqual(model.total, 0)
        XCTAssertEqual(model.remaining, 0)
    }

    func testCorruptFileGivesEmptyModelWithoutCrash() throws {
        try FileManager.default.createDirectory(
            at: root, withIntermediateDirectories: true
        )
        try "{ ikke json".write(
            to: MustDoStore.url(root: root, date: day),
            atomically: true, encoding: .utf8
        )
        let model = makeModel()
        model.reload()
        XCTAssertTrue(model.items.isEmpty)
    }

    func testMoreThanFiveItemsArePrefixedAtTheDisplayBoundary() throws {
        try writeFile((1...8).map { MustDoItem(id: "i\($0)", text: "Punkt \($0)") })
        let model = makeModel()
        model.reload()

        XCTAssertEqual(model.items.count, 8, "modellen kjenner hele fila")
        XCTAssertEqual(model.visibleItems.count, MustDoModel.maxVisible)
        XCTAssertEqual(model.visibleItems.map(\.id), ["i1", "i2", "i3", "i4", "i5"])
        XCTAssertEqual(model.total, 5, "telleren følger det som VISES")
        XCTAssertEqual(model.remaining, 5)
    }

    // MARK: - Toggle → disk

    func testToggleFlipsAndPersistsBytesOnDisk() throws {
        try writeFile([
            MustDoItem(id: "a", text: "Skriv tilbud"),
            MustDoItem(id: "b", text: "Ring tannlegen"),
        ])
        let model = makeModel()
        model.reload()
        model.toggle(id: "b")

        XCTAssertEqual(model.items.map(\.done), [false, true])

        let onDisk = try readFromDisk()
        XCTAssertEqual(onDisk.items.map(\.done), [false, true])
        XCTAssertNotNil(onDisk.items[1].doneAt, "doneAt settes ved avkryssing")
        XCTAssertNil(onDisk.items[0].doneAt)
        XCTAssertEqual(onDisk.date, "2026-07-30", "date settes til filnavnets dag")
        XCTAssertNotNil(onDisk.updated)
    }

    func testToggleBackClearsDoneAt() throws {
        try writeFile([MustDoItem(id: "a", text: "A", done: true, doneAt: "før")])
        let model = makeModel()
        model.reload()
        model.toggle(id: "a")

        let onDisk = try readFromDisk()
        XCTAssertEqual(onDisk.items[0].done, false)
        XCTAssertNil(onDisk.items[0].doneAt)
    }

    func testToggleNeverRewritesIDs() throws {
        try writeFile([MustDoItem(id: "en-stabil-slug", text: "A")])
        let model = makeModel()
        model.reload()
        model.toggle(id: "en-stabil-slug")
        XCTAssertEqual(try readFromDisk().items.map(\.id), ["en-stabil-slug"])
    }

    func testToggleOfUnknownIDIsNoop() throws {
        try writeFile([MustDoItem(id: "a", text: "A")])
        let before = try Data(contentsOf: MustDoStore.url(root: root, date: day))

        let model = makeModel()
        model.reload()
        model.toggle(id: "finnes-ikke")

        XCTAssertEqual(model.items.map(\.done), [false])
        let after = try Data(contentsOf: MustDoStore.url(root: root, date: day))
        XCTAssertEqual(before, after, "ingen skriving ved ukjent id")
    }

    /// Read-modify-write mot DISK: en agent som la til et punkt etter at
    /// panelet leste fila, skal ikke miste det av et checkbox-klikk.
    func testTogglePreservesItemsAddedExternallySinceLastRead() throws {
        try writeFile([MustDoItem(id: "a", text: "A")])
        let model = makeModel()
        model.reload()

        // Agenten skriver mellom lesing og klikk.
        try writeFile([
            MustDoItem(id: "a", text: "A"),
            MustDoItem(id: "b", text: "B (lagt til av agent)"),
        ])
        model.toggle(id: "a")

        let onDisk = try readFromDisk()
        XCTAssertEqual(onDisk.items.map(\.id), ["a", "b"])
        XCTAssertEqual(onDisk.items.map(\.done), [true, false])
        XCTAssertEqual(model.items.map(\.id), ["a", "b"])
    }

    func testToggleCreatesDirectoryWhenDirectoryIsMissing() throws {
        // Ingen katalog i det hele tatt — men modellen har punkter i minnet
        // (fila ble slettet under føttene på panelet).
        let model = makeModel()
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.path))
        try writeFile([MustDoItem(id: "a", text: "A")])
        model.reload()
        try FileManager.default.removeItem(at: root)

        model.toggle(id: "a")
        XCTAssertEqual(try readFromDisk().items.map(\.done), [true])
    }

    // MARK: - Endringsdeteksjon (mtime/size) og ekko-suppresjon

    func testReloadIfChangedPicksUpExternalRewrite() throws {
        try writeFile([MustDoItem(id: "a", text: "A")])
        let model = makeModel()
        model.reload()
        XCTAssertEqual(model.items.count, 1)

        // Ekstern omskriving (agent/editor) — ny størrelse, ny mtime.
        try writeFile([
            MustDoItem(id: "a", text: "A"),
            MustDoItem(id: "b", text: "B"),
            MustDoItem(id: "c", text: "C"),
        ])
        model.reloadIfChanged()
        XCTAssertEqual(model.items.map(\.id), ["a", "b", "c"])
    }

    func testReloadIfChangedPicksUpAFileThatDidNotExistYet() {
        let model = makeModel()
        model.reload()
        XCTAssertTrue(model.items.isEmpty)

        XCTAssertNoThrow(try writeFile([MustDoItem(id: "a", text: "A")]))
        model.reloadIfChanged()
        XCTAssertEqual(model.items.map(\.id), ["a"])
    }

    func testReloadIfChangedPicksUpDeletion() throws {
        try writeFile([MustDoItem(id: "a", text: "A")])
        let model = makeModel()
        model.reload()

        try FileManager.default.removeItem(at: MustDoStore.url(root: root, date: day))
        model.reloadIfChanged()
        XCTAssertTrue(model.items.isEmpty)
    }

    /// Ekko-suppresjonen: appens EGEN skriving stashes, så watcher-/poll-
    /// stien finner «ingen endring» og lar modellen stå urørt.
    func testOwnWriteDoesNotEcho() throws {
        try writeFile([MustDoItem(id: "a", text: "A")])
        let model = makeModel()
        model.reload()
        model.toggle(id: "a")
        let afterToggle = model.items

        // Simuler at katalog-watcheren melder appens egen skriving.
        model.reloadIfChanged()
        XCTAssertEqual(model.items, afterToggle)

        // …og at fila faktisk ikke ble rørt av det.
        XCTAssertEqual(try readFromDisk().items.map(\.done), [true])
    }

    // MARK: - setDay (dagsrullering)

    func testSetDaySwitchesFile() throws {
        try writeFile([MustDoItem(id: "i-dag", text: "I dag")])
        try writeFile([MustDoItem(id: "i-morgen", text: "I morgen")], on: nextDay)

        let model = makeModel()
        model.reload()
        XCTAssertEqual(model.items.map(\.id), ["i-dag"])

        model.setDay(nextDay)
        XCTAssertEqual(model.items.map(\.id), ["i-morgen"])
    }

    func testSetDayToDayWithoutFileGivesEmptyList() throws {
        try writeFile([MustDoItem(id: "i-dag", text: "I dag")])
        let model = makeModel()
        model.reload()

        model.setDay(nextDay)
        XCTAssertTrue(model.items.isEmpty, "seksjonen forsvinner, ingen mas")
        XCTAssertEqual(model.total, 0)
    }

    func testSetDayToSameDayIsNoop() throws {
        try writeFile([MustDoItem(id: "a", text: "A")])
        let model = makeModel()
        model.reload()

        // En annen klokkeslett samme dag → samme startOfDay → ingen bytte.
        let laterSameDay = day.addingTimeInterval(3600 * 13)
        model.setDay(laterSameDay)
        XCTAssertEqual(model.items.map(\.id), ["a"])
    }

    func testToggleAfterSetDayWritesToTheNewDaysFile() throws {
        try writeFile([MustDoItem(id: "i-morgen", text: "I morgen")], on: nextDay)
        let model = makeModel()
        model.start()
        model.setDay(nextDay)
        model.toggle(id: "i-morgen")
        model.stop()

        XCTAssertEqual(try readFromDisk(on: nextDay).items.map(\.done), [true])
        XCTAssertFalse(
            FileManager.default.fileExists(
                atPath: MustDoStore.url(root: root, date: day).path
            ),
            "gårsdagens fil skal ikke opprettes av et klikk"
        )
    }

    /// Hver `setDay` kansellerer den gamle `DispatchSource`; cancel-handleren
    /// lukker fd-en. Uten det ville et døgn med mange rulleringer lekke
    /// deskriptorer. Måler faktiske åpne fd-er, ikke bare at koden kjører.
    func testRepeatedSetDayDoesNotLeakFileDescriptors() throws {
        try writeFile([MustDoItem(id: "a", text: "A")])
        let model = makeModel()
        model.start()

        // La et par rulleringer varme opp (første watcher, evt. cacher).
        for offset in 1...3 {
            model.setDay(day.addingTimeInterval(86400 * Double(offset)))
        }
        // `DispatchSource.cancel()` kjører cancel-handleren (som lukker fd-en)
        // ASYNKRONT på kildens kø — her hovedkøen. Kjør runloopen slik at de
        // faktisk får gå før vi teller.
        drainMainQueue()
        let baseline = Self.openFileDescriptorCount()

        for offset in 4...60 {
            model.setDay(day.addingTimeInterval(86400 * Double(offset)))
        }
        model.stop()
        drainMainQueue()
        let after = Self.openFileDescriptorCount()

        XCTAssertLessThanOrEqual(
            after, baseline,
            "58 dagsrulleringer skal ikke etterlate åpne deskriptorer (\(baseline) → \(after))"
        )
    }

    private func drainMainQueue(_ seconds: TimeInterval = 0.3) {
        RunLoop.current.run(until: Date().addingTimeInterval(seconds))
    }

    private static func openFileDescriptorCount() -> Int {
        var count = 0
        for fd in Int32(0)..<getdtablesize() where fcntl(fd, F_GETFD) != -1 {
            count += 1
        }
        return count
    }

    // MARK: - tick (mtime-pollen)

    func testTickPollsEveryTenthCall() throws {
        try writeFile([MustDoItem(id: "a", text: "A")])
        let model = makeModel()
        model.reload()

        try writeFile([MustDoItem(id: "a", text: "A"), MustDoItem(id: "b", text: "B")])
        for _ in 1...(MustDoModel.pollTickInterval - 1) { model.tick() }
        XCTAssertEqual(model.items.count, 1, "pollen har ikke gått ennå")

        model.tick()
        XCTAssertEqual(model.items.map(\.id), ["a", "b"])
    }
}
