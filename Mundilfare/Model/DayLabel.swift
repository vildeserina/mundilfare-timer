import Foundation

/// Ren formattering av dagnavigasjonens dato-label.
/// All tid injiseres — aldri `Date()` her inne.
enum DayLabel {
    /// «I dag» / «I morgen» / «I går», ellers «torsdag 31. juli» (nb).
    /// `today` er referansedagen (DaySelectionModel.today) — IKKE hentet av
    /// funksjonen selv, så tester og midnattsrullering styrer den.
    static func format(
        date: Date,
        today: Date,
        calendar: Calendar = .autoupdatingCurrent,
        locale: Locale = Locale(identifier: "nb")
    ) -> String {
        if calendar.isDate(date, inSameDayAs: today) { return "I dag" }
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: today),
           calendar.isDate(date, inSameDayAs: tomorrow) {
            return "I morgen"
        }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: today),
           calendar.isDate(date, inSameDayAs: yesterday) {
            return "I går"
        }

        // Formatter per kall — ikke statisk cache: labelen er billig (én per
        // klikk/rullering), og en cache ville fryse locale/tidssone.
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "EEEE d. MMMM"
        return formatter.string(from: date)
    }
}
