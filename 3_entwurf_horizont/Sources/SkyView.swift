import SwiftUI

/// Zurückgelegter Weg der Wolken. Er wächst Bild für Bild, damit sie bei anderem Wind
/// nur schneller oder langsamer ziehen und nicht an eine andere Stelle springen.
private final class CloudPath {
    private var last: Double?, travelled = 0.0
    func advance(to time: Double, speed: Double) -> Double {
        if let last { travelled += min(0.1, max(0, time - last)) * speed }
        last = time
        return travelled
    }
}

struct SkyView: View {
    let state: SkyState
    let position: Double
    /// Standbild für das Widget: derselbe Himmel, verkleinert auf dessen Höhe.
    var still = false
    /// So hoch steigen Sonne und Mond (0 = oberer Rand), damit sie nicht hinter der Schrift stehen.
    var ceiling = 0.47
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var cloudPath = CloudPath()

    var body: some View {
        if still { picture } else { live }
    }

    private var picture: some View {
        Canvas { g, size in
            let scale = Double(size.height) / 400
            g.scaleBy(x: scale, y: scale)
            // Bei Gewitter der Moment kurz nach dem Einschlag
            draw(&g, CGSize(width: size.width / scale, height: 400), noise(0, 17) * 3 + 0.05, 0)
        }
        .accessibilityHidden(true)
    }

