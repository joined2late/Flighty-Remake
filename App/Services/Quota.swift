import Foundation

/// The places a free flight data key can be kept, in the order they are used: the main one, then three backups.
/// When one has nothing left, the app carries on with the next one that has a key.
enum APISpace: String, CaseIterable, Identifiable {
    case rapid = "aerodatabox", market = "aerodatabox.market", airlabs, aviationstack
    var id: String { rawValue }

    /// Where the key is kept in the Keychain. The two older names are unchanged, so saved keys still work.
    var account: String { rawValue }
    var key: String? { Keychain.get(account) }

    var source: DataSource {
        switch self {
        case .rapid, .market: .aerodatabox
        case .airlabs: .airlabs
        case .aviationstack: .aviationstack
        }
    }

    var title: String {
        switch self {
        case .rapid: "AeroDataBox (RapidAPI)"
        case .market: "AeroDataBox (API.Market)"
        case .airlabs: "AirLabs"
        case .aviationstack: "AviationStack"
        }
    }

    var place: String {
        switch self {
        case .rapid: "Main"
        case .market: "Backup 1"
        case .airlabs: "Backup 2"
        case .aviationstack: "Backup 3"
        }
    }

    var detail: String {
        switch self {
        case .rapid: "Everything, on any date. Starts again every month."
        case .market: "The same data as the main one, with its own free key. Its free plan may be a single amount that doesn't start again, so it is counted that way."
        case .airlabs: "Current flights only. Its free plan has times and status; gates are often missing."
        case .aviationstack: "Current flights only, with gates and delays."
        }
    }

    var signup: URL {
        switch self {
        case .rapid: URL(string: "https://rapidapi.com/aedbx-aedbx/api/aerodatabox")!
        case .market: URL(string: "https://api.market/store/aedbx/aerodatabox")!
        case .airlabs: URL(string: "https://airlabs.co/signup")!
        case .aviationstack: URL(string: "https://aviationstack.com/signup/free")!
        }
    }

    /// What the free plan includes.
    var limit: Int {
        switch self {
        case .rapid, .market: 400
        case .airlabs: 1000
        case .aviationstack: 100
        }
    }
    var monthly: Bool { self != .market }

    private var counter: String {
        guard monthly else { return "quota.\(rawValue).total" }
        let c = Calendar(identifier: .gregorian).dateComponents([.year, .month], from: .now)
        return "quota.\(rawValue).\(c.year ?? 0)-\(c.month ?? 0)"
    }

    /// The estimate: what this app has asked for, corrected whenever the provider says what is left.
    var used: Int { UserDefaults.standard.integer(forKey: counter) }
    var remaining: Int { max(0, limit - used) }

    /// Guards the read-and-increment so calls made at the same time are all counted.
    private static let lock = NSLock()
    func add(_ n: Int) {
        Self.lock.lock(); defer { Self.lock.unlock() }
        UserDefaults.standard.set(used + n, forKey: counter)
    }
    func setUsed(_ n: Int) {
        Self.lock.lock(); defer { Self.lock.unlock() }
        UserDefaults.standard.set(max(0, n), forKey: counter)
    }
    func markFull() { setUsed(limit) }
}

/// Adds up the spaces, so the free plans are never exceeded.
enum Quota {
    /// Kept back by automatic refreshes for searches and refreshes the user asks for.
    private static func reserve(_ s: DataSource) -> Int { s == .aviationstack ? 5 : 20 }
    /// Airport figures and forecasts load by themselves only while this much is left for tracking flights.
    private static let extrasFloor = 100

    /// What one lookup costs.
    static func cost(_ s: DataSource) -> Int { s == .aerodatabox ? 2 : 1 }

    static func spaces(_ s: DataSource) -> [APISpace] { APISpace.allCases.filter { $0.source == s && $0.key != nil } }

    static func canSpend(_ s: DataSource, manual: Bool, cost units: Int? = nil) -> Bool {
        let need = units ?? cost(s), list = spaces(s)
        return list.contains { $0.remaining >= need } && list.map(\.remaining).reduce(0, +) >= need + (manual ? 0 : reserve(s))
    }

    static func canSpendOnExtras(_ units: Int) -> Bool {
        let list = spaces(.aerodatabox)
        return list.contains { $0.remaining >= units } && list.map(\.remaining).reduce(0, +) >= units + extrasFloor
    }
}
