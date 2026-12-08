import Foundation

/// Chooses a data source, applies the free-plan budgets and merges live positions.
enum FlightService {
    /// User preference stored in Settings.
    static var preferred: DataSource {
        get { DataSource(rawValue: UserDefaults.standard.string(forKey: "source") ?? "") ?? .demo }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: "source") }
    }

    static func hasKey(_ s: DataSource) -> Bool {
        switch s {
        case .demo: true
        case .aviationstack: Keychain.get(APIKey.aviationstack) != nil
        case .aerodatabox: Keychain.get(APIKey.aerodatabox) != nil
        }
    }

    /// Search a flight number on a local date (yyyy-MM-dd).
    static func search(airline: String, number: String, date: String, manual: Bool = true) async throws -> [Flight] {
        let source = preferred
        switch source {
        case .demo:
            return Demo.search(airline: airline, number: number, date: date)
        case .aerodatabox:
            guard Quota.canSpend(.aerodatabox, manual: manual) else { throw FlightAPIError.quota(.aerodatabox) }
            return try await AeroDataBox.search(airline: airline, number: number, date: date)
        case .aviationstack:
            guard Quota.canSpend(.aviationstack, manual: manual) else { throw FlightAPIError.quota(.aviationstack) }
            // The free plan only returns current flights, so filter to the requested date where possible.
            let all = try await AviationStack.search(airline: airline, number: number)
            let onDate = all.filter { Fmt.localDay($0.depSched, $0.dep.timeZone) == date }
            return onDate.isEmpty ? all : onDate
        }
    }

    /// How long to wait between automatic refreshes for a flight, per source.
    /// AviationStack (100/month) is used very sparingly; OpenSky positions are free and refresh often.
    static func refreshInterval(for f: Flight, now: Date = .now) -> TimeInterval? {
        let phase = f.phase(at: now)
        if phase == .landed || phase == .cancelled { return nil }
        let untilDep = f.depTime.timeIntervalSince(now)
        switch f.source {
        case .demo:
            return nil
        case .aerodatabox:
            if phase.isAirborne { return 30 * 60 }
            if untilDep < 3 * 3600 { return 20 * 60 }
            if untilDep < 24 * 3600 { return 3 * 3600 }
            return nil
        case .aviationstack:
            if phase.isAirborne { return 3 * 3600 }
            if untilDep < 2 * 3600 { return 60 * 60 }
            if untilDep < 12 * 3600 { return 6 * 3600 }
            return nil
        }
    }

    static func isDue(_ f: Flight, now: Date = .now) -> Bool {
        guard let interval = refreshInterval(for: f, now: now) else { return false }
        return now.timeIntervalSince(f.updatedAt) >= interval
    }

    /// Latest data for a tracked flight, keeping the user's own details.
    static func refresh(_ f: Flight, manual: Bool) async throws -> Flight {
        var next = f
        if f.source != .demo, manual || isDue(f) {
            guard Quota.canSpend(f.source, manual: manual) else { throw FlightAPIError.quota(f.source) }
            let date = Fmt.localDay(f.depSched, f.dep.timeZone)
            let legs: [Flight] = f.source == .aerodatabox
                ? try await AeroDataBox.search(airline: f.airline, number: f.number, date: date)
                : try await AviationStack.search(airline: f.airline, number: f.number)
            if let leg = legs.first(where: { $0.dep.iata == f.dep.iata && $0.arr.iata == f.arr.iata && abs($0.depSched.timeIntervalSince(f.depSched)) < 12 * 3600 }) {
                next = leg
                next.id = f.id
                next.seat = f.seat; next.booking = f.booking; next.notes = f.notes
                next.notify = f.notify; next.liveActivity = f.liveActivity
                if next.icao24 == nil { next.icao24 = f.icao24 }
            }
        }
        // Free live position while airborne.
        if next.phase().isAirborne, let hex = next.icao24, let pos = await OpenSky.position(icao24: hex),
           pos.updated > (next.live?.updated ?? .distantPast) {
            next.live = pos
        }
        return next
    }
}
