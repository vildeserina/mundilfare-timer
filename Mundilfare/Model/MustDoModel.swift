import Foundation
import os

/// Observerbar eier av dagens må-gjøre-punkter.
///
/// ## To uavhengige mekanismer for å oppdage eksterne endringer
///
/// 1. **Katalog-watcher** (`DispatchSource.makeFileSystemObjectSource` på
///    ROTKATALOGEN, ikke fila): fanger at fila blir opprettet, byttet ut
///    atomisk (temp + rename — slik `Data.write(.atomic)` og alle fornuftige
///    agenter skriver) eller slettet. En watcher på selve FILA blir permanent
///    døv etter en atomic replace (vnoden den holder dør med tempfila) og kan
///    ikke se en fil som ennå ikke finnes. Reaksjon < 1 s.
/// 2. **mtime/size-poll** hvert 10. tick (≈ 10 s), kalt fra `AppDelegate`s
///    `ticker.onTick`: fanger IN-PLACE-skriving (`>`-redirect, en editor som
///    skriver rett i fila) som aldri rører katalogens vnode og derfor er
///    usynlig for watcheren. Én attributt-lesning per 10 s — gratis.
///
/// Begge går gjennom `reloadIfChanged()`, som sammenlikner mtime+størrelse mot
/// verdien appen stashet etter sin EGEN skriving. Det er ekko-suppresjonen:
/// et klikk på en checkbox skal ikke utløse en reload av det appen nettopp
/// skrev selv.
@MainActor
final class MustDoModel: ObservableObject {
    /// Maks antall punkter som vises. Fila kan inneholde flere (en agent kan
    /// ha vært raus) — panelet viser de fem første og ingenting mer.
    static let maxVisible = 5
    /// UserDefaults-nøkkel for en overstyrt rotkatalog.
    static let rootKey = "mustDoRoot"
    /// Miljøvariabel som overstyrer alt (QA skriver ALDRI i den ekte mappen).
    static let rootEnvKey = "MUNDILFARE_MUSTDO_DIR"
    /// Default: appens egen mappe i Application Support.
    static let defaultRootPath = "~/Library/Application Support/Mundilfare/mustdo"
    /// Hvor mange ticks mellom hver mtime-poll.
    static let pollTickInterval = 10

    /// Alle punkter i dagens fil, i filas rekkefølge.
    @Published private(set) var items: [MustDoItem] = []

    /// Punktene panelet faktisk viser — maks `maxVisible`.
    var visibleItems: [MustDoItem] { Array(items.prefix(Self.maxVisible)) }
    /// Antall viste punkter (telleren «2/3» sin nevner).
    var total: Int { visibleItems.count }
    /// Antall viste punkter som ikke er krysset av.
    var remaining: Int { visibleItems.filter { !$0.done }.count }
    /// Antall viste punkter som er krysset av (telleren «2/3» sin teller).
    var doneCount: Int { total - remaining }

    /// Rotkatalogen filene leses fra og skrives til.
    let root: URL
    /// Dagen modellen viser (alltid `startOfDay`).
    private(set) var day: Date

    private let calendar: Calendar
    private let clock: () -> Date
    private let logger = Logger(
        subsystem: "app.mundilfare", category: "mustdo"
    )

    private var source: DispatchSourceFileSystemObject?
    private var debounce: DispatchWorkItem?
    private var lastStat: FileStat?
    private var tickCount = 0

    /// mtime + størrelse: nok til å se enhver realistisk ekstern endring, og
    /// til å kjenne igjen appens egen skriving.
    private struct FileStat: Equatable {
        let modified: Date
        let size: Int
    }

    init(
        root: URL? = nil,
        day: Date = Date(),
        calendar: Calendar = .autoupdatingCurrent,
        clock: @escaping () -> Date = { Date() },
        defaults: UserDefaults = .standard,
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) {
        self.root = root ?? Self.resolveRoot(
            environment: environment, defaults: defaults
        )
        self.calendar = calendar
        self.clock = clock
        self.day = calendar.startOfDay(for: day)
    }

    deinit {
        debounce?.cancel()
        source?.cancel()
    }

    /// Rot: miljøvariabel → UserDefaults → default-mappen. Tilde ekspanderes
    /// i alle tre, så både `~/...` og absolutte stier virker.
    static func resolveRoot(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        defaults: UserDefaults = .standard
    ) -> URL {
        for candidate in [environment[rootEnvKey], defaults.string(forKey: rootKey)] {
            if let candidate, !candidate.isEmpty {
                return URL(fileURLWithPath: (candidate as NSString).expandingTildeInPath)
            }
        }
        return URL(fileURLWithPath: (defaultRootPath as NSString).expandingTildeInPath)
    }

    // MARK: - Livssyklus

    /// Leser dagens fil og starter katalog-watcheren.
    func start() {
        reload()
        startWatching()
    }

