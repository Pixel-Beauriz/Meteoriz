import SwiftUI
import UIKit

/// Zeitregler: ein Streifen mit Temperaturkurve und Regen, der unter einer festen Marke läuft.
struct TimeScrubber: View {
    let scene: WeatherScene
    @Binding var position: Double
    @Binding var scroll: ScrollPosition

    nonisolated static let step = 26.0
    /// Von oben: Kurve, Uhrzeiten, freie Zone für den Daumen.
    static let curve = 90.0, labels = 28.0, grip = 38.0
    static let height = curve + labels + grip
    private var start: Int { Int(scene.now) }
    private var end: Int { min(scene.forecast.hours, scene.forecast.daily.dates.count * 24) - 1 }

    var body: some View {
        let range = temperatureRange
        GeometryReader { geo in
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 0) {
                    ForEach(start...max(start, end), id: \.self) { hour in
                        HourCell(forecast: scene.forecast, hour: hour, range: range, isLast: hour == end, marker: geo.size.width / 2)
                            .frame(width: Self.step)
                    }
                }
            }
            .contentMargins(.horizontal, geo.size.width / 2, for: .scrollContent)
            .scrollTargetBehavior(HourSnap())
            .scrollPosition($scroll)
            .onScrollGeometryChange(for: Double.self) { $0.contentOffset.x + $0.contentInsets.leading } action: { _, x in
                // Bildschirmpunkte sind gerundet: knapp neben der vollen Stunde gilt die volle Stunde
                let raw = Double(start) + x / Self.step, full = raw.rounded()
                position = min(Double(end), max(scene.now, abs(raw - full) < 0.03 ? full : raw))
            }
            .overlay {
                Capsule().fill(.white).frame(width: 3).padding(.top, 2).padding(.bottom, Self.labels + Self.grip + 2)
                    .shadow(color: .black.opacity(0.35), radius: 3)
                    .allowsHitTesting(false)
            }
            .coordinateSpace(.named("scrubber"))
        }
        .accessibilityElement()
        .accessibilityLabel("Zeitregler")
        .accessibilityValue(scene.timeLabel(at: position))
        .accessibilityAdjustableAction { direction in
            let hour = Int(position.rounded()) - start + (direction == .increment ? 1 : -1)
            scroll.scrollTo(x: Double(max(0, hour)) * Self.step)
        }
    }

    private var temperatureRange: ClosedRange<Double> {
        let t = scene.forecast.hourly.temp.compactMap { $0 }
        return (t.min() ?? 0)...max((t.max() ?? 1), (t.min() ?? 0) + 1)
    }
}

/// Rastet genau auf vollen Stunden ein.
private struct HourSnap: ScrollTargetBehavior {
    func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        target.rect.origin.x = (target.rect.origin.x / TimeScrubber.step).rounded() * TimeScrubber.step
    }
}

private struct HourCell: View {
    let forecast: Forecast, hour: Int, range: ClosedRange<Double>, isLast: Bool, marker: Double

    var body: some View {
        Canvas { g, size in
            let width = Double(size.width), curve = TimeScrubber.curve
            func y(_ h: Int) -> Double {
                let t = forecast.temperature(at: Double(h)) ?? range.lowerBound
                return 6 + (1 - (t - range.lowerBound) / (range.upperBound - range.lowerBound)) * (curve - 24)
            }
            let mm = forecast.precipitation(at: Double(hour))
            if forecast.isWet(hour) {   // gleiche Regel wie Text und Himmel: 0,1 mm bei 5 % gilt als trocken
                let h = max(3, min(1, sqrt(mm / 5)) * curve * 0.62)
                g.fill(Path(roundedRect: CGRect(x: 2, y: curve - h, width: width - 4, height: h), cornerRadius: 3),
                       with: .color(Color(red: 0.62, green: 0.83, blue: 1).opacity(0.75)))
            }
            if !isLast {
                // Weiche Kurve: die Kontrollpunkte liegen auf der Steigung der Nachbarstunden
                let w = width, a = y(hour), b = y(hour + 1), before = y(max(0, hour - 1)), after = y(hour + 2)
                var line = Path()
                line.move(to: CGPoint(x: 0, y: a))
                line.addCurve(to: CGPoint(x: w, y: b), control1: CGPoint(x: w / 3, y: a + (b - before) / 6),
                              control2: CGPoint(x: w * 2 / 3, y: b - (after - a) / 6))
                g.stroke(line, with: .color(.white), style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
            }
            let midnight = hour % 24 == 0
            g.fill(Path(CGRect(x: 0, y: curve, width: midnight ? 1.5 : 1, height: hour % 3 == 0 ? 6 : 3)), with: .color(.white.opacity(0.6)))
        }
        .overlay(alignment: .top) {
            // Möglich, aber nicht erwartet: Risiko als Zahl statt Balken. Sie passt genau zwischen
            // zwei Stunden und weicht der Marke etwas aus, damit auf beiden Seiten Luft bleibt.
            let risk = forecast.probability(at: Double(hour))
            if hour % 3 == 0, risk >= 40, !forecast.isWet(hour) {
                (Text("\(Int(risk.rounded()))").font(.system(size: 12, weight: .semibold))
                    + Text("%").font(.system(size: 9, weight: .semibold)))
                    .foregroundStyle(Color(red: 0.62, green: 0.83, blue: 1))
                    .fixedSize()
                    .visualEffect { [marker] label, geo in
                        let d = (geo.frame(in: .named("scrubber")).midX - marker) / (TimeScrubber.step / 2)
                        return label.offset(x: 3.5 * (abs(d) <= 1 ? d : max(0, 2 - abs(d)) * (d < 0 ? -1 : 1)))
                    }
                    .offset(y: TimeScrubber.curve - 17)
            }
        }
        .overlay(alignment: .topLeading) {
            if hour % 3 == 0 {
                Text(hour % 24 == 0 ? forecast.weekday(hour / 24) : "\(hour % 24)")
                    .font(.system(size: 17, weight: hour % 24 == 0 ? .bold : .medium)).monospacedDigit()
                    .foregroundStyle(.white.opacity(hour % 24 == 0 ? 1 : 0.8))
                    .fixedSize()
                    .frame(width: 0, height: TimeScrubber.labels - 6)
                    .offset(y: TimeScrubber.curve + 8)
            }
        }
    }
}

extension Forecast {
    func weekday(_ day: Int) -> String {
        guard let d = Forecast.zurich.date(byAdding: .day, value: day, to: firstDay) else { return "" }
        return ["So", "Mo", "Di", "Mi", "Do", "Fr", "Sa"][Forecast.zurich.component(.weekday, from: d) - 1]
    }
}

extension WeatherScene {
    func timeLabel(at p: Double) -> String {
        if p - now < 0.05 { return "Jetzt" }
        let q = (p * 4).rounded() / 4, day = Int(q) / 24
        let time = String(format: "%d:%02d", Int(q) % 24, Int((q - q.rounded(.down)) * 60))
        let name = day == Int(now) / 24 ? "Heute" : day == Int(now) / 24 + 1 ? "Morgen" : forecast.weekday(day)
        return "\(name), \(time)"
    }
}
