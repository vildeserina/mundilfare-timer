import AppKit
import Combine
import SwiftUI
import os

/// SwiftUI App-livssyklus: eier `MenuBarExtra` (menylinjekontrollen).
/// Panelet eies av `AppDelegate` via `NSApplicationDelegateAdaptor` —
/// begge deler samme modellobjekter, så menylinje-toggles oppdaterer
/// panelet umiddelbart.
@main
struct MundilfareApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        // Window-stil (ikke menu-stil): kalenderradene har fargeprikk + toggle
        // som egne SwiftUI-views — menu-stilen flater slikt til menypunkter.
        MenuBarExtra {
            MenuBarView(
                model: delegate.model,
                settings: delegate.settings,
                display: delegate.display,
                mustDoDisplay: delegate.mustDoDisplay,
                nextDisplay: delegate.nextDisplay,
                loginItem: delegate.loginItem
            )
        } label: {
            Image(systemName: "timer")
        }
        .menuBarExtraStyle(.window)
    }
}

/// Applikasjonsdelegat: velger event-kilde, eier panelet og QA-krokene.
/// Alt opprettes i `init` slik at `MenuBarExtra`-innholdet trygt kan
/// referere objektene uansett når SwiftUI bygger det.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, ObservableObject {
    let model: EventListModel
    let settings: CalendarSettings
    let display: PanelDisplayModel
    let panelController: PanelController
    let loginItem: LoginItemModel
    let daySelection: DaySelectionModel
    let mustDo: MustDoModel
    let mustDoDisplay: MustDoDisplayModel
    let nextDisplay: NextDisplayModel
    private let ticker: TickerModel
    private let clock: @Sendable () -> Date
    private var wakeObserver: NSObjectProtocol?
    private var dayObservers: [NSObjectProtocol] = []
    private var displayStateSink: AnyCancellable?
    private var miniResetSink: AnyCancellable?
    private var mustDoSink: AnyCancellable?
    private let logger = Logger(subsystem: "app.mundilfare", category: "app")

    override init() {
        let env = ProcessInfo.processInfo.environment
        let useReference = env["MUNDILFARE_MOCK_REFERENCE"] == "1"
        let useMock = useReference || env["MUNDILFARE_USE_MOCK"] == "1"

        // Referanse-QA fryser klokka til 13:10:00 i dag, så skjermbildet får
        // de samme tallene (20 min / 5 min) uansett når QA kjøres.
        let clock: @Sendable () -> Date
        if useReference {
            let frozen = Calendar.current.date(
                bySettingHour: 13, minute: 10, second: 0, of: Date()
            ) ?? Date()
            clock = { frozen }
        } else {
            clock = { Date() }
        }
        self.clock = clock

        let source: EventSource = if useReference {
            MockEventSource.reference()
        } else if useMock {
            if env["MUNDILFARE_MOCK_EMPTY"] == "1" {
                MockEventSource.empty()
            } else if env["MUNDILFARE_MOCK_NEXT_ONLY"] == "1" {
                MockEventSource.nextOnly()
            } else if env["MUNDILFARE_MOCK_TRANSITION"] == "1" {
                MockEventSource.transition()
            } else if env["MUNDILFARE_MOCK_URGENCY"] == "1" {
                MockEventSource.urgency()
            } else {
                MockEventSource.standard()
            }
        } else {
            EventKitSource()
        }
        if useMock { logger.info("Kjører med MockEventSource (mock-miljøvariabel satt)") }

        // QA-krok: egen UserDefaults-suite så restart-tester (toggles, posisjon)
        // ikke forurenser appens ekte innstillinger.
        let defaults: UserDefaults
        if let suite = env["MUNDILFARE_DEFAULTS_SUITE"],
           let suiteDefaults = UserDefaults(suiteName: suite) {
            defaults = suiteDefaults
        } else {
            defaults = .standard
        }

        settings = CalendarSettings(defaults: defaults)
        daySelection = DaySelectionModel(clock: clock)
        model = EventListModel(
            source: source, settings: settings,
            daySelection: daySelection, clock: clock
        )
        ticker = TickerModel(clock: clock)
        display = PanelDisplayModel(defaults: defaults)
        // Må-gjøre-punktene. Roten kommer fra
        // `MUNDILFARE_MUSTDO_DIR` → UserDefaults `mustDoRoot` → default-
        // mappen, slik at QA aldri skriver i den ekte mappen.
        mustDo = MustDoModel(day: clock(), clock: clock, defaults: defaults)
        mustDoDisplay = MustDoDisplayModel(defaults: defaults)
        // NESTE-accordionens tilstand og antall.
        nextDisplay = NextDisplayModel(defaults: defaults)
        panelController = PanelController(
            model: model, ticker: ticker, display: display,
            daySelection: daySelection,
            mustDo: mustDo, mustDoDisplay: mustDoDisplay,
            nextDisplay: nextDisplay,
            defaults: defaults
        )
        loginItem = LoginItemModel()
        super.init()
    }

    deinit {
        if let wakeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver)
        }
        dayObservers.forEach(NotificationCenter.default.removeObserver)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // .accessory: ingen Dock-ikon — også når binæren kjøres rett fra CLI
        // uten app-bundle (LSUIElement dekker bundle-kjøring).
        NSApp.setActivationPolicy(.accessory)

        // Persistert visningstilstand anvendes ved oppstart — et panel som
        // var skjult forblir skjult over omstart (hentes via menylinja).
        panelController.applyDisplayState()
        model.start()
        // Les dagens må-gjøre-fil og start katalog-watcheren.
        mustDo.start()
        ticker.start()

        // Mac-søvn fryser Timer-en på hovedløpet — ved våkning re-fetches
        // hendelsene (dagen kan ha byttet, kalenderen kan ha endret seg) og
        // klokka resynkes umiddelbart i stedet for å vente på neste tick.
        // NB: didWakeNotification går via NSWorkspace sitt EGET notificationCenter.
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.handleEnvironmentChange("didWake")
            }
        }

        // Dagsrullering og klokkeendringer. Notifikasjonene gir
        // umiddelbar reaksjon når de leveres — men NSCalendarDayChanged er
        // ikke garantert (låst skjerm) — så 1 s-ticken under er garantien.
        // Tidssonebytte flytter henting-vinduet selv uten datobytte.
        for name: Notification.Name in [
            .NSCalendarDayChanged, .NSSystemClockDidChange, .NSSystemTimeZoneDidChange,
        ] {
            dayObservers.append(NotificationCenter.default.addObserver(
                forName: name, object: nil, queue: .main
            ) { [weak self] note in
                MainActor.assumeIsolated {
                    self?.handleEnvironmentChange(note.name.rawValue)
                }
            })
        }

        // Garantistien: døgnsjekk hvert sekund (billig — én isDate-sammen-
        // likning). Rullerer døgnet, re-fetches den nye dagens hendelser.
        // Må-gjøre legger seg på samme callback: mtime-pollen (hvert 10. tick,
        // inne i `mustDo.tick()`) fanger in-place-redigering av JSON-fila som
        // katalog-watcheren ikke ser. Callbacken må forbli billig — den kjører
        // hvert sekund.
        let daySelection = daySelection
        let model = model
        let mustDo = mustDo
        var ticksSinceSourceRefresh = 0
        ticker.onTick = { now in
            // Dagsbytte: `daySelection.didChange` får EventListModel til å
            // hente den nye dagen selv — ikke hent en gang til her.
            if daySelection.update(now: now) {
                mustDo.setDay(now)
            }
            mustDo.tick()
            // Be EventKit synke mot Google ca. hvert minutt. Uten dette ser
            // panelet en ny kalenderblokk først når macOS selv gidder å polle
            // EventKit throttler kallet internt, så tellerne her
            // er bare for å holde sekund-callbacken billig.
            ticksSinceSourceRefresh += 1
            if ticksSinceSourceRefresh >= 60 {
                ticksSinceSourceRefresh = 0
                model.refreshSources()
            }
        }

        // Dagnavigasjonen finnes bare i full visning — bytte til mini
        // nullstiller valget så mini aldri viser en annen dags innhold.
        miniResetSink = display.$state
            .sink { state in
                if state == .mini { daySelection.reset() }
            }

        // Test-krokene (filskriving, syntetiske klikk m.m. styrt av
        // miljøvariabler) finnes bare i utviklingsbygg — aldri i appen
        // `bundle.sh` pakker som release.
        #if DEBUG
        setUpQAHooks()
        #endif
    }

    /// Felles handler for «verden endret seg»-signalene: Mac-våkning,
    /// dagsrullering, klokkeflytt og tidssonebytte. Resynker ticken,
    /// oppdaterer dagsreferansen og re-fetcher hendelsene.
    private func handleEnvironmentChange(_ reason: String) {
        logger.info("\(reason): resynker klokke og re-fetcher hendelser")
        let now = clock()
        // Tøm systemets tidssone-cache, så `autoupdatingCurrent` (kalendere
        // og formattere) garantert ser en ny sone. Billig, og skjer sjelden.
        NSTimeZone.resetSystemTimeZone()
        // Rullerte døgnet, har `didChange`-sinken allerede hentet på nytt.
        let rolledOver = daySelection.update(now: now)
        ticker.resync()
        if !rolledOver { model.refresh() }
        // Etter søvn eller dagsbytte er den lokale kalenderdatabasen som regel
        // den som er utdatert — be EventKit hente fra serverne, ikke bare les
        // den på nytt. Svaret kommer via .EKEventStoreChanged.
        model.refreshSources()
        // Dagen kan ha byttet under søvn, og fila kan ha endret seg
        // mens watcheren var frosset — bytt dag og les uansett på nytt.
        mustDo.setDay(now)
        mustDo.reloadIfChanged()
        if let path = QAFile.environment["MUNDILFARE_QA_WAKE_FILE"] {
            QAFile.append(
                "wake handled at \(Date()) reason=\(reason) events=\(model.events.count)\n",
                to: path
            )
        }
    }

    /// Debug-kroker for autonom QA (alle no-op uten miljøvariabelen satt):
    /// - `MUNDILFARE_WINDOWID_FILE`: skriv CGWindowID for `screencapture -l`
    /// - `MUNDILFARE_SNAPSHOT_FILE`: rendre panelet til PNG etter 2 s (uten Screen
    ///   Recording-TCC)
    /// - `MUNDILFARE_SNAPSHOT_FILE_2` (+ `MUNDILFARE_SNAPSHOT_DELAY_2`, default 65 s):
    ///   andre snapshot — live-tick- og toggle-bevis
    /// - `MUNDILFARE_QA_TOGGLE_OFF=<calendarID>`: slå av kalenderen etter 3 s via
    ///   samme kodevei som menylinje-togglen
    /// - `MUNDILFARE_QA_MOVE_TO="x,y"`: flytt panelets øvre venstre hjørne etter 1 s
    /// - `MUNDILFARE_FRAME_FILE`: skriv panelrammen til fil etter 2 s (posisjons-QA)
    /// - `MUNDILFARE_QA_EFFECT_FILE`: dump blur-konfigurasjonen (effektviews +
    ///   vindustransparens) etter 2 s — blur-bevis uten Screen Recording-TCC
    /// - `MUNDILFARE_QA_POST_WAKE=<sek>`: post simulert `didWakeNotification` etter N s
    ///   (+ `MUNDILFARE_QA_WAKE_FILE`: skriv bevis på at våkne-håndteringen kjørte)
    /// - `MUNDILFARE_QA_LOGIN_FILE`: login-item register/unregister-syklus med
    ///   statuser til fil (rydder alltid opp med unregister)
    /// - `MUNDILFARE_QA_SET_DISPLAY="mini@1,hidden@3,show@5"`:
    ///   kjør visningstilstands-handlinger (full/mini/hidden/show/toggleMini/
    ///   toggleHidden) på gitte tidspunkt, via samme kodevei som chevron/meny
    /// - `MUNDILFARE_QA_DISPLAY_FILE`: APPEND en tilstandslinje ved
    ///   oppstart og etter hver endring (state, lastVisible, panelVisible,
    ///   appActive, frontmost) — fokus-invariant- og persistensbevis
    /// - `MUNDILFARE_QA_CHEVRON_FRAME_FILE`: chevronens skjermrekt +
    ///   CG-klikkpunkt etter 2 s (for ekte CGEvent-klikk utenfra)
    /// - `MUNDILFARE_QA_SEND_CHEVRON_CLICK=<sek>`: syntetisk klikk
    ///   gjennom `panel.sendEvent` (fallback når CGEvent-post ikke er mulig)
    /// - `MUNDILFARE_QA_RESIZE_LOG`: APPEND tid+høyde ved hver
    ///   vindusresize — beviser at accordion-animasjonen glir
    /// - `MUNDILFARE_QA_STEP_DAY="1@2,0@6"`: bla dager på gitte
    ///   tidspunkt via samme kodevei som ‹/›-chevronene (0 = reset/label)
    /// - `MUNDILFARE_QA_MUSTDO_FILE`: APPEND en linje ved oppstart
    ///   og ved hver endring i punktlista (tid, teller, appActive, id-er +
    ///   done-flagg) — bevis for watcher-/poll-latens og fokus-invarianten
    /// - `MUNDILFARE_QA_TOGGLE_MUSTDO="<id>@<sek>"`: kryss av
    ///   må-gjøre-punktet med gitt id via samme kodevei som et radklikk
    ///   (kombiner med `MUNDILFARE_MUSTDO_DIR` mot en temp-katalog)
    /// - `MUNDILFARE_QA_SET_NEXT="expanded@2,count5@4,toggle@6"`:
    ///   driv NESTE-accordionen utenfra — expanded/collapsed/toggle/count<N>,
    ///   via samme kodevei som chevronen og stepperen i menylinja
    private func setUpQAHooks() {
        let env = ProcessInfo.processInfo.environment
        let controller = panelController

        if let path = env["MUNDILFARE_WINDOWID_FILE"] {
            try? String(controller.windowNumber).write(
                toFile: path, atomically: true, encoding: .utf8
            )
        }

        if let path = env["MUNDILFARE_SNAPSHOT_FILE"] {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                controller.writeSnapshot(to: path)
            }
        }

        if let path = env["MUNDILFARE_SNAPSHOT_FILE_2"] {
            let delay = env["MUNDILFARE_SNAPSHOT_DELAY_2"].flatMap(Double.init) ?? 65
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                controller.writeSnapshot(to: path)
            }
        }

        if let calendarID = env["MUNDILFARE_QA_TOGGLE_OFF"], !calendarID.isEmpty {
            let settings = settings
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                settings.setEnabled(false, forCalendar: calendarID)
            }
        }

        if let spec = env["MUNDILFARE_QA_MOVE_TO"] {
            let parts = spec.split(separator: ",").compactMap { Double($0) }
            if parts.count == 2 {
                let point = NSPoint(x: parts[0], y: parts[1])
                DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                    controller.moveTopLeft(to: point)
                }
            }
        }

        if let path = env["MUNDILFARE_FRAME_FILE"] {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                try? controller.frameDescription.write(
                    toFile: path, atomically: true, encoding: .utf8
                )
            }
        }

        // Blur-bevis uten Screen Recording-TCC — dump konfigurasjonen
        // til NSVisualEffectView-ene i panelhierarkiet etter 2 s.
        if let path = env["MUNDILFARE_QA_EFFECT_FILE"] {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                try? controller.effectDescription.write(
                    toFile: path, atomically: true, encoding: .utf8
                )
            }
        }

        // Simulert våkning: post didWakeNotification på NSWorkspace sitt
        // notificationCenter etter N sekunder — verifiserer lytterkoblingen
        // autonomt (ekte pmset-søvn er for inngripende; noteres som manuell sjekk).
        if let delayStr = env["MUNDILFARE_QA_POST_WAKE"], let delay = Double(delayStr) {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                NSWorkspace.shared.notificationCenter.post(
                    name: NSWorkspace.didWakeNotification, object: NSWorkspace.shared
                )
            }
        }

        // Login-item-syklus: status før → register → status → unregister → status,
        // skrevet til fil. Rydder alltid opp (unregister til slutt) så QA aldri
        // etterlater et login-item som peker inn i dist/-scratch.
        if let path = env["MUNDILFARE_QA_LOGIN_FILE"] {
            let loginItem = loginItem
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                var lines: [String] = ["initial: \(loginItem.statusDescription)"]
                loginItem.setEnabled(true)
                lines.append("after register: \(loginItem.statusDescription) isEnabled=\(loginItem.isEnabled)")
                loginItem.setEnabled(false)
                lines.append("after unregister: \(loginItem.statusDescription) isEnabled=\(loginItem.isEnabled)")
                try? lines.joined(separator: "\n").write(
                    toFile: path, atomically: true, encoding: .utf8
                )
            }
        }

        // Visningstilstands-sekvenser via samme kodevei som
        // chevron/menylinje — "handling@sekunder", kommaseparert.
        if let spec = env["MUNDILFARE_QA_SET_DISPLAY"] {
            let display = display
            for step in spec.split(separator: ",") {
                let parts = step.split(separator: "@")
                guard parts.count == 2, let delay = Double(parts[1]) else { continue }
                let action = String(parts[0])
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                    switch action {
                    case "full": display.setVisible(.full)
                    case "mini": display.setVisible(.mini)
                    case "hidden": display.hide()
                    case "show": display.show()
                    case "toggleMini": display.toggleMini()
                    case "toggleHidden": display.toggleHidden()
                    default: break
                    }
                }
            }
        }

        // Tilstandslogg — én linje ved ~1 s og etter hver endring
        // (0.1 s etterslep så PanelController rekker å ordre vinduet inn/ut).
        if let path = env["MUNDILFARE_QA_DISPLAY_FILE"] {
            let display = display
            let appendLine = {
                let front = NSWorkspace.shared.frontmostApplication?
                    .bundleIdentifier ?? "?"
                QAFile.append(
                    "t=\(Date().timeIntervalSince1970)"
                        + " state=\(display.state.rawValue)"
                        + " lastVisible=\(display.lastVisible.rawValue)"
                        + " panelVisible=\(controller.isPanelVisible)"
                        + " appActive=\(NSApp.isActive)"
                        + " front=\(front)\n",
                    to: path
                )
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { appendLine() }
            displayStateSink = display.$state
                .dropFirst()
                .sink { _ in
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                        appendLine()
                    }
                }
        }

        // Dagnavigasjon via samme kodevei som ‹/›/label —
        // "delta@sekunder", kommaseparert; delta 0 = reset (labelen).
        if let spec = env["MUNDILFARE_QA_STEP_DAY"] {
            let daySelection = daySelection
            for step in spec.split(separator: ",") {
                let parts = step.split(separator: "@")
                guard parts.count == 2,
                      let delta = Int(parts[0]), let delay = Double(parts[1])
                else { continue }
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                    delta == 0 ? daySelection.reset() : daySelection.step(delta)
                }
            }
        }

        // APPEND en linje ved oppstart og hver gang punktlista
        // endrer seg — tidsstemplet beviser hvor raskt watcher- og poll-
        // stiene faktisk plukker opp en ekstern endring.
        if let path = env["MUNDILFARE_QA_MUSTDO_FILE"] {
            let mustDo = mustDo
            let appendLine = {
                let ids = mustDo.items
                    .map { "\($0.id):\($0.done ? 1 : 0)" }
                    .joined(separator: ",")
                QAFile.append(
                    "t=\(Date().timeIntervalSince1970)"
                        + " total=\(mustDo.total)"
                        + " remaining=\(mustDo.remaining)"
                        + " appActive=\(NSApp.isActive)"
                        + " items=[\(ids)]\n",
                    to: path
                )
            }
            appendLine()
            mustDoSink = mustDo.$items.dropFirst().sink { _ in
                DispatchQueue.main.async { appendLine() }
            }
        }

        // Kryss av et må-gjøre-punkt via samme kodevei som et klikk
        // på raden — "<id>@<sekunder>", kommaseparert. Beviser at klikket
        // skriver til disk uten å aktivere appen.
        if let spec = env["MUNDILFARE_QA_TOGGLE_MUSTDO"] {
            let mustDo = mustDo
            for step in spec.split(separator: ",") {
                let parts = step.split(separator: "@")
                guard parts.count == 2, let delay = Double(parts[1]) else { continue }
                let id = String(parts[0])
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                    mustDo.toggle(id: id)
                }
            }
        }

        // NESTE-accordionen via samme kodevei som chevron/stepper —
        // "handling@sekunder", kommaseparert. Handlinger: expanded, collapsed,
        // toggle, count<N>.
        if let spec = env["MUNDILFARE_QA_SET_NEXT"] {
            let nextDisplay = nextDisplay
            for step in spec.split(separator: ",") {
                let parts = step.split(separator: "@")
                guard parts.count == 2, let delay = Double(parts[1]) else { continue }
                let action = String(parts[0])
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                    switch action {
                    case "expanded": nextDisplay.setState(.expanded)
                    case "collapsed": nextDisplay.setState(.collapsed)
                    case "toggle": nextDisplay.toggleCollapsed()
                    default:
                        if action.hasPrefix("count"),
                           let n = Int(action.dropFirst("count".count)) {
                            nextDisplay.setCount(n)
                        }
                    }
                }
            }
        }

        if let path = env["MUNDILFARE_QA_CHEVRON_FRAME_FILE"] {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                try? controller.chevronFrameDescription.write(
                    toFile: path, atomically: true, encoding: .utf8
                )
            }
        }

        if let delayStr = env["MUNDILFARE_QA_SEND_CHEVRON_CLICK"],
           let delay = Double(delayStr) {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                controller.sendSyntheticChevronClick()
            }
        }

        // Vindusinventar for QA: statusitem-vinduet (MenuBarExtra) er usynlig
        // for CGWindowList på macOS 26, så eneste autonome bevis på at
        // menylinje-ikonet finnes er å inspisere NSApp.windows innenfra.
        if let path = env["MUNDILFARE_WINDOWS_FILE"] {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                let lines = NSApp.windows.map { w in
                    "\(type(of: w)) level=\(w.level.rawValue) visible=\(w.isVisible) frame=\(NSStringFromRect(w.frame))"
                }
                try? lines.joined(separator: "\n").write(
                    toFile: path, atomically: true, encoding: .utf8
                )
            }
        }
    }
}

/// Append-hjelper for QA-loggfiler (tilstandslinjer, resize-logg) —
/// oppretter fila ved første linje.
enum QAFile {
    /// Miljøet lest én gang. `ProcessInfo.environment` bygger en ny ordbok
    /// ved hvert kall, og noen av QA-sjekkene ligger i varme stier
    /// (resize, flytting, klikk).
    static let environment = ProcessInfo.processInfo.environment

    static func append(_ line: String, to path: String) {
        guard let data = line.data(using: .utf8) else { return }
        if let handle = FileHandle(forWritingAtPath: path) {
            handle.seekToEndOfFile()
            handle.write(data)
            try? handle.close()
        } else {
            try? line.write(toFile: path, atomically: true, encoding: .utf8)
        }
    }
}
