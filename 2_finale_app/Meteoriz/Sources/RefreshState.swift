import Combine
import Foundation

/// Ob gerade ein manuelles Pull-to-Refresh läuft, für das kleine Overlay in ContentView.
final class RefreshState: ObservableObject {
    @Published var isRefreshing = false

    /// Heller Look («Swiss»): Statusleiste und Hintergrund werden hell. Gespeichert, damit
    /// die App beim nächsten Start sofort richtig aussieht, bevor die Seite geladen ist.
    @Published var isLightLook = UserDefaults.standard.bool(forKey: "isLightLook") {
        didSet { UserDefaults.standard.set(isLightLook, forKey: "isLightLook") }
    }
}
