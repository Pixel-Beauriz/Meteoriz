import SwiftUI
import WidgetKit

/// Himmel, Ort und Prognose zu einem Zeitpunkt.
struct Moment {
    var place: ForecastPlace, forecast: Forecast, position: Double, note: String?

    var night: Bool { night(at: position) }
    func night(at p: Double) -> Bool { Sun.isNight(at: forecast.date(at: p), lat: place.lat, lon: place.lon) }
    var symbol: String { forecast.weather(at: position).symbol(night: night) }
    var temperature: String { degrees(forecast.temperature(at: position)) }
    func sky(wide: Bool) -> some View { SkyView(state: SkyState(forecast, lat: place.lat, lon: place.lon, at: position), position: position, still: true, ceiling: wide ? 0.43 : 0.57) }

    /// Mehr als 40 Zeichen passen nicht auf zwei Zeilen, dann gilt die Kurzform.
    var summary: String {
        if let note { return note }
        let text = forecast.summary(at: position)
        return text.count > 40 ? forecast.shortSummary(at: position) : text
    }
}

// MARK: Home-Bildschirm

struct SmallFace: View {
    let m: Moment

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PlaceName(m: m)
            Text(m.temperature)
                .font(.system(size: 58, weight: .light)).tracking(-2).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.7)
                .padding(.vertical, -4)
                .widgetAccentable()
            Spacer(minLength: 0)
            Summary(m: m)
        }
        .modifier(OnSky())
    }
}

struct MediumFace: View {
    let m: Moment

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 0) {
                    PlaceName(m: m)
                    Text(m.temperature)
                        .font(.system(size: 46, weight: .light)).tracking(-1.5).monospacedDigit()
                        .lineLimit(1).padding(.vertical, -4)
                        .widgetAccentable()
                }
                .layoutPriority(1)
                Spacer(minLength: 0)
                Summary(m: m).multilineTextAlignment(.trailing).frame(maxWidth: 190, alignment: .trailing)
            }
            HourStrip(m: m)
        }
        .modifier(OnSky())
    }
}

private struct PlaceName: View {
    let m: Moment
    var body: some View {
        HStack(spacing: 4) {
            if m.place.own { Image(systemName: "location.fill").font(.system(size: 9)) }
            Text(m.place.name).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
        }
    }
}

/// Bricht vor «dann trocken» um, wenn der Platz reicht.
private struct Summary: View {
    let m: Moment
    var body: some View {
        ViewThatFits(in: .horizontal) {
            Text(m.summary.replacingOccurrences(of: ", dann", with: ",\ndann"))
            Text(m.summary).minimumScaleFactor(0.85)
        }
        .font(.footnote.weight(.semibold)).lineLimit(2)
    }
}

/// Weisse Schrift bleibt auch vor hellen Wolken lesbar.
private struct OnSky: ViewModifier {
    func body(content: Content) -> some View {
        content
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(0.35), radius: 5, y: 1)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

/// Die nächsten 12 Stunden wie im Zeitregler der App: Temperaturkurve, Regenbalken, Uhrzeiten.
struct HourStrip: View {
    let m: Moment
    private static let count = 12

    var body: some View {
        let f = m.forecast, first = Int(m.position), last = min(first + Self.count, f.hours - 1)
        let temps = (first...max(first, last)).compactMap { f.temperature(at: Double($0)) }
        let low = temps.min() ?? 0, span = max(4, (temps.max() ?? 1) - low)
        Canvas { g, size in
            let step = Double(size.width) / Double(Self.count), base = Double(size.height) - 15
            func x(_ h: Int) -> Double { Double(h - first) * step }
            func y(_ h: Int) -> Double {
                let t = f.temperature(at: Double(min(max(first, h), last))) ?? low
                return 17 + (1 - (t - low) / span) * (base - 17 - 8)
            }
            for h in first..<max(first, last) where f.isWet(h) {   // gleiche Regel wie der Text
                let tall = max(3, min(1, sqrt(f.precipitation(at: Double(h)) / 5)) * (base - 14))
                g.fill(Path(roundedRect: CGRect(x: x(h) + 1.5, y: base - tall, width: step - 3, height: tall), cornerRadius: 2.5),
                       with: .color(Color(red: 0.62, green: 0.83, blue: 1).opacity(0.5)))
            }
            var line = Path()
            line.move(to: CGPoint(x: 0, y: y(first)))
            for h in first..<max(first, last) {
                line.addCurve(to: CGPoint(x: x(h + 1), y: y(h + 1)),
                              control1: CGPoint(x: x(h) + step / 3, y: y(h) + (y(h + 1) - y(h - 1)) / 6),
                              control2: CGPoint(x: x(h) + step * 2 / 3, y: y(h + 1) - (y(h + 2) - y(h)) / 6))
            }
            g.stroke(line, with: .color(.white), style: StrokeStyle(lineWidth: 2, lineCap: .round))
            for h in first...max(first, last) where h % 3 == 0 {
                let edge: UnitPoint = h == first ? .leading : h == last ? .trailing : .center
                let hour = h % 24 == 0 ? "0" : "\(h % 24)"
                g.draw(Text(degrees(f.temperature(at: Double(h)))).font(.system(size: 12, weight: .semibold)).foregroundStyle(.white),
                       at: CGPoint(x: x(h), y: y(h) - 10), anchor: edge)
                g.draw(Text(hour).font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.85)),
                       at: CGPoint(x: x(h), y: Double(size.height) - 6), anchor: edge)
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: Sperrbildschirm

struct CircularFace: View {
    let m: Moment
    var body: some View {
        VStack(spacing: 0) {
            Image(systemName: m.symbol).font(.system(size: 15))
            Text(m.temperature).font(.system(size: 20, weight: .semibold)).widgetAccentable()
        }
    }
}

struct RectangularFace: View {
    let m: Moment
    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 5) {
                Image(systemName: m.symbol)
                Text(m.temperature)
                Text(m.place.name).fontWeight(.regular).lineLimit(1)
            }
            .font(.headline)
            .widgetAccentable()
            Text(m.note ?? m.forecast.summary(at: m.position)).font(.caption).lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
