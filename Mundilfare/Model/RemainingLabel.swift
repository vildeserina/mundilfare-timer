import Foundation

/// Formatering av gjenstående tid til fremdriftsbar-labelen.
/// Én ren funksjon — alle steder som viser gjenstående tid bruker denne,
/// så formatet aldri kan sprike mellom visninger.
///
/// - Over 90 s: «X min», rundet OPP (samme konvensjon som
///   `EventProgress.remainingMinutesLabel`: 91 s → «2 min»).
/// - 90 s eller mindre: `m:ss` som teller per sekund («1:30» → «0:59» → «0:07»).
///   Sekundene rundes også OPP: «0:01» står helt til hendelsen faktisk er
///   ferdig, og en tick målt til 89.6 s viser «1:30» — formatet krysser
///   grensen ÉN gang og hopper aldri tilbake til «2 min».
/// - 0 eller negativt gjenstående gir «0:00» (defensivt — raden er uansett
///   filtrert bort av `EventFiltering.ongoing` før den når UI).
enum RemainingLabel {
    static func format(remaining: TimeInterval) -> String {
        guard remaining > 90 else {
            let totalSeconds = max(0, Int(remaining.rounded(.up)))
            return String(format: "%d:%02d", totalSeconds / 60, totalSeconds % 60)
        }
        let minutes = Int((remaining / 60).rounded(.up))
        return "\(minutes) min"
    }
}
