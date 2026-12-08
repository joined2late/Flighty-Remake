import Foundation

/// Counts API calls per calendar month so the free plans are never exceeded.
enum Quota {
    /// Monthly limits of the free plans. Calls stop a few short of the limit to leave room for manual refreshes.
    static func limit(_ source: DataSource) -> Int {
        switch source {
        case .aviationstack: 100
        case .aerodatabox: 600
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

    private static var monthKey: String {
        let c = Calendar(identifier: .gregorian).dateComponents([.year, .month], from: .now)
        return "\(c.year ?? 0)-\(c.month ?? 0)"
    }

    private static func key(_ s: DataSource) -> String { "quota.\(s.rawValue).\(monthKey)" }

    static func used(_ s: DataSource) -> Int { UserDefaults.standard.integer(forKey: key(s)) }
    static func remaining(_ s: DataSource) -> Int { max(0, limit(s) - used(s)) }

    /// Automatic refreshes keep a reserve for searches and manual refreshes.
    static func canSpend(_ s: DataSource, manual: Bool) -> Bool {
        remaining(s) > (manual ? 0 : reserve(s))
    }

    /// Guards the read-and-increment so calls made at the same time are all counted.
    private static let lock = NSLock()

    static func record(_ s: DataSource) {
        lock.lock(); defer { lock.unlock() }
        UserDefaults.standard.set(used(s) + 1, forKey: key(s))
    }

    /// Lets the user correct the count if they used the key elsewhere this month.
    static func set(_ s: DataSource, used n: Int) {
        lock.lock(); defer { lock.unlock() }
        UserDefaults.standard.set(max(0, n), forKey: key(s))
    }
}
