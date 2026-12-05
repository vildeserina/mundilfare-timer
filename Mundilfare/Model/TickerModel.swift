import Foundation
import Observation

/// Driver UI-ets 1 s-tick: publiserer `now` slik at kile, bar og labels
/// beveger seg over tid. Klokka injiseres — QA-scenarier kan fryse tiden
/// (`MUNDILFARE_MOCK_REFERENCE`), og logikken forblir testbar.
@Observable
@MainActor
final class TickerModel {
    /// Nåtidspunktet slik UI-et skal se det. Oppdateres hvert sekund.
    private(set) var now: Date

    /// Kalles ved hver tick (og `resync()`) med det ferske tidspunktet.
    /// Garantien for dagsrullering — `NSCalendarDayChanged` leveres
    /// ikke pålitelig (f.eks. ved låst skjerm), ticken går alltid.
    /// Callbacken må være billig; den kjører hvert sekund.
    var onTick: ((Date) -> Void)?

    private let clock: @Sendable () -> Date
    private var timer: Timer?

    init(clock: @escaping @Sendable () -> Date = { Date() }) {
        self.clock = clock
        self.now = clock()
    }

    /// Starter 1 s-ticken. Tolerant timer (0.2 s) — macOS får slå sammen
    /// oppvåkninger, sekundpresisjon er mer enn godt nok for minuttvisning.
    func start() {
        guard timer == nil else { return }
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            // Timeren ligger på RunLoop.main, så vi er allerede på main —
            // ingen grunn til å lage en ny Task hvert sekund.
            MainActor.assumeIsolated {
                guard let self else { return }
                self.now = self.clock()
                self.onTick?(self.now)
            }
        }
        timer.tolerance = 0.2
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    /// Umiddelbar oppdatering av `now` utenom 1 s-rytmen. Brukes ved
    /// `NSWorkspace.didWakeNotification`: `Timer` fryser under Mac-søvn, så
    /// første tick etter våkning kan ellers være opptil et sekund unna — og
    /// UI-et skal vise korrekt tid i det skjermen slås på, ikke etter neste tick.
    func resync() {
        now = clock()
        onTick?(now)
    }
}
