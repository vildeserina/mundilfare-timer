import SwiftUI

/// Panelinnholdet: designtro hendelsesrader.
/// Én rad per pågående hendelse, sortert på sluttid, med skillelinjer mellom.
/// `ticker.now` driver kile, bar og «X min» hvert sekund.
///
/// `display.visibleState` velger mellom full visning og mini-raden
/// (`MiniRowView`); byttet animeres som en accordion (~0.2 s easeInOut på
/// høyden — `NSHostingController.preferredContentSize` følger SwiftUI-layouten
/// per frame, så vinduet glir med). Chevronen øverst til høyre toggler.
/// Layouten leser `visibleState` (ikke `state`), så panelet aldri blafrer i
/// feil tilstand i det det hentes tilbake fra skjult.
///
/// `DayNavBarView` øverst i full visning blar mellom dager. I dag
/// vises som før (pågående rader + NESTE); andre dager som ren dagsliste
/// (`DayListView`) — skiva gir bare mening for i dag.
///
/// «MÅ GJØRE»-seksjonen nederst i full visning for i dag
/// (`MustDoSectionView`), bak en skillelinje — kun når dagens fil har punkter.
///
/// NESTE er en accordion (`NextDisplayModel`). Antallet rader i
/// kollapset tilstand er brukerens innstilling, og den gamle avledede regelen
/// («pågår noe → 3, ellers hele dagen») er borte — chevronen vinner alltid.
struct PanelContentView: View {
    @ObservedObject var model: EventListModel
    @ObservedObject var display: PanelDisplayModel
    @ObservedObject var daySelection: DaySelectionModel
    @ObservedObject var mustDo: MustDoModel
    @ObservedObject var mustDoDisplay: MustDoDisplayModel
    @ObservedObject var nextDisplay: NextDisplayModel
    let ticker: TickerModel

    /// Pågående akkurat nå — re-filtrert per tick slik at rader forsvinner
    /// i det hendelsen slutter. Sortert på sluttid **synkende** (senest slutt
    /// øverst) — designets rekkefølge: hovedhendelsen øverst, korte blokker under.
    private var ongoing: [MundilfareEvent] {
        EventFiltering.ongoing(model.events, now: ticker.now)
    }

    /// HELE resten av dagen — re-evaluert per tick slik at en hendelse flytter
    /// seg fra NESTE til pågående i det den starter. Grunnlaget for både
    /// beskjæringen under og telleren i seksjonens header.
    private var allUpcoming: [MundilfareEvent] {
        UpcomingSelection.upcoming(model.events, now: ticker.now, limit: Int.max)
    }

    /// Det NESTE faktisk viser. Styrt av accordion-tilstanden, ikke
    /// lenger avledet av om noe pågår — chevronen vinner alltid.
    private var upcoming: [MundilfareEvent] {
        let all = allUpcoming
        return nextDisplay.state == .expanded
            ? all
            : Array(all.prefix(nextDisplay.count))
    }

    var body: some View {
        content
            .frame(width: DesignTokens.panelWidth, alignment: .leading)
            .background(
                // Frosted glass — blur bak vinduet med mørk tint over,
                // i stedet for designets heldekkende flatfarge (godkjent endring).
                ZStack {
                    BlurBackground()
                    RoundedRectangle(cornerRadius: DesignTokens.panelRadius, style: .continuous)
                        .fill(DesignTokens.panelTint)
                }
            )
            .overlay(alignment: .topTrailing) {
                // Chevron-glyfen bor i panelets padding-stripe (innhold slutter
                // 22 pt fra kanten), så den kolliderer ikke med trunkerte titler;
                // hit-området (24 pt) får strekke seg usynlig innover.
                ChevronToggle(display: display)
                    .padding(.trailing, 5)
                    .padding(.top, display.visibleState == .mini ? 7 : 5)
            }
            // Accordion-byttet full ↔ mini: easeInOut ~0.2 s på layouten.
            // Verdi-scopet animasjon — tick-oppdateringene animeres ikke.
            .animation(.easeInOut(duration: 0.2), value: display.visibleState)
            .padding(1) // luft til panelkanten så skyggen ikke klippes
    }

