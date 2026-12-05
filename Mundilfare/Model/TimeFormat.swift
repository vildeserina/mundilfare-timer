import Foundation

/// Én felles `HH:mm`-formatter for alle visninger (rader, piller, mini).
///
/// `autoupdatingCurrent` gjør at klokkeslettene følger et tidssonebytte
/// uten omstart, samme som kalenderen modellene regner dager med.
@MainActor
enum TimeFormat {
    private static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = .autoupdatingCurrent
        f.dateFormat = "HH:mm"
        return f
    }()

    /// `13:05`
    static func time(_ date: Date) -> String {
        formatter.string(from: date)
    }

    /// `13:05 – 13:30`
    static func range(_ start: Date, _ end: Date) -> String {
        "\(time(start)) – \(time(end))"
    }
}
