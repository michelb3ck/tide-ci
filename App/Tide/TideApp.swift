import SwiftUI
import TideCore

@main
struct TideApp: App {



    private let library: Library?
    private let failure: String?

    init() {
        do {
            library = try Library.onThisDevice()
            failure = nil
        } catch {
            library = nil
            failure = String(describing: error)
        }
    }

    var body: some Scene {
        WindowGroup {
            if let library {
                ShellView()
                    .environment(library)
            } else {
                StartupFailureView(reason: failure ?? "unbekannter Fehler")
            }
        }
    }
}
