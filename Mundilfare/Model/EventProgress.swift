import Foundation

/// Ren fremdriftslogikk for en pågående hendelse. All tid injiseres via
/// `now:` — aldri `Date()` her inne.
enum EventProgress {
    /// Forløpt andel av hendelsen, clampet til [0, 1].
    /// Korrupt intervall (`end <= start`) gir 0 — raden skal uansett være
    /// filtrert bort før den når UI.
    static func elapsedFraction(start: Date, end: Date, now: Date) -> Double {
        let duration = end.timeIntervalSince(start)
        guard duration > 0 else { return 0 }
        let elapsed = now.timeIntervalSince(start)
        return min(max(elapsed / duration, 0), 1)
    }

    /// Gjenstående tid i sekunder (negativ hvis hendelsen er ferdig).
    static func remainingSeconds(end: Date, now: Date) -> TimeInterval {
        end.timeIntervalSince(now)
    }

    /// Gjenstående minutter til «X min»-labelen, **rundet opp**:
    /// 19:01 gjenstående → 20, nøyaktig 60 s → 1.
    ///
    /// Valg: alt i (0 s, 60 s] viser «1 min» — labelen når aldri «0 min» så
    /// lenge hendelsen pågår; ved `now >= end` er raden filtrert bort.
    /// Gjenstående ≤ 0 gir 0 (defensivt).
    static func remainingMinutesLabel(end: Date, now: Date) -> Int {
        let remaining = remainingSeconds(end: end, now: now)
        guard remaining > 0 else { return 0 }
        return Int((remaining / 60).rounded(.up))
    }
}
