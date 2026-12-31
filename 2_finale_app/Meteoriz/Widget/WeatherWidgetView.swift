import SwiftUI
import WidgetKit

struct WeatherWidgetView: View {
    let entry: Entry

    var body: some View {
        if #available(iOS 17, *) {
            StandByAware(entry: entry)
        } else {
            FamilyView(entry: entry)
        }
    }
}

/// Im Standby-Modus lässt iOS den Hintergrund weg. Der Swiss-Look wäre dann schwarz auf
/// schwarz, darum gilt dort helle Schrift.
@available(iOS 17, *)
private struct StandByAware: View {
    let entry: Entry
    @Environment(\.showsWidgetContainerBackground) private var showsBackground
    var body: some View {
        FamilyView(entry: showsBackground || entry.look != .swiss ? entry : entry.with(look: .glass))
    }
}

private struct FamilyView: View {
    let entry: Entry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        content.widgetBackground {
            entry.look.background(entry.forecast?.weather(at: entry.position) ?? .cloudy, night: entry.isNight(at: entry.position))
        }
    }

    @ViewBuilder private var content: some View {
        if let place = entry.place, let forecast = entry.forecast {
            switch family {
            case .accessoryInline: InlineView(entry: entry, forecast: forecast)
            case .accessoryCircular: CircularView(entry: entry, forecast: forecast)
            case .accessoryRectangular: RectangularView(entry: entry, forecast: forecast)
            case .systemMedium: MediumView(entry: entry, place: place, forecast: forecast)
            default: SmallView(entry: entry, place: place, forecast: forecast)
            }
        } else {
            MissingView(entry: entry)
        }
    }
}

// MARK: Home-Bildschirm

private struct SmallView: View {
    let entry: Entry, place: ForecastPlace, forecast: Forecast

    var body: some View {
        let p = entry.position, look = entry.look, t = forecast.temperature(at: p) ?? 0
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 4) {
                Text(place.shortName)
                    .font(look.name(15))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Spacer(minLength: 2)
                WeatherIcon(entry: entry, forecast: forecast, position: p, size: 19)
            }
            Text(degrees(t))
                .font(look.big(56))
                .foregroundColor(look.temperatureColor(t))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .accessibilityLabel("\(Int(t.rounded())) Grad, \(forecast.weather(at: p).label)")
            Spacer(minLength: 0)
            if look == .swiss {
                Rectangle().fill(look.accent).frame(width: 28, height: 4).padding(.bottom, 6).widgetAccentable()
            }
            Text(entry.note ?? forecast.fittingSummary(at: p))
                .font(look.small(12))
                .foregroundColor(look.secondary)
                .lineLimit(2)
                .minimumScaleFactor(0.85)
        }
        .foregroundColor(look.text)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

private struct MediumView: View {
    let entry: Entry, place: ForecastPlace, forecast: Forecast

    var body: some View {
        let look = entry.look, first = Int(entry.position) + 1
        HStack(spacing: 14) {
            SmallView(entry: entry, place: place, forecast: forecast).frame(width: 124)
            Rectangle().fill(look.text.opacity(look == .swiss ? 1 : 0.18)).frame(width: 1)
            HStack(spacing: 0) {
                ForEach(0..<4, id: \.self) { n in
                    HourColumn(entry: entry, forecast: forecast, hour: first + n * 2)
                }
            }
        }
    }
}

private struct HourColumn: View {
    let entry: Entry, forecast: Forecast, hour: Int

    var body: some View {
        let look = entry.look, p = Double(hour), t = forecast.temperature(at: p)
        let prob = forecast.probability(at: p)
        VStack(spacing: 0) {
            Text(String(format: "%02d", hour % 24)).font(look.small(12)).foregroundColor(look.secondary)
            Spacer(minLength: 0)
            WeatherIcon(entry: entry, forecast: forecast, position: p, size: 19).frame(height: 24)
            Spacer(minLength: 0)
            Text(degrees(t)).font(look.small(15, strong: true)).foregroundColor(look.temperatureColor(t ?? 0))
            Text(prob >= 10 ? "\(Int(prob.rounded()))%" : " ")
                .font(look.small(11)).foregroundColor(look.rain).padding(.top, 3)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(hour % 24) Uhr, \(forecast.weather(at: p).label), \(Int((t ?? 0).rounded())) Grad, Regen \(Int(prob)) Prozent")
    }
}

private struct WeatherIcon: View {
    let entry: Entry, forecast: Forecast, position: Double, size: CGFloat

