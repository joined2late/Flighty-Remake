import Foundation
import CoreLocation

/// One flight on an airport's departures or arrivals board.
struct BoardFlight: Codable, Hashable, Identifiable {
    var id: String
    var airline: String
    var airlineName: String
    /// "QF 1"
    var code: String
    /// The airport at the other end.
    var iata: String
    var city: String
    var sched: Date
    /// Expected or real time, when the airport or airline has reported one.
    var revised: Date?
    var cancelled: Bool
    var done: Bool
    var terminal: String?
    var gate: String?
    var belt: String?

    var time: Date { revised ?? sched }
    var late: Int { Int((time.timeIntervalSince(sched) / 60).rounded()) }
    /// True when there is something to judge punctuality by.
    var reported: Bool { cancelled || revised != nil }
}

/// All flights at an airport from five hours ago to seven hours ahead. One lookup (2 AeroDataBox units).
struct AirportBoard: Codable {
    var iata: String
    var at: Date
    var departures: [BoardFlight]
    var arrivals: [BoardFlight]

    static let cost = 2
    static let hoursBack = 5, hoursAhead = 7

    struct Score {
        var onTime = 0, late = 0, cancelled = 0
        var total: Int { onTime + late + cancelled }
        func percent(_ n: Int) -> Int { total == 0 ? 0 : Int((Double(n) / Double(total) * 100).rounded()) }
    }

    /// Punctuality of the flights due so far. Flights nobody has reported on are left out.
    func score(_ list: [BoardFlight]) -> Score {
        var s = Score()
        for f in list where f.reported && (f.sched <= at || f.cancelled) {
            if f.cancelled { s.cancelled += 1 } else if f.late >= 15 { s.late += 1 } else { s.onTime += 1 }
        }
        return s
    }

    /// The two hours before the listing was loaded. Nil with fewer than three flights to judge by.
    func recent(_ list: [BoardFlight]) -> AirportDelay? {
        let some = list.filter { $0.reported && $0.sched <= at && $0.sched > at.addingTimeInterval(-2 * 3600) }
        guard some.count >= 3 else { return nil }
        let late = some.filter { !$0.cancelled }.map { max(0, $0.late) }.sorted()
        return AirportDelay(total: some.count, cancelled: some.filter(\.cancelled).count, median: late.isEmpty ? 0 : late[late.count / 2])
    }

    // MARK: Loading

