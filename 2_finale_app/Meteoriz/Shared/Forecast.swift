import Foundation

/// Prognose eines Orts aus dem data-Branch (siehe scripts/build_forecast_data.py).
/// Die Stundenwerte sind nach Schweizer Uhrzeit nummeriert: Index 0 = 00:00 des ersten Tags.
struct Forecast: Codable {
    struct Hourly: Codable {
        var temp: [Double?]
        var precip: [Double?]
        var wind: [Double?]?
        var gust: [Double?]?
        var prob: [Double?]?
    }
    struct Daily: Codable {
        var dates: [String]
        var tmin: [Double?]
        var tmax: [Double?]
        var picto: [Int?]
    }
    var run: String?
    var hourly: Hourly
    var picto3h: [Int?]
    var daily: Daily

    // MARK: Zeit

    static let zurich: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Zurich")!
        return c
    }()

    private static func day(_ s: String) -> Date? {
        let p = s.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3 else { return nil }
        return zurich.date(from: DateComponents(year: p[0], month: p[1], day: p[2]))
    }

    var firstDay: Date { daily.dates.first.flatMap(Self.day) ?? Self.zurich.startOfDay(for: Date()) }

    /// Position eines Zeitpunkts in den Stundenwerten, mit Bruchteil für die Minuten.
    func position(of date: Date) -> Double {
        let cal = Self.zurich
        let days = cal.dateComponents([.day], from: firstDay, to: cal.startOfDay(for: date)).day ?? 0
        let t = cal.dateComponents([.hour, .minute], from: date)
        return Double(days * 24 + (t.hour ?? 0)) + Double(t.minute ?? 0) / 60
    }

    func date(at position: Double) -> Date {
        let cal = Self.zurich
        let p = max(0, position)
        let day = cal.date(byAdding: .day, value: Int(p) / 24, to: firstDay) ?? firstDay
        let hour = Int(p) % 24
        let minute = Int((p - p.rounded(.down)) * 60)
        return cal.date(bySettingHour: hour, minute: minute, second: 0, of: day) ?? day
    }

    var runDate: Date? {
        guard let run, run.count == 12 else { return nil }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyyMMddHHmm"
        return f.date(from: run)
    }

    // MARK: Werte

    var hours: Int { hourly.temp.count }

    private func interpolated(_ a: [Double?], _ p: Double) -> Double? {
        let i = Int(p.rounded(.down))
        guard i >= 0, i < a.count, let v = a[i] else { return nil }
        guard i + 1 < a.count, let w = a[i + 1] else { return v }
        return v + (w - v) * (p - Double(i))
    }
    private func value(_ a: [Double?]?, _ p: Double) -> Double? {
        let i = Int(p.rounded(.down))
        guard let a, i >= 0, i < a.count else { return nil }
        return a[i]
    }

    func temperature(at p: Double) -> Double? { interpolated(hourly.temp, p) }
    func precipitation(at p: Double) -> Double { value(hourly.precip, p) ?? 0 }
    func probability(at p: Double) -> Double { value(hourly.prob, p) ?? 0 }
    func wind(at p: Double) -> Double? { value(hourly.wind, p) }
    func gust(at p: Double) -> Double? { value(hourly.gust, p) }

    func weather(at p: Double) -> Weather {
        let i = Int(p / 3)
        guard p >= 0, i < picto3h.count, let code = picto3h[i] else { return .cloudy }
        return Weather(picto: code)
    }

    // MARK: Niederschlag in Worten

    func isWet(_ i: Int) -> Bool {
        precipitation(at: Double(i)) >= 0.1 && (hourly.prob == nil || probability(at: Double(i)) >= 40)
    }

    private func precipitationName(_ i: Int) -> String {
        switch weather(at: Double(i)) {
        case .sleet: return "Schneeregen"
        case .snow: return "Schnee"
        case .thunder: return "Gewitter"
        default: return "Regen"
        }
    }

    private func clock(_ i: Int, from start: Int) -> String {
        let hour = i % 24
        if i / 24 == start / 24 { return "\(hour) Uhr" }
        return hour == 0 ? "Mitternacht" : "morgen \(hour) Uhr"
    }

    /// «Trocken bis 23 Uhr, dann Regen» – für die 24 Stunden ab `p`.
    func summary(at p: Double) -> String {
        let start = Int(p.rounded(.down))
        let end = min(hours, start + 24)
        guard start >= 0, start < end else { return "" }
        if isWet(start) {
            // Als Ende zählt erst eine Pause von mindestens zwei Stunden.
            let stop = ((start + 1)..<end).first { !isWet($0) && ($0 + 1 >= hours || !isWet($0 + 1)) }
            guard let stop else { return "\(precipitationName(start)) für 24 Stunden" }
            return "\(precipitationName(start)) bis \(clock(stop, from: start)), dann trocken"
        }
        guard let next = ((start + 1)..<end).first(where: isWet) else {
            return "Für 24 Stunden trocken"
        }
        return "Trocken bis \(clock(next, from: start)), dann \(precipitationName(next))"
    }

    /// Kurzform für den Sperrbildschirm.
    func shortSummary(at p: Double) -> String {
        let start = Int(p.rounded(.down))
        let end = min(hours, start + 24)
        guard start >= 0, start < end else { return "" }
        if isWet(start) {
            let stop = ((start + 1)..<end).first { !isWet($0) && ($0 + 1 >= hours || !isWet($0 + 1)) }
            return stop.map { "\(precipitationName(start)) bis \($0 % 24) Uhr" } ?? precipitationName(start)
        }
        guard let next = ((start + 1)..<end).first(where: isWet) else { return "Trocken" }
        return "\(precipitationName(next)) ab \(next % 24) Uhr"
    }

    // MARK: Abgleich mit einer Messstation (gleiche Formel wie matchToStation in index.html)

    func shifted(by diff: Double, from date: Date) -> Forecast {
        var f = self
        let from = position(of: date)
        for i in f.hourly.temp.indices where Double(i) >= from.rounded(.down) && Double(i) <= from + 12 {
            guard let t = f.hourly.temp[i] else { continue }
            let v = t + diff * exp(-max(0, Double(i) - from) / 6)
            f.hourly.temp[i] = v
            let d = i / 24
            if d < f.daily.tmax.count, let m = f.daily.tmax[d] { f.daily.tmax[d] = max(m, v) }
            if d < f.daily.tmin.count, let m = f.daily.tmin[d] { f.daily.tmin[d] = min(m, v) }
        }
        return f
    }
}

/// «+6°», ohne «-0°»
func degrees(_ t: Double?) -> String {
    guard let t else { return "–" }
    let r = Int(t.rounded())
    return (r >= 0 ? "+" : "−") + "\(abs(r))°"
}
