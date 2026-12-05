import AppKit
import Combine
import SwiftUI

/// Eier panelet og SwiftUI-innholdet. Panelhøyden følger innholdet
/// via `NSHostingView.sizingOptions = .preferredContentSize`.
///
/// Posisjonspersistens: MANUELL lagring av panelets øvre venstre hjørne i
/// `UserDefaults` (ved `didMove`), ikke `setFrameAutosaveName`. Autosave
/// lagrer hele rammen inkl. størrelse — og størrelsen eies her av SwiftUI-
/// innholdet (`preferredContentSize`), så en gjenopprettet gammel høyde ville
/// slåss med innholdsstyrt resizing. Øvre venstre hjørne (ikke origin) lagres
/// fordi panelet vokser/krymper i høyden: det er toppkanten som skal stå stille.
@MainActor
final class PanelController: ObservableObject {
    /// UserDefaults-nøkkel: øvre venstre hjørne som `NSStringFromPoint`.
    static let positionKey = "panelTopLeft"

    /// Om panelvinduet faktisk er ordret inn på skjermen (QA/observasjon).
    /// Sannheten om ØNSKET tilstand bor i `PanelDisplayModel`.
    @Published private(set) var isPanelVisible = false

    private let panel: FloatingPanel
    private let model: EventListModel
    private let display: PanelDisplayModel
    private let defaults: UserDefaults
    private var moveObserver: NSObjectProtocol?
    private var resizeObserver: NSObjectProtocol?
    private var displaySubscription: AnyCancellable?

    /// Panelets ankerpunkt: øvre venstre hjørne. Innholdsstyrt resizing
    /// (`preferredContentSize`) beholder ellers NEDRE venstre hjørne, slik at
    /// toppkanten ville hoppet hver gang en rad kommer/forsvinner — og
    /// posisjonsgjenoppretting ville truffet feil etter første layout-pass
    /// (panelet starter med frøstørrelse og vokser til innholdet).
    private var desiredTopLeft: NSPoint?

