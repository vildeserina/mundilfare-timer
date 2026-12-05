import SwiftUI

/// Tom dag (ingen pågående, ingen kommende): panelet består, men hviler.
/// Samme flate, radius og typografi som resten — kort melding i sekundærfarge,
/// lite fotavtrykk. Skal føles som «appen hviler», ikke «appen feiler».
///
/// Teksten er parameter — i dag sier «Ingen flere hendelser i dag»,
/// en frembladd dag sier «Ingen planlagte hendelser».
struct EmptyStateView: View {
    var text = "Ingen flere hendelser i dag"

    var body: some View {
        Text(text)
            .font(DesignTokens.timeFont)
            .foregroundStyle(DesignTokens.textSecondary)
            .padding(.vertical, 4)
    }
}
