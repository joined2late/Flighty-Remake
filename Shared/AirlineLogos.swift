import SwiftUI
import UIKit
import Observation
import WidgetKit

/// Airline logos from Kiwi.com's public image CDN (free, no key).
///
/// The app downloads each logo once into the App Group container, so widgets and Live Activities
/// (which can't load images from the network) read the same files. Airlines the CDN has no logo for
/// keep their letter badge; that result is remembered for 30 days.
@MainActor @Observable
final class AirlineLogos {
    static let shared = AirlineLogos()

    /// Bumped whenever a logo is saved, so badges that are on screen redraw.
    private(set) var version = 0
    @ObservationIgnored private var memory: [String: UIImage] = [:]
    @ObservationIgnored private var inFlight: Set<String> = []
    /// The CDN answers unknown codes with a generic plane image (HTTP 200); this is its bytes.
    @ObservationIgnored private var placeholder: Data?

    private static let retryMissingAfter: TimeInterval = 30 * 24 * 3600

    nonisolated static func remoteURL(_ iata: String) -> URL? {
        URL(string: "https://images.kiwi.com/airlines/128x128/\(iata).png")
    }

    private static var folder: URL? {
        // Without the shared folder the app keeps its own copy; only the widgets go without logos then.
        guard let base = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: SharedStore.appGroup)
            ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return nil }
        let url = base.appendingPathComponent("AirlineLogos", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private static func file(_ iata: String, _ ext: String) -> URL? {
        folder?.appendingPathComponent("\(iata).\(ext)")
    }

    /// The saved logo for an IATA code, if one has been downloaded.
    func image(for iata: String) -> UIImage? {
        _ = version
        let code = iata.uppercased()
        if let img = memory[code] { return img }
        guard let url = Self.file(code, "png"), let img = UIImage(contentsOfFile: url.path) else { return nil }
        memory[code] = img
        return img
    }

    /// True when the logo is saved, or the CDN recently had none for this code.
    private static func isSettled(_ code: String) -> Bool {
        let fm = FileManager.default
        if let png = file(code, "png"), fm.fileExists(atPath: png.path) { return true }
        if let none = file(code, "none"),
           let date = (try? fm.attributesOfItem(atPath: none.path))?[.modificationDate] as? Date {
            return Date.now.timeIntervalSince(date) < retryMissingAfter
        }
        return false
    }

    /// Downloads logos that aren't saved yet. Call from the app only.
    func fetch(_ codes: [String]) async {
        let wanted = Set(codes.map { Airlines.find($0).iata.uppercased() }).filter { code in
            code.count == 2 && memory[code] == nil && !inFlight.contains(code) && !Self.isSettled(code)
        }
        guard !wanted.isEmpty, Self.folder != nil else { return }
        inFlight.formUnion(wanted)
        defer { inFlight.subtract(wanted) }

        if placeholder == nil { placeholder = await Self.download("ZZ") }
        guard let placeholder else { return }   // offline: try again next time

        var saved = 0
        for code in wanted {
            guard let data = await Self.download(code),
                  let png = Self.file(code, "png"), let none = Self.file(code, "none") else { continue }
            if data == placeholder || UIImage(data: data) == nil {
                try? Data().write(to: none)
            } else {
                try? data.write(to: png, options: .atomic)
                try? FileManager.default.removeItem(at: none)
                saved += 1
            }
        }
        if saved > 0 {
            version += 1
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    private nonisolated static func download(_ code: String) async -> Data? {
        guard let url = remoteURL(code) else { return nil }
        let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200, !data.isEmpty else { return nil }
        return data
    }
}
