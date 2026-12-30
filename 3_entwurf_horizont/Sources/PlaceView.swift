import MapKit
import SwiftUI

/// Das Fenster hinter dem Ortsnamen: Adresse, Messstation, Sonne und Mond, weitere Orte.
struct PlaceView: View {
    @ObservedObject var model: SceneModel
    let position: Double
    @StateObject private var search = PlaceSearch()
    @State private var query = ""
    @State private var searching = false
    @State private var detent = PresentationDetent.medium
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if query.trimmingCharacters(in: .whitespaces).isEmpty {
                    if let scene = model.scene { info(scene) }
                    places
                } else {
                    results
                }
            }
            .scrollContentBackground(.hidden)
            .searchable(text: $query, isPresented: $searching, placement: .navigationBarDrawer(displayMode: .always), prompt: "Ort oder Adresse in der Schweiz")
            .autocorrectionDisabled()
            .navigationTitle(model.scene?.place ?? "Ort wählen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if case .place(let p) = model.selection {
                    ToolbarItem(placement: .topBarLeading) {
                        Button { model.toggleFavorite(p) } label: { Image(systemName: model.isFavorite(p) ? "star.fill" : "star") }
                            .accessibilityLabel(model.isFavorite(p) ? "Favorit entfernen" : "Als Favorit sichern")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) { Button("Fertig") { dismiss() } }
            }
        }
        .tint(.white)
        .presentationDetents([.medium, .large], selection: $detent)
        .presentationDragIndicator(.visible)
        .onChange(of: searching) { if searching { detent = .large } }
        .onChange(of: query) { search.update(query) }
    }

    // MARK: Zum gezeigten Ort

    @ViewBuilder private func info(_ scene: WeatherScene) -> some View {
        if scene.notice != nil || scene.address != nil || scene.pointAlt != nil {
            Section("Standort") {
                if let notice = scene.notice {
                    Text(notice)
                    if model.locationDenied, model.selection == .here {
                        Link("Standort in den Einstellungen freigeben", destination: URL(string: UIApplication.openSettingsURLString)!)
                    }
                }
                if let address = scene.address, address != scene.place { Label(address, systemImage: "mappin.and.ellipse") }
                if let alt = scene.pointAlt { LabeledContent("Höhe des Prognosepunkts", value: metres(alt)) }
            }
        }
        if let s = scene.station {
            Section {
                VStack(alignment: .leading, spacing: 2) {
                    Text(s.name).font(.headline)
                    Text("\(s.km.formatted(.number.precision(.fractionLength(1)).locale(Self.swiss))) km entfernt, \(metres(s.alt))").font(.subheadline).foregroundStyle(.secondary)
                }
                LabeledContent("Gemessen um \(clock(s.date))") {
                    Text(temperature(s.temp)).font(.body.weight(.semibold)).monospacedDigit().foregroundStyle(.primary)
                }
            } header: { Text("Nahe Messstation") } footer: {
                Text(s.matched ? "Die Temperatur der nächsten Stunden ist an diesen Messwert angeglichen."
                               : "Zu weit weg oder auf einer anderen Höhe: Die Temperatur stammt nur aus der Prognose.")
            }
        }
        sky(scene)
    }

    private func sky(_ scene: WeatherScene) -> some View {
        let p = max(position, scene.now)
        let day = Forecast.zurich.startOfDay(for: scene.forecast.date(at: p)), index = Int(p) / 24, today = Int(scene.now) / 24
        let name = index == today ? "heute" : index == today + 1 ? "morgen" : "am \(scene.forecast.weekday(index))"
        let sun = RiseSet(day: day) { Sun.position(at: $0, lat: scene.lat, lon: scene.lon).elevation }
        let moon = RiseSet(day: day) { Moon(at: $0, lat: scene.lat, lon: scene.lon).elevation }
        let phase = Moon.phaseName(on: day, lat: scene.lat, lon: scene.lon)
        return Section("Sonne und Mond \(name)") {
            times("Sonne", "sun.max.fill", sun)
            times("Mond", "moon.fill", moon)
            Label(phase.name, systemImage: phase.symbol)
        }
    }

    private func times(_ title: String, _ symbol: String, _ t: RiseSet) -> some View {
        HStack {
            Label(title, systemImage: symbol)
            Spacer()
            Label(t.rise.map(clock) ?? "–", systemImage: "arrow.up").labelStyle(Tight())
            Label(t.set.map(clock) ?? "–", systemImage: "arrow.down").labelStyle(Tight()).frame(minWidth: 74, alignment: .trailing)
        }
        .monospacedDigit()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title): Aufgang \(t.rise.map(clock) ?? "keiner"), Untergang \(t.set.map(clock) ?? "keiner")")
    }

    // MARK: Orte

    private var places: some View {
        Group {
            Section("Orte") {
                row("Mein Standort", nil, "location", chosen: model.selection == .here) { choose(.here) }
                ForEach(model.favorites) { p in
                    row(p.name, p.detail, "star", chosen: model.selection == .place(p)) { choose(.place(p)) }
                }
                .onDelete { model.removeFavorites(at: $0) }
            }
            #if DEBUG
            Section("Beispielwetter (nur zum Testen)") {
                ForEach(Demo.allCases) { d in row(d.rawValue, nil, d.symbol, chosen: model.selection == .demo(d)) { choose(.demo(d)) } }
            }
            #endif
        }
    }

    @ViewBuilder private var results: some View {
        if let message = search.message { Text(message).foregroundStyle(.secondary) }
        ForEach(search.results, id: \.self) { hit in
            row(hit.title, hit.subtitle, "mappin", chosen: false) {
                Task { if let p = await search.resolve(hit) { choose(.place(p)) } }
            }
        }
    }

    private func row(_ title: String, _ detail: String?, _ symbol: String, chosen: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                        if let detail, !detail.isEmpty, detail != title { Text(detail).font(.subheadline).foregroundStyle(.secondary) }
                    }
                } icon: { Image(systemName: symbol) }
                Spacer()
                if chosen { Image(systemName: "checkmark").fontWeight(.semibold) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }

    private func choose(_ s: Selection) {
        model.select(s)
        dismiss()
    }

    // MARK: Schreibweise

    private static let swiss = Locale(identifier: "de_CH")
    private func metres(_ m: Double) -> String { "\(Int(m.rounded()).formatted(.number.locale(Self.swiss))) m ü. M." }
    private func temperature(_ t: Double) -> String { (t < 0 ? "−" : "+") + abs(t).formatted(.number.precision(.fractionLength(1)).locale(Self.swiss)) + "°" }
    private func clock(_ d: Date) -> String {
        let c = Forecast.zurich.dateComponents([.hour, .minute], from: d)
        return String(format: "%d:%02d", c.hour!, c.minute!)
    }
}

