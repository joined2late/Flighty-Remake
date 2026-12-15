import SwiftUI
import WidgetKit

/// Side view of the real aircraft, in the airline's own paint when there is an image of it, else white with its colour on the fin. Length and height are to scale.
/// The images are renders of 3D models (web/public/aircraft, shared with the browser demo; credits in LICENSE.md there).
struct AircraftArt: View {
    let model: String?
    var tail: Color = .blue
    var airline: String?
    /// Widgets have little memory, so they use a smaller copy.
    var small = false

    var body: some View {
        let key = AircraftImages.key(for: model)
        if let airline, AircraftImages.hasLivery(key, airline), let plane = AircraftImages.image("liveries/\(key)-\(airline)", small: small) {
            Image(uiImage: plane).resizable().interpolation(.high).widgetAccentedRenderingMode(.fullColor)
                .aspectRatio(plane.size, contentMode: .fit)
                .accessibilityLabel(model ?? "Aircraft")
        } else if let plane = AircraftImages.image(key, small: small) {
            Image(uiImage: plane)
                .resizable()
                .interpolation(.high)
                .overlay {
                    if let fin = AircraftImages.image(key + "-fin", small: small) {
                        // Multiplied over the render, so the fin keeps its own light and shade.
                        tail.mask(Image(uiImage: fin).resizable().interpolation(.high)).blendMode(.multiply)
                    }
                }
                .compositingGroup()
                .aspectRatio(plane.size, contentMode: .fit)
                .accessibilityLabel(model ?? "Aircraft")
        }
    }
}

/// Which image a model name uses (models.json, shared with the browser demo) and the loaded images.
enum AircraftImages {
    /// The images are in the app. The widget extension sits inside it, in PlugIns, and reads them from there.
    private static let bundle: Bundle = {
        let here = Bundle.main.bundleURL
        guard here.pathExtension == "appex" else { return .main }
        return Bundle(url: here.deletingLastPathComponent().deletingLastPathComponent()) ?? .main
    }()

    private struct Table: Decodable { let rules: [[String]]; let liveries: [String: [String]] }

    private static let table: Table? = {
        guard let url = bundle.url(forResource: "models", withExtension: "json"), let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(Table.self, from: data)
    }()
    private static let rules: [(pattern: String, key: String)] = (table?.rules ?? []).compactMap { $0.count == 2 ? (pattern: $0[0], key: $0[1]) : nil }

    static func hasLivery(_ key: String, _ airline: String) -> Bool { table?.liveries[key]?.contains(airline) ?? false }

    /// Image key for a model name or type code, such as "Airbus A350-900", "Boeing 737 MAX 8" or "B77W".
    static func key(for model: String?) -> String {
        let m = (model ?? "").uppercased().trimmingCharacters(in: .whitespaces)
        return rules.first { m.range(of: $0.pattern, options: .regularExpression) != nil }?.key ?? "a320neo"
    }

    private static let cache = NSCache<NSString, UIImage>()

    static func image(_ name: String, small: Bool = false) -> UIImage? {
        let id = (small ? "small/" + name : name) as NSString
        if let hit = cache.object(forKey: id) { return hit }
        guard let url = bundle.url(forResource: name, withExtension: "webp", subdirectory: "aircraft"),
              let data = try? Data(contentsOf: url), let full = UIImage(data: data) else { return nil }
        let image = small ? full.preparingThumbnail(of: CGSize(width: 520, height: 520 * full.size.height / full.size.width)) ?? full : full
        cache.setObject(image, forKey: id)
        return image
    }
}

/// Screenshot mode only: the images as the cards show them.
struct AircraftGallery: View {
    var body: some View {
        VStack(spacing: 10) {
            AircraftArt(model: "Airbus A350-900", airline: "SQ")
            AircraftArt(model: "Boeing 737-800", airline: "VA")
            AircraftArt(model: "Airbus A321neo", airline: "LA")
            AircraftArt(model: "Boeing 787-10", airline: "BA")
            AircraftArt(model: "ATR 72-600", airline: "NZ")
            AircraftArt(model: "Airbus A320neo", airline: "ZZ")
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(red: 0.37, green: 0.6, blue: 0.9))
    }
}
