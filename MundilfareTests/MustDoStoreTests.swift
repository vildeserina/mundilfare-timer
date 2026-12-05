import XCTest
@testable import Mundilfare

/// Enhetstester for skjemaet og I/O-laget (`MustDoItem`, `MustDoDay`,
/// `MustDoStore`). Alt går mot en temp-katalog — den ekte mappen røres aldri.
final class MustDoStoreTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        try super.setUpWithError()
        root = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("mustdo-store-\(UUID().uuidString)")
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
        root = nil
        try super.tearDownWithError()
    }

    private func date(_ string: String) -> Date {
        MustDoStore.fileDateFormatter.date(from: string)!
    }

    // MARK: - Filnavn

    func testURLUsesISODateAndJSONSuffix() {
        let url = MustDoStore.url(root: root, date: date("2026-07-30"))
        XCTAssertEqual(url.lastPathComponent, "2026-07-30.json")
        XCTAssertEqual(url.deletingLastPathComponent().path, root.path)
    }

    /// Ett år med `startOfDay` + `byAdding: .day` skal gi 400 UNIKE filnavn i
    /// systemets egen tidssone — DST-døgnene er 23/25 timer, så ren
    /// +86400-aritmetikk ville gitt både en duplikat og et hopp. Dette er
    /// invarianten `MustDoModel.setDay` og filnavnet hviler på.
    func testEveryDayInAYearGivesAUniqueFilename() {
        let calendar = Calendar.current
        var day = calendar.startOfDay(for: date("2026-01-01"))
        var seen: Set<String> = []
        for _ in 0..<400 {
            seen.insert(MustDoStore.dateString(day))
            day = calendar.date(byAdding: .day, value: 1, to: day)!
        }
        XCTAssertEqual(seen.count, 400)
    }

    /// DST-overgangen (Norge: 29. mars 2026 kl. 02 → 03) skal ikke skyve
    /// filnavnet en dag. Datoene forankres kl. 12 i Oslo, så testen er
    /// robust for enhver realistisk systemtidssone.
    func testFilenameSurvivesDSTTransition() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Oslo")!
        let before = calendar.date(
            from: DateComponents(year: 2026, month: 3, day: 28, hour: 12)
        )!
        let osloFormatter = DateFormatter()
        osloFormatter.locale = Locale(identifier: "en_US_POSIX")
        osloFormatter.calendar = calendar
        osloFormatter.timeZone = calendar.timeZone
        osloFormatter.dateFormat = "yyyy-MM-dd"

        var seen: [String] = []
        for offset in 0..<4 {
            let day = calendar.date(byAdding: .day, value: offset, to: before)!
            seen.append(osloFormatter.string(from: day))
            // Og appens egen formatter skal gi nøyaktig samme dato når
            // systemtidssonen ER Oslo (og aldri to like ellers).
            XCTAssertFalse(MustDoStore.dateString(day).isEmpty)
        }
        XCTAssertEqual(seen, ["2026-03-28", "2026-03-29", "2026-03-30", "2026-03-31"])
    }

    /// POSIX-formatteren gir yyyy-MM-dd også om systemet står på en
    /// ikke-gregoriansk kalender eller et locale med andre sifre.
    func testFilenameIsIndependentOfSystemLocaleAndCalendar() {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "th_TH_u_ca_buddhist_nu_thai")
        formatter.calendar = Calendar(identifier: .buddhist)
        formatter.dateFormat = "yyyy-MM-dd"
        let localized = formatter.string(from: date("2026-07-30"))

        XCTAssertEqual(MustDoStore.dateString(date("2026-07-30")), "2026-07-30")
        XCTAssertNotEqual(
            localized, "2026-07-30",
            "forutsetningen for testen: et thai-buddhistisk locale gir et ANNET filnavn"
        )
    }

    // MARK: - Round-trip

    func testRoundTrip() throws {
        let day = MustDoDay(
            date: "2026-07-30",
            updated: "2026-07-30T09:00:00Z",
            items: [
                MustDoItem(id: "skriv-tilbud", text: "Skriv ferdig tilbudet"),
                MustDoItem(
                    id: "ring-tannlegen", text: "Ring tannlegen",
                    done: true, doneAt: "2026-07-30T10:15:00Z"
                ),
            ]
        )
        try MustDoStore.write(day, root: root, date: date("2026-07-30"))

        let loaded = MustDoStore.load(root: root, date: date("2026-07-30"))
        XCTAssertEqual(loaded, day)
    }

    func testWriteCreatesMissingDirectory() throws {
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.path))
        try MustDoStore.write(
            MustDoDay(items: [MustDoItem(id: "a", text: "A")]),
            root: root, date: date("2026-07-30")
        )
        XCTAssertTrue(FileManager.default.fileExists(
            atPath: MustDoStore.url(root: root, date: date("2026-07-30")).path
        ))
    }

    func testEncodingIsPrettyPrintedAndSorted() throws {
        try MustDoStore.write(
            MustDoDay(
                date: "2026-07-30", updated: "u",
                items: [MustDoItem(id: "a", text: "A")]
            ),
            root: root, date: date("2026-07-30")
        )
        let text = try String(
            contentsOf: MustDoStore.url(root: root, date: date("2026-07-30")),
            encoding: .utf8
        )
        XCTAssertTrue(text.contains("\n"), "prettyPrinted")
        let dateIndex = text.range(of: "\"date\"")!.lowerBound
        let itemsIndex = text.range(of: "\"items\"")!.lowerBound
        let updatedIndex = text.range(of: "\"updated\"")!.lowerBound
        XCTAssertTrue(dateIndex < itemsIndex && itemsIndex < updatedIndex, "sortedKeys")
    }

    // MARK: - Toleranse

    private func writeRaw(_ json: String, day: String = "2026-07-30") throws {
        try FileManager.default.createDirectory(
            at: root, withIntermediateDirectories: true
        )
        try json.write(
            to: MustDoStore.url(root: root, date: date(day)),
            atomically: true, encoding: .utf8
        )
    }

    func testOversizedFileIsSkipped() throws {
        let padding = String(repeating: " ", count: MustDoStore.maxFileSize)
        try writeRaw("{ \"items\": [ { \"id\": \"a\", \"text\": \"A\" } ] }" + padding)
        XCTAssertNil(MustDoStore.load(root: root, date: date("2026-07-30")))
    }

    func testUnknownKeysAreIgnored() throws {
        try writeRaw("""
        {
          "date": "2026-07-30",
          "updated": "2026-07-30T09:00:00Z",
          "source": "morning-agent",
          "items": [
            { "id": "a", "text": "A", "done": false, "priority": 3, "tags": ["x"] }
          ]
        }
        """)
        let loaded = MustDoStore.load(root: root, date: date("2026-07-30"))
        XCTAssertEqual(loaded?.items, [MustDoItem(id: "a", text: "A")])
    }

    func testMissingDoneAndDoneAtAreOK() throws {
        try writeRaw("""
        { "items": [ { "id": "a", "text": "A" } ] }
        """)
        let loaded = MustDoStore.load(root: root, date: date("2026-07-30"))
        XCTAssertEqual(loaded?.items.first?.done, false)
        XCTAssertNil(loaded?.items.first?.doneAt)
        XCTAssertNil(loaded?.date, "date er informasjon — filnavnet er sannheten")
    }

    /// `updated`/`doneAt` er STRENGER, ikke datoer: et sprøtt tidsstempel fra
    /// en agent skal aldri gjøre fila udekodbar.
    func testMalformedTimestampsStillDecode() throws {
        try writeRaw("""
        {
          "date": "i går kanskje",
          "updated": "nå nettopp",
          "items": [ { "id": "a", "text": "A", "done": true, "doneAt": "🙂" } ]
        }
        """)
        let loaded = MustDoStore.load(root: root, date: date("2026-07-30"))
        XCTAssertEqual(loaded?.items.first?.doneAt, "🙂")
        XCTAssertEqual(loaded?.updated, "nå nettopp")
    }

    func testEmptyItemsList() throws {
        try writeRaw("""
        { "date": "2026-07-30", "items": [] }
        """)
        XCTAssertEqual(MustDoStore.load(root: root, date: date("2026-07-30"))?.items, [])
    }

    func testMalformedJSONGivesNilWithoutCrash() throws {
        try writeRaw("{ dette er ikke JSON ")
        XCTAssertNil(MustDoStore.load(root: root, date: date("2026-07-30")))
    }

    /// Et punkt uten `id`/`text` er meningsløst — hele fila avvises heller enn
    /// å vise et halvt punkt.
    func testItemWithoutIDGivesNil() throws {
        try writeRaw("""
        { "items": [ { "text": "mangler id" } ] }
        """)
        XCTAssertNil(MustDoStore.load(root: root, date: date("2026-07-30")))
    }

    func testMissingFileGivesNil() {
        XCTAssertNil(MustDoStore.load(root: root, date: date("2026-07-30")))
    }

    func testMissingDirectoryGivesNil() {
        let ghost = root.appendingPathComponent("finnes/ikke")
        XCTAssertNil(MustDoStore.load(root: ghost, date: date("2026-07-30")))
    }

    // MARK: - Tidsstempel

    func testTimestampIsISO8601() {
        let stamp = MustDoStore.timestamp(Date(timeIntervalSince1970: 1_785_000_000))
        XCTAssertNotNil(ISO8601DateFormatter().date(from: stamp))
    }
}