    var body: some View {
        let icon = Image(systemName: forecast.weather(at: position).symbol(night: entry.isNight(at: position)))
            .font(.system(size: size))
        switch entry.look {
        case .swiss: icon.foregroundColor(.black)
        case .instrument: icon.foregroundColor(entry.look.accent)
        default: icon.symbolRenderingMode(.multicolor)
        }
    }
}

// MARK: Sperrbildschirm

private struct InlineView: View {
    let entry: Entry, forecast: Forecast
    var body: some View {
        let p = entry.position
        Label("\(degrees(forecast.temperature(at: p))) · \(forecast.shortSummary(at: p))",
              systemImage: forecast.weather(at: p).symbol(night: entry.isNight(at: p)))
    }
}

private struct CircularView: View {
    let entry: Entry, forecast: Forecast
    var body: some View {
        let p = entry.position
        ZStack {
            AccessoryWidgetBackground()
            VStack(spacing: 0) {
                Image(systemName: forecast.weather(at: p).symbol(night: entry.isNight(at: p))).font(.system(size: 15))
                Text(degrees(forecast.temperature(at: p))).font(.system(size: 20, weight: .semibold)).widgetAccentable()
            }
        }
    }
}

private struct RectangularView: View {
    let entry: Entry, forecast: Forecast
    var body: some View {
        let p = entry.position, d = Int(p) / 24
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 5) {
                Image(systemName: forecast.weather(at: p).symbol(night: entry.isNight(at: p)))
                Text(degrees(forecast.temperature(at: p))).fontWeight(.semibold)
                if d < forecast.daily.tmax.count {
                    Text("\(degrees(forecast.daily.tmin[d])) bis \(degrees(forecast.daily.tmax[d]))").font(.caption).opacity(0.7)
                }
            }
            .font(.headline)
            .widgetAccentable()
            Text(entry.note ?? forecast.summary(at: p)).font(.caption).lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: Ohne Daten

private struct MissingView: View {
    let entry: Entry
    @Environment(\.widgetFamily) private var family
    var body: some View {
        let text = entry.place == nil ? "Öffne Meteoriz, um deinen Ort festzulegen" : "Wetterdaten nicht erreichbar"
        switch family {
        case .accessoryInline: Text(entry.place == nil ? "Meteoriz öffnen" : "Keine Daten")
        case .accessoryCircular: Image(systemName: "location.slash")
        case .accessoryRectangular: Text(text).font(.caption)
        default:
            Text(text).font(entry.look.small(13)).foregroundColor(entry.look.text).multilineTextAlignment(.center)
        }
    }
}

// MARK: Hilfen

extension Entry {
    func with(look: Look) -> Entry { Entry(date: date, place: place, forecast: forecast, look: look) }
    var note: String? {
        guard let staleSince else { return nil }
        let f = DateFormatter()
        f.locale = Locale(identifier: "de_CH")
        f.timeZone = TimeZone(identifier: "Europe/Zurich")
        f.dateFormat = Forecast.zurich.isDate(staleSince, inSameDayAs: date) ? "HH:mm" : "EE HH:mm"
        return "Prognose nicht aktuell, Stand \(f.string(from: staleSince))"
    }
}

private extension Forecast {
    /// Mehr als 40 Zeichen («Trocken bis morgen 13 Uhr, dann Schneeregen») passen im kleinen Widget nicht auf zwei Zeilen.
    func fittingSummary(at p: Double) -> String {
        let text = summary(at: p)
        return text.count > 40 ? shortSummary(at: p) : text
    }
}

extension ForecastPlace {
    /// Im Widget reicht der Ort: «Zentralstrasse 5, Luzern» → «Luzern»
    var shortName: String {
        name.split(separator: ",").last.map { $0.trimmingCharacters(in: .whitespaces) } ?? name
    }
}

extension View {
    @ViewBuilder func widgetBackground<B: View>(@ViewBuilder _ background: () -> B) -> some View {
        if #available(iOS 17, *) {
            containerBackground(for: .widget, content: background)
        } else {
            padding(14).background(background())
        }
    }
}
