import Foundation

/// Counts API use per calendar month so the free plans are never exceeded.
/// AviationStack counts calls; AeroDataBox counts units, and every lookup the app makes costs 2.
enum Quota {
    /// Monthly limits of the free plans. Calls stop a few short of the limit to leave room for manual refreshes.
    static func limit(_ source: DataSource) -> Int {
        switch source {
        case .aviationstack: 100
        case .aerodatabox: 400
        case .demo, .manual: .max
        }
    }

    static func reserve(_ source: DataSource) -> Int {
        switch source {
        case .aviationstack: 5
        case .aerodatabox: 20
        case .demo, .manual: 0
        }
    }

    /// What one lookup costs.
    static func cost(_ source: DataSource) -> Int { source == .aerodatabox ? 2 : 1 }
    static func unitName(_ source: DataSource) -> String { source == .aerodatabox ? "units" : "calls" }

    private static var monthKey: String {
        let c = Calendar(identifier: .gregorian).dateComponents([.year, .month], from: .now)
        return "\(c.year ?? 0)-\(c.month ?? 0)"
    }

    private static func key(_ s: DataSource) -> String { "quota.\(s.rawValue).\(monthKey)" }

    static func used(_ s: DataSource) -> Int { UserDefaults.standard.integer(forKey: key(s)) }
    static func remaining(_ s: DataSource) -> Int { max(0, limit(s) - used(s)) }

    /// Automatic refreshes keep a reserve for searches and manual refreshes.
    static func canSpend(_ s: DataSource, manual: Bool, cost units: Int? = nil) -> Bool {
        remaining(s) >= (units ?? cost(s)) + (manual ? 0 : reserve(s))
    }

    /// Guards the read-and-increment so calls made at the same time are all counted.
    private static let lock = NSLock()

    static func record(_ s: DataSource, cost units: Int? = nil) {
        lock.lock(); defer { lock.unlock() }
        UserDefaults.standard.set(used(s) + (units ?? cost(s)), forKey: key(s))
    }

    /// Counts one AeroDataBox lookup. When the response says how many units are left, that number wins,
    /// because the same key may also be used in the browser.
    static func recordAeroDataBox(_ response: URLResponse, cost units: Int = 2) {
        record(.aerodatabox, cost: units)
        if let h = response as? HTTPURLResponse,
           let left = h.value(forHTTPHeaderField: "x-ratelimit-api-units-remaining").flatMap({ Int($0) }) {
            set(.aerodatabox, used: limit(.aerodatabox) - left)
        }
    }

    /// Lets the user correct the count if they used the key elsewhere this month.
    static func set(_ s: DataSource, used n: Int) {
        lock.lock(); defer { lock.unlock() }
        UserDefaults.standard.set(max(0, n), forKey: key(s))
    }
}