    @ViewBuilder
    private var content: some View {
        switch model.access {
        case .notDetermined:
            statusText("Venter på kalendertilgang …")
                .padding(DesignTokens.panelPadding)
        case .denied:
            statusText("Ingen kalendertilgang — gi tilgang i Systeminnstillinger → Personvern.")
                .padding(DesignTokens.panelPadding)
        case .granted:
            if display.visibleState == .mini {
                // Mini: én kompakt rad (~38 pt totalhøyde) — samme horisontale
                // padding-rytme som full visning, egen smal vertikal.
                MiniRowView(events: model.events, now: ticker.now)
                    .padding(.horizontal, DesignTokens.panelPadding)
                    .padding(.vertical, 10)
            } else {
                fullContent
                    .padding(DesignTokens.panelPadding)
            }
        }
    }

    private var fullContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Trailing-padding ≥ 24 pt: mini-chevronen bor i øvre høyre
            // hjørne — nav-baren skal aldri under dens hit-flate.
            DayNavBarView(daySelection: daySelection)
                .padding(.trailing, 28)
                .padding(.bottom, 10)

            if daySelection.isToday {
                todayContent
                // Må-gjøre-punktene nederst — kun i dag, kun full
                // visning, og kun når det FINNES punkter. Tom/manglende fil
                // gir ingen overskrift og ingen tom seksjon.
                if showsMustDo {
                    // Samme skillelinje-rytme som mellom hendelsesradene:
                    // luft over linja, luft under, ~18–21 pt hver vei.
                    Rectangle()
                        .fill(DesignTokens.divider)
                        .frame(height: 1)
                        .padding(.top, 16)
                    MustDoSectionView(model: mustDo, display: mustDoDisplay)
                        .padding(.top, 18)
                        .padding(.bottom, 2)
                }
            } else if model.events.isEmpty {
                EmptyStateView(text: "Ingen planlagte hendelser")
            } else {
                DayListView(events: model.events)
                    .padding(.bottom, 2)
            }
        }
    }

    /// Seksjonen vises bare i dag, bare når den ikke er skjult fra menylinja,
    /// og bare når dagens fil faktisk har punkter.
    private var showsMustDo: Bool {
        daySelection.isToday && mustDoDisplay.isVisible && mustDo.total > 0
    }

    private var todayContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            let events = ongoing
            let next = upcoming
            if events.isEmpty && next.isEmpty {
                // Tom dag: panelet består med lite fotavtrykk (EmptyStateView).
                EmptyStateView()
            } else {
                // Vertikal rytme fra designet: ~6 pt inn mot panelpaddingen
                // ytterst, ~21 pt mot skillelinjene mellom rader.
                ForEach(Array(events.enumerated()), id: \.element.id) { index, event in
                    if index > 0 {
                        Rectangle()
                            .fill(DesignTokens.divider)
                            .frame(height: 1)
                    }
                    EventRowView(event: event, now: ticker.now)
                        .padding(.top, index == 0 ? 6 : 21)
                        .padding(.bottom, index == events.count - 1 && next.isEmpty ? 6 : 21)
                }
                if !next.isEmpty {
                    // Ingen pågående → kun NESTE, uten skillelinje øverst.
                    if !events.isEmpty {
                        Rectangle()
                            .fill(DesignTokens.divider)
                            .frame(height: 1)
                    }
                    NextSectionView(
                        events: next, total: allUpcoming.count, display: nextDisplay
                    )
                    .padding(.top, events.isEmpty ? 4 : 21)
                    .padding(.bottom, 2)
                }
            }
        }
    }

    private func statusText(_ text: String) -> some View {
        Text(text)
            .font(DesignTokens.timeFont)
            .foregroundStyle(DesignTokens.textSecondary)
            .padding(.vertical, 4)
    }
}
