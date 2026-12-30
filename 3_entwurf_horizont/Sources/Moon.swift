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

        let sun = Sun.position(at: date, lat: lat, lon: lon)
        let sunEl = sun.elevation * rad, dAz = sun.azimuth * rad - az
        elongation = acos(min(1, max(-1, sin(sunEl) * sin(el) + cos(sunEl) * cos(el) * cos(dAz)))) / rad
        litDirection = atan2(cos(sunEl) * sin(dAz), sin(sunEl) * cos(el) - cos(sunEl) * sin(el) * cos(dAz))
    }
}
