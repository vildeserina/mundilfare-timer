import SwiftUI

/// Dagsliste for en annen dag enn i dag: alle planlagte hendelser
/// som piller, stigende på starttid. Ingen skive/pågående-rader — nedtelling
/// gir bare mening for i dag.
///
/// Panelet har ingen scroll (`preferredContentSize` følger innholdet), så
/// lista kappes ved `maxRows` med en «+N flere»-linje — en 14-møters dag
/// skal ikke fylle skjermen.
struct DayListView: View {
    let events: [MundilfareEvent]

    static let maxRows = 10

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(events.prefix(Self.maxRows)) { event in
                EventPillView(event: event)
            }
            if events.count > Self.maxRows {
                Text("+\(events.count - Self.maxRows) flere")
                    .font(DesignTokens.nextPillFont)
                    .foregroundStyle(DesignTokens.textSecondary)
                    .padding(.leading, 15)
            }
        }
    }
}