    private static func file(_ iata: String) -> URL? {
        guard let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else { return nil }
        let dir = base.appendingPathComponent("Boards", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("\(iata).json")
    }

    /// The last board loaded for this airport, if it is from the last 12 hours.
    static func saved(_ iata: String, hours: Double = 12) -> AirportBoard? {
        guard let url = file(iata), let data = try? Data(contentsOf: url), let b = try? JSONDecoder().decode(AirportBoard.self, from: data),
              Date.now.timeIntervalSince(b.at) < hours * 3600 else { return nil }
        return b
    }

    @MainActor private static var loading: [String: Task<AirportBoard?, Error>] = [:]

    /// The listing without asking the user: what is saved from the last three hours, else a new one while there is
    /// plenty left for tracking flights, else the older one. Two screens asking at once share one lookup.
    @MainActor static func automatic(_ p: Place) async -> AirportBoard? {
        if let hit = saved(p.iata, hours: 3) { return hit }
        guard Quota.canSpendOnExtras(cost) else { return saved(p.iata) }
        let task = loading[p.iata] ?? Task { try await load(p) }
        loading[p.iata] = task
        defer { loading[p.iata] = nil }
        return (try? await task.value) ?? saved(p.iata)
    }

    static func load(_ p: Place) async throws -> AirportBoard? {
        let now = Date.now
        let from = Fmt.date(now.addingTimeInterval(-Double(hoursBack) * 3600), p.timeZone, "yyyy-MM-dd'T'HH:mm")
        let to = Fmt.date(now.addingTimeInterval(Double(hoursAhead) * 3600 - 60), p.timeZone, "yyyy-MM-dd'T'HH:mm")
        let path = "/flights/airports/iata/\(p.iata)/\(from)/\(to)?direction=Both&withLeg=true&withCancelled=true&withCodeshared=false&withCargo=false&withPrivate=false"
        guard let json = try await AeroDataBox.get(path, cost: cost) as? [String: Any] else { return nil }
        let board = AirportBoard(iata: p.iata, at: now, departures: rows(json["departures"], departing: true), arrivals: rows(json["arrivals"], departing: false))
        guard !board.departures.isEmpty || !board.arrivals.isEmpty else { return nil }
        if let url = file(p.iata), let data = try? JSONEncoder().encode(board) { try? data.write(to: url, options: .atomic) }
        return board
    }

    /// Reads each flight on its own, so an odd one is skipped instead of losing the whole board.
    static func rows(_ value: Any?, departing: Bool) -> [BoardFlight] {
        var seen = Set<String>(), out: [BoardFlight] = []
        for x in value as? [[String: Any]] ?? [] {
            let movement = x["movement"] as? [String: Any]
            guard let here = x[departing ? "departure" : "arrival"] as? [String: Any] ?? movement else { continue }
            let there = x[departing ? "arrival" : "departure"] as? [String: Any] ?? movement
            func time(_ key: String) -> Date? { APIDate.utc((here[key] as? [String: Any])?["utc"] as? String) }
            guard let sched = time("scheduledTime") else { continue }
            func text(_ key: String) -> String? { (here[key] as? String)?.nilIfEmpty ?? (here[key] as? NSNumber)?.stringValue }
            let airport = there?["airport"] as? [String: Any]
            let al = x["airline"] as? [String: Any]
            let number = (x["number"] as? String) ?? ""
            let parsed = Airlines.parseFlightNumber(number)
            let code = parsed.map { "\($0.airline) \($0.number)" } ?? number
            let airline = parsed?.airline ?? (al?["iata"] as? String) ?? "??"
            let status = ((x["status"] as? String) ?? "").lowercased()
            let id = "\(code)-\(Int(sched.timeIntervalSince1970))"
            guard seen.insert(id).inserted else { continue }
            let iata = (airport?["iata"] as? String) ?? ""
            let known = Airports.find(iata)
            out.append(BoardFlight(
                id: id, airline: airline, airlineName: (al?["name"] as? String) ?? Airlines.find(airline).name, code: code,
                iata: iata, city: known?.city ?? (airport?["municipalityName"] as? String) ?? (airport?["name"] as? String) ?? "Unknown",
                sched: sched, revised: time("revisedTime") ?? time("runwayTime"),
                cancelled: status.hasPrefix("cancel"), done: departing ? ["departed", "enroute", "approaching", "arrived", "landed"].contains(status) : ["arrived", "landed"].contains(status),
                terminal: text("terminal"), gate: text("gate"), belt: text("baggageBelt")))
        }
        return out.sorted { $0.sched < $1.sched }
    }
}

// MARK: - Gates (OpenStreetMap through the Overpass API: free, no key, kept for a month)

struct Gate: Codable, Hashable { var name: String; var lat: Double; var lon: Double }

enum GateMap {
    private struct Saved: Codable { var at: Date; var gates: [Gate] }
    private static var asked: [String: Date] = [:]

    private static func file(_ iata: String) -> URL? {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?.appendingPathComponent("gates-\(iata).json")
    }

    /// Gates of the major airports that come with the app (web/public/gates.json), so they work without a connection.
    private static let builtIn: [String: [Gate]] = {
        guard let url = Bundle.main.url(forResource: "gates", withExtension: "json"), let data = try? Data(contentsOf: url),
              let all = (try? JSONSerialization.jsonObject(with: data)) as? [String: [[Any]]] else { return [:] }
        return all.mapValues { rows in
            rows.compactMap { r in
                guard r.count == 3, let name = r[0] as? String, let lat = (r[1] as? NSNumber)?.doubleValue, let lon = (r[2] as? NSNumber)?.doubleValue else { return nil }
                return Gate(name: name, lat: lat, lon: lon)
            }
        }
    }()

