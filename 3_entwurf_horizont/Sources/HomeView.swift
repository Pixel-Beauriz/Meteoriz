import SwiftUI
import UIKit

struct HomeView: View {
    @StateObject private var model = SceneModel()
    @State private var position = 0.0
    @State private var scroll = ScrollPosition(edge: .leading)
    @State private var showDays = false
    @State private var showSource = false
    @Environment(\.scenePhase) private var phase

    var body: some View {
        ZStack {
            if let scene = model.scene {
                content(scene)
            } else {
                LinearGradient(colors: [RGB(0x18275A).color, RGB(0x8C5470).color], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
                if model.failed {
                    VStack(spacing: 16) {
                        Text("Prognose nicht erreichbar").font(.title3.weight(.semibold))
                        Button("Erneut versuchen") { model.showHere() }.padding(.horizontal, 20).padding(.vertical, 12).glass(Capsule())
                    }
                } else {
                    ProgressView().tint(.white)
                }
            }
        }
        .foregroundStyle(.white)
        .task { if model.scene == nil { start() } }
        .onChange(of: phase) { old, new in
            // Beim Zurückkehren neu laden, wie in Meteoriz
            if old == .background || (old == .inactive && new == .active && isStale), model.demo == nil, model.scene != nil { model.showHere() }
        }
    }

    private var isStale: Bool {
        guard let s = model.scene else { return false }
        return s.forecast.position(of: Date()) - s.now > 0.25
    }

    /// Startwert für Bildschirmfotos: «-demo storm -hour 18»
    private func start() {
        let d = UserDefaults.standard
        let names: [String: Demo] = ["storm": .storm, "snow": .snow, "summer": .summer, "fog": .fog]
        if let demo = d.string(forKey: "demo").flatMap({ names[$0] }) { model.show(demo) } else { model.showHere() }
        if d.object(forKey: "hour") != nil {
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { if let s = model.scene { jump(to: d.double(forKey: "hour"), s) } }
        }
        if d.bool(forKey: "days") { DispatchQueue.main.asyncAfter(deadline: .now() + 4) { showDays = true } }
    }

    @ViewBuilder private func content(_ scene: WeatherScene) -> some View {
        let p = max(position, scene.now), state = SkyState(scene, at: p)
        SkyView(state: state, position: p)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 30).onEnded { if $0.translation.height < -60 { showDays = true } })
        VStack(alignment: .leading, spacing: 0) {
            header(scene)
            reading(scene, p).padding(.top, 26).allowsHitTesting(false)
            Spacer(minLength: 12)
            footer(scene, p)
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 8)
        .onChange(of: scene.now, initial: true) { jump(to: scene.now, scene, animated: false) }
        .modifier(Haptics(scene: scene, position: p))
        .sheet(isPresented: $showSource) { SourceView().presentationDetents([.medium, .large]).presentationDragIndicator(.visible) }
        .sheet(isPresented: $showDays) {
            DaysView(scene: scene, position: p) { hour in
                showDays = false
                jump(to: hour, scene)
            }
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
    }

    private func header(_ scene: WeatherScene) -> some View {
        Menu {
            Button { model.showHere() } label: { Label("Mein Standort", systemImage: "location") }
            Section("Beispielwetter") {
                ForEach(Demo.allCases) { demo in
                    Button { model.show(demo) } label: { Label(demo.rawValue, systemImage: demo.symbol) }
                }
            }
        } label: {
            HStack(spacing: 7) {
                Image(systemName: model.demo == nil ? "location.fill" : "theatermasks.fill").font(.footnote)
                Text(scene.place).font(.headline).lineLimit(1)
                Image(systemName: "chevron.down").font(.caption2.weight(.bold)).opacity(0.7)
            }
            .padding(.horizontal, 16).frame(minHeight: 44)
            .glass(Capsule())
        }
    }

