import SwiftUI

/// Alles, was den Himmel zu einem Zeitpunkt ausmacht. Zwischen den Prognosewerten wird
/// überblendet, damit sich der Himmel beim Ziehen fliessend verändert.
struct SkyState {
    var elevation = 20.0, azimuth = 180.0
    var moon: Moon
    var cloud = 0.0, rain = 0.0, snow = 0.0, fog = 0.0, thunder = 0.0, lightning = 0.0, wind = 5.0, gust = 10.0

    init(_ f: Forecast, lat: Double, lon: Double, at p: Double) {
        (elevation, azimuth) = Sun.position(at: f.date(at: p), lat: lat, lon: lon)
        moon = Moon(at: f.date(at: p), lat: lat, lon: lon)
        // Jedes Piktogramm gilt für 3 Stunden: von Mitte zu Mitte überblenden
        let s = p / 3 - 0.5, k = s - s.rounded(.down)
        let a = f.weather(at: max(0, s.rounded(.down)) * 3), b = f.weather(at: (s.rounded(.down) + 1) * 3)
        let t = k * k * (3 - 2 * k)
        func mix(_ v: (Weather) -> Double) -> Double { v(a) + (v(b) - v(a)) * t }
        cloud = mix { w in
            switch w {
            case .clear: return 0
            case .mostlyClear: return 0.2
            case .partlyCloudy: return 0.45
            case .showers: return 0.75
            default: return 1
            }
        }
        fog = mix { $0 == .fog ? 1 : 0 }
        thunder = mix { $0 == .thunder ? 1 : 0 }
        // Regen, Schnee und Blitze gelten wie der Text für die ganze Stunde. Überblendet wird erst
        // an ihrem Ende, weil der Regler auf der vollen Stunde einrastet: 20 Minuten lang, vor
        // einsetzendem Niederschlag nur 5, damit es bei «trocken» nicht schon lange regnet.
        let hour = Int(p), lead = f.isWet(hour) ? 1.0 / 3 : 1.0 / 12
        let h = max(0, (p - Double(hour) - (1 - lead)) / lead)
        func blend(_ v: (Int) -> Double) -> Double { v(hour) + (v(hour + 1) - v(hour)) * h }
        func strength(_ i: Int) -> Double { f.isWet(i) ? min(1, sqrt(f.precipitation(at: Double(i)) / 4)) : 0 }
        func weather(_ i: Int) -> Weather { f.weather(at: Double(i)) }
        // Schneeregen: Tropfen und Flocken zugleich, von beidem etwas weniger
        rain = blend { strength($0) * (weather($0) == .snow ? 0 : weather($0) == .sleet ? 0.7 : 1) }
        snow = blend { strength($0) * (weather($0) == .snow ? 1 : weather($0) == .sleet ? 0.4 : 0) }
        lightning = blend { weather($0) == .thunder ? 1 : 0 }
        wind = f.wind(at: p) ?? 5
        gust = f.gust(at: p) ?? wind
    }

    /// Tempo der Wolken in Bildbreiten pro Sekunde. Ab 40 km/h treiben die Böen sie zusätzlich an.
    var cloudSpeed: Double { 0.002 + wind * 0.00012 + max(0, min(gust, 100) - 40) * 0.0014 }

    /// 0 = Nacht, 1 = Tag
    var daylight: Double { min(1, max(0, (elevation + 6) / 14)) }
}

struct RGB {
    var r, g, b: Double
    init(_ hex: UInt32) { r = Double(hex >> 16 & 255) / 255; g = Double(hex >> 8 & 255) / 255; b = Double(hex & 255) / 255 }
    func mix(_ o: RGB, _ t: Double) -> RGB {
        var c = self
        c.r += (o.r - r) * t; c.g += (o.g - g) * t; c.b += (o.b - b) * t
        return c
    }
    var color: Color { Color(red: r, green: g, blue: b) }
}

extension SkyState {
    private static let keys: [(Double, RGB, RGB)] = [
        (-18, RGB(0x050914), RGB(0x101A36)), (-9, RGB(0x0A1230), RGB(0x27335F)),
        (-4, RGB(0x18275A), RGB(0x8C5470)), (0, RGB(0x27457F), RGB(0xE08552)),
        (6, RGB(0x2A5FA8), RGB(0xD9A57C)), (15, RGB(0x2263B6), RGB(0x74A8D6)), (60, RGB(0x1857B4), RGB(0x5A9BDA)),
    ]

    var top: RGB { colors.0 }
    var bottom: RGB { colors.1 }

    private var colors: (RGB, RGB) {
        let e = min(60, max(-18, elevation))
        let i = max(1, Self.keys.firstIndex { $0.0 >= e } ?? 1)
        let (lo, hi) = (Self.keys[i - 1], Self.keys[i]), t = (e - lo.0) / (hi.0 - lo.0)
        var a = lo.1.mix(hi.1, t), b = lo.2.mix(hi.2, t)
        let d = daylight, grey = cloud * 0.88
        a = a.mix(RGB(0x0D121C).mix(RGB(0x4E5F73), d), grey)
        b = b.mix(RGB(0x1B2331).mix(RGB(0x8493A3), d), grey)
        let dark = RGB(0x0E1320)
        a = a.mix(dark, max(rain * 0.35, thunder * 0.65)); b = b.mix(dark, max(rain * 0.2, thunder * 0.45))
        let mist = RGB(0x222B38).mix(RGB(0x8D9AA6), d)
        return (a.mix(mist, fog * 0.6), b.mix(mist, fog * 0.8))
    }
}
