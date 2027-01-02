import SwiftUI







struct StartupFailureView: View {
    let reason: String

    var body: some View {
        ContentUnavailableView {
            Label("Tide kann nicht starten", systemImage: "exclamationmark.triangle")
        } description: {
            Text("Die Datenbank auf diesem Gerät lässt sich nicht öffnen.")
            Text(reason)
                .font(.footnote)
        }
        .accessibilityIdentifier("library.failed")
    }
}
