import Foundation
import os

/// Ett må-gjøre-punkt. `id` er en stabil slug som appen ALDRI
/// skriver om — agenter (og du) bruker den som håndtak på tvers av
/// skrivinger. `doneAt` er en fri streng (ISO 8601 slik appen skriver den):
/// en malformert tidsstempel skal aldri gjøre fila udekodbar.
struct MustDoItem: Codable, Equatable, Identifiable {
    var id: String
    var text: String
    var done: Bool
    var doneAt: String?

    init(id: String, text: String, done: Bool = false, doneAt: String? = nil) {
        self.id = id
        self.text = text
        self.done = done
        self.doneAt = doneAt
    }

    /// Tolerant dekoding: ukjente nøkler ignoreres (Codable-default), og et
    /// punkt uten `done` regnes som ikke fullført. `id` og `text` er de eneste
    /// kravene — uten dem er punktet meningsløst.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        text = try container.decode(String.self, forKey: .text)
        done = try container.decodeIfPresent(Bool.self, forKey: .done) ?? false
        doneAt = try container.decodeIfPresent(String.self, forKey: .doneAt)
    }
}

/// Én dags må-gjøre-fil: `{ date, updated, items }`.
///
/// Alle tre feltene dekodes tolerant — **filnavnet er sannheten** om hvilken
/// dag fila gjelder, så `date` er ren informasjon (og et ledd agenter kan lese)
/// og aldri en grunn til å forkaste innholdet.
struct MustDoDay: Codable, Equatable {
    var date: String?
    var updated: String?
    var items: [MustDoItem]

    init(date: String? = nil, updated: String? = nil, items: [MustDoItem] = []) {
        self.date = date
        self.updated = updated
        self.items = items
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        date = try container.decodeIfPresent(String.self, forKey: .date)
        updated = try container.decodeIfPresent(String.self, forKey: .updated)
        items = try container.decodeIfPresent([MustDoItem].self, forKey: .items) ?? []
    }
}

/// Lesing og skriving av må-gjøre-filene. Ren I/O — ingen tilstand, ingen UI.
///
/// Filstien er `<root>/yyyy-MM-dd.json`. Formatteren er låst til POSIX-locale
/// og gregoriansk kalender: filnavnet skal være identisk uansett om systemet
/// står på buddhistisk kalender eller et locale med andre sifre, og
/// `DateFormatter` (ikke aritmetikk) gjør at DST-døgn treffer riktig dato.
enum MustDoStore {
    private static let logger = Logger(
        subsystem: "app.mundilfare", category: "mustdo"
    )

    /// Største fil som leses (1 MB). Alt over regnes som feil og hoppes over.
    static let maxFileSize = 1_000_000

    /// yyyy-MM-dd for filnavnet. `DateFormatter` er trådsikker for formatering
    /// på macOS 10.9+, så én delt instans er trygt.
    static let fileDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = .autoupdatingCurrent
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    private static let timestampFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }()

    /// Datodelen av filnavnet for `date`.
    static func dateString(_ date: Date) -> String {
        fileDateFormatter.string(from: date)
    }

    /// ISO 8601-tidsstempel slik appen skriver `updated`/`doneAt`.
    static func timestamp(_ date: Date) -> String {
        timestampFormatter.string(from: date)
    }

    /// `<root>/yyyy-MM-dd.json`.
    static func url(root: URL, date: Date) -> URL {
        root.appendingPathComponent("\(dateString(date)).json")
    }

    /// Leser dagens fil. `nil` ved alt som går galt — fil/katalog finnes ikke
    /// (stille, det er normaltilstanden før dagens punkter er skrevet) eller
    /// innholdet er korrupt (logges). Kaster aldri, dialoger aldri.
    static func load(root: URL, date: Date) -> MustDoDay? {
        let url = url(root: root, date: date)
        // Tak på filstørrelsen: en dagsliste er noen hundre byte. En enorm
        // fil (feil, eller noe som skriver i mappa) skal ikke spise minnet.
        if let size = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? Int,
           size > maxFileSize {
            logger.error(
                "Må-gjøre-fila \(url.lastPathComponent, privacy: .public) er for stor (\(size) byte) – hoppes over"
            )
            return nil
        }
        guard let data = try? Data(contentsOf: url) else { return nil }
        do {
            return try JSONDecoder().decode(MustDoDay.self, from: data)
        } catch {
            logger.error(
                "Korrupt må-gjøre-fil \(url.lastPathComponent, privacy: .public): \(error.localizedDescription, privacy: .public)"
            )
            return nil
        }
    }

    /// Skriver dagens fil atomisk (temp + rename), og oppretter katalogen om
    /// den mangler — mappen kan være halvsynket eller katalogen ny.
    @discardableResult
    static func write(_ day: MustDoDay, root: URL, date: Date) throws -> URL {
        let url = url(root: root, date: date)
        try FileManager.default.createDirectory(
            at: root, withIntermediateDirectories: true
        )
        let encoder = JSONEncoder()
        // Stabil, diff-vennlig JSON: fila kan ligge i en git-synket mappe og
        // redigeres av både mennesker og agenter.
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(day)
        try data.write(to: url, options: .atomic)
        return url
    }
}