    private var live: some View {
        TimelineView(.animation(minimumInterval: 1 / 60, paused: reduceMotion)) { context in
            // Kleine Zahl statt Sekunden seit 1970: sonst geht in der Rechnung Genauigkeit verloren
            let time = reduceMotion ? 0 : context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 100_000)
            let travelled = cloudPath.advance(to: time, speed: state.cloudSpeed)
            Canvas(rendersAsynchronously: false) { g, size in
                draw(&g, size, time, travelled)
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    private func noise(_ i: Int, _ k: Int) -> Double {
        let v = sin(Double(i) * 127.1 + Double(k) * 311.7) * 43758.5453
        return v - v.rounded(.down)
    }

    private func draw(_ g: inout GraphicsContext, _ size: CGSize, _ time: Double, _ travelled: Double) {
        let full = Path(CGRect(origin: .zero, size: size)), horizon = Double(size.height) * 0.70
        g.fill(full, with: .linearGradient(Gradient(colors: [state.top.color, state.bottom.color]),
                                           startPoint: .zero, endPoint: CGPoint(x: 0, y: horizon)))
        stars(g, size, horizon, time)
        lights(g, size, horizon)
        clouds(g, size, travelled)
        bolt(g, size, horizon, time)
        mountains(g, size, horizon)
        if state.fog > 0.01 { mist(g, size, horizon, time) }
        if state.rain > 0.02 { rainfall(g, size, time) }
        if state.snow > 0.02 { snowfall(g, size, time) }
        if !still { flash(g, full, time) }
    }

    private func stars(_ g: GraphicsContext, _ size: CGSize, _ horizon: Double, _ time: Double) {
        let visible = min(1, max(0, (-state.elevation - 5) / 9)) * (1 - state.cloud) * (1 - state.fog)
        guard visible > 0.02 else { return }
        for i in 0..<130 {
            let r = 0.5 + noise(i, 3) * 1.1, twinkle = 0.75 + 0.25 * sin(time * (0.6 + noise(i, 4)) + Double(i))
            let rect = CGRect(x: noise(i, 1) * size.width, y: noise(i, 2) * horizon, width: r * 2, height: r * 2)
            g.fill(Path(ellipseIn: rect), with: .color(.white.opacity(visible * twinkle * (0.35 + noise(i, 5) * 0.65))))
        }
    }

    /// Sonne und Mond laufen von Osten (links) nach Westen (rechts).
    private func lights(_ g: GraphicsContext, _ size: CGSize, _ horizon: Double) {
        func point(_ elevation: Double, _ azimuth: Double) -> CGPoint {
            let x: Double = Double(size.width) * (azimuth - 55) / 250
            let height: Double = horizon - Double(size.height) * ceiling
            return CGPoint(x: x, y: horizon - elevation / 66 * height)
        }
        func disc(_ c: CGPoint, _ r: Double, _ color: Color) {
            g.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)), with: .color(color))
        }
        func glow(_ c: CGPoint, _ r: Double, _ color: Color) {
            g.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)),
                   with: .radialGradient(Gradient(colors: [color, .clear]), center: c, startRadius: 0, endRadius: r))
        }
        let clear = (1 - state.cloud * 0.92) * (1 - state.fog * 0.75)
        if state.elevation > -8 {
            let c = point(state.elevation, state.azimuth), low = min(1, max(0, 1 - state.elevation / 18))
            let warm = RGB(0xFFF3D0).mix(RGB(0xFFA45C), low)
            glow(c, 230, warm.color.opacity((0.28 + 0.27 * low) * clear))
            glow(c, 80, warm.color.opacity(0.55 * clear))
            disc(c, 25, warm.mix(RGB(0xFFFFFF), 0.45).color.opacity(clear * clear * min(1, clear * 3)))
        }
        moon(g, point(min(62, state.moon.elevation), state.moon.azimuth), horizon, clear, glow)
    }

    /// Der Mond steht dort, wo er wirklich steht, mit der echten Phase. Die helle Seite zeigt zur Sonne.
    private func moon(_ g: GraphicsContext, _ c: CGPoint, _ horizon: Double, _ clear: Double, _ glow: (CGPoint, Double, Color) -> Void) {
        let m = state.moon, r = 22.0
        guard m.elevation > -4 else { return }
        let night = min(1, max(0, (4 - state.elevation) / 12))   // am Tag nur blass
        let shown = clear * (0.4 + 0.6 * night)
        glow(c, 95, Color(red: 0.75, green: 0.82, blue: 1).opacity(0.32 * m.illuminated * night * clear))
        // Dunkle Seite: verdeckt die Sterne und schimmert nachts ganz schwach
        let disc = Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
        let sky = state.top.mix(state.bottom, min(1, max(0, c.y / horizon)))
        let dark = min(1, max(0, (-state.elevation - 5) / 6))
        g.fill(disc, with: .color(sky.mix(RGB(0x8FA0C4), 0.10 * dark).color.opacity(dark * clear)))
        // Beleuchtete Seite: aussen ein Halbkreis, innen die Licht-Schatten-Grenze (halbe Ellipse)
        let edge = cos(m.elongation * .pi / 180)
        var lit = Path()
        for step in 0...80 {
            let a = Double(step) / 40 * .pi - .pi / 2         // einmal herum, ab oben
            let x = a <= .pi / 2 ? cos(a) : -cos(a) * edge
            let q = CGPoint(x: x * r, y: sin(a) * r)
            if step == 0 { lit.move(to: q) } else { lit.addLine(to: q) }
        }
        lit.closeSubpath()
        let turn = CGAffineTransform(translationX: c.x, y: c.y).rotated(by: m.litDirection - .pi / 2)
        g.fill(lit.applying(turn), with: .color(Color(red: 0.95, green: 0.96, blue: 1).opacity(shown)))
    }

    private func clouds(_ g: GraphicsContext, _ size: CGSize, _ travelled: Double) {
        guard state.cloud > 0.03 else { return }
        let d = state.daylight
        let light = RGB(0x2B3547).mix(RGB(0xE6ECF2), d).mix(RGB(0x3A4352), max(state.rain * 0.55, state.thunder * 0.8))
        g.drawLayer { layer in
            layer.addFilter(.blur(radius: 16))
            for i in 0..<12 {
                // Mehr Bewölkung = mehr Wolken; jede blendet einzeln ein
                let shown = min(1, max(0, state.cloud * 13 - Double(i)))
                guard shown > 0 else { continue }
                // Die Wolken ziehen mit der echten Zeit und mit dem Regler
                let drift = noise(i, 7) + travelled + position * 0.045
                let x = (drift - drift.rounded(.down)) * (size.width + 360) - 180
                let y = size.height * (0.06 + noise(i, 8) * 0.44), w = 120 + noise(i, 9) * 130
                for k in 0..<4 {
                    let kx = x + (Double(k) - 1.5) * w * 0.3, h = w * (0.26 + noise(i * 5 + k, 10) * 0.2)
                    layer.fill(Path(ellipseIn: CGRect(x: kx - w * 0.28, y: y - h / 2, width: w * 0.56, height: h)),
                               with: .color(light.color.opacity(0.34 * shown)))
                }
            }
        }
    }

    private func mountains(_ g: GraphicsContext, _ size: CGSize, _ horizon: Double) {
        let near = RGB(0x070B14).mix(RGB(0x1C3042), state.daylight)
        for layer in 0..<3 {
            let depth = Double(layer), base = horizon + depth * size.height * 0.045
            var path = Path()
            path.move(to: CGPoint(x: 0, y: size.height))
            for step in 0...80 {
                let x = Double(step) / 80, u = x * (3.1 + depth * 1.3) + depth * 7.3
                let ridge = abs(sin(u * 1.7)) * 0.5 + abs(sin(u * 3.9 + 1)) * 0.28 + abs(sin(u * 9.1 + 2)) * 0.10
                path.addLine(to: CGPoint(x: x * size.width, y: base - ridge * size.height * (0.13 - depth * 0.03)))
            }
            path.addLine(to: CGPoint(x: size.width, y: size.height))
            path.closeSubpath()
            g.fill(path, with: .color(state.bottom.mix(near, 0.42 + depth * 0.27).color))
        }
    }

    private func mist(_ g: GraphicsContext, _ size: CGSize, _ horizon: Double, _ time: Double) {
        let c = RGB(0x2A3340).mix(RGB(0xB9C2CB), state.daylight)
        g.drawLayer { layer in
            layer.addFilter(.blur(radius: 34))
            for i in 0..<6 {
                let x = sin(time * 0.04 + Double(i) * 1.9) * 60, y = horizon - 150 + Double(i) * 48
                layer.fill(Path(ellipseIn: CGRect(x: x - 120, y: y, width: size.width + 240, height: 80)),
                           with: .color(c.color.opacity(0.42 * state.fog)))
            }
        }
    }

    private func rainfall(_ g: GraphicsContext, _ size: CGSize, _ time: Double) {
        let slant = min(0.45, state.wind / 90)
        for band in 0..<3 {   // drei Tiefen: hinten fein und langsam, vorne kräftig und schnell
            var path = Path()
            let b = Double(band), length = 11 + b * 9
            for i in 0..<Int(110 * state.rain) {
                let n = i + band * 1000, y = (noise(n, 11) + time * (1.1 + b * 0.35)).truncatingRemainder(dividingBy: 1) * (size.height + 60) - 30
                let x = noise(n, 12) * (size.width + 260) - y * slant
                path.move(to: CGPoint(x: x, y: y))
                path.addLine(to: CGPoint(x: x - length * slant, y: y + length))
            }
            g.stroke(path, with: .color(.white.opacity(0.16 + b * 0.09)), style: StrokeStyle(lineWidth: 0.8 + b * 0.35, lineCap: .round))
        }
    }

    private func snowfall(_ g: GraphicsContext, _ size: CGSize, _ time: Double) {
        for i in 0..<Int(60 + 200 * state.snow) {
            let r = 0.9 + noise(i, 13) * 2.4, fall = 0.035 + r * 0.018
            let y = (noise(i, 14) + time * fall).truncatingRemainder(dividingBy: 1) * (size.height + 20) - 10
            let x = noise(i, 15) * size.width + sin(time * 0.7 + Double(i)) * 14
            g.fill(Path(ellipseIn: CGRect(x: x, y: y, width: r * 2, height: r * 2)), with: .color(.white.opacity(0.35 + noise(i, 16) * 0.5)))
        }
    }

    /// Höchstens alle 5 Sekunden ein Blitz oder Wetterleuchten, bei «Bewegung reduzieren» keines.
    /// Liefert die Nummer des Blitzes und die Sekunden seit dem Einschlag.
    private func strike(_ time: Double) -> (Int, Double)? {
        guard still || !reduceMotion, state.lightning > 0.5 else { return nil }
        let slot = Int(time / 5), t = time - Double(slot) * 5 - noise(slot, 17) * 3
        // Jeder zweite Abschnitt blitzt sicher, die übrigen manchmal: nie länger als rund 13 Sekunden Pause
        return (slot % 2 == 0 || noise(slot, 18) > 0.4) && t > 0 && t < 0.9 ? (slot, t) : nil
    }

    private func flash(_ g: GraphicsContext, _ full: Path, _ time: Double) {
        guard let (_, t) = strike(time) else { return }
        g.fill(full, with: .color(Color(red: 0.85, green: 0.88, blue: 1).opacity(0.34 * exp(-t * 5) * state.thunder)))
    }

    /// Gezackter Blitz mit Ästen aus den Wolken bis hinter die Berge. Jeder sieht anders aus,
    /// dazwischen gibt es manchmal nur Wetterleuchten.
    private func bolt(_ g: GraphicsContext, _ size: CGSize, _ horizon: Double, _ time: Double) {
        guard let (slot, t) = strike(time), slot % 2 == 0 || noise(slot, 19) > 0.5, t < 0.85 else { return }
        // Ein Aufleuchten, ein schwächeres Nachzucken, dann verglühen
        let glow = t < 0.12 ? 1 : t < 0.18 ? 0.35 : 0.95 * exp(-(t - 0.18) * 5)
        func branch(from: CGPoint, to: CGPoint, steps: Int, seed: Int) -> [CGPoint] {
            let sway: Double = (to.y - from.y) * 0.13
            return (0...steps).map { i in
                let k = Double(i) / Double(steps), edge = i == 0 || i == steps ? 0.0 : 1.0
                let dx: Double = (noise(seed + i, 20) - 0.5) * 2 * sway * edge
                let dy: Double = (noise(seed + i, 21) - 0.5) * 0.5 / Double(steps) * edge
                return CGPoint(x: from.x + (to.x - from.x) * k + dx, y: from.y + (to.y - from.y) * (k + dy))
            }
        }
        func line(_ p: [CGPoint]) -> Path { var path = Path(); path.addLines(p); return path }
        let seed = slot % 10_000 * 40, x = size.width * (0.22 + noise(slot, 22) * 0.6)
        let main = branch(from: CGPoint(x: x, y: size.height * 0.36),
                          to: CGPoint(x: x + (noise(slot, 23) - 0.5) * size.width * 0.3, y: horizon), steps: 13, seed: seed)
        let twigs = [3, 6, 8].map { i -> Path in
            let side = noise(seed + i, 24) > 0.5 ? 1.0 : -1.0, reach = size.width * (0.10 + noise(seed + i, 25) * 0.12)
            return line(branch(from: main[i], to: CGPoint(x: main[i].x + side * reach, y: main[i].y + reach * 1.1), steps: 5, seed: seed + 10 + i * 6))
        }
        let halo = Color(red: 0.66, green: 0.72, blue: 1), core = Color(red: 0.97, green: 0.97, blue: 1), trunk = line(main)
        func stroke(_ c: GraphicsContext, _ color: Color, _ width: Double) {
            c.stroke(trunk, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
            for twig in twigs { c.stroke(twig, with: .color(color.opacity(0.7)), style: StrokeStyle(lineWidth: width * 0.45, lineCap: .round, lineJoin: .round)) }
        }
        g.drawLayer { layer in
            layer.opacity = glow * min(1, state.thunder * 1.6)
            layer.drawLayer { soft in soft.addFilter(.blur(radius: 14)); stroke(soft, halo.opacity(0.9), 14) }
            stroke(layer, core, 2.6)
        }
    }
}
