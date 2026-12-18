import Foundation

/// Storage shared between the app and its widgets / Live Activities through an App Group.
enum SharedStore {
    /// Storage shared by the app and its widgets. SideStore and AltStore give it another name when they sign the app
    /// and list that name in Info.plist.
    /// The widget also looks in the app that contains it, in case a signing tool only renamed it there.
    static let appGroup: String = {
        let name = "group.com.windowseat.shared"
        func listed(_ info: [String: Any]?) -> [String] { info?["ALTAppGroups"] as? [String] ?? [] }
        var found = listed(Bundle.main.infoDictionary)
        if Bundle.main.bundleURL.pathExtension == "appex" {
            let app = Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent()
            found += listed(Bundle(url: app)?.infoDictionary)
        }
        // Ours first, then any other name a tool gave it, then the original. The first one this copy can open wins.
        let order = found.filter { $0.hasPrefix(name) } + found.filter { !$0.hasPrefix(name) } + [name]
        return order.first { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: $0) != nil } ?? order[0]
    }()
    private static let flightsKey = "flights.v1"
    private static let friendsKey = "friends.v1"
    private static let appearanceKey = "appearance"
    private static let unitKey = "unit"

    /// Falls back to the app's own storage if the App Group isn't available (e.g. a signing tool dropped it).
    static let defaults: UserDefaults = {
        guard isSharedContainerAvailable, let shared = UserDefaults(suiteName: appGroup) else { return .standard }
        return shared
    }()

    static var isSharedContainerAvailable: Bool {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup) != nil
    }

    private static let encoder = JSONEncoder()
    private static let decoder = JSONDecoder()

    /// A second copy in the app's own folder. The shared storage has another name after some re-signs
    /// (SideStore names it after the Apple ID), and then this copy keeps the flights.
    private static func backupFile(_ key: String) -> URL? {
        guard Bundle.main.bundlePath.hasSuffix(".app"),
              let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return nil }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("\(key).json")
    }

    private static func save<T: Encodable>(_ value: T, _ key: String) {
        guard let data = try? encoder.encode(value) else { return }
        defaults.set(data, forKey: key)
        if let url = backupFile(key) { try? data.write(to: url, options: .atomic) }
    }

    private struct Maybe<T: Decodable>: Decodable {
        let value: T?
        init(from decoder: Decoder) throws { value = try? T(from: decoder) }
    }

    /// Reads a saved list item by item, so one unreadable entry can't hide the others. Nil when nothing is saved.
    private static func load<T: Decodable>(_ key: String) -> [T]? {
        for data in [defaults.data(forKey: key), backupFile(key).flatMap { try? Data(contentsOf: $0) }] {
            guard let data, let list = try? decoder.decode([Maybe<T>].self, from: data) else { continue }
            let items = list.compactMap(\.value)
            if items.count < list.count { defaults.set(data, forKey: key + ".backup") }
            return items
        }
        return nil
    }

    static var hasSavedFlights: Bool { defaults.data(forKey: flightsKey) != nil || backupFile(flightsKey).map { FileManager.default.fileExists(atPath: $0.path) } ?? false }

    static func loadFlights() -> [Flight]? { load(flightsKey) }
    static func saveFlights(_ flights: [Flight]) { save(flights, flightsKey) }
    static func loadFriends() -> [Friend]? { load(friendsKey) }
    static func saveFriends(_ friends: [Friend]) {
        save(friends, friendsKey)
    }

    static func loadFavourites() -> [Place] {
        defaults.data(forKey: "favourites.v1").flatMap { try? decoder.decode([Place].self, from: $0) } ?? []
    }

    static func saveFavourites(_ places: [Place]) {
        if let data = try? encoder.encode(places) { defaults.set(data, forKey: "favourites.v1") }
    }

    static var unit: DistanceUnit {
        get { DistanceUnit(rawValue: defaults.string(forKey: unitKey) ?? "") ?? .km }
        set { defaults.set(newValue.rawValue, forKey: unitKey) }
    }

    /// The flight widgets should feature: airborne first, then the next departure.
    static func featuredFlight(_ flights: [Flight], now: Date = .now) -> Flight? {
        let active = flights.filter { $0.isActive(at: now) && $0.archived != true && $0.phase(at: now) != .cancelled }
        if let flying = active.first(where: { $0.phase(at: now).isAirborne }) { return flying }
        return active.filter { $0.phase(at: now) != .landed }.min { $0.depTime < $1.depTime }
            ?? active.max { $0.arrTime < $1.arrTime }
    }

    static func upcoming(_ flights: [Flight], now: Date = .now) -> [Flight] {
        flights.filter { $0.isActive(at: now) && $0.archived != true }.sorted { $0.depTime < $1.depTime }
    }
}
