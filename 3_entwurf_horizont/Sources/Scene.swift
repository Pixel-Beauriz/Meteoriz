import CoreLocation
import Foundation

/// Was der Entwurf zeigt: eine Prognose, ein Ort und der Zeitpunkt «jetzt» darin.
struct WeatherScene {
    var place: String
    var lat: Double
    var lon: Double
    var forecast: Forecast
    var now: Double
}

/// Beispielwetter, damit sich alle Himmel ausprobieren lassen.
enum Demo: String, CaseIterable, Identifiable {
    case storm = "Gewitter im Juli", snow = "Schneetag", summer = "Klarer Sommertag", fog = "Nebel, dann Sonne"
    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .storm: return "cloud.bolt.rain"
        case .snow: return "cloud.snow"
        case .summer: return "sun.max"
        case .fog: return "cloud.fog"
        }
    }

    var scene: WeatherScene {
        // Piktogramme je 3 Stunden für zwei Tage, danach wiederholt
        let (first, picto, mid, swing, now): (String, [Int], Double, Double, Double)
        switch self {
        case .storm: (first, picto, mid, swing, now) = ("2026-07-14", [1, 1, 1, 2, 3, 24, 24, 20, 17, 5, 3, 2, 1, 1, 1, 1], 23, 6, 14.5)
        case .snow: (first, picto, mid, swing, now) = ("2026-01-20", [5, 5, 16, 16, 19, 19, 16, 5, 3, 2, 1, 1, 1, 1, 1, 1], -3, 2.5, 8.2)
        case .summer: (first, picto, mid, swing, now) = ("2026-06-20", [1, 1, 1, 1, 2, 2, 1, 1, 1, 1, 1, 1, 1, 2, 1, 1], 20, 7, 19.2)
        case .fog: (first, picto, mid, swing, now) = ("2026-10-24", [28, 28, 28, 28, 2, 1, 1, 28, 28, 28, 28, 3, 1, 1, 1, 28], 8, 4, 8.5)
        }
        let cal = Forecast.zurich
        let p = first.split(separator: "-").compactMap { Int($0) }
        let start = cal.date(from: DateComponents(year: p[0], month: p[1], day: p[2]))!
        let dates = (0..<7).map { d -> String in
            let c = cal.dateComponents([.year, .month, .day], from: cal.date(byAdding: .day, value: d, to: start)!)
            return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
        }
        let codes = (0..<56).map { picto[$0 % picto.count] }
        let temp = (0..<168).map { h -> Double in mid + swing * sin((Double(h % 24) - 9) / 24 * 2 * .pi) + Double(h / 24 % 3) * 0.7 }
        let rain = (0..<168).map { h -> Double in
            switch Weather(picto: codes[h / 3]) {
            case .thunder: return [4.5, 7, 3][h % 3]
            case .rain, .showers: return [1.2, 0.8, 0.5][h % 3]
            case .snow: return [0.6, 1.0, 0.8][h % 3]
            default: return 0
            }
        }
        let f = Forecast(run: nil,
                         hourly: .init(temp: temp, precip: rain,
                                       wind: codes.flatMap { c in Array(repeating: Weather(picto: c) == .thunder ? 38 : 9, count: 3) },
                                       gust: codes.flatMap { c in Array(repeating: Weather(picto: c) == .thunder ? 74 : 17, count: 3) },
                                       prob: rain.map { $0 > 0 ? min(95, 60 + $0 * 8) : 5 }),
                         picto3h: codes,
                         daily: .init(dates: dates,
                                      tmin: (0..<7).map { d in temp[(d * 24)..<(d * 24 + 24)].min() },
                                      tmax: (0..<7).map { d in temp[(d * 24)..<(d * 24 + 24)].max() },
                                      picto: (0..<7).map { codes[$0 * 8 + 5] }))
        return WeatherScene(place: rawValue, lat: 47.05, lon: 8.31, forecast: f, now: now)
    }
}

@MainActor
final class SceneModel: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published var scene: WeatherScene?
    @Published var failed = false
    @Published var demo: Demo?

    private let manager = CLLocationManager()
    private var loading: Task<Void, Never>?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    }

    func show(_ demo: Demo) {
        loading?.cancel()
        self.demo = demo
        failed = false
        scene = demo.scene
    }

    func showHere() {
        if demo != nil { scene = nil }   // kein Beispielwetter unter «Mein Standort» stehen lassen
        demo = nil
        failed = false
        switch manager.authorizationStatus {
        case .notDetermined: manager.requestWhenInUseAuthorization()
        case .authorizedAlways, .authorizedWhenInUse: manager.requestLocation()
        default: load(lat: 46.948, lon: 7.447, name: "Bern")
        }
    }

    private func load(lat: Double, lon: Double, name: String?) {
        loading?.cancel()
        loading = Task {
            do {
                async let title = name == nil ? Self.placeName(lat: lat, lon: lon) : name!
                guard let key = try await ForecastService.nearestKey(lat: lat, lon: lon) else {
                    return load(lat: 46.948, lon: 7.447, name: "Bern")   // ausserhalb der Schweiz
                }
                let f = try await ForecastService.forecast(key: key)
                let place = await title
                guard !Task.isCancelled, demo == nil else { return }
                scene = WeatherScene(place: place, lat: lat, lon: lon, forecast: f, now: f.position(of: Date()))
            } catch {
                if !Task.isCancelled { failed = true }
            }
        }
    }

    private static func placeName(lat: Double, lon: Double) async -> String {
        let marks = try? await CLGeocoder().reverseGeocodeLocation(CLLocation(latitude: lat, longitude: lon), preferredLocale: Locale(identifier: "de_CH"))
        return marks?.first?.locality ?? "Dein Standort"
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in if demo == nil, scene == nil, self.manager.authorizationStatus != .notDetermined { showHere() } }
    }
    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let c = locations.last?.coordinate else { return }
        Task { @MainActor in if demo == nil { load(lat: c.latitude, lon: c.longitude, name: nil) } }
    }
    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in if demo == nil, scene == nil { load(lat: 46.948, lon: 7.447, name: "Bern") } }
    }
}
