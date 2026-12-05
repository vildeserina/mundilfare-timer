import AppKit

/// Flytende, ikke-fokusstjelende panel.
///
/// `.nonactivatingPanel` er hele poenget med appen: panelet skal være ambient —
/// klikk og dragging på det må ALDRI aktivere Mundilfare eller trekke tastaturfokus
/// fra appen du faktisk jobber i. `canBecomeKey`/`canBecomeMain` overstyres
/// til `false` som belte-og-bukse for det samme.
///
/// `level = .floating` legger panelet over vanlige vinduer, og
/// `[.canJoinAllSpaces, .fullScreenAuxiliary]` gjør at det følger med til alle
/// Spaces og vises over fullskjermsapper.
final class FloatingPanel: NSPanel {
    init(contentRect: NSRect) {
        super.init(
            contentRect: contentRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        isMovableByWindowBackground = true

        // Gjennomsiktig vindusflate — den mørke, avrundede flaten tegnes i SwiftUI.
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true

        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}
