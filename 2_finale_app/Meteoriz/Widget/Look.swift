import SwiftUI

/// Die vier Looks der App, übersetzt fürs Widget (Webschriften gibt es hier nicht).
enum Look: String {
    case classic, glass, swiss, instrument

    init(_ name: String) { self = Look(rawValue: name) ?? .classic }

    var text: Color { self == .swiss ? .black : .white }
    var secondary: Color {
        switch self {
        case .swiss: return Color(white: 0.36)
        case .glass: return .white.opacity(0.8)
        default: return Color(red: 0.62, green: 0.66, blue: 0.75)
        }
    }
    var accent: Color {
        switch self {
        case .classic: return Color(red: 0.29, green: 0.95, blue: 0.78)
        case .glass: return .white
        case .swiss: return Color(red: 0.886, green: 0, blue: 0.102)
        case .instrument: return Color(red: 0.953, green: 0.698, blue: 0.29)
        }
    }
    var rain: Color {
        switch self {
        case .classic: return Color(red: 0.42, green: 0.72, blue: 1)
        case .glass: return Color(red: 0.75, green: 0.88, blue: 1)
        case .swiss: return accent
        case .instrument: return Color(red: 0.29, green: 0.76, blue: 0.95)
        }
    }

    func temperatureColor(_ t: Double) -> Color {
        guard self == .classic else { return text }
        switch t {
        case 30...: return Color(red: 0.95, green: 0.7, blue: 0.29)
        case 25..<30: return Color(red: 0.95, green: 0.83, blue: 0.29)
        case 10..<25: return .white
        case 0..<10: return Color(red: 0.29, green: 0.71, blue: 0.95)
        default: return Color(red: 0.64, green: 0.85, blue: 0.95)
        }
    }

    func big(_ size: CGFloat) -> Font {
        switch self {
        case .classic, .instrument: return .system(size: size, weight: .semibold).width(.compressed)
        case .glass: return .system(size: size, weight: .thin)
        case .swiss: return .custom("HelveticaNeue-Bold", fixedSize: size)
        }
    }
    func small(_ size: CGFloat, strong: Bool = false) -> Font {
        switch self {
        case .classic, .instrument: return .system(size: size, weight: strong ? .medium : .regular, design: .monospaced)
        case .glass: return .system(size: size, weight: strong ? .semibold : .regular)
        case .swiss: return .custom(strong ? "HelveticaNeue-Bold" : "HelveticaNeue", fixedSize: size)
        }
    }
    func name(_ size: CGFloat) -> Font {
        self == .classic || self == .instrument ? .system(size: size, weight: .semibold).width(.condensed) : small(size, strong: true)
    }

    func background(_ weather: Weather, night: Bool) -> LinearGradient {
        func g(_ a: UInt32, _ b: UInt32) -> LinearGradient {
            LinearGradient(colors: [Color(hex: a), Color(hex: b)], startPoint: .top, endPoint: .bottom)
        }
        switch self {
        case .classic: return g(0x161C28, 0x0C1018)
        case .instrument: return g(0x15171C, 0x0A0B0E)
        case .swiss: return g(0xFFFFFF, 0xFFFFFF)
        case .glass:
            switch weather {
            case .thunder: return g(0x161A29, 0x3D4460)
            case .rain, .showers, .sleet: return g(0x2A394D, 0x4F677F)
            case .snow: return g(0x4C637E, 0x66809B)
            case .fog, .cloudy: return night ? g(0x222C3D, 0x3A475A) : g(0x4B5B70, 0x667488)
            default: return night ? g(0x0A1230, 0x27367A) : g(0x2A6FD0, 0x3F86CC)
            }
        }
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255)
    }
}
