import Foundation

/// Chooses a data source, applies the free-plan budgets and merges live positions.
enum FlightService {
    /// The source used for new searches. Unless the user picked one on the Developer page, real data is
    /// used automatically as soon as a key exists: AeroDataBox (any date) first, then AviationStack.
    /// Without a key, searching throws `noKey`; made-up flights are never returned.
    static var preferred: DataSource {
        get {
            if let chosen = DataSource(rawValue: UserDefaults.standard.string(forKey: "source") ?? ""), chosen != .demo, hasKey(chosen) {
                return chosen
            }
            return !hasKey(.aerodatabox) && hasKey(.aviationstack) ? .aviationstack : .aerodatabox
        }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: "source") }
    }

    static var isLive: Bool { hasKey(preferred) }

    static func hasKey(_ s: DataSource) -> Bool {
        switch s {
        case .demo: true
        case .manual: false
        case .aviationstack: Keychain.get(APIKey.aviationstack) != nil
        case .aerodatabox: Keychain.get(APIKey.aerodatabox) != nil
        }
    }

    /// Search a flight number on a local date (yyyy-MM-dd).
    static func search(airline: String, number: String, date: String, manual: Bool = true) async throws -> [Flight] {
        let source = preferred
        guard isLive else { throw FlightAPIError.noKey(source) }
        switch source {
        case .demo, .manual:
            return []
        case .aerodatabox:
            guard Quota.canSpend(.aerodatabox, manual: manual) else { throw FlightAPIError.quota(.aerodatabox) }
            let legs = try await AeroDataBox.search(airline: airline, number: number, date: date)
            return await completeAirports(legs)
        case .aviationstack:
            guard Quota.canSpend(.aviationstack, manual: manual) else { throw FlightAPIError.quota(.aviationstack) }
            // The free plan only returns current flights, so filter to the requested date where possible.
            let all = try await AviationStack.search(airline: airline, number: number)
            let onDate = all.filter { Fmt.localDay($0.depSched, $0.dep.timeZone) == date }
            if onDate.isEmpty && !all.isEmpty {
                throw FlightAPIError.provider("AviationStack's free plan only covers today's flights. Pick Today, or add an AeroDataBox key for other dates.")
            }
            return await completeAirports(onDate)
        }
    }

    /// Adds map positions and time zones for airports the built-in list doesn't cover.
    static func completeAirports(_ flights: [Flight]) async -> [Flight] {
        var out: [Flight] = []
        for f in flights { out.append(await AirportDirectory.complete(f)) }
        return out
    }

    /// How long to wait between automatic refreshes for a flight, per source.
    /// Sized for the free plans: a long-haul trip on AeroDataBox costs about 50 of the 400 monthly units, and
    /// AviationStack (100 calls a month) is used very sparingly. Live positions are free and refresh often.
    static func refreshInterval(for f: Flight, now: Date = .now) -> TimeInterval? {
        let phase = f.phase(at: now)
        if phase == .cancelled { return nil }
        if phase == .landed {
            // A last look after landing for the actual time, gate and belt.
            let settled = f.apiStatus == .landed || f.apiStatus == .arrived
            if !f.isReal || settled { return nil }
            let since = now.timeIntervalSince(f.arrTime)
            if since < 2 * 3600 { return (f.source == .aerodatabox ? 30 : 60) * 60 }
            // No connection at the time? Look once more within three days, so the log gets the real times.
            return f.source == .aerodatabox && since < 72 * 3600 && f.updatedAt < f.arrTime.addingTimeInterval(2 * 3600) ? 0 : nil
        }
        let untilDep = f.depTime.timeIntervalSince(now)
        switch f.source {
        case .demo, .manual:
            return nil
        case .aerodatabox:
            if phase.isAirborne { return 60 * 60 }
            if untilDep < 3 * 3600 { return 30 * 60 }
            if untilDep < 8 * 3600 { return 90 * 60 }
            if untilDep < 24 * 3600 { return 6 * 3600 }
            // The day-before check (about one lookup), then a weekly look for schedule changes in the last month.
            if untilDep < 36 * 3600 { return 12 * 3600 }
            if untilDep < 30 * 24 * 3600 { return 7 * 24 * 3600 }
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
        if f.isReal, manual || isDue(f) {
            guard Quota.canSpend(f.source, manual: manual) else { throw FlightAPIError.quota(f.source) }
            let date = Fmt.localDay(f.depSched, f.dep.timeZone)
            let legs: [Flight] = f.source == .aerodatabox
                ? try await AeroDataBox.search(airline: f.airline, number: f.number, date: date)
                : try await AviationStack.search(airline: f.airline, number: f.number)
            if let leg = legs.first(where: { $0.dep.iata == f.dep.iata && $0.arr.iata == f.arr.iata && abs($0.depSched.timeIntervalSince(f.depSched)) < 12 * 3600 }) {
                next = leg
                next.id = f.id
                next.keepDetails(of: f)
                next.dataAt = .now
                if next.icao24 == nil { next.icao24 = f.icao24 }
                if next.aircraftReg == nil { next.aircraftReg = f.aircraftReg }
                if next.aircraftModel == nil { next.aircraftModel = f.aircraftModel }
                if next.live == nil { next.live = f.live }
                // Keep airport details already resolved (the APIs don't always include coordinates).
                if next.dep.lat == 0 && next.dep.lon == 0 { next.dep = f.dep }
                if next.arr.lat == 0 && next.arr.lon == 0 { next.arr = f.arr }
                if next.distanceKm == nil { next.distanceKm = f.distanceKm }
            } else {
                // No matching leg: still count the attempt so it isn't retried until the next interval.
                next.dataAt = f.dataAt ?? f.updatedAt
                next.updatedAt = .now
            }
        }
        // Free live position while airborne, also for flights added by hand.
        if next.phase().isAirborne, next.source != .demo { await addLivePosition(&next) }
        return next
    }

    /// adsb.fi by aircraft, then by callsign, then OpenSky. None of these need a key.
    private static func addLivePosition(_ f: inout Flight) async {
        var plane: ADSB.Plane?
        if let hex = f.icao24 { plane = await ADSB.find(hex: hex) }
        if plane == nil { plane = await ADSB.find(airline: f.airline, number: f.number) }
        if let p = plane, isOnRoute(p.position, f) {
            if p.position.updated > (f.live?.updated ?? .distantPast) { f.live = p.position }
            f.icao24 = f.icao24 ?? p.hex
            f.aircraftReg = f.aircraftReg ?? p.registration
            f.aircraftModel = f.aircraftModel ?? p.model
        } else if let hex = f.icao24, let pos = await OpenSky.position(icao24: hex), isOnRoute(pos, f),
                  pos.updated > (f.live?.updated ?? .distantPast) {
            f.live = pos
        }
    }

    /// One flight number can cover several legs or yesterday's delayed flight, so only accept a plane near this route.
    private static func isOnRoute(_ p: LivePosition, _ f: Flight) -> Bool {
        let here = (p.lat, p.lon)
        let detour = Geo.distanceKm((f.dep.lat, f.dep.lon), here) + Geo.distanceKm(here, (f.arr.lat, f.arr.lon))
        return detour < Geo.distanceKm(f.dep, f.arr) * 1.25 + 300
    }
}
