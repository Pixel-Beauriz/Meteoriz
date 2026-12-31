import SwiftUI
import WidgetKit

@main
struct HorizontWidgetBundle: WidgetBundle {
    var body: some Widget { SkyWidget() }
}

struct SkyWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "sky", provider: Provider()) { WidgetFace(entry: $0) }
            .configurationDisplayName("Himmel")
            .description("Der Himmel über deinem Ort, mit Temperatur und Regen. Quelle: MeteoSchweiz")
            .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct Entry: TimelineEntry {
    let date: Date
    var moment: Moment?
    var hasPlace = true
}

private struct WidgetFace: View {
    let entry: Entry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        content.containerBackground(for: .widget) {
            if let m = entry.moment { m.sky(wide: family == .systemMedium) } else {
                LinearGradient(colors: [RGB(0x18275A).color, RGB(0x8C5470).color], startPoint: .top, endPoint: .bottom)
            }
        }
    }

    @ViewBuilder private var content: some View {
        if let m = entry.moment {
            switch family {
            case .accessoryInline: Label("\(m.temperature) · \(m.forecast.shortSummary(at: m.position))", systemImage: m.symbol)
            case .accessoryCircular: ZStack { AccessoryWidgetBackground(); CircularFace(m: m) }
            case .accessoryRectangular: RectangularFace(m: m)
            case .systemMedium: MediumFace(m: m)
            default: SmallFace(m: m)
            }
        } else {
            switch family {
            case .accessoryInline: Text(entry.hasPlace ? "Keine Daten" : "Horizont öffnen")
            case .accessoryCircular: Image(systemName: "location.slash")
            default:
                Text(entry.hasPlace ? "Prognose nicht erreichbar" : "Öffne Horizont, um deinen Ort festzulegen")
                    .font(.footnote.weight(.semibold)).foregroundStyle(.white).multilineTextAlignment(.center)
            }
        }
    }
}

private struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Entry { Self.example }

    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
        if context.isPreview && WidgetStore.place == nil { return completion(Self.example) }
        Task { completion(await load().first ?? Self.example) }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        Task {
            let entries = await load()
            let wait = entries.first?.moment != nil ? 45.0 : 15.0
            completion(Timeline(entries: entries, policy: .after(Date().addingTimeInterval(wait * 60))))
        }
    }

    /// Ein Bild für jetzt und je eines pro halbe Stunde: So wandert der Himmel auch dann weiter,
    /// wenn iOS das Widget seltener neu laden lässt.
    private func load() async -> [Entry] {
        let now = Date()
        guard let place = WidgetStore.place else { return [Entry(date: now, hasPlace: false)] }
        var forecast: Forecast?
        if let fresh = try? await ForecastService.forecast(for: place) {
            forecast = fresh
            WidgetStore.cached = .init(key: place.key, forecast: fresh)
        } else if let cached = WidgetStore.cached, cached.key == place.key {
            forecast = cached.forecast
        }
        guard let f = forecast, f.temperature(at: f.position(of: now)) != nil else { return [Entry(date: now)] }
        let next = (now.timeIntervalSince1970 / 1800).rounded(.up) * 1800
        let dates = [now] + (0..<16).map { Date(timeIntervalSince1970: next + Double($0) * 1800) }
        return dates.map { d in
            Entry(date: d, moment: f.temperature(at: f.position(of: d)) == nil ? nil
                  : Moment(place: place, forecast: f, position: f.position(of: d), note: Self.stale(f, at: d)))
        }
    }

    /// Ab 6 Stunden gilt die Prognose als nicht mehr aktuell.
    private static func stale(_ forecast: Forecast, at date: Date) -> String? {
        guard let run = forecast.runDate, date.timeIntervalSince(run) > 6 * 3600 else { return nil }
        let f = DateFormatter()
        f.locale = Locale(identifier: "de_CH")
        f.timeZone = TimeZone(identifier: "Europe/Zurich")
        f.dateFormat = Forecast.zurich.isDate(run, inSameDayAs: date) ? "HH:mm" : "EE HH:mm"
        return "Prognose nicht aktuell, Stand \(f.string(from: run))"
    }

    /// Für die Widget-Auswahl, solange noch kein Ort bekannt ist: heiterer Tag, gegen Abend Regen.
    private static var example: Entry {
        let cal = Forecast.zurich, today = cal.startOfDay(for: Date())
        let names = (0..<2).map { d -> String in
            let c = cal.dateComponents([.year, .month, .day], from: cal.date(byAdding: .day, value: d, to: today)!)
            return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
        }
        let f = Forecast(run: nil,
                         hourly: .init(temp: (0..<48).map { 14 + 5 * sin(Double($0 - 9) / 24 * 2 * .pi) },
                                       precip: (0..<48).map { (18..<22).contains($0) ? 0.8 : 0 }, wind: nil, gust: nil, prob: nil),
                         picto3h: (0..<16).map { $0 == 6 || $0 == 7 ? 14 : 3 },
                         daily: .init(dates: names, tmin: [9, 9], tmax: [19, 19], picto: [3, 3]))
        let date = cal.date(bySettingHour: 15, minute: 0, second: 0, of: today)!
        return Entry(date: Date(), moment: Moment(place: .bern, forecast: f, position: f.position(of: date), note: nil))
    }
}
