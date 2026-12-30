import Foundation

/// Mondstand und Mondphase (Näherung nach Meeus mit den grössten Störungen, rund 0.3° genau).
struct Moon {
    /// Höhe über dem Horizont und Himmelsrichtung (0 = Nord, 90 = Ost) in Grad.
    var elevation: Double
    var azimuth: Double
    /// Winkelabstand zur Sonne in Grad: 0 = Neumond, 90 = Halbmond, 180 = Vollmond.
    var elongation: Double
    /// Richtung der beleuchteten Seite: 0 = oben, 90 = rechts (im Bogenmass).
    var litDirection: Double
    /// Alter der Phase in Grad: 0 = Neumond, 90 = erstes Viertel, 180 = Vollmond, 270 = letztes Viertel.
    var phase: Double

    /// Beleuchteter Anteil der Scheibe, 0 bis 1.
    var illuminated: Double { (1 - cos(elongation * .pi / 180)) / 2 }

    init(at date: Date, lat: Double, lon: Double) {
        let rad = Double.pi / 180
        let n = date.timeIntervalSince1970 / 86400 + 2440587.5 - 2451545.0
        let L = 218.316 + 13.17639648 * n                  // mittlere Länge
        let D = (297.850 + 12.19074912 * n) * rad          // mittlerer Abstand zur Sonne
        let Ms = (357.529 + 0.98560028 * n) * rad          // Anomalie der Sonne
        let M = (134.963 + 13.06499295 * n) * rad          // Anomalie des Mondes
        let F = (93.272 + 13.22935024 * n) * rad           // Abstand vom Knoten
        let lonSum = 6.289 * sin(M) + 1.274 * sin(2 * D - M) + 0.658 * sin(2 * D) + 0.214 * sin(2 * M)
            - 0.185 * sin(Ms) - 0.114 * sin(2 * F)
        let latSum = 5.128 * sin(F) + 0.281 * sin(M + F) + 0.278 * sin(M - F) + 0.173 * sin(2 * D - F)
        let lambda = (L + lonSum).truncatingRemainder(dividingBy: 360) * rad, beta = latSum * rad
        let eps = 23.439 * rad
        let ra = atan2(sin(lambda) * cos(eps) - tan(beta) * sin(eps), cos(lambda))
        let dec = asin(sin(beta) * cos(eps) + cos(beta) * sin(eps) * sin(lambda))
        let gmst = (18.697374558 + 24.06570982441908 * n).truncatingRemainder(dividingBy: 24) * 15 * rad
        let h = gmst + lon * rad - ra, phi = lat * rad
        let el = asin(sin(phi) * sin(dec) + cos(phi) * cos(dec) * cos(h))
        let az = atan2(-sin(h), tan(dec) * cos(phi) - sin(phi) * cos(h))
        elevation = el / rad - 0.95 * cos(el)              // von der Erdoberfläche aus steht er etwas tiefer
        azimuth = (az / rad + 360).truncatingRemainder(dividingBy: 360)

        let g = (357.528 + 0.9856003 * n) * rad
        let sunLon = 280.460 + 0.9856474 * n + 1.915 * sin(g) + 0.020 * sin(2 * g)
        let age = (L + lonSum - sunLon).truncatingRemainder(dividingBy: 360)
        phase = age < 0 ? age + 360 : age

        let sun = Sun.position(at: date, lat: lat, lon: lon)
        let sunEl = sun.elevation * rad, dAz = sun.azimuth * rad - az
        elongation = acos(min(1, max(-1, sin(sunEl) * sin(el) + cos(sunEl) * cos(el) * cos(dAz)))) / rad
        litDirection = atan2(cos(sunEl) * sin(dAz), sin(sunEl) * cos(el) - cos(sunEl) * sin(el) * cos(dAz))
    }
}

extension Moon {
    /// Name und Symbol der Phase für einen Tag. Neumond, Halbmond und Vollmond gelten nur am Tag, an dem sie eintreten.
    static func phaseName(on day: Date, lat: Double, lon: Double) -> (name: String, symbol: String) {
        let end = Forecast.zurich.date(byAdding: .day, value: 1, to: day)!
        let a = Moon(at: day, lat: lat, lon: lon).phase, b = Moon(at: end, lat: lat, lon: lon).phase
        if b < a { return ("Neumond", "moonphase.new.moon") }
        for (angle, name, symbol) in [(90.0, "Halbmond, zunehmend", "moonphase.first.quarter"), (180, "Vollmond", "moonphase.full.moon"),
                                      (270, "Halbmond, abnehmend", "moonphase.last.quarter")] where a < angle && b >= angle { return (name, symbol) }
        switch a {
        case ..<90: return ("Sichel, zunehmend", "moonphase.waxing.crescent")
        case ..<180: return ("Zunehmender Mond", "moonphase.waxing.gibbous")
        case ..<270: return ("Abnehmender Mond", "moonphase.waning.gibbous")
        default: return ("Sichel, abnehmend", "moonphase.waning.crescent")
        }
    }
}

/// Auf- und Untergang an einem Schweizer Kalendertag. Beim Mond kann eines davon fehlen.
struct RiseSet {
    var rise: Date?, set: Date?

    init(day: Date, elevation: (Date) -> Double) {
        let end = Forecast.zurich.date(byAdding: .day, value: 1, to: day)!, step = 300.0
        var t = day, before = elevation(day) + 0.833
        while t < end {
            let next = t.addingTimeInterval(step), after = elevation(next) + 0.833
            if (before < 0) != (after < 0) {
                let hit = t.addingTimeInterval(step * before / (before - after))
                if after > before { rise = rise ?? hit } else { set = set ?? hit }
            }
            t = next; before = after
        }
    }
}
