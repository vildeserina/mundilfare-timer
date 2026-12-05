import Combine
import Foundation
import ServiceManagement
import os

/// «Start ved innlogging» via `SMAppService.mainApp`.
///
/// Leser FAKTISK status fra systemet ved oppstart (ikke en egen lagret bool) —
/// da kan ikke togglen og virkeligheten komme i utakt, f.eks. hvis du
/// fjerner login-itemet i Systeminnstillinger → Generelt → Påloggingsobjekter.
///
/// Feil degraderer stille (logg, ingen dialog): togglen leses bare på nytt fra
/// systemstatusen, så UI-et viser sannheten uansett utfall.
///
/// NB: `SMAppService` registrerer BUNDLEN slik den kjøres nå. Appen må ligge på
/// et stabilt sted (f.eks. /Applications) — et login-item som peker inn i en
/// scratch-katalog (dist/ som slettes ved neste bygg) blir foreldreløst.
/// Dokumentert i README.
@MainActor
final class LoginItemModel: ObservableObject {
    /// Om appen starter ved innlogging — speiler `SMAppService.mainApp.status`.
    @Published private(set) var isEnabled: Bool = false

    private let logger = Logger(subsystem: "app.mundilfare", category: "loginitem")

    init() {
        refresh()
    }

    /// Les faktisk status fra systemet. `.enabled` er PÅ; alt annet
    /// (`.notRegistered`, `.requiresApproval`, `.notFound`) vises som AV.
    func refresh() {
        isEnabled = SMAppService.mainApp.status == .enabled
    }

    func setEnabled(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            logger.error("Login-item \(enabled ? "register" : "unregister", privacy: .public) feilet: \(error.localizedDescription, privacy: .public)")
        }
        refresh()
    }

    /// Rå status som tekst — kun for QA/logging.
    var statusDescription: String {
        switch SMAppService.mainApp.status {
        case .enabled: "enabled"
        case .notRegistered: "notRegistered"
        case .requiresApproval: "requiresApproval"
        case .notFound: "notFound"
        @unknown default: "unknown"
        }
    }
}