    init(
        model: EventListModel,
        ticker: TickerModel,
        display: PanelDisplayModel,
        daySelection: DaySelectionModel,
        mustDo: MustDoModel,
        mustDoDisplay: MustDoDisplayModel,
        nextDisplay: NextDisplayModel,
        defaults: UserDefaults = .standard
    ) {
        self.model = model
        self.display = display
        self.defaults = defaults

        // NSHostingController + .preferredContentSize lar SwiftUI-innholdet styre
        // vindusstørrelsen løpende (ren NSHostingView resizet ikke borderless-panelet).
        let hosting = NSHostingController(
            rootView: PanelContentView(
                model: model, display: display,
                daySelection: daySelection,
                mustDo: mustDo, mustDoDisplay: mustDoDisplay,
                nextDisplay: nextDisplay,
                ticker: ticker
            )
        )
        hosting.sizingOptions = [.preferredContentSize]

        // Startstørrelse er bare et frø — justeres til innholdet ved første
        // layout-pass. Bredden settes lik innholdets faste bredde (+2 for
        // kant-luften i PanelContentView) så default-posisjonen (øverst til
        // høyre) regnes med riktig bredde allerede før første layout.
        panel = FloatingPanel(contentRect: NSRect(
            x: 0, y: 0, width: DesignTokens.panelWidth + 2, height: 120
        ))
        panel.contentViewController = hosting

        positionInitially()

        // Lagre posisjonen ved hver flytting (dragging ELLER programmatisk).
        moveObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didMoveNotification,
            object: panel,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                let frame = self.panel.frame
                self.desiredTopLeft = NSPoint(x: frame.minX, y: frame.maxY)
                self.savePosition()
            }
        }

        // Innholdsstyrt resize → pin toppkanten tilbake til ankeret.
        resizeObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didResizeNotification,
            object: panel,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.repinTopLeft()
                self?.logResizeIfNeeded()
            }
        }

        // hidden ↔ synlig: ordre vinduet ut/inn når visningstilstanden
        // endres (menylinja, chevron via show(), QA). `dropFirst` — den
        // FØRSTE anvendelsen skjer eksplisitt i `applyDisplayState()` ved
        // oppstart, som før (vinduet skal ikke ordres front i init).
        displaySubscription = display.$state
            .dropFirst()
            .sink { [weak self] state in
                guard let self else { return }
                state == .hidden ? self.hide() : self.show()
            }
    }

    deinit {
        if let moveObserver { NotificationCenter.default.removeObserver(moveObserver) }
        if let resizeObserver { NotificationCenter.default.removeObserver(resizeObserver) }
    }

    private func repinTopLeft() {
        guard let anchor = desiredTopLeft else { return }
        let frame = panel.frame
        let current = NSPoint(x: frame.minX, y: frame.maxY)
        if current != anchor {
            panel.setFrameTopLeftPoint(anchor)
        }
    }

    /// Lagret posisjon fra forrige kjøring hvis den fortsatt er på en skjerm,
    /// ellers øverst til høyre på hovedskjermen med litt luft.
    private func positionInitially() {
        if let stored = defaults.string(forKey: Self.positionKey) {
            let topLeft = NSPointFromString(stored)
            if isOnSomeScreen(topLeft) {
                desiredTopLeft = topLeft
                panel.setFrameTopLeftPoint(topLeft)
                return
            }
        }
        guard let screen = NSScreen.main else { return }
        let visible = screen.visibleFrame
        // ALDRI `panel.frame.width` her — `contentViewController =
        // hosting` har allerede resizet vinduet til det u-layoutede hosting-
        // viewet (bredde 0), så default-posisjonen havnet 378 pt utenfor
        // skjermkanten. Innholdsbredden er kjent konstant.
        let topLeft = NSPoint(
            x: visible.maxX - (DesignTokens.panelWidth + 2) - 24,
            y: visible.maxY - 24
        )
        desiredTopLeft = topLeft
        panel.setFrameTopLeftPoint(topLeft)
    }

    /// Grov sanity-sjekk: punktet må ligge på en tilkoblet skjerm — ellers
    /// (skjermoppsettet endret siden sist) faller vi tilbake til default.
    private func isOnSomeScreen(_ point: NSPoint) -> Bool {
        NSScreen.screens.contains { $0.visibleFrame.insetBy(dx: -1, dy: -1).contains(point) }
    }

    private func savePosition() {
        let frame = panel.frame
        let topLeft = NSPoint(x: frame.minX, y: frame.maxY)
        defaults.set(NSStringFromPoint(topLeft), forKey: Self.positionKey)
        if QAFile.environment["MUNDILFARE_QA_DEBUG"] == "1" {
            FileHandle.standardError.write(Data("savePosition: \(topLeft)\n".utf8))
        }
    }

    /// Anvend persistert visningstilstand ved oppstart: skjult forblir
    /// skjult over omstart; ellers ordres panelet front (uten aktivering).
    func applyDisplayState() {
        display.state == .hidden ? hide() : show()
    }

    /// Viser panelet uten å aktivere appen. Idempotent — `orderFrontRegardless`
    /// på et allerede synlig panel er støyfritt (ingen ghost-vinduer).
    private func show() {
        panel.orderFrontRegardless()
        isPanelVisible = true
    }

    private func hide() {
        panel.orderOut(nil)
        isPanelVisible = false
    }

    /// CGWindowID for skjermbilder (`screencapture -l`).
    var windowNumber: Int { panel.windowNumber }

    /// QA-krok: flytt panelets øvre venstre hjørne programmatisk
    /// (trigger `didMove` → posisjonen lagres, som ved dragging).
    func moveTopLeft(to point: NSPoint) {
        panel.setFrameTopLeftPoint(point)
    }

    /// QA-krok: panelets ramme som streng (for restart-verifikasjon av posisjon).
    var frameDescription: String { NSStringFromRect(panel.frame) }

    /// QA-krok: beskriv blur-oppsettet — `NSVisualEffectView`-ene i
    /// panelets hierarki + vinduets transparens/fokusregler. Autonom QA kan
    /// ikke SE behind-window-blur uten Screen Recording-TCC (`cacheDisplay`
    /// rendrer egen hierarki, `screencapture` krever tillatelsen); dette er
    /// beviset på at effekten faktisk er installert med riktig konfigurasjon.
    var effectDescription: String {
        var lines = [
            "window: isOpaque=\(panel.isOpaque)"
                + " backgroundClear=\(panel.backgroundColor == .clear)"
                + " nonactivating=\(panel.styleMask.contains(.nonactivatingPanel))"
                + " hasShadow=\(panel.hasShadow)"
        ]
        func walk(_ view: NSView) {
            if let effect = view as? NSVisualEffectView {
                lines.append(
                    "effectView: material=\(effect.material.rawValue)"
                        + " blendingMode=\(effect.blendingMode.rawValue)"
                        + " state=\(effect.state.rawValue)"
                        + " maskImage=\(effect.maskImage != nil)"
                        + " appearance=\(effect.appearance?.name.rawValue ?? "nil")"
                        + " frame=\(NSStringFromRect(effect.frame))"
                )
            }
            view.subviews.forEach(walk)
        }
        if let content = panel.contentView { walk(content) }
        return lines.joined(separator: "\n")
    }

    /// QA-krok: chevronens posisjon — NS-skjermrekt + ferdig
    /// CG-klikkpunkt (origo øverst til venstre på primærskjermen) for
    /// `CGEventPost`-basert ekte-klikk-testing av fokus-invarianten.
    var chevronFrameDescription: String {
        guard let chevron = findChevronView() else { return "chevron: not found" }
        let inWindow = chevron.convert(chevron.bounds, to: nil)
        let screenRect = panel.convertToScreen(inWindow)
        let primaryHeight = NSScreen.screens.first?.frame.maxY ?? 0
        return "ns=\(NSStringFromRect(screenRect))\n"
            + "cg=\(screenRect.midX),\(primaryHeight - screenRect.midY)"
    }

    /// QA-krok: syntetisk chevron-klikk GJENNOM vinduets egen
    /// event-rute (`panel.sendEvent`) — dekker hit-testing, acceptsFirstMouse-
    /// logikken og mouseUp-handlingen når ekte CGEvent-klikk ikke er mulig.
    func sendSyntheticChevronClick() {
        guard let chevron = findChevronView() else {
            FileHandle.standardError.write(Data("chevron-klikk: view ikke funnet\n".utf8))
            return
        }
        let point = chevron.convert(
            NSPoint(x: chevron.bounds.midX, y: chevron.bounds.midY), to: nil
        )
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            if let event = NSEvent.mouseEvent(
                with: type, location: point, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: panel.windowNumber, context: nil,
                eventNumber: 0, clickCount: 1, pressure: 1
            ) {
                panel.sendEvent(event)
            }
        }
    }

    private func findChevronView() -> NSView? {
        func walk(_ view: NSView) -> NSView? {
            if view is ChevronClickView { return view }
            for sub in view.subviews {
                if let found = walk(sub) { return found }
            }
            return nil
        }
        guard let content = panel.contentView else { return nil }
        return walk(content)
    }

    /// QA-krok: logg panelhøyden ved hver resize —
    /// mellomhøyder innenfor ~0.2 s beviser at accordion-animasjonen
    /// faktisk glir og ikke snapper.
    private func logResizeIfNeeded() {
        guard let path = QAFile.environment["MUNDILFARE_QA_RESIZE_LOG"] else { return }
        let line = String(
            format: "t=%.3f h=%.1f\n",
            Date().timeIntervalSince1970, panel.frame.height
        )
        QAFile.append(line, to: path)
    }

    /// QA-fallback uten Screen Recording-TCC: rendrer panelinnholdet til PNG
    /// via `cacheDisplay` (egen view-hierarki krever ingen tillatelser).
    func writeSnapshot(to path: String) {
        guard let view = panel.contentView else {
            FileHandle.standardError.write(Data("snapshot: mangler contentView\n".utf8))
            return
        }
        let bounds = view.bounds
        guard bounds.width > 0, bounds.height > 0 else {
            FileHandle.standardError.write(Data("snapshot: bounds er tomme (\(bounds))\n".utf8))
            return
        }
        guard let rep = view.bitmapImageRepForCachingDisplay(in: bounds) else {
            FileHandle.standardError.write(Data("snapshot: bitmapImageRep feilet\n".utf8))
            return
        }
        view.cacheDisplay(in: bounds, to: rep)
        guard let data = rep.representation(using: .png, properties: [:]) else {
            FileHandle.standardError.write(Data("snapshot: PNG-konvertering feilet\n".utf8))
            return
        }
        do {
            try data.write(to: URL(fileURLWithPath: path))
        } catch {
            FileHandle.standardError.write(Data("snapshot: skriving feilet: \(error)\n".utf8))
        }
    }
}
