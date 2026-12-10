import Foundation
import EventKit

// MARK: - Weather (Open-Meteo: free, no key)

struct Weather: Hashable, Codable {
    var temperatureC: Double
    var code: Int
    var isDay: Bool
    var at: Date = .now

    /// " • 3h 5m ago" once the weather is more than an hour old.
    var age: String {
        let s = Date.now.timeIntervalSince(at)
        return s > 3600 ? " • \(Fmt.duration(s)) ago" : ""
    }

    var symbol: String {
        switch code {
        case 0: isDay ? "sun.max.fill" : "moon.stars.fill"
        case 1, 2: isDay ? "cloud.sun.fill" : "cloud.moon.fill"
        case 3: "cloud.fill"
        case 45, 48: "cloud.fog.fill"
        case 51...57: "cloud.drizzle.fill"
        case 61...67, 80...82: "cloud.rain.fill"
        case 71...77, 85, 86: "cloud.snow.fill"
        case 95...99: "cloud.bolt.rain.fill"
        default: "cloud.fill"
        }
    }

    var summary: String {
        switch code {
        case 0: "Clear"
        case 1: "Mostly clear"
        case 2: "Partly cloudy"
        case 3: "Overcast"
        case 45, 48: "Fog"
        case 51...57: "Drizzle"
        case 61...67: "Rain"
        case 71...77: "Snow"
        case 80...82: "Showers"
        case 85, 86: "Snow showers"
        case 95...99: "Thunderstorms"
        default: "Cloudy"
        }
    }

    func temperature(_ unit: DistanceUnit) -> String {
        unit == .mi ? "\(Int((temperatureC * 9 / 5 + 32).rounded()))°F" : "\(Int(temperatureC.rounded()))°C"
    }
}

enum WeatherService {
    private static let key = "weather.v1"
    /// Kept for a day, so it can still be shown (with its age) without a connection.
    @MainActor private static var saved: [String: Weather] = UserDefaults.standard.data(forKey: key)
        .flatMap { try? JSONDecoder().decode([String: Weather].self, from: $0) } ?? [:]

    @MainActor static func current(at p: Place) async -> Weather? {
        let old = saved[p.iata].flatMap { Date.now.timeIntervalSince($0.at) < 24 * 3600 ? $0 : nil }
        if let old, Date.now.timeIntervalSince(old.at) < 30 * 60 { return old }
        let url = URL(string: "https://api.open-meteo.com/v1/forecast?latitude=\(p.lat)&longitude=\(p.lon)&current=temperature_2m,weather_code,is_day")!
        struct R: Decodable { struct C: Decodable { let temperature_2m: Double; let weather_code: Int; let is_day: Int }; let current: C }
        guard let (data, _) = try? await URLSession.shared.data(from: url),
              let r = try? JSONDecoder().decode(R.self, from: data) else { return old }
        let w = Weather(temperatureC: r.current.temperature_2m, code: r.current.weather_code, isDay: r.current.is_day == 1)
        saved = saved.filter { Date.now.timeIntervalSince($0.value.at) < 24 * 3600 }
        saved[p.iata] = w
        UserDefaults.standard.set(try? JSONEncoder().encode(saved), forKey: key)
        return w
    }
}

// MARK: - Inbound plane ("where's my plane?")

enum InboundService {
    private static var cache: [String: Flight?] = [:]

    /// The flight the same aircraft operates before yours. Uses one AeroDataBox lookup when a key is set
    /// (cached per flight, so reopening the page doesn't spend another call).
    static func find(for f: Flight) async -> Flight? {
        if let cached = cache[f.id] { return cached }
        let result = await lookup(f)
        cache[f.id] = result
        return result
    }

