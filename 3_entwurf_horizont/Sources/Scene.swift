import CoreLocation
import Foundation
import WidgetKit

/// Was die App zeigt: eine Prognose, ein Ort und der Zeitpunkt «jetzt» darin.
struct WeatherScene {
    /// Pro Ladevorgang neu, damit der Zeitregler beim Ortswechsel sicher neu beginnt.
    var id = UUID()
    var place: String
    var lat: Double
    var lon: Double
    var forecast: Forecast
    var now: Double
    var address: String?
    var pointAlt: Double?       // Höhe des Prognosepunkts
    var station: StationInfo?
    var notice: String?         // z.B. warum nicht der eigene Standort gezeigt wird
}

/// Die nahe Messstation, wie sie im Ortsfenster steht.
struct StationInfo {
    var name: String, km: Double, alt: Double, temp: Double, date: Date
    var matched: Bool           // Temperatur der nächsten Stunden daran angeglichen
    var link: ForecastPlace.Station?   // damit das Widget gleich abgleichen kann
}

/// Ein gesuchter Ort. Favoriten bleiben auf dem Gerät.
struct Place: Codable, Equatable, Identifiable {
    var name: String, detail: String, lat: Double, lon: Double
    var id: String { String(format: "%.4f,%.4f", lat, lon) }
}

enum Selection: Equatable {
    case here, place(Place), demo(Demo)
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
        case .storm: (first, picto, mid, swing, now) = ("2026-07-14", [1, 1, 1, 2, 3, 24, 24, 20, 17, 5, 3, 2, 1, 1, 1, 1], 23, 6, 15.5)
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
    @Published private(set) var scene: WeatherScene?
    @Published private(set) var failed = false
    @Published private(set) var selection = Selection.here
    @Published private(set) var favorites: [Place] = SceneModel.stored("favorites") ?? []

    private let manager = CLLocationManager()
    private var loading: Task<Void, Never>?
    private var locationTries = 0
    private static let bern = Place(name: "Bern", detail: "", lat: 46.948, lon: 7.447)

