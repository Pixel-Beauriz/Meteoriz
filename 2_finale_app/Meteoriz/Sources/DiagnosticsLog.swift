import Foundation
import Combine
import UIKit

/// Welche App-Version gerade läuft, für das Debug-Log. Die Versionsnummer bleibt zwischen
/// Test-Installationen oft gleich, darum gehört der Zeitpunkt des Builds dazu.
enum AppVersion {
    static let text: String = {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        #if DEBUG
        let kind = "Testversion"
        #else
        let kind = "Store-Version"
        #endif
        return "Meteoriz \(version) (\(build)) · \(kind)"
    }()

    static let details: String = {
        let system = "iOS \(UIDevice.current.systemVersion)"
        guard let path = Bundle.main.executablePath,
              let date = try? FileManager.default.attributesOfItem(atPath: path)[.modificationDate] as? Date else {
            return system
        }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "de_CH")
        formatter.dateFormat = "dd.MM.yyyy, HH:mm"
        return "Erstellt am \(formatter.string(from: date)) · \(system)"
    }()
}

struct DiagnosticEntry: Identifiable {
    enum Level: String {
        case info = "INFO"
        case warning = "WARN"
        case error = "ERROR"
    }

    let id = UUID()
    let date = Date()
    let level: Level
    let source: String
    let message: String
}

/// Sammelt technische Fehler (Netzwerk, WebView-Ladefehler, JS-Exceptions) für die
/// Fehleranzeige: aktuellster Fehler als dezentes Banner, komplette Historie im
/// Debug-Log (per Schütteln des Geräts erreichbar).
final class DiagnosticsLog: ObservableObject {
    @Published private(set) var entries: [DiagnosticEntry] = []
    @Published var bannerEntry: DiagnosticEntry?

    private let maxEntries = 200
    private var bannerDismissWorkItem: DispatchWorkItem?
    private var pendingBannerWorkItem: DispatchWorkItem?
    private static let bannerGracePeriod: TimeInterval = 2.5

    func log(_ level: DiagnosticEntry.Level, source: String, _ message: String) {
        let entry = DiagnosticEntry(level: level, source: source, message: message)
        DispatchQueue.main.async {
            self.entries.append(entry)
            if self.entries.count > self.maxEntries {
                self.entries.removeFirst(self.entries.count - self.maxEntries)
            }
            // Technische Meldungen nur in Debug-Builds einblenden. In der Store-Version zeigt
            // die Seite selbst verständliche Hinweise.
            #if DEBUG
            if level == .error || level == .warning {
                self.scheduleBanner(entry)
            }
            #endif
        }
    }

    // Viele JS-Fehler (z.B. ein abgebrochener Request beim schnellen Pull-to-Refresh)
    // lösen sich innerhalb weniger Sekunden von selbst, wenn die Daten trotzdem laden.
    // Der Banner erscheint deshalb erst nach einer kurzen Gnadenfrist – meldet die
    // Seite in der Zwischenzeit per reportSuccess() einen erfolgreichen Datenload,
    // wird der Banner gar nicht erst gezeigt.
    private func scheduleBanner(_ entry: DiagnosticEntry) {
        pendingBannerWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.showBanner(entry)
        }
        pendingBannerWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.bannerGracePeriod, execute: work)
    }

    func reportSuccess() {
        pendingBannerWorkItem?.cancel()
        pendingBannerWorkItem = nil
    }

    private func showBanner(_ entry: DiagnosticEntry) {
        bannerDismissWorkItem?.cancel()
        bannerEntry = entry
        let work = DispatchWorkItem { [weak self] in
            if self?.bannerEntry?.id == entry.id {
                self?.bannerEntry = nil
            }
        }
        bannerDismissWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 5, execute: work)
    }

    func dismissBanner() {
        pendingBannerWorkItem?.cancel()
        bannerDismissWorkItem?.cancel()
        bannerEntry = nil
    }

    func clear() {
        entries.removeAll()
    }

    var exportText: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        let header = "\(AppVersion.text)\n\(AppVersion.details)\n\n"
        return header + entries.map { "[\(formatter.string(from: $0.date))] \($0.level.rawValue) · \($0.source): \($0.message)" }
            .joined(separator: "\n")
    }
}
