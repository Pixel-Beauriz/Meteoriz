import Foundation

/// Ein Ort mit seinem Prognosepunkt. Die Seite wählt ihn aus und übergibt ihn der nativen App.
struct ForecastPlace: Codable, Equatable {
    struct Station: Codable, Equatable {
        var id: String        // Kürzel der Messstation, z.B. «LUZ»
        var key: String       // Prognosepunkt der Station
        var weight: Double    // wie stark ihre Abweichung hier gilt (0…1)
    }
    var key: String           // «<id>-<typ>»
    var name: String
    var lat: Double
    var lon: Double
    var own: Bool             // eigener Standort (sonst gesuchter Ort)
    var station: Station?

    static let bern = ForecastPlace(key: "", name: "Bern", lat: 46.948, lon: 7.447, own: false, station: nil)
}

enum ForecastService {
    private static let base = URL(string: "https://raw.githubusercontent.com/Pixel-Beauriz/Meteoriz/data")!
    private static let observations = URL(string: "https://data.geo.admin.ch/ch.meteoschweiz.messwerte-aktuell/VQHA80.csv")!

    private static let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 12
        c.timeoutIntervalForResource = 20
        return URLSession(configuration: c)
    }()

    private static func data(_ url: URL) async throws -> Data {
        let (d, r) = try await session.data(from: url)
        guard (r as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return d
    }

    static func forecast(key: String) async throws -> Forecast {
        try JSONDecoder().decode(Forecast.self, from: await data(base.appendingPathComponent("forecasts/\(key).json")))
    }

    /// Prognose für den Ort, wenn möglich mit dem aktuellen Messwert abgeglichen.
    static func forecast(for place: ForecastPlace) async throws -> Forecast {
        async let plain = forecast(key: place.key)
        async let measured = stationDifference(place.station)
        let f = try await plain
        guard let (diff, date) = await measured else { return f }
        return f.shifted(by: diff, from: date)
    }

    private static func stationDifference(_ station: ForecastPlace.Station?) async -> (Double, Date)? {
        guard let station,
              let csv = (try? await data(observations)).flatMap({ String(data: $0, encoding: .isoLatin1) }),
              let own = try? await forecast(key: station.key),
              let (temp, date) = observation(station.id, in: csv),
              abs(date.timeIntervalSinceNow) < 45 * 60,
              let expected = own.temperature(at: own.position(of: date)) else { return nil }
        return (station.weight * max(-6, min(6, temp - expected)), date)
    }

    static func observation(_ id: String, in csv: String) -> (Double, Date)? {
        let lines = csv.split(whereSeparator: \.isNewline)
        guard let header = lines.first?.split(separator: ";", omittingEmptySubsequences: false),
              let column = header.firstIndex(of: "tre200s0"),
              let row = lines.first(where: { $0.hasPrefix(id + ";") })?.split(separator: ";", omittingEmptySubsequences: false),
              column < row.count, let temp = Double(row[column]) else { return nil }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyyMMddHHmm"
        return f.date(from: String(row[1])).map { (temp, $0) }
    }

    /// Nächstgelegener Prognosepunkt («<id>-<typ>»), höchstens 15 km entfernt.
    static func nearestKey(lat: Double, lon: Double) async throws -> String? {
        let raw = try JSONSerialization.jsonObject(with: await data(base.appendingPathComponent("poi.json"))) as? [[Any]] ?? []
        let k = cos(lat * .pi / 180)
        var best: (Double, String)?
        for p in raw where p.count >= 4 {
            guard let a = p[2] as? Double, let b = p[3] as? Double else { continue }
            let d = hypot(a - lat, (b - lon) * k) * 111.2
            if d < best?.0 ?? .infinity { best = (d, "\(p[0])-\(p[1])") }
        }
        guard let best, best.0 <= 15 else { return nil }
        return best.1
    }
}
