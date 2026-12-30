import Foundation

/// Prognosepunkt aus poi.json: [id, typ, lat, lon, höhe]. Typ 1 = Messstation.
struct ForecastPoint {
    var id: String, type: String, lat: Double, lon: Double, alt: Double?
    var key: String { "\(id)-\(type)" }

    func km(_ la: Double, _ lo: Double) -> Double {
        hypot(lat - la, (lon - lo) * cos(la * .pi / 180)) * 111.2
    }

    static func nearest(_ points: [ForecastPoint], lat: Double, lon: Double) -> ForecastPoint? {
        points.min { $0.km(lat, lon) < $1.km(lat, lon) }
    }

    static func parse(_ data: Data) throws -> [ForecastPoint] {
        (try JSONSerialization.jsonObject(with: data) as? [[Any]] ?? []).compactMap { p in
            guard p.count >= 4, let lat = p[2] as? Double, let lon = p[3] as? Double else { return nil }
            return ForecastPoint(id: "\(p[0])", type: "\(p[1])", lat: lat, lon: lon, alt: p.count > 4 ? p[4] as? Double : nil)
        }
    }
}

/// Messstation mit ihrem letzten Messwert.
struct Station {
    var id: String, name: String, lat: Double, lon: Double, alt: Double, temp: Double, date: Date

    static func parse(meta: String, observations: String) -> [Station] {
        let measured = Dictionary(rows(observations).compactMap { r in r["Station/Location"].map { ($0, r) } }, uniquingKeysWith: { a, _ in a })
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyyMMddHHmm"
        return rows(meta).compactMap { m in
            guard let id = m["station_abbr"], let o = measured[id],
                  let temp = o["tre200s0"].flatMap(Double.init), let date = o["Date"].flatMap(f.date),
                  let lat = m["station_coordinates_wgs84_lat"].flatMap(Double.init),
                  let lon = m["station_coordinates_wgs84_lon"].flatMap(Double.init),
                  let alt = m["station_height_masl"].flatMap(Double.init) else { return nil }
            return Station(id: id, name: m["station_name"] ?? id, lat: lat, lon: lon, alt: alt, temp: temp, date: date)
        }
    }

    private static func rows(_ csv: String) -> [[String: String]] {
        func cells(_ l: Substring) -> [String] {
            l.split(separator: ";", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: CharacterSet(charactersIn: " \"")) }
        }
        let lines = csv.split(whereSeparator: \.isNewline)
        guard let head = lines.first.map(cells) else { return [] }
        return lines.dropFirst().map { Dictionary(zip(head, cells($0)), uniquingKeysWith: { a, _ in a }) }
    }
}

/// Abgleich mit einer nahen Messstation, gleiche Regeln wie matchToStation in Meteoriz (index.html).
struct StationMatch {
    var station: Station, point: ForecastPoint, weight: Double

    static let maxAge = 45.0 * 60, maxKm = 20.0

    static func recent(_ stations: [Station], _ now: Date) -> [Station] {
        stations.filter { now.timeIntervalSince($0.date) < maxAge }
    }

    static func find(for target: ForecastPoint, stations: [Station], points: [ForecastPoint], now: Date) -> StationMatch? {
        guard let alt = target.alt else { return nil }
        let near = recent(stations, now).compactMap { s -> (Station, Double)? in
            let km = Self.km(s, target), h = (s.alt - alt) / 150, w = exp(-km / 20 - h * h)
            return km < maxKm && w >= 0.15 ? (s, w) : nil
        }.sorted { $0.1 > $1.1 }
        // Vergleichbar ist nur die Prognose für die Station selbst
        for (s, w) in near {
            if let p = ForecastPoint.nearest(points, lat: s.lat, lon: s.lon), p.type == "1", p.km(s.lat, s.lon) < 0.5 {
                return StationMatch(station: s, point: p, weight: w)
            }
        }
        return nil
    }

    static func km(_ s: Station, _ p: ForecastPoint) -> Double {
        hypot(p.lat - s.lat, (p.lon - s.lon) * cos(s.lat * .pi / 180)) * 111.2
    }

    /// `own` ist die Prognose für die Station selbst.
    func apply(to forecast: Forecast, own: Forecast) -> Forecast {
        guard let expected = own.temperature(at: own.position(of: station.date)) else { return forecast }
        return forecast.shifted(by: weight * max(-6, min(6, station.temp - expected)), from: station.date)
    }
}

/// Lädt Prognosepunkte und Messwerte. Punkte und Stationsliste ändern sich kaum und bleiben im Speicher.
actor StationService {
    static let shared = StationService()
    private var points: [ForecastPoint] = []
    private var meta: String?

    private static let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 12
        c.timeoutIntervalForResource = 20
        return URLSession(configuration: c)
    }()

    private func data(_ url: String) async throws -> Data {
        let (d, r) = try await Self.session.data(from: URL(string: url)!)
        guard (r as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return d
    }

    func loadPoints() async throws -> [ForecastPoint] {
        if points.isEmpty { points = try ForecastPoint.parse(await data("https://raw.githubusercontent.com/Pixel-Beauriz/Meteoriz/data/poi.json")) }
        return points
    }

    func loadStations() async throws -> [Station] {
        async let observed = data("https://data.geo.admin.ch/ch.meteoschweiz.messwerte-aktuell/VQHA80.csv")
        if meta == nil {
            meta = String(data: try await data("https://data.geo.admin.ch/ch.meteoschweiz.ogd-smn/ogd-smn_meta_stations.csv"), encoding: .isoLatin1)
        }
        return Station.parse(meta: meta ?? "", observations: String(data: try await observed, encoding: .isoLatin1) ?? "")
    }
}
