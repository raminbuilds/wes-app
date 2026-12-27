import SwiftUI

@main
struct WesApp: App {
    init() { AudioDiagnostic.runIfRequested(); StandardsDiagnostic.runIfRequested() }
    var body: some Scene {
        WindowGroup("Wes") {
            RootView()
                .frame(minWidth: 960, minHeight: 650)
        }
        .defaultSize(width: 1250, height: 800)
    }
}
