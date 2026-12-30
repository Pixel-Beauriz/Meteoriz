import Foundation

/// Wetterlage aus dem MeteoSchweiz-Piktogramm (1–42 am Tag, 101–142 in der Nacht),
/// gleich zugeordnet wie MCH_TO_WMO in index.html.
enum Weather: String {
    case clear, mostlyClear, partlyCloudy, cloudy, fog, showers, rain, sleet, snow, thunder

    init(picto: Int) {
        switch picto > 100 ? picto - 100 : picto {
        case 1: self = .clear
        case 2: self = .mostlyClear
        case 3: self = .partlyCloudy
        case 4, 5, 26, 35: self = .cloudy
        case 6, 9, 29, 32, 33: self = .showers
        case 7, 10, 15, 18, 21, 31:
            // MeteoSchweiz: «Schnee oder Regen». Meteoriz zeigt dafür Schnee, wie index.html
            #if HORIZONT
            self = .sleet
            #else
            self = .snow
            #endif
        case 8, 11, 16, 19, 22, 30, 34: self = .snow
        case 12, 13, 23, 24, 25, 36, 37, 38, 39, 40, 41, 42: self = .thunder
        case 14, 17, 20: self = .rain
        case 27, 28: self = .fog
        default: self = .cloudy
        }
    }

    func symbol(night: Bool) -> String {
        switch self {
        case .clear: return night ? "moon.stars.fill" : "sun.max.fill"
        case .mostlyClear, .partlyCloudy: return night ? "cloud.moon.fill" : "cloud.sun.fill"
        case .cloudy: return "cloud.fill"
        case .fog: return "cloud.fog.fill"
        case .showers: return night ? "cloud.moon.rain.fill" : "cloud.sun.rain.fill"
        case .rain: return "cloud.rain.fill"
        case .sleet: return "cloud.sleet.fill"
        case .snow: return "cloud.snow.fill"
        case .thunder: return "cloud.bolt.rain.fill"
        }
    }

    var label: String {
        switch self {
        case .clear: return "Klar"
        case .mostlyClear: return "Meist klar"
        case .partlyCloudy: return "Teils bewölkt"
        case .cloudy: return "Bewölkt"
        case .fog: return "Nebel"
        case .showers: return "Schauer"
        case .rain: return "Regen"
        case .sleet: return "Schneeregen"
        case .snow: return "Schnee"
        case .thunder: return "Gewitter"
        }
    }
}
