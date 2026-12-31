import Foundation

/// Gemeinsamer Speicher von App und Widget (App Group). Bleibt auf dem Gerät.
enum WidgetStore {
    #if HORIZONT
    static let group = "group.ch.beuckmann.horizont"
    #else
    static let group = "group.ch.beuckmann.meteoriz"
    #endif
    private static var defaults: UserDefaults? { UserDefaults(suiteName: group) }

    static var place: ForecastPlace? {
        get { read("place") }
        set { write(newValue, "place") }
    }
    static var look: String {
        get { defaults?.string(forKey: "look") ?? "classic" }
        set { defaults?.set(newValue, forKey: "look") }
    }

    /// Zuletzt geladene Prognose, damit das Widget ohne Netz nicht leer bleibt.
    struct Cached: Codable {
        var key: String
        var forecast: Forecast
    }
    static var cached: Cached? {
        get { read("cached") }
        set { write(newValue, "cached") }
    }

    private static func read<T: Decodable>(_ key: String) -> T? {
        defaults?.data(forKey: key).flatMap { try? JSONDecoder().decode(T.self, from: $0) }
    }
    private static func write<T: Encodable>(_ value: T?, _ key: String) {
        defaults?.set(value.flatMap { try? JSONEncoder().encode($0) }, forKey: key)
    }
}
