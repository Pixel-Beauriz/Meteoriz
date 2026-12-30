import SwiftUI
import WidgetKit

@main
struct MeteorizWidgetBundle: WidgetBundle {
    var body: some Widget { WeatherWidget() }
}

struct WeatherWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "weather", provider: Provider()) { entry in
            WeatherWidgetView(entry: entry)
        }
        .configurationDisplayName("Wetter")
        .description("Temperatur und Regen an deinem Standort, im Look der App. Quelle: MeteoSchweiz")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct Entry: TimelineEntry {
    let date: Date
    let place: ForecastPlace?
    let forecast: Forecast?
    let look: Look

    var position: Double { forecast?.position(of: date) ?? 0 }
    func isNight(at position: Double) -> Bool {
        guard let place, let forecast else { return false }
        return Sun.isNight(at: forecast.date(at: position), lat: place.lat, lon: place.lon)
    }
    /// Ab 6 Stunden gilt die Prognose als nicht mehr aktuell (wie in der App).
    var staleSince: Date? {
        guard let run = forecast?.runDate, date.timeIntervalSince(run) > 6 * 3600 else { return nil }
        return run
    }
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Entry {
        Entry(date: Date(), place: .bern, forecast: .sample, look: Look(WidgetStore.look))
    }

    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
        if context.isPreview && WidgetStore.place == nil { return completion(placeholder(in: context)) }
        Task { completion(await load().first ?? placeholder(in: context)) }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        Task {
            let entries = await load()
            let complete = entries.first?.forecast != nil
            completion(Timeline(entries: entries, policy: .after(Date().addingTimeInterval(complete ? 45 * 60 : 15 * 60))))
        }
    }

    /// Ein Eintrag für jetzt und je einer pro halbe Stunde: so stimmt die Anzeige auch dann,
    /// wenn iOS das Widget seltener neu laden lässt.
    private func load() async -> [Entry] {
        let look = Look(WidgetStore.look), now = Date()
        guard let place = WidgetStore.place else {
            return [Entry(date: now, place: nil, forecast: nil, look: look)]
        }
        var forecast: Forecast?
        if let fresh = try? await ForecastService.forecast(for: place) {
            forecast = fresh
            WidgetStore.cached = .init(key: place.key, forecast: fresh)
        } else if let cached = WidgetStore.cached, cached.key == place.key {
            forecast = cached.forecast
        }
        if let f = forecast, f.temperature(at: f.position(of: now)) == nil { forecast = nil }
        guard forecast != nil else { return [Entry(date: now, place: place, forecast: nil, look: look)] }
        let next = (now.timeIntervalSince1970 / 1800).rounded(.up) * 1800
        let dates = [now] + (0..<16).map { Date(timeIntervalSince1970: next + Double($0) * 1800) }
        return dates.map { Entry(date: $0, place: place, forecast: forecast, look: look) }
    }
}

extension Forecast {
    /// Beispieldaten für die Vorschau in der Widget-Auswahl.
    static var sample: Forecast {
        let today = zurich.startOfDay(for: Date())
        let names = (0..<2).map { d -> String in
            let c = zurich.dateComponents([.year, .month, .day], from: zurich.date(byAdding: .day, value: d, to: today)!)
            return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
        }
        let now = zurich.component(.hour, from: Date())
        return Forecast(
            run: nil,
            hourly: .init(temp: (0..<48).map { 14 + 5 * sin(Double($0 - 9) / 24 * 2 * .pi) },
                          precip: (0..<48).map { $0 >= now + 5 && $0 < now + 9 ? 0.8 : 0 },
                          wind: nil, gust: nil, prob: nil),
            picto3h: (0..<16).map { $0 * 3 + 3 > now + 5 && $0 * 3 < now + 9 ? 14 : 3 },
            daily: .init(dates: names, tmin: [9, 9], tmax: [19, 19], picto: [3, 3]))
    }
}