private struct Tight: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) { configuration.icon.font(.caption.weight(.semibold)).foregroundStyle(.secondary); configuration.title }
    }
}

/// Vorschläge beim Tippen von Apples Ortssuche. Koordinaten werden erst für den gewählten Vorschlag geholt.
@MainActor
final class PlaceSearch: NSObject, ObservableObject, @preconcurrency MKLocalSearchCompleterDelegate {
    @Published private(set) var results: [MKLocalSearchCompletion] = []
    @Published private(set) var message: String?
    private let completer = MKLocalSearchCompleter()

    override init() {
        super.init()
        completer.region = MKCoordinateRegion(center: .init(latitude: 46.8, longitude: 8.2), span: .init(latitudeDelta: 3.2, longitudeDelta: 5.5))
        completer.regionPriority = .required
        completer.resultTypes = [.address, .pointOfInterest]
        completer.delegate = self
    }

    func update(_ query: String) {
        message = nil
        let q = query.trimmingCharacters(in: .whitespaces)
        if q.isEmpty { completer.cancel(); results = [] } else { completer.queryFragment = q }
    }

    func resolve(_ hit: MKLocalSearchCompletion) async -> Place? {
        message = nil
        guard let item = try? await MKLocalSearch(request: .init(completion: hit)).start().mapItems.first else {
            message = "Dieser Ort liess sich nicht laden. Prüfe deine Verbindung und versuche es nochmals."
            return nil
        }
        let mark = item.placemark
        guard mark.isoCountryCode == "CH" || mark.isoCountryCode == "LI" else {
            message = "\(hit.title) liegt ausserhalb der Schweiz. Dafür gibt es keine Prognose."
            return nil
        }
        return Place(name: hit.title, detail: mark.addressLine(), lat: mark.coordinate.latitude, lon: mark.coordinate.longitude)
    }

    func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        var seen = Set<String>()      // Apple liefert denselben Ort manchmal doppelt
        results = completer.results.filter { seen.insert($0.title + "|" + $0.subtitle).inserted }
        message = results.isEmpty ? "Nichts gefunden." : nil
    }
    func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) {
        results = []
        message = "Die Suche ist gerade nicht erreichbar."
    }
}