    func stop() {
        debounce?.cancel()
        debounce = nil
        stopWatching()
    }

    /// Bytt dag (midnattsrullering, våkning, klokkeflytt). No-op på samme dag.
    ///
    /// Watcheren startes på nytt selv om katalogen er den samme: det holder
    /// koden ærlig om at HVER `setDay` kansellerer den gamle kilden, og
    /// cancel-handleren lukker fd-en. Uten det ville et døgn med mange
    /// rulleringer kunne lekke deskriptorer.
    func setDay(_ date: Date) {
        let newDay = calendar.startOfDay(for: date)
        guard newDay != day else { return }
        day = newDay
        lastStat = nil
        stopWatching()
        reload()
        startWatching()
    }

    /// Kalles ved HVER tick fra `AppDelegate`; poller disken hvert 10. kall.
    /// Prøver samtidig å (re)installere watcheren hvis katalogen ikke fantes
    /// da appen startet — mappen kan dukke opp midt i en økt.
    func tick() {
        tickCount += 1
        guard tickCount % Self.pollTickInterval == 0 else { return }
        if source == nil { startWatching() }
        reloadIfChanged()
    }

    // MARK: - Lesing

    /// Tvungen lesing fra disk. Manglende/korrupt fil → tom liste (seksjonen
    /// forsvinner helt; ingen tom overskrift, ingen mas).
    func reload() {
        let loaded = MustDoStore.load(root: root, date: day)
        items = loaded?.items ?? []
        lastStat = currentStat()
    }

    /// Leser bare hvis fila faktisk er endret siden sist appen så den —
    /// også appens egen skriving stashes her, så en toggle ikke gir ekko.
    func reloadIfChanged() {
        let stat = currentStat()
        guard stat != lastStat else { return }
        reload()
    }

    // MARK: - Skriving

    /// Krysser av / av-krysser punktet med `id` og persisterer til disk.
    ///
    /// Read-modify-write mot DISKEN, ikke mot minnet: en agent kan ha lagt
    /// til eller endret punkter siden forrige lesing, og et klikk skal aldri
    /// kaste bort deres arbeid. (Samtidig skriving er last-writer-wins —
    /// akseptert for et enbrukerverktøy.)
    func toggle(id: String) {
        var stored = MustDoStore.load(root: root, date: day)
            ?? MustDoDay(date: MustDoStore.dateString(day), items: items)
        guard let index = stored.items.firstIndex(where: { $0.id == id }) else {
            // Ukjent id (fila endret under føttene på UI-et) — ikke skriv.
            return
        }
        let now = clock()
        stored.items[index].done.toggle()
        stored.items[index].doneAt = stored.items[index].done
            ? MustDoStore.timestamp(now)
            : nil
        stored.date = MustDoStore.dateString(day)
        stored.updated = MustDoStore.timestamp(now)

        do {
            try MustDoStore.write(stored, root: root, date: day)
            items = stored.items
            // Ekko-suppresjon: stash vår egen skriving før watcheren rekker
            // å melde den, så debouncen finner «ingen endring».
            lastStat = currentStat()
        } catch {
            logger.error(
                "Kunne ikke skrive må-gjøre-fila: \(error.localizedDescription, privacy: .public)"
            )
        }
    }

    // MARK: - Watcher

    private func startWatching() {
        stopWatching()
        // O_EVTONLY: åpner kun for hendelsesovervåking — hindrer ikke
        // unmount og teller ikke som en «ekte» åpning av katalogen.
        let fd = open(root.path, O_EVTONLY)
        guard fd >= 0 else {
            // Katalogen finnes ikke (ennå). Ikke en feil: `tick()` prøver igjen.
            return
        }
        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: [.write, .rename, .delete, .revoke],
            queue: .main
        )
        source.setEventHandler { [weak self] in
            MainActor.assumeIsolated { self?.scheduleReload() }
        }
        source.setCancelHandler { close(fd) }
        source.resume()
        self.source = source
    }

    private func stopWatching() {
        // `cancel()` kjører cancel-handleren, som lukker fd-en.
        source?.cancel()
        source = nil
    }

    /// Debounce ~200 ms: én atomic replace gir flere katalog-hendelser
    /// (tempfil opprettet, renamet, gammel fjernet) — vi vil lese én gang.
    private func scheduleReload() {
        debounce?.cancel()
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated { self?.reloadIfChanged() }
        }
        debounce = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2, execute: work)
    }

    private func currentStat() -> FileStat? {
        let path = MustDoStore.url(root: root, date: day).path
        guard let attributes = try? FileManager.default
            .attributesOfItem(atPath: path),
            let modified = attributes[.modificationDate] as? Date,
            let size = attributes[.size] as? Int
        else { return nil }
        return FileStat(modified: modified, size: size)
    }
}