    private static func lookup(_ f: Flight) async -> Flight? {
        if f.source == .demo { return demo(for: f) }
        guard f.depSched.timeIntervalSinceNow < 24 * 3600, f.phase() != .landed else { return nil }
        guard let reg = f.aircraftReg?.replacingOccurrences(of: " ", with: ""), !reg.isEmpty,
              let key = Keychain.get(APIKey.aerodatabox), Quota.canSpend(.aerodatabox, manual: true) else { return nil }
        let date = Fmt.localDay(f.depSched, f.dep.timeZone)
        var req = URLRequest(url: URL(string: "https://\(AeroDataBox.host)/flights/reg/\(reg)/\(date)?withLocation=true&dateLocalRole=Both")!)
        req.setValue(key, forHTTPHeaderField: "X-RapidAPI-Key")
        req.setValue(AeroDataBox.host, forHTTPHeaderField: "X-RapidAPI-Host")
        await AeroDataBox.pace.wait()
        guard let (data, resp) = try? await URLSession.shared.data(for: req) else { return nil }
        Quota.recordAeroDataBox(resp)
        guard (resp as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        let legs = AeroDataBox.decodeLegs(data)
        return legs
            .filter { $0.arr.iata == f.dep.iata && $0.arrSched <= f.depSched }
            .max { $0.arrSched < $1.arrSched }
    }

    /// Demo: a believable earlier leg into the departure airport.
    static func demo(for f: Flight) -> Flight? {
        let candidates = Airports.all.filter { $0.iata != f.dep.iata && Geo.distanceKm($0, f.dep) > 500 && Geo.distanceKm($0, f.dep) < 4000 }
        guard !candidates.isEmpty else { return nil }
        let origin = candidates[Int(Demo.hash(f.id)) % candidates.count]
        let block = Demo.blockTime(origin, f.dep)
        let arrive = f.depSched.addingTimeInterval(-95 * 60)
        var inbound = Demo.build(f.airline, String((Int(f.number) ?? 100) + 1), origin, f.dep, dep: arrive.addingTimeInterval(-block))
        inbound.aircraftReg = f.aircraftReg
        inbound.aircraftModel = f.aircraftModel
        return inbound
    }
}

// MARK: - Calendar

enum CalendarExport {
    enum Result { case added, denied, failed }

    static func add(_ f: Flight) async -> Result {
        let store = EKEventStore()
        guard (try? await store.requestWriteOnlyAccessToEvents()) == true else { return .denied }
        let e = EKEvent(eventStore: store)
        e.title = "✈︎ \(f.code) \(f.dep.iata) → \(f.arr.iata)"
        e.startDate = f.depSched
        e.endDate = f.arrSched
        e.timeZone = f.dep.timeZone
        e.location = "\(f.dep.name) Airport"
        e.notes = [
            "\(f.airlineName) \(f.code)",
            "Departs \(Fmt.time(f.depSched, f.dep.timeZone)) \(f.dep.city)" + (f.depTerminal.map { " · Terminal \($0)" } ?? ""),
            "Arrives \(Fmt.time(f.arrSched, f.arr.timeZone)) \(f.arr.city)",
            f.seat.map { "Seat \($0)" }, f.booking.map { "Booking \($0)" },
        ].compactMap { $0 }.joined(separator: "\n")
        e.addAlarm(EKAlarm(relativeOffset: -3 * 3600))
        e.calendar = store.defaultCalendarForNewEvents
        do { try store.save(e, span: .thisEvent); return .added } catch { return .failed }
    }
}

// MARK: - Share links: windowseat://add?flight=QF11&date=2026-12-10

enum FlightLink {
    static func url(for f: Flight) -> URL {
        var c = URLComponents()
        c.scheme = "windowseat"
        c.host = "add"
        c.queryItems = [URLQueryItem(name: "flight", value: f.compactCode),
                        URLQueryItem(name: "date", value: Fmt.localDay(f.depSched, f.dep.timeZone)),
                        URLQueryItem(name: "from", value: f.dep.iata)]
        return c.url!
    }

    /// Parses a share link into (airline, number, date, from).
    static func parse(_ url: URL) -> (airline: String, number: String, date: String, from: String?)? {
        guard url.scheme == "windowseat", url.host == "add",
              let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems,
              let flight = items.first(where: { $0.name == "flight" })?.value,
              let date = items.first(where: { $0.name == "date" })?.value,
              let p = Airlines.parseFlightNumber(flight) else { return nil }
        return (p.airline, p.number, date, items.first(where: { $0.name == "from" })?.value)
    }
}
