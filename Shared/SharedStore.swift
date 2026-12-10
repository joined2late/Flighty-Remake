import Foundation

/// Storage shared between the app and its widgets / Live Activities through an App Group.
enum SharedStore {
    /// Storage shared by the app and its widgets. SideStore and AltStore give it another name when they sign the app
    /// and list that name in Info.plist.
    static let appGroup: String = {
        let name = "group.com.windowseat.shared"
        let renamed = Bundle.main.object(forInfoDictionaryKey: "ALTAppGroups") as? [String] ?? []
        return renamed.first { $0.hasPrefix(name) } ?? name
    }()
    private static let flightsKey = "flights.v1"
    private static let friendsKey = "friends.v1"
    private static let appearanceKey = "appearance"
    private static let unitKey = "unit"

    /// Falls back to standard defaults if the App Group isn't available (e.g. a signing tool dropped it).
    static var defaults: UserDefaults { UserDefaults(suiteName: appGroup) ?? .standard }

    static var isSharedContainerAvailable: Bool {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup) != nil
    }

    private static let encoder = JSONEncoder()
    private static let decoder = JSONDecoder()

    static var hasSavedFlights: Bool { defaults.data(forKey: flightsKey) != nil }

    /// Keeps unreadable saved data aside instead of losing it.
    static func backUpUnreadableData() {
        if let data = defaults.data(forKey: flightsKey) { defaults.set(data, forKey: flightsKey + ".backup") }
    }

    static func loadFlights() -> [Flight]? {
        guard let data = defaults.data(forKey: flightsKey) else { return nil }
        return try? decoder.decode([Flight].self, from: data)
    }

    static func saveFlights(_ flights: [Flight]) {
        if let data = try? encoder.encode(flights) { defaults.set(data, forKey: flightsKey) }
    }

    static func loadFriends() -> [Friend]? {
        guard let data = defaults.data(forKey: friendsKey) else { return nil }
        return try? decoder.decode([Friend].self, from: data)
    }

    static func saveFriends(_ friends: [Friend]) {
        if let data = try? encoder.encode(friends) { defaults.set(data, forKey: friendsKey) }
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
        let active = flights.filter { $0.isActive(at: now) && $0.phase(at: now) != .cancelled }
        if let flying = active.first(where: { $0.phase(at: now).isAirborne }) { return flying }
        return active.filter { $0.phase(at: now) != .landed }.min { $0.depTime < $1.depTime }
            ?? active.max { $0.arrTime < $1.arrTime }
    }

    static func upcoming(_ flights: [Flight], now: Date = .now) -> [Flight] {
        flights.filter { $0.isActive(at: now) }.sorted { $0.depTime < $1.depTime }
    }
}
