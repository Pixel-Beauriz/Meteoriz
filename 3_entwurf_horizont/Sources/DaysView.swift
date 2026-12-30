import SwiftUI

struct DaysView: View {
    let scene: WeatherScene, position: Double
    let select: (Double) -> Void

    var body: some View {
        let f = scene.forecast, today = Int(scene.now) / 24
        let low = f.daily.tmin.compactMap { $0 }.min() ?? 0, high = max(low + 1, f.daily.tmax.compactMap { $0 }.max() ?? 1)
        ScrollView {
            VStack(spacing: 0) {
                ForEach(today..<f.daily.dates.count, id: \.self) { d in
                    Button { select(d == today ? scene.now : Double(d * 24 + 12)) } label: {
                        row(d, today: today, low: low, high: high)
                    }
                    .buttonStyle(.plain)
                    if d < f.daily.dates.count - 1 { Divider() }
                }
            }
            .padding(.horizontal, 20).padding(.top, 28)

            VStack(alignment: .leading, spacing: 12) {
                Text(scene.timeLabel(at: position)).font(.headline)
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 16) {
                    value("Regen", String(format: "%.1f mm", f.precipitation(at: position)))
                    value("Regenrisiko", "\(Int(f.probability(at: position).rounded())) %")
                    value("Wind", "\(Int((f.wind(at: position) ?? 0).rounded())) km/h")
                    value("Böen", "\(Int((f.gust(at: position) ?? 0).rounded())) km/h")
                }
            }
            .padding(20)
        }
    }

    private func value(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.subheadline).foregroundStyle(.secondary)
            Text(text).font(.title3.weight(.semibold)).monospacedDigit()
        }
    }

    private func row(_ d: Int, today: Int, low: Double, high: Double) -> some View {
        let f = scene.forecast, a = f.daily.tmin[d] ?? low, b = f.daily.tmax[d] ?? high
        let weather = f.daily.picto[d].map(Weather.init(picto:)) ?? .cloudy
        return HStack(spacing: 12) {
            Text(d == today ? "Heute" : f.weekday(d)).font(.body.weight(.semibold)).frame(width: 58, alignment: .leading)
            Image(systemName: weather.symbol(night: false)).symbolRenderingMode(.multicolor).font(.title3).frame(width: 34)
            Text(degrees(a)).foregroundStyle(.secondary).frame(width: 44, alignment: .trailing)
            GeometryReader { g in
                let w = g.size.width, x = (a - low) / (high - low) * w
                Capsule().fill(.quaternary)
                Capsule()
                    .fill(LinearGradient(colors: [Color(red: 0.45, green: 0.75, blue: 1), Color(red: 1, green: 0.78, blue: 0.4)], startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(6, (b - a) / (high - low) * w)).offset(x: x)
            }
            .frame(height: 6)
            Text(degrees(b)).fontWeight(.semibold).frame(width: 44, alignment: .leading)
        }
        .monospacedDigit()
        .frame(minHeight: 50)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(d == today ? "Heute" : f.weekday(d)), \(weather.label), \(Int(a.rounded())) bis \(Int(b.rounded())) Grad")
        .accessibilityAddTraits(.isButton)
    }
}