    var isDemo: Bool { if case .demo = selection { return true } else { return false } }
    var locationDenied: Bool { [.denied, .restricted].contains(manager.authorizationStatus) }

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        // Ohne Standortfreigabe mit dem zuletzt gewählten Ort beginnen
        if locationDenied, let last: Place = Self.stored("lastPlace") { selection = .place(last) }
    }

    // MARK: Auswahl

    func select(_ new: Selection) {
        loading?.cancel()
        if new != selection { scene = nil }     // nie das Wetter des vorherigen Orts unter neuem Namen
        selection = new
        if case .place(let p) = new { Self.store(p, "lastPlace") }
        reload()
    }

    /// Lädt den gewählten Ort neu, auch beim Zurückkehren in die App.
    func reload() {
        failed = false
        switch selection {
        case .demo(let demo): scene = demo.scene
        case .place(let p): load(p)
        case .here:
            switch manager.authorizationStatus {
            case .notDetermined: manager.requestWhenInUseAuthorization()
            case .authorizedAlways, .authorizedWhenInUse: locationTries = 0; manager.requestLocation()
            default: load(Self.bern, notice: "Ohne Standortfreigabe siehst du das Wetter in Bern.")
            }
        }
    }

    // MARK: Favoriten

    func isFavorite(_ p: Place) -> Bool { favorites.contains { $0.id == p.id } }

    func toggleFavorite(_ p: Place) {
        if isFavorite(p) { favorites.removeAll { $0.id == p.id } } else { favorites.append(p) }
        Self.store(favorites, "favorites")
    }

    func removeFavorites(at offsets: IndexSet) {
        favorites.remove(atOffsets: offsets)
        Self.store(favorites, "favorites")
    }

    private static func stored<T: Decodable>(_ key: String) -> T? {
        UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(T.self, from: $0) }
    }
    private static func store<T: Encodable>(_ value: T, _ key: String) {
        UserDefaults.standard.set(try? JSONEncoder().encode(value), forKey: key)
    }

    // MARK: Laden

    /// `here`: eigener Standort, Name und Adresse werden erst gesucht.
    private func load(_ place: Place, here: Bool = false, notice: String? = nil) {
        loading?.cancel()
        let exact = manager.accuracyAuthorization == .fullAccuracy
        loading = Task {
            do {
                let points = try await StationService.shared.loadPoints()
                guard let point = ForecastPoint.nearest(points, lat: place.lat, lon: place.lon), point.km(place.lat, place.lon) <= 15 else {
                    guard !Task.isCancelled else { return }
                    return load(Self.bern, notice: "\(here ? "Dein Standort" : place.name) liegt ausserhalb der Schweiz. Du siehst das Wetter in Bern.")
                }
                // Messwerte und Adresse dürfen die Anzeige höchstens kurz aufhalten
                let stations = Task { await Self.match(point, points, place) }
                let address = Task { here ? await Self.address(place, exact: exact) : nil }
                let forecast = try await ForecastService.forecast(key: point.key)
                let quickStations = await value(of: stations, within: 1.5)
                let quickAddress = await value(of: address, within: 1.5)
                guard !Task.isCancelled else { return }

                @MainActor func show(_ match: (StationInfo?, (Forecast) -> Forecast)?, _ found: Place??, id: UUID) {
                    let named = (found ?? nil) ?? place
                    let f = match?.1(forecast) ?? forecast
                    scene = WeatherScene(id: id, place: named.name, lat: place.lat, lon: place.lon, forecast: f, now: scene?.id == id ? scene!.now : f.position(of: Date()),
                                         address: named.detail.isEmpty ? nil : named.detail, pointAlt: point.alt, station: match?.0, notice: notice)
                    // Das Widget zeigt denselben Ort. Bern als Notlösung ersetzt keinen früher gewählten.
                    if notice == nil || WidgetStore.place == nil {
                        // Der eigene Standort wird nur auf rund 1 km gerundet abgelegt; das reicht für Sonne und Mond
                        func rough(_ v: Double) -> Double { here ? (v * 100).rounded() / 100 : v }
                        WidgetStore.place = ForecastPlace(key: point.key, name: named.name, lat: rough(place.lat), lon: rough(place.lon), own: here, station: match?.0?.link)
                        WidgetStore.cached = .init(key: point.key, forecast: f)
                        WidgetCenter.shared.reloadAllTimelines()
                    }
                }
                let id = UUID()
                show(quickStations, quickAddress, id: id)
                failed = false
                if quickStations == nil || quickAddress == nil {
                    let late = (await stations.value, await address.value)
                    guard !Task.isCancelled else { return }
                    show(late.0, late.1, id: id)
                }
            } catch {
                guard !Task.isCancelled else { return }
                // Ohne Netz gilt die geladene Prognose weiter, nur «jetzt» rückt vor
                if var s = scene, s.forecast.position(of: Date()) < Double(s.forecast.hours - 1) {
                    s.now = s.forecast.position(of: Date())
                    scene = s
                } else {
                    scene = nil
                    failed = true
                }
            }
        }
    }

    private static func match(_ point: ForecastPoint, _ points: [ForecastPoint], _ place: Place) async -> (StationInfo?, (Forecast) -> Forecast) {
        let now = Date()
        guard let stations = try? await StationService.shared.loadStations() else { return (nil, { $0 }) }
        let here = ForecastPoint(id: "", type: "", lat: place.lat, lon: place.lon, alt: nil)
        func info(_ s: Station, _ matched: Bool) -> StationInfo {
            StationInfo(name: s.name, km: StationMatch.km(s, here), alt: s.alt, temp: s.temp, date: s.date, matched: matched)
        }
        if let m = StationMatch.find(for: point, stations: stations, points: points, now: now),
           let own = try? await ForecastService.forecast(key: m.point.key) {
            var matched = info(m.station, true)
            matched.link = .init(id: m.station.id, key: m.point.key, weight: m.weight)
            return (matched, { m.apply(to: $0, own: own) })
        }
        let nearest = StationMatch.recent(stations, now).min { StationMatch.km($0, here) < StationMatch.km($1, here) }
        return (nearest.map { info($0, false) }, { $0 })
    }

    private static func address(_ p: Place, exact: Bool) async -> Place {
        let marks = try? await CLGeocoder().reverseGeocodeLocation(CLLocation(latitude: p.lat, longitude: p.lon), preferredLocale: Locale(identifier: "de_CH"))
        var found = p
        found.name = marks?.first?.locality ?? "Dein Standort"
        found.detail = marks?.first.map { $0.addressLine(street: exact) } ?? ""   // bei ungefährem Standort keine Strasse vortäuschen
        return found
    }

    /// Ergebnis der Aufgabe, oder nil, wenn sie länger braucht. Sie läuft dann weiter.
    private func value<T>(of task: Task<T, Never>, within seconds: Double) async -> T? {
        await withCheckedContinuation { c in
            var open = true
            Task { let v = await task.value; if open { open = false; c.resume(returning: v) } }
            Task { try? await Task.sleep(for: .seconds(seconds)); if open { open = false; c.resume(returning: nil) } }
        }
    }

    // MARK: Standort (zählt nur, solange «Mein Standort» gewählt ist)

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in if selection == .here, self.manager.authorizationStatus != .notDetermined, scene == nil || scene?.notice != nil { reload() } }
    }
    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let c = locations.last?.coordinate else { return }
        Task { @MainActor in if selection == .here { load(Place(name: "Dein Standort", detail: "", lat: c.latitude, lon: c.longitude), here: true) } }
    }
    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in
            // «Gerade nicht bestimmbar» kommt kurz nach dem Start vor: zweimal nachfragen
            locationTries += 1
            if locationTries <= 2 {
                try? await Task.sleep(for: .seconds(1))
                if selection == .here { self.manager.requestLocation() }
            } else if selection == .here, scene == nil { load(Self.bern, notice: "Dein Standort ist gerade nicht verfügbar. Du siehst das Wetter in Bern.") }
        }
    }
}

extension CLPlacemark {
    /// «Bahnhofstrasse 1, 8001 Zürich»
    func addressLine(street: Bool = true) -> String {
        let road = street ? [thoroughfare, subThoroughfare].compactMap { $0 }.joined(separator: " ") : ""
        let town = [postalCode, locality].compactMap { $0 }.joined(separator: " ")
        return [road, town].filter { !$0.isEmpty }.joined(separator: ", ")
    }
}
