import Foundation

/// Worldwide airport coordinates and time zones, so real flights to any airport map correctly.
/// Downloads a free public dataset (github.com/mwgg/Airports) once, keeps only airports with
/// IATA codes, and caches that on the phone.
enum AirportDirectory {
    private struct Entry: Codable { let name: String; let city: String; let lat: Double; let lon: Double; let tz: String; var icao: String? }

    private static let source = URL(string: "https://raw.githubusercontent.com/mwgg/Airports/master/airports.json")!
    private static var cacheURL: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("airports-iata-2.json")
    }
    private static var table: [String: Entry]?
    private static var loading: Task<[String: Entry], Never>?

    private static func load() async -> [String: Entry] {
        if let table { return table }
        if let task = loading { return await task.value }
        let task = Task<[String: Entry], Never> {
            if let data = try? Data(contentsOf: cacheURL),
               let cached = try? JSONDecoder().decode([String: Entry].self, from: data) {
                return cached
            }
            guard let (data, _) = try? await URLSession.shared.data(from: source),
                  let raw = try? JSONSerialization.jsonObject(with: data) as? [String: [String: Any]] else { return [:] }
            var out: [String: Entry] = [:]
            for (_, a) in raw {
                guard let iata = (a["iata"] as? String)?.uppercased(), iata.count == 3,
                      let lat = a["lat"] as? Double, let lon = a["lon"] as? Double,
                      let tz = a["tz"] as? String, !tz.isEmpty else { continue }
                out[iata] = Entry(name: a["name"] as? String ?? iata, city: a["city"] as? String ?? iata, lat: lat, lon: lon, tz: tz, icao: a["icao"] as? String)
            }
            if let encoded = try? JSONEncoder().encode(out) { try? encoded.write(to: cacheURL) }
            return out
        }
        loading = task
        let result = await task.value
        if !result.isEmpty { table = result }   // offline: try again next time
        loading = nil
        return result
    }

    /// Any airport in the world by its IATA code.
    static func place(_ iata: String) async -> Place? {
        let code = iata.uppercased()
        if let known = Airports.find(code) { return known }
        return await load()[code].map { Place(iata: code, name: $0.name, city: $0.city, lat: $0.lat, lon: $0.lon, tz: $0.tz) }
    }

    static func icao(_ iata: String) async -> String? { await load()[iata.uppercased()]?.icao }

    /// Airports matching a code, city or name, the built-in major airports first.
    static func search(_ query: String, max: Int = 6) async -> [Place] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard q.count >= 2 else { return [] }
        func fits(_ code: String, _ city: String, _ name: String) -> Bool {
            code.lowercased().hasPrefix(q) || city.lowercased().contains(q) || name.lowercased().contains(q)
        }
        var out = q.count == 3 ? [await place(q)].compactMap { $0 } : []
        out += Airports.all.filter { fits($0.iata, $0.city, $0.name) }
        if out.count < max {
            out += await load().filter { fits($0.key, $0.value.city, $0.value.name) }.sorted { $0.key < $1.key }.prefix(max)
                .map { Place(iata: $0.key, name: $0.value.name, city: $0.value.city, lat: $0.value.lat, lon: $0.value.lon, tz: $0.value.tz) }
        }
        var seen = Set<String>()
        return Array(out.filter { seen.insert($0.iata).inserted }.prefix(max))
    }

    /// Fills in coordinates, time zone and names for airports the built-in list doesn't know.
    static func complete(_ p: Place) async -> Place {
        if let known = Airports.find(p.iata), p.lat == 0, p.lon == 0 { return Place(iata: p.iata, name: p.name, city: p.city, lat: known.lat, lon: known.lon, tz: p.tz) }
        guard p.lat == 0 && p.lon == 0 else { return p }
        guard let e = await load()[p.iata] else { return p }
        return Place(iata: p.iata,
                     name: p.name == p.iata ? e.name : p.name,
                     city: (p.city == p.iata || p.city == p.name) ? e.city : p.city,
                     lat: e.lat, lon: e.lon,
                     tz: TimeZone(identifier: p.tz) == nil || p.tz == TimeZone.current.identifier ? e.tz : p.tz)
    }

    static func complete(_ f: Flight) async -> Flight {
        var f = f
        f.dep = await complete(f.dep)
        f.arr = await complete(f.arr)
        if f.distanceKm == nil || f.distanceKm == 0 { f.distanceKm = Geo.distanceKm(f.dep, f.arr) }
        return f
    }
}
