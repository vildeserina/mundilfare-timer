import AppKit
import SwiftUI

/// Gjenbrukbar klikk- og hover-fanger for det non-aktiverende panelet
/// (logikken er løftet ordrett ut av chevronens klikkfanger).
///
/// Hvorfor AppKit og ikke SwiftUI `Button`:
/// - `acceptsFirstMouse(for:) == true` garanterer at ETT klikk treffer selv
///   om panelet aldri er key (det kan per `FloatingPanel` aldri bli det) —
///   uten den kan første klikk slukes som «aktiveringsklikk». Dette er
///   fokus-invariantens sjel: klikket når fram uten at appen aktiveres.
/// - Handlingen fyres på `mouseUp` INNENFOR egne bounds, ikke på `mouseDown`
///   — vanlig knappesemantikk, og det som skiller klikk fra drag.
///
/// Målt i QA: `isMovableByWindowBackground`-drag håndteres av
/// WindowServer FØR viewet ser eventet, så et sluk av `mouseDown` stopper
/// det ikke — drar du fra klikkflaten, flyttes panelet som ellers. Det er
/// ønsket oppførsel: hele flaten er dragbar. `mouseUp`-bounds-sjekken sørger
/// for at en slik drag aldri utløser handlingen, mens et rent klikk uten
/// bevegelse alltid gjør det.
class ClickCatcherView: NSView {
    var action: (() -> Void)?
    var onHover: ((Bool) -> Void)?
    /// Navn i QA-debugloggen (`MUNDILFARE_QA_DEBUG=1`); nil → ingen logging.
    var qaName: String?

    /// Første klikk skal telle selv om vinduet ikke er key — panelet kan
    /// aldri bli key, så uten denne ville klikk kunne kreve to forsøk.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    /// Sluk mouseDown (ikke `super`): eventet skal ikke videre i responder-
    /// kjeden. Handlingen hører hjemme på `mouseUp` — se klassekommentaren.
    override func mouseDown(with event: NSEvent) {
        qaLog("mouseDown")
    }

    override func mouseUp(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        qaLog("mouseUp inBounds=\(bounds.contains(point))")
        if bounds.contains(point) {
            action?()
        }
    }

    private func qaLog(_ message: String) {
        guard let qaName,
              QAFile.environment["MUNDILFARE_QA_DEBUG"] == "1"
        else { return }
        FileHandle.standardError.write(Data("\(qaName) \(message)\n".utf8))
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways],
            owner: self,
            userInfo: nil
        ))
    }

    override func mouseEntered(with event: NSEvent) { onHover?(true) }
    override func mouseExited(with event: NSEvent) { onHover?(false) }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .pointingHand)
    }
}

/// SwiftUI-bro: legg som `.overlay` på flaten som skal være klikkbar.
struct ClickCatcher: NSViewRepresentable {
    let action: () -> Void
    var onHover: ((Bool) -> Void)?
    var qaName: String?

    func makeNSView(context: Context) -> ClickCatcherView {
        let view = ClickCatcherView()
        view.action = action
        view.onHover = onHover
        view.qaName = qaName
        return view
    }

    func updateNSView(_ nsView: ClickCatcherView, context: Context) {
        nsView.action = action
        nsView.onHover = onHover
        nsView.qaName = qaName
    }
}
