import AppKit
import SwiftUI

/// Innholdet i menylinje-popoveren (`MenuBarExtra`, window-stil):
/// vis/skjul panel, kalenderliste med av/på-toggles (navn + fargeprikk), avslutt.
///
/// Window-stil er valgt over menu-stil fordi fargeprikkene og toggle-radene
/// er egne SwiftUI-views — menu-stilen flater innholdet til vanlige menypunkter.
struct MenuBarView: View {
    @ObservedObject var model: EventListModel
    @ObservedObject var settings: CalendarSettings
    @ObservedObject var display: PanelDisplayModel
    @ObservedObject var mustDoDisplay: MustDoDisplayModel
    @ObservedObject var nextDisplay: NextDisplayModel
    @ObservedObject var loginItem: LoginItemModel

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Button(action: { display.toggleHidden() }) {
                Label(
                    display.isVisible ? "Skjul panel" : "Vis panel",
                    systemImage: display.isVisible ? "eye.slash" : "eye"
                )
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)
            .padding(.vertical, 4)

            // Full/mini-valget speiler chevronen. Når panelet er skjult viser
            // det huskeverdien (`visibleState`); et valg henter panelet tilbake.
            Picker("Visning", selection: Binding(
                get: { display.visibleState },
                set: { display.setVisible($0) }
            )) {
                Text("Full").tag(PanelDisplayState.full)
                Text("Mini").tag(PanelDisplayState.mini)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(.vertical, 2)

            // Må-gjøre-seksjonen har sin EGEN synlighet — den kan
            // skjules uten å skjule panelet, og huskes over omstart.
            Button(action: { mustDoDisplay.toggleHidden() }) {
                Label(
                    mustDoDisplay.isVisible ? "Skjul må-gjøre" : "Vis må-gjøre",
                    systemImage: mustDoDisplay.isVisible
                        ? "checklist.unchecked" : "checklist"
                )
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)
            .padding(.vertical, 4)

            // Hvor mange NESTE-rader den kollapsede seksjonen viser.
            // Popoveren er aktiverende (i motsetning til panelet), så en vanlig
            // SwiftUI-kontroll er trygg her — fokus-invarianten gjelder panelet.
            Stepper(
                value: Binding(
                    get: { nextDisplay.count },
                    set: { nextDisplay.setCount($0) }
                ),
                in: NextDisplayModel.countRange
            ) {
                Text("Neste vises: \(nextDisplay.count)")
            }
            .padding(.vertical, 2)

            Divider().padding(.vertical, 4)

            Text("KALENDERE")
                .font(.system(size: 10, weight: .semibold))
                .tracking(0.8)
                .foregroundStyle(.secondary)
                .padding(.bottom, 2)

            if model.calendars.isEmpty {
                Text("Ingen kalendere tilgjengelig")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 2)
            } else {
                ForEach(model.calendars) { calendar in
                    Toggle(isOn: binding(for: calendar.id)) {
                        HStack(spacing: 8) {
                            Circle()
                                .fill(Color(calendar.color ?? DesignTokens.fallbackCalendarColor))
                                .frame(width: 9, height: 9)
                            Text(calendar.title)
                                .lineLimit(1)
                        }
                    }
                    .toggleStyle(.checkbox)
                    .padding(.vertical, 2)
                }
            }

            Divider().padding(.vertical, 4)

            // Leser og skriver faktisk SMAppService-status — togglen kan ikke
            // komme i utakt med Systeminnstillinger → Påloggingsobjekter.
            Toggle(
                "Start ved innlogging",
                isOn: Binding(
                    get: { loginItem.isEnabled },
                    set: { loginItem.setEnabled($0) }
                )
            )
            .toggleStyle(.checkbox)
            .padding(.vertical, 2)
            .onAppear { loginItem.refresh() }

            Divider().padding(.vertical, 4)

            Button(action: { NSApp.terminate(nil) }) {
                Label("Avslutt Mundilfare", systemImage: "power")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)
            .padding(.vertical, 4)
        }
        .padding(12)
        .frame(width: 230, alignment: .leading)
        // Klikk på menylinjeikonet mens panelet er skjult henter det tilbake
        // (window-stilens popover bygges ved åpning → onAppear fyres per
        // ikon-klikk, ikke ved app-start).
        .onAppear {
            if !display.isVisible {
                display.show()
            }
            // Åpner du menylinja, vil du se ferske tall — be EventKit synke
            // mot serverne nå i stedet for å vente på macOS' eget intervall.
            model.refreshSources()
        }
    }

    private func binding(for calendarID: String) -> Binding<Bool> {
        Binding(
            get: { settings.isEnabled(calendarID) },
            set: { settings.setEnabled($0, forCalendar: calendarID) }
        )
    }
}