    @MainActor static func find(_ iata: String, lat: Double, lon: Double) async -> [Gate] {
        if let known = builtIn[iata], !known.isEmpty { return known }
        let old = file(iata).flatMap { try? Data(contentsOf: $0) }.flatMap { try? JSONDecoder().decode(Saved.self, from: $0) }
        if let old, Date.now.timeIntervalSince(old.at) < 30 * 86_400 { return old.gates }
        // The service is shared and free, so a failed lookup waits a few minutes before the next try.
        if let last = asked[iata], Date.now.timeIntervalSince(last) < 300 { return old?.gates ?? [] }
        asked[iata] = .now
        var c = URLComponents(string: "https://overpass-api.de/api/interpreter")!
        c.queryItems = [URLQueryItem(name: "data", value: "[out:json][timeout:20];nwr[aeroway=gate][ref](around:6000,\(lat),\(lon));out center tags 600;")]
        var req = URLRequest(url: c.url!, timeoutInterval: 25)
        req.setValue("WindowSeat/1.0", forHTTPHeaderField: "User-Agent")
        guard let (data, resp) = try? await URLSession.shared.data(for: req), (resp as? HTTPURLResponse)?.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any], let list = json["elements"] as? [[String: Any]] else { return old?.gates ?? [] }
        var seen = Set<String>(), out: [Gate] = []
        for e in list {
            let at = e["center"] as? [String: Any] ?? e
            guard let ref = (e["tags"] as? [String: Any])?["ref"] as? String, ref.count <= 6, let la = (at["lat"] as? NSNumber)?.doubleValue,
                  let lo = (at["lon"] as? NSNumber)?.doubleValue, seen.insert(ref).inserted else { continue }
            out.append(Gate(name: ref, lat: la, lon: lo))
        }
        if let url = file(iata), let data = try? JSONEncoder().encode(Saved(at: .now, gates: out)) { try? data.write(to: url, options: .atomic) }
        return out
    }
}

// MARK: - Planes near yours (adsb.fi, free, no key)

struct NearbyPlane: Hashable {
    var hex: String, lat: Double, lon: Double, heading: Double
    /// Airline code for the badge and "SYD-TFU", or the flight number when the route isn't known.
    var airline: String, label: String
}

enum NearbyPlanes {
    private static var routes: [String: String] = [:]

    /// Up to six airliners within 150 nautical miles, without your own plane.
    @MainActor static func find(near p: LivePosition, except hex: String?) async -> [NearbyPlane] {
        guard let url = URL(string: String(format: "https://opendata.adsb.fi/api/v3/lat/%.3f/lon/%.3f/dist/150", p.lat, p.lon)),
              let list = await ADSB.around(url) else { return [] }
        let here = (p.lat, p.lon)
        var found: [(Double, NearbyPlane, String, String)] = []
        for a in list {
            guard let h = a["hex"] as? String, h != hex?.lowercased(), !(a["alt_baro"] is String),
                  let lat = (a["lat"] as? NSNumber)?.doubleValue, let lon = (a["lon"] as? NSNumber)?.doubleValue,
                  let call = (a["flight"] as? String)?.trimmingCharacters(in: .whitespaces), call.count > 3,
                  let m = call.wholeMatch(of: #/([A-Z]{3})(\d{1,4}[A-Z]{0,2})/#) else { continue }
            let icao = String(m.1), number = String(m.2)
            guard let al = Airlines.all.first(where: { $0.icao == icao }) else { continue }
            let km = Geo.distanceKm(here, (lat, lon))
            guard km > 3 else { continue }   // your own plane, seen without its code
            found.append((km, NearbyPlane(hex: h, lat: lat, lon: lon, heading: (a["track"] as? NSNumber)?.doubleValue ?? 0, airline: al.iata, label: "\(al.iata) \(number)"), al.iata, number))
        }
        var out: [NearbyPlane] = []
        for (_, plane, airline, number) in found.sorted(by: { $0.0 < $1.0 }).prefix(6) {
            var plane = plane
            let key = airline + number
            if routes[key] == nil {
                let stops = await KnownRoute.find(airline: airline, number: number)
                routes[key] = stops.count == 2 ? "\(stops[0].iata)-\(stops[1].iata)" : ""
            }
            if let r = routes[key], !r.isEmpty { plane.label = r }
            out.append(plane)
        }
        return out
    }
}
