import Combine
import Foundation

/// Panelets visningstilstand: `full` (alle rader), `mini` (én
/// kompakt rad med mest presserende hendelse) eller `hidden` (panelet er
/// ordret ut av skjermen — appen lever videre i menylinja).
enum PanelDisplayState: String {
    case full
    case mini
    case hidden
}

/// Observerbar eier av visningstilstanden, persistert i `UserDefaults`.
///
/// `hidden` husker den forrige SYNLIGE tilstanden i egen nøkkel
/// (`lastVisible`), så «Vis panel» alltid gjenoppretter det panelet faktisk
/// var: mini → skjul → vis gir mini, ikke full. Korrupt/ukjent lagret verdi
/// faller tilbake til `full` — appen skal aldri starte usynlig ved et
/// ødelagt defaults-innhold med mindre `hidden` faktisk var lagret gyldig.
@MainActor
final class PanelDisplayModel: ObservableObject {
    /// UserDefaults-nøkkel: rå `PanelDisplayState.rawValue`.
    static let stateKey = "panelDisplayState"
    /// UserDefaults-nøkkel: forrige synlige tilstand (`full`/`mini`).
    static let lastVisibleKey = "panelLastVisibleState"

    @Published private(set) var state: PanelDisplayState
    /// Forrige synlige tilstand — per definisjon aldri `hidden`.
    private(set) var lastVisible: PanelDisplayState

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults

        let storedState = defaults.string(forKey: Self.stateKey)
            .flatMap(PanelDisplayState.init(rawValue:))
        let storedLast = defaults.string(forKey: Self.lastVisibleKey)
            .flatMap(PanelDisplayState.init(rawValue:))

        let state = storedState ?? .full
        // En synlig tilstand er sin egen fasit; for `hidden` gjelder den
        // lagrede huskeverdien — men aldri `hidden` (korrupt) → full.
        let last: PanelDisplayState = if state != .hidden {
            state
        } else if let storedLast, storedLast != .hidden {
            storedLast
        } else {
            .full
        }
        self.state = state
        self.lastVisible = last
    }

    /// Om panelet skal være på skjermen.
    var isVisible: Bool { state != .hidden }

    /// Tilstanden panelet VISER (eller skal vise når det hentes tilbake):
    /// `hidden` peker på huskeverdien. Brukes av chevron-retning, mini/full-
    /// valget i menylinja og layouten, så panelet aldri blafrer i feil
    /// tilstand idet det hentes tilbake.
    var visibleState: PanelDisplayState { state == .hidden ? lastVisible : state }

    /// Chevronen: full ↔ mini. No-op når panelet er skjult (chevronen er
    /// ikke på skjermen da — et kall kan bare komme fra QA/race og skal
    /// ikke endre huskeverdien i det stille).
    func toggleMini() {
        guard state != .hidden else { return }
        setState(state == .full ? .mini : .full)
    }

    /// Menylinja: «Skjul panel».
    func hide() {
        guard state != .hidden else { return }
        setState(.hidden)
    }

    /// Menylinja/ikonklikk: «Vis panel» — gjenoppretter forrige synlige.
    func show() {
        guard state == .hidden else { return }
        setState(lastVisible)
    }

    func toggleHidden() {
        state == .hidden ? show() : hide()
    }

    /// Menylinjas full/mini-valg: setter synlig tilstand direkte — henter
    /// panelet tilbake hvis det var skjult. `hidden` avvises (bruk `hide()`).
    func setVisible(_ newValue: PanelDisplayState) {
        guard newValue == .full || newValue == .mini else { return }
        setState(newValue)
    }

    private func setState(_ new: PanelDisplayState) {
        guard new != state else { return }
        state = new
        if new != .hidden { lastVisible = new }
        defaults.set(state.rawValue, forKey: Self.stateKey)
        defaults.set(lastVisible.rawValue, forKey: Self.lastVisibleKey)
    }
}
