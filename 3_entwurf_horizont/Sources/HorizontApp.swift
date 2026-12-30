import SwiftUI

/// Entwurf: der Bildschirm ist der Himmel, ein Zeitregler führt durch die Prognose.
@main
struct HorizontApp: App {
    var body: some Scene {
        WindowGroup { HomeView().preferredColorScheme(.dark) }
    }
}
