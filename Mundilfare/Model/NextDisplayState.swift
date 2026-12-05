import Combine
import Foundation

/// NESTE-seksjonens visningstilstand: `collapsed` viser de
/// `count` første kommende hendelsene, `expanded` viser hele resten av dagen.
///
/// I motsetning til `MustDoSectionState` finnes ingen `hidden` — NESTE er
/// kjernen i panelet, og skal du bort fra alt, finnes mini-visningen
///. Uten `hidden` trengs heller ingen «husk forrige synlige
/// tilstand»-mekanikk, så modellen er en forenklet `MustDoDisplayModel`.
enum NextSectionState: String {
    case expanded
    case collapsed
}

/// Observerbar eier av NESTE-tilstanden og antallet rader, persistert i
/// `UserDefaults`.
///
/// Erstatter den avledede regelen «pågår noe → 3, ellers hele dagen»
///. Chevronen vinner nå alltid:
/// tilstanden er brukerens valg, ikke noe panelet gjetter seg til.
@MainActor
final class NextDisplayModel: ObservableObject {
    /// UserDefaults-nøkkel: rå `NextSectionState.rawValue`.
    /// (Nøkkelverdiene er de opprinnelige, så lagrede innstillinger overlever.)
    static let stateKey = "nesteSectionState"
    /// UserDefaults-nøkkel: antall rader i `collapsed`.
    static let countKey = "nesteVisibleCount"

    /// Lovlige antall. Under 1 gir en tom seksjon med chevron — meningsløst;
    /// over 10 er `expanded` uansett det du vil ha.
    static let countRange = 1...10
    static let defaultCount = 3

    @Published private(set) var state: NextSectionState
    @Published private(set) var count: Int

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults

        // Korrupt/ukjent lagret verdi → collapsed. Panelet skal starte kompakt;
        // en ødelagt defaults-plist skal ikke gi en vegg av hendelser.
        state = defaults.string(forKey: Self.stateKey)
            .flatMap(NextSectionState.init(rawValue:)) ?? .collapsed

        // `integer(forKey:)` gir 0 både for «mangler» og «lagret som 0» —
        // begge skal ende på defaulten, så clampingen skiller dem ikke.
        let storedCount = defaults.object(forKey: Self.countKey) as? Int
        count = storedCount.map(Self.clamp) ?? Self.defaultCount
    }

    /// Chevronen: collapsed ↔ expanded.
    func toggleCollapsed() {
        setState(state == .expanded ? .collapsed : .expanded)
    }

    /// Setter tilstanden direkte (menylinja, QA-kroken).
    func setState(_ new: NextSectionState) {
        guard new != state else { return }
        state = new
        defaults.set(state.rawValue, forKey: Self.stateKey)
    }

    /// Antall rader i `collapsed`. Verdier utenfor `countRange` clampes
    /// i stedet for å avvises — en stepper skal aldri kunne låse seg.
    func setCount(_ new: Int) {
        let clamped = Self.clamp(new)
        guard clamped != count else { return }
        count = clamped
        defaults.set(count, forKey: Self.countKey)
    }

    private static func clamp(_ value: Int) -> Int {
        min(countRange.upperBound, max(countRange.lowerBound, value))
    }
}