    private func reading(_ scene: WeatherScene, _ p: Double) -> some View {
        let f = scene.forecast, t = f.temperature(at: p), day = Int(p) / 24
        return VStack(alignment: .leading, spacing: 2) {
            Text(scene.timeLabel(at: p)).font(.title3.weight(.medium)).monospacedDigit().opacity(0.9)
            Text(degrees(t))
                .font(.system(size: 124, weight: .light)).tracking(-5)
                .monospacedDigit()
                .contentTransition(.numericText(value: t ?? 0))
                .animation(.snappy(duration: 0.25), value: Int((t ?? 0).rounded()))
                .lineLimit(1).minimumScaleFactor(0.6)
                .padding(.vertical, -10)
            Text(f.summary(at: p)).font(.title2.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
            if day < f.daily.tmax.count {
                Text("\(degrees(f.daily.tmin[day])) bis \(degrees(f.daily.tmax[day])) · Wind \(Int((f.wind(at: p) ?? 0).rounded())) km/h")
                    .font(.body.weight(.medium)).monospacedDigit().opacity(0.9).padding(.top, 4)
            }
        }
        .shadow(color: .black.opacity(0.30), radius: 10, y: 1)
        .accessibilityElement(children: .combine)
    }

    private func footer(_ scene: WeatherScene, _ p: Double) -> some View {
        VStack(spacing: 12) {
            HStack {
                Button { showDays = true } label: {
                    Label("7 Tage", systemImage: "calendar").font(.subheadline.weight(.semibold)).lineLimit(1).fixedSize()
                        .padding(.horizontal, 16).frame(minHeight: 44).glass(Capsule())
                }
                Spacer()
                if p - scene.now > 0.4 {
                    Button { jump(to: scene.now, scene) } label: {
                        Label("Jetzt", systemImage: "arrow.uturn.backward").font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 16).frame(minHeight: 44).glass(Capsule())
                    }
                    .transition(.opacity)
                }
            }
            .animation(.easeOut(duration: 0.2), value: p - scene.now > 0.4)
            TimeScrubber(scene: scene, position: $position, scroll: $scroll)
                .id(scene.place)
                .frame(height: 112)
                .padding(.vertical, 12)
                .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
                .glass(RoundedRectangle(cornerRadius: 30, style: .continuous))
            Button { showSource = true } label: {
                HStack(spacing: 5) {
                    Text(model.demo == nil ? "Quelle: MeteoSchweiz" : "Beispielwetter, keine echten Daten")
                    Image(systemName: "info.circle")
                }
                .font(.footnote).opacity(0.85).frame(minHeight: 32).contentShape(Rectangle())
            }
            .accessibilityHint("Zeigt Datenquelle und Lizenz")
        }
        .buttonStyle(.plain)
    }

    private func jump(to hour: Double, _ scene: WeatherScene, animated: Bool = true) {
        let x = max(0, hour.rounded(.down) - scene.now.rounded(.down)) * TimeScrubber.step
        if animated { withAnimation(.smooth(duration: 0.7)) { scroll.scrollTo(x: x) } } else { position = scene.now; scroll.scrollTo(x: x) }
    }
}

/// Feines Tippen bei jeder Stunde, ein kräftigerer Schlag, wenn Regen einsetzt.
private struct Haptics: ViewModifier {
    let scene: WeatherScene, position: Double
    func body(content: Content) -> some View {
        let hour = Int(position)
        content
            .sensoryFeedback(trigger: hour) { old, new in
                guard abs(new - old) == 1 else { return nil }   // nicht beim Springen
                let f = scene.forecast
                return f.isWet(new) && !f.isWet(old) ? .impact(weight: .heavy) : .selection
            }
    }
}

extension View {
    /// Echtes Liquid Glass ab iOS 26, sonst das bisherige Milchglas. «Transparenz reduzieren»
    /// berücksichtigt iOS bei beiden selbst.
    @ViewBuilder func glass<S: Shape>(_ shape: S) -> some View {
        if #available(iOS 26, *) {
            glassEffect(.regular.interactive(), in: shape)
        } else {
            background(.ultraThinMaterial, in: shape)
        }
    }
}
