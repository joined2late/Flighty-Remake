import Foundation

/// Worldwide airport coordinates and time zones, so real flights to any airport map correctly.
/// The list comes with the app (web/public/airports.json, built from github.com/mwgg/Airports), so it works offline.
enum AirportDirectory {
    private struct Entry { let name: String; let city: String; let lat: Double; let lon: Double; let tz: String; let icao: String? }

    /// Read once, off the main thread. Each row is [iata, name, city, country, lat, lon, tz, icao].
    private static let table = Task.detached(priority: .userInitiated) { () -> [String: Entry] in
        guard let url = Bundle.main.url(forResource: "airports", withExtension: "json"), let data = try? Data(contentsOf: url),
              let rows = try? JSONSerialization.jsonObject(with: data) as? [[Any]] else { return [:] }
        var out: [String: Entry] = [:], lands: [String: String] = [:]
        for r in rows where r.count >= 8 {
            guard let iata = r[0] as? String, let name = r[1] as? String, let city = r[2] as? String,
                  let lat = r[4] as? Double, let lon = r[5] as? Double, let tz = r[6] as? String else { continue }
            let icao = r[7] as? String
            if let land = r[3] as? String, land.count == 2 { lands[iata] = land }
            out[iata] = Entry(name: name, city: city.isEmpty ? name : city, lat: lat, lon: lon, tz: tz, icao: icao?.isEmpty == false ? icao : nil)
        }
        let found = lands
        await MainActor.run { AirportDirectory.countries = found }
        return out
    }

    /// Country code of every airport, once the list has been read.
    nonisolated(unsafe) static var countries: [String: String] = [:]

    /// Reads the list ahead of its first use.
    static func warmUp() { Task { _ = await load() } }

    private static func load() async -> [String: Entry] { await table.value }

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
        if p.lat != 0 || p.lon != 0 {
            // A missing time zone is read as this phone's own; the list knows the real one.
            guard p.tz == TimeZone.current.identifier, let e = await load()[p.iata], e.tz != p.tz else { return p }
            var p = p
            p.tz = e.tz
            return p
        }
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
