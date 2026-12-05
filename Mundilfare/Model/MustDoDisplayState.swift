import Combine
import Foundation

/// Må-gjøre-seksjonens egen visningstilstand — uavhengig av
/// panelets `PanelDisplayState`: `expanded` (header + rader), `collapsed`
/// (én linje: «MÅ GJØRE · 2 av 3 igjen») eller `hidden` (seksjonen finnes
/// ikke i panelet — hentes tilbake fra menylinja).
enum MustDoSectionState: String {
    case expanded
    case collapsed
    case hidden
}

/// Observerbar eier av seksjonstilstanden, persistert i `UserDefaults`.
///
/// Formen er en bevisst kopi av `PanelDisplayModel`: `hidden` husker den
/// forrige SYNLIGE tilstanden i egen nøkkel, så «Vis må-gjøre» gjenoppretter
/// det seksjonen faktisk var. Korrupt/ukjent lagret verdi faller tilbake til
/// `expanded` — punktene skal aldri bli usynlige av et ødelagt defaults-
/// innhold med mindre `hidden` faktisk var lagret gyldig.
@MainActor
final class MustDoDisplayModel: ObservableObject {
    /// UserDefaults-nøkkel: rå `MustDoSectionState.rawValue`.
    static let stateKey = "mustDoSectionState"
    /// UserDefaults-nøkkel: forrige synlige tilstand (`expanded`/`collapsed`).
    static let lastVisibleKey = "mustDoLastVisibleSectionState"

    @Published private(set) var state: MustDoSectionState
    /// Forrige synlige tilstand — per definisjon aldri `hidden`.
    private(set) var lastVisible: MustDoSectionState

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults

        let storedState = defaults.string(forKey: Self.stateKey)
            .flatMap(MustDoSectionState.init(rawValue:))
        let storedLast = defaults.string(forKey: Self.lastVisibleKey)
            .flatMap(MustDoSectionState.init(rawValue:))

        let state = storedState ?? .expanded
        let last: MustDoSectionState = if state != .hidden {
            state
        } else if let storedLast, storedLast != .hidden {
            storedLast
        } else {
            .expanded
        }
        self.state = state
        self.lastVisible = last
    }

    /// Om seksjonen skal vises i panelet i det hele tatt.
    var isVisible: Bool { state != .hidden }

    /// Tilstanden seksjonen VISER (eller vil vise når den hentes tilbake).
    var visibleState: MustDoSectionState { state == .hidden ? lastVisible : state }

    /// Collapse-chevronen: expanded ↔ collapsed. No-op når seksjonen er
    /// skjult (chevronen er ikke på skjermen da).
    func toggleCollapsed() {
        guard state != .hidden else { return }
        setState(state == .expanded ? .collapsed : .expanded)
    }

    /// Menylinja: «Skjul må-gjøre».
    func hide() {
        guard state != .hidden else { return }
        setState(.hidden)
    }

    /// Menylinja: «Vis må-gjøre» — gjenoppretter forrige synlige tilstand.
    func show() {
        guard state == .hidden else { return }
        setState(lastVisible)
    }

    func toggleHidden() {
        state == .hidden ? show() : hide()
    }

    /// Setter en synlig tilstand direkte — henter seksjonen tilbake hvis den
    /// var skjult. `hidden` avvises (bruk `hide()`).
    func setVisible(_ newValue: MustDoSectionState) {
        guard newValue == .expanded || newValue == .collapsed else { return }
        setState(newValue)
    }

    private func setState(_ new: MustDoSectionState) {
        guard new != state else { return }
        state = new
        if new != .hidden { lastVisible = new }
        defaults.set(state.rawValue, forKey: Self.stateKey)
        defaults.set(lastVisible.rawValue, forKey: Self.lastVisibleKey)
    }
}
