import Foundation

/// Sonnenstand (NOAA-Näherung, auf Bruchteile eines Grads genau).
enum Sun {
    /// Höhe über dem Horizont und Himmelsrichtung (0 = Nord, 90 = Ost) in Grad.
    static func position(at date: Date, lat: Double, lon: Double) -> (elevation: Double, azimuth: Double) {
        let rad = Double.pi / 180
        let n = date.timeIntervalSince1970 / 86400 + 2440587.5 - 2451545.0
        let L = (280.460 + 0.9856474 * n).truncatingRemainder(dividingBy: 360)
        let g = (357.528 + 0.9856003 * n) * rad
        let lambda = (L + 1.915 * sin(g) + 0.020 * sin(2 * g)) * rad
        let eps = 23.439 * rad
        let ra = atan2(cos(eps) * sin(lambda), cos(lambda))
        let dec = asin(sin(eps) * sin(lambda))
        let gmst = (18.697374558 + 24.06570982441908 * n).truncatingRemainder(dividingBy: 24) * 15 * rad
        let h = gmst + lon * rad - ra
        let el = asin(sin(lat * rad) * sin(dec) + cos(lat * rad) * cos(dec) * cos(h))
        let az = atan2(-sin(h), tan(dec) * cos(lat * rad) - sin(lat * rad) * cos(h))
        return (el / rad, (az / rad + 360).truncatingRemainder(dividingBy: 360))
    }

    static func isNight(at date: Date, lat: Double, lon: Double) -> Bool {
        position(at: date, lat: lat, lon: lon).elevation < -0.83
    }
}
