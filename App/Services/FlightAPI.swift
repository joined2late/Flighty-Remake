import Foundation

enum FlightAPIError: LocalizedError {
    case noKey(DataSource)
    case quota(DataSource)
    case badKey(DataSource)
    case rateLimited(DataSource)
    case http(Int)
    case provider(String)
    case needsHTTP

    /// True when another provider may still answer.
    var canSwitch: Bool {
        switch self {
        case .noKey, .quota, .badKey, .rateLimited, .http: true
        case .provider, .needsHTTP: false
        }
    }

    var errorDescription: String? {
        switch self {
        case .noKey: "Add a free flight data key to look up real flights."
        case .quota(let s): "\(s.label) free limit reached. Add a backup key to carry on now."
        case .badKey(let s): "\(s.label) rejected the API key. Check the key, and that its free plan is active."
        case .rateLimited(let s): "\(s.label) is rate limiting requests. Try again in a minute."
        case .http(let code): "Flight lookup failed (HTTP \(code))."
        case .provider(let msg): msg
        case .needsHTTP: "AviationStack refused a secure connection."
        }
    }
}

/// A list whose items are read one by one, so one odd flight is skipped instead of failing the whole answer.
struct Lossy<T: Decodable>: Decodable {
    private struct Maybe: Decodable {
        let value: T?
        init(from decoder: Decoder) throws { value = try? T(from: decoder) }
    }
    let items: [T]
    init(from decoder: Decoder) throws { items = try [Maybe](from: decoder).compactMap(\.value) }
}

/// Parses dates from the APIs.
enum APIDate {
    private static let iso: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    /// "2026-12-08 22:50Z" or "2026-12-08T22:50:00+00:00"
    static func utc(_ s: String?) -> Date? {
        guard var s, !s.isEmpty else { return nil }
        s = s.replacingOccurrences(of: " ", with: "T")
        if s.hasSuffix("Z"), s.count == 17 { s = String(s.dropLast()) + ":00Z" } // 2026-12-08T22:50Z
        return iso.date(from: s)
    }

    /// AviationStack labels local airport times as "+00:00"; read the wall-clock time in the airport's zone.
    static func wallClock(_ s: String?, tz: TimeZone) -> Date? {
        guard let s, s.count >= 19 else { return nil }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = tz
        f.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        return f.date(from: String(s.prefix(19)))
    }
}

private func makePlace(iata: String?, name: String?, city: String?, lat: Double?, lon: Double?, tz: String?) -> Place {
    let code = (iata ?? "???").uppercased()
    let known = Airports.find(code)
    return Place(iata: code,
                 name: name ?? known?.name ?? code,
                 city: city ?? known?.city ?? name ?? code,
                 lat: lat ?? known?.lat ?? 0,
                 lon: lon ?? known?.lon ?? 0,
                 tz: tz ?? known?.tz ?? TimeZone.current.identifier)
}

private func flightId(_ airline: String, _ number: String, _ dep: Place, _ depSched: Date) -> String {
    "\(airline)\(number)-\(Fmt.localDay(depSched, dep.timeZone))-\(dep.iata)"
}

// MARK: - AviationStack (free plan: 100 calls/month, current flights only)

enum AviationStack {
    struct Response: Decodable { let data: Lossy<Item>?; let error: APIErr? }
    struct APIErr: Decodable {
        let code: String?; let message: String?
        private enum Keys: String, CodingKey { case code, message }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: Keys.self)
            code = (try? c.decode(String.self, forKey: .code)) ?? (try? c.decode(Int.self, forKey: .code)).map(String.init)
            message = try? c.decode(String.self, forKey: .message)
        }
    }
    struct Item: Decodable {
        let flight_date: String?
        let flight_status: String?
        let departure: Side
        let arrival: Side
        let airline: Al?
        let flight: Fl?
        let aircraft: Ac?
        let live: Live?
    }
    struct Side: Decodable {
        let airport: String?; let timezone: String?; let iata: String?
        let terminal: String?; let gate: String?; let baggage: String?
        let delay: Int?
        let scheduled: String?; let estimated: String?; let actual: String?
        let estimated_runway: String?; let actual_runway: String?
    }
    struct Al: Decodable { let name: String?; let iata: String? }
    struct Fl: Decodable { let number: String?; let iata: String? }
    struct Ac: Decodable { let registration: String?; let iata: String?; let icao24: String? }
    struct Live: Decodable {
        let updated: String?; let latitude: Double?; let longitude: Double?
        let altitude: Double?; let direction: Double?; let speed_horizontal: Double?; let is_ground: Bool?
    }

    static func search(airline: String, number: String) async throws -> [Flight] {
        guard let key = Keychain.get(APIKey.aviationstack) else { throw FlightAPIError.noKey(.aviationstack) }
        do {
            return try await request(airline: airline, number: number, key: key, scheme: "https")
        } catch FlightAPIError.needsHTTP {
            // Older free keys only allow plain HTTP.
            return try await request(airline: airline, number: number, key: key, scheme: "http")
        }
    }

    private static func request(airline: String, number: String, key: String, scheme: String) async throws -> [Flight] {
        var c = URLComponents(string: "\(scheme)://api.aviationstack.com/v1/flights")!
        c.queryItems = [URLQueryItem(name: "access_key", value: key),
                        URLQueryItem(name: "flight_iata", value: "\(airline)\(number)"),
                        URLQueryItem(name: "limit", value: "10")]
        let (data, resp) = try await URLSession.shared.data(from: c.url!)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        let decoded = try? JSONDecoder().decode(Response.self, from: data)
        if let err = decoded?.error {
            switch err.code {
            case "invalid_access_key", "missing_access_key", "inactive_user": throw FlightAPIError.badKey(.aviationstack)
            case "usage_limit_reached": APISpace.aviationstack.markFull(); throw FlightAPIError.quota(.aviationstack)
            case "https_access_restricted" where scheme == "https": throw FlightAPIError.needsHTTP
            case "rate_limit_reached": throw FlightAPIError.rateLimited(.aviationstack)
            default: throw FlightAPIError.provider(err.message ?? "AviationStack error")
            }
        }
        guard code == 200, let items = decoded?.data?.items else { throw FlightAPIError.http(code) }
        APISpace.aviationstack.add(1)
        return items.compactMap { map($0, airline: airline, number: number) }
    }

    private static func latest(_ a: Date?, _ b: Date?) -> Date? {
        switch (a, b) {
        case let (x?, y?): return max(x, y)
        default: return a ?? b
        }
    }

    private static func map(_ i: Item, airline: String, number: String) -> Flight? {
        let dep = makePlace(iata: i.departure.iata, name: i.departure.airport, city: nil, lat: nil, lon: nil, tz: i.departure.timezone)
        let arr = makePlace(iata: i.arrival.iata, name: i.arrival.airport, city: nil, lat: nil, lon: nil, tz: i.arrival.timezone)
        guard let depSched = APIDate.wallClock(i.departure.scheduled, tz: dep.timeZone),
              let arrSched = APIDate.wallClock(i.arrival.scheduled, tz: arr.timeZone) else { return nil }
        let status: FlightStatus = switch i.flight_status ?? "" {
        case "scheduled": .scheduled
        case "active": .enroute
        case "landed": .landed
        case "cancelled": .cancelled
        case "diverted", "incident": .diverted
        default: .unknown
        }
        var live: LivePosition?
        if let l = i.live, let lat = l.latitude, let lon = l.longitude, l.is_ground != true {
            live = LivePosition(lat: lat, lon: lon, altitudeFt: l.altitude.map { $0 * 3.28084 },
                                speedKt: l.speed_horizontal.map { $0 * 0.539957 }, heading: l.direction,
                                updated: APIDate.utc(l.updated) ?? .now, source: "aviationstack")
        }
        // AviationStack often fills "estimated" with the scheduled time; the reported delay is more reliable.
        let depEst = latest(APIDate.wallClock(i.departure.estimated, tz: dep.timeZone),
                            i.departure.delay.map { depSched.addingTimeInterval(Double($0) * 60) })
        return Flight(
            id: flightId(airline, number, dep, depSched), airline: airline, number: number, dep: dep, arr: arr,
            depSched: depSched, depEst: depEst,
            depActual: APIDate.wallClock(i.departure.actual ?? i.departure.actual_runway, tz: dep.timeZone),
            arrSched: arrSched,
            arrEst: latest(APIDate.wallClock(i.arrival.estimated ?? i.arrival.estimated_runway, tz: arr.timeZone),
                           i.arrival.delay.map { arrSched.addingTimeInterval(Double($0) * 60) }),
            arrActual: APIDate.wallClock(i.arrival.actual ?? i.arrival.actual_runway, tz: arr.timeZone),
            depTerminal: i.departure.terminal, depGate: i.departure.gate,
            arrTerminal: i.arrival.terminal, arrGate: i.arrival.gate, baggage: i.arrival.baggage,
            aircraftModel: i.aircraft?.iata, aircraftReg: i.aircraft?.registration, icao24: i.aircraft?.icao24?.lowercased(),
            apiStatus: status, live: live, distanceKm: nil,
            source: .aviationstack, updatedAt: .now)
    }
}

// MARK: - AeroDataBox (RapidAPI; schedules for any date, gates, delays, aircraft)

enum AeroDataBox {
    static let host = "aerodatabox.p.rapidapi.com"

    struct Item: Decodable {
        let number: String?
        let status: String?
        let airline: Al?
        let departure: Side
        let arrival: Side
        let aircraft: Ac?
        let location: Loc?
        let greatCircleDistance: Dist?
    }
    struct Side: Decodable {
        let airport: Ap?
        let scheduledTime: T?; let revisedTime: T?; let predictedTime: T?; let runwayTime: T?
        let terminal: String?; let gate: String?; let baggageBelt: String?
    }
    struct Ap: Decodable {
        let iata: String?; let name: String?; let shortName: String?; let municipalityName: String?
        let location: LL?; let timeZone: String?
    }
    struct LL: Decodable { let lat: Double?; let lon: Double? }
    struct Al: Decodable { let iata: String?; let name: String? }
    struct T: Decodable { let utc: String?; let local: String? }
    struct Ac: Decodable { let reg: String?; let modeS: String?; let model: String? }
    struct Loc: Decodable {
        let lat: Double?; let lon: Double?; let reportedAtUtc: String?
        let altitude: Feet?; let groundSpeed: Kt?; let trueTrack: Deg?
    }
    struct Feet: Decodable { let feet: Double? }
    struct Kt: Decodable { let kt: Double? }
    struct Deg: Decodable { let deg: Double? }
    struct Dist: Decodable { let km: Double? }

    private static let marketBase = "https://prod.api.market/api/v1/aedbx/aerodatabox"

    /// Sends one request with the first key that still has enough left. A key that turns out to be used up or
    /// rejected hands over to the next one. Nil when there is no data.
    static func fetch(_ path: String, cost: Int) async throws -> Data? {
        let spaces = Quota.spaces(.aerodatabox)
        guard !spaces.isEmpty else {
            if FlightService.hasKey(.airlabs) || FlightService.hasKey(.aviationstack) { throw FlightAPIError.provider("This needs a free AeroDataBox key.") }
            throw FlightAPIError.noKey(.aerodatabox)
        }
        var last = FlightAPIError.quota(.aerodatabox)
        for space in spaces where space.remaining >= cost {
            guard let key = space.key else { continue }
            var req = URLRequest(url: URL(string: (space == .market ? marketBase : "https://\(host)") + path)!)
            if space == .market {
                req.setValue(key, forHTTPHeaderField: "x-api-market-key")
            } else {
                req.setValue(key, forHTTPHeaderField: "X-RapidAPI-Key")
                req.setValue(host, forHTTPHeaderField: "X-RapidAPI-Host")
            }
            await pace.wait()
            let (data, resp) = try await URLSession.shared.data(for: req)
            do { return try accept(resp, data, cost: cost, space: space) && !data.isEmpty ? data : nil } catch FlightAPIError.quota(let s) {
                last = .quota(s)
            } catch FlightAPIError.badKey(let s) {
                last = .badKey(s)
            }
        }
        throw last
    }

    /// All legs of a flight number on a local departure date ("yyyy-MM-dd").
    static func search(airline: String, number: String, date: String) async throws -> [Flight] {
        guard let data = try await fetch("/flights/number/\(airline)\(number)/\(date)?withAircraftImage=false&withLocation=true&dateLocalRole=Departure", cost: 2) else { return [] }
        guard let items = try? JSONDecoder().decode(Lossy<Item>.self, from: data).items else {
            throw FlightAPIError.provider("AeroDataBox sent an answer the app can't read. Try again later.")
        }
        return items.compactMap { map($0, airline: airline, number: number) }
    }

    /// Counts the units and turns errors into words. False when there is no data for this request.
    private static func accept(_ resp: URLResponse, _ data: Data, cost: Int, space: APISpace) throws -> Bool {
        let http = resp as? HTTPURLResponse
        let code = http?.statusCode ?? 0
        let message = ((try? JSONSerialization.jsonObject(with: data)) as? [String: Any])?["message"] as? String
        func count() {
            space.add(cost)
            // The provider's own number wins, because the same key may also be used in the browser.
            if space == .rapid, let left = http?.value(forHTTPHeaderField: "x-ratelimit-api-units-remaining").flatMap({ Int($0) }) { space.setUsed(space.limit - left) }
        }
        switch code {
        case 200: count(); return true
        case 204, 404: count(); return false
        case 400: throw FlightAPIError.provider(message.map { "AeroDataBox: \($0)" } ?? "AeroDataBox has no flights for this date.")
        case 402: space.markFull(); throw FlightAPIError.quota(.aerodatabox)
        case 401, 403: throw FlightAPIError.badKey(.aerodatabox)
        case 429:
            // The same code means "too fast" and "used up"; only the text tells them apart.
            let m = (message ?? "").lowercased()
            if !m.contains("per second"), ["month", "quota", "units"].contains(where: { m.contains($0) }) {
                space.markFull()
                throw FlightAPIError.quota(.aerodatabox)
            }
            throw FlightAPIError.rateLimited(.aerodatabox)
        default: throw FlightAPIError.http(code)
        }
    }

    /// Decodes legs whose airline and number come from the response (e.g. a by-registration search).
    static func decodeLegs(_ data: Data) -> [Flight] {
        guard let items = try? JSONDecoder().decode(Lossy<Item>.self, from: data).items else { return [] }
        return items.compactMap { i in
            let parsed = i.number.flatMap { Airlines.parseFlightNumber($0) }
            let airline = parsed?.airline ?? i.airline?.iata ?? "??"
            return map(i, airline: airline, number: parsed?.number ?? "")
        }
    }

    /// Any other AeroDataBox request, as plain JSON. Returns nil when it has no data. Counts `cost` units.
    static func get(_ path: String, cost: Int) async throws -> Any? {
        guard let data = try await fetch(path, cost: cost) else { return nil }
        return try JSONSerialization.jsonObject(with: data)
    }

    /// The free plan allows one request a second, so requests wait their turn.
    static let pace = Pace()

    private static var listings: [String: [Flight]] = [:]
    /// What a route search costs: two half-day listings.
    static let routeCost = 4

    /// Every departure from one airport to another on a local date. Looked up once per airport and day.
    static func route(from: Place, to: Place, date: String) async throws -> [Flight] {
        let key = "\(from.iata)-\(date)"
        if listings[key] == nil {
            var all: [Flight] = []
            for half in [("00:00", "11:59"), ("12:00", "23:59")] {
                let path = "/flights/airports/iata/\(from.iata)/\(date)T\(half.0)/\(date)T\(half.1)?direction=Departure&withLeg=true&withCancelled=true&withCodeshared=false&withCargo=false&withPrivate=false"
                guard let json = try await get(path, cost: 2) as? [String: Any], let list = json["departures"] as? [[String: Any]] else { continue }
                // Listings leave out the airport they are for.
                let filled = list.map { x -> [String: Any] in
                    var x = x
                    var d = x["departure"] as? [String: Any] ?? [:]
                    if (d["airport"] as? [String: Any])?["iata"] == nil {
                        d["airport"] = ["iata": from.iata, "name": from.name, "municipalityName": from.city, "timeZone": from.tz,
                                        "location": ["lat": from.lat, "lon": from.lon]] as [String: Any]
                    }
                    x["departure"] = d
                    return x
                }
                all += decodeLegs((try? JSONSerialization.data(withJSONObject: filled)) ?? Data())
            }
            listings[key] = all
        }
        var seen = Set<String>()
        let found = (listings[key] ?? []).filter { $0.arr.iata == to.iata && seen.insert($0.id).inserted }
        return await FlightService.completeAirports(found).sorted { $0.depSched < $1.depSched }
    }

    private static func place(_ s: Side) -> Place {
        makePlace(iata: s.airport?.iata, name: s.airport?.shortName ?? s.airport?.name, city: s.airport?.municipalityName,
                  lat: s.airport?.location?.lat, lon: s.airport?.location?.lon, tz: s.airport?.timeZone)
    }

    private static func map(_ i: Item, airline: String, number: String) -> Flight? {
        let dep = place(i.departure), arr = place(i.arrival)
        guard let depSched = APIDate.utc(i.departure.scheduledTime?.utc) else { return nil }
        let arrSched = APIDate.utc(i.arrival.scheduledTime?.utc) 
            // No arrival time from the airport: the usual time for this distance.
            ?? depSched.addingTimeInterval((i.greatCircleDistance?.km ?? Geo.distanceKm(dep, arr)) / 830 * 3600 + 35 * 60)
        let status: FlightStatus = switch (i.status ?? "").lowercased() {
        case "expected", "delayed": .scheduled
        case "checkin": .checkin
        case "boarding": .boarding
        case "gateclosed": .gateClosed
        case "departed": .departed
        case "enroute": .enroute
        case "approaching": .approaching
        case "arrived": .arrived
        case "landed": .landed
        case "canceled", "canceleduncertain": .cancelled
        case "diverted": .diverted
        default: .unknown
        }
        let landed = status == .landed || status == .arrived
        let departed = landed || [.departed, .enroute, .approaching].contains(status)
        // Only a real update from the airline or airport moves the times. AeroDataBox's own forecast (predictedTime)
        // only shows in the Detailed Timetable, or a flight a week away would look late.
        let depRev = APIDate.utc(i.departure.revisedTime?.utc)
        let arrRev = APIDate.utc(i.arrival.revisedTime?.utc)
        var live: LivePosition?
        if let l = i.location, let lat = l.lat, let lon = l.lon {
            live = LivePosition(lat: lat, lon: lon, altitudeFt: l.altitude?.feet, speedKt: l.groundSpeed?.kt,
                                heading: l.trueTrack?.deg, updated: APIDate.utc(l.reportedAtUtc) ?? .now, source: "aerodatabox")
        }
        return Flight(
            id: flightId(airline, number, dep, depSched), airline: airline, number: number, dep: dep, arr: arr,
            depSched: depSched, depEst: depRev,
            depActual: departed ? (depRev ?? APIDate.utc(i.departure.runwayTime?.utc)) : nil,
            arrSched: arrSched, arrEst: arrRev,
            arrActual: landed ? (arrRev ?? APIDate.utc(i.arrival.runwayTime?.utc)) : nil,
            depTerminal: i.departure.terminal, depGate: i.departure.gate,
            arrTerminal: i.arrival.terminal, arrGate: i.arrival.gate, baggage: i.arrival.baggageBelt,
            aircraftModel: i.aircraft?.model, aircraftReg: i.aircraft?.reg, icao24: i.aircraft?.modeS?.lowercased(),
            apiStatus: status, live: live, distanceKm: i.greatCircleDistance?.km,
            source: .aerodatabox, updatedAt: .now,
            takeOff: departed ? APIDate.utc(i.departure.runwayTime?.utc) : nil,
            landing: landed ? APIDate.utc(i.arrival.runwayTime?.utc) : nil,
            depPredicted: APIDate.utc(i.departure.predictedTime?.utc), arrPredicted: APIDate.utc(i.arrival.predictedTime?.utc))
    }
}

// MARK: - OpenSky (free live ADS-B positions; anonymous works, an API client raises limits)

enum OpenSky {
    /// Cached access token. Guarded by a lock: refreshes for several flights can run at once.
    private static var cached: (value: String, expires: Date)?
    private static let lock = NSLock()
    private static var token: (value: String, expires: Date)? {
        get { lock.lock(); defer { lock.unlock() }; return cached }
        set { lock.lock(); cached = newValue; lock.unlock() }
    }

    private static func bearer() async -> String? {
        guard let id = Keychain.get(APIKey.openskyId), let secret = Keychain.get(APIKey.openskySecret) else { return nil }
        if let t = token, t.expires > .now.addingTimeInterval(30) { return t.value }
        var req = URLRequest(url: URL(string: "https://auth.opensky-network.org/auth/realms/opensky-network/protocol/openid-connect/token")!)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        let body = "grant_type=client_credentials&client_id=\(id.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "")&client_secret=\(secret.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "")"
        req.httpBody = Data(body.utf8)
        struct Tok: Decodable { let access_token: String; let expires_in: Double }
        guard let (data, _) = try? await URLSession.shared.data(for: req),
              let t = try? JSONDecoder().decode(Tok.self, from: data) else { return nil }
        token = (t.access_token, .now.addingTimeInterval(t.expires_in))
        return t.access_token
    }

    static func position(icao24: String) async -> LivePosition? {
        guard let url = URL(string: "https://opensky-network.org/api/states/all?icao24=\(icao24.lowercased())") else { return nil }
        var req = URLRequest(url: url)
        if let b = await bearer() { req.setValue("Bearer \(b)", forHTTPHeaderField: "Authorization") }
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let states = json["states"] as? [[Any]], let s = states.first, s.count > 10 else { return nil }
        guard let lon = s[5] as? Double, let lat = s[6] as? Double else { return nil }
        if (s[8] as? Bool) == true { return nil } // on the ground
        let contact = (s[4] as? Double) ?? (json["time"] as? Double) ?? Date.now.timeIntervalSince1970
        return LivePosition(lat: lat, lon: lon,
                            altitudeFt: (s[7] as? Double).map { $0 * 3.28084 },
                            speedKt: (s[9] as? Double).map { $0 * 1.94384 },
                            heading: s[10] as? Double,
                            updated: Date(timeIntervalSince1970: contact), source: "opensky")
    }
}

// MARK: - adsb.fi (free live ADS-B positions, no key; personal use)

/// Where a plane is right now, from its radio callsign or its hex address. Also says which aircraft it is.
enum ADSB {
    struct Plane {
        var position: LivePosition
        var hex: String?
        var registration: String?
        var model: String?
    }

    static func find(hex: String) async -> Plane? { await fetch("hex/\(hex.lowercased())") }

    /// "QF 1" broadcasts as "QFA1": the airline's ICAO code and the number.
    static func find(airline: String, number: String) async -> Plane? {
        let icao = Airlines.find(airline).icao
        guard icao.count == 3, icao.allSatisfy(\.isLetter), !number.isEmpty else { return nil }
        return await fetch("callsign/\(icao)\(number)")
    }

    /// Every plane around a point, as the service sends them.
    static func around(_ url: URL) async -> [[String: Any]]? {
        await pace.wait()
        guard let (data, resp) = try? await URLSession.shared.data(from: url), (resp as? HTTPURLResponse)?.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return json["ac"] as? [[String: Any]] ?? json["aircraft"] as? [[String: Any]]
    }

    private static func fetch(_ path: String) async -> Plane? {
        await pace.wait()
        guard let url = URL(string: "https://opendata.adsb.fi/api/v2/\(path)"),
              let (data, resp) = try? await URLSession.shared.data(from: url),
              (resp as? HTTPURLResponse)?.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let planes = json["ac"] as? [[String: Any]] else { return nil }
        // "alt_baro" is a number in the air and the word "ground" on the ground.
        guard let a = planes.first(where: { $0["lat"] is NSNumber && $0["lon"] is NSNumber && !($0["alt_baro"] is String) }),
              let lat = (a["lat"] as? NSNumber)?.doubleValue, let lon = (a["lon"] as? NSNumber)?.doubleValue else { return nil }
        let age = (a["seen_pos"] as? NSNumber)?.doubleValue ?? 0
        let position = LivePosition(lat: lat, lon: lon,
                                    altitudeFt: (a["alt_baro"] as? NSNumber)?.doubleValue,
                                    speedKt: (a["gs"] as? NSNumber)?.doubleValue,
                                    heading: (a["track"] as? NSNumber)?.doubleValue,
                                    updated: Date.now.addingTimeInterval(-age), source: "adsb.fi")
        // "AIRBUS A-380-800" -> "Airbus A380-800"
        let model = (a["desc"] as? String).map { $0.capitalized.replacingOccurrences(of: "A-3", with: "A3") }
        return Plane(position: position, hex: a["hex"] as? String, registration: a["r"] as? String, model: model)
    }

    /// adsb.fi allows one request a second.
    private static let pace = Pace()
}

/// Spaces requests out to one a second.
actor Pace {
    private var next = Date.distantPast
    func wait() async {
        let start = max(.now, next)
        next = start.addingTimeInterval(1.1)
        let delay = start.timeIntervalSinceNow
        if delay > 0 { try? await Task.sleep(for: .seconds(delay)) }
    }
}

// MARK: - adsb.lol standing data (real routes of flight numbers, no key, no times)

enum KnownRoute {
    /// The airports a flight number flies between, in order. Empty when unknown.
    static func find(airline: String, number: String) async -> [Place] {
        let icao = Airlines.find(airline).icao
        guard icao.count == 3, icao.allSatisfy(\.isLetter) else { return [] }
        struct R: Decodable {
            struct A: Decodable { let iata: String?; let name: String?; let location: String?; let lat: Double?; let lon: Double? }
            let _airports: [A]?
        }
        guard let url = URL(string: "https://vrs-standing-data.adsb.lol/routes/\(icao.prefix(2))/\(icao)\(number).json"),
              let (data, resp) = try? await URLSession.shared.data(from: url),
              (resp as? HTTPURLResponse)?.statusCode == 200,
              let r = try? JSONDecoder().decode(R.self, from: data) else { return [] }
        return (r._airports ?? []).compactMap { a in
            guard let code = a.iata, code.count == 3 else { return nil }
            return Airports.find(code) ?? makePlace(iata: code, name: a.name, city: a.location, lat: a.lat, lon: a.lon, tz: nil)
        }
    }
}

// MARK: - AirLabs (free plan; the current flight of a flight number)

enum AirLabs {
    static func search(airline: String, number: String) async throws -> [Flight] {
        guard let key = APISpace.airlabs.key else { throw FlightAPIError.noKey(.airlabs) }
        var c = URLComponents(string: "https://airlabs.co/api/v9/flight")!
        c.queryItems = [URLQueryItem(name: "flight_iata", value: "\(airline)\(number)"), URLQueryItem(name: "api_key", value: key)]
        let (data, resp) = try await URLSession.shared.data(from: c.url!)
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        if let error = json?["error"] as? [String: Any] {
            let code = ((error["code"] as? String) ?? "").lowercased()
            if code.contains("api_key") { throw FlightAPIError.badKey(.airlabs) }
            if code.contains("minute") || code.contains("hour") { throw FlightAPIError.rateLimited(.airlabs) }
            if code.contains("limit") { APISpace.airlabs.markFull(); throw FlightAPIError.quota(.airlabs) }
            APISpace.airlabs.add(1)
            if code.contains("no_data") || code.contains("not_found") { return [] }
            throw FlightAPIError.provider("AirLabs: \((error["message"] as? String) ?? "lookup failed").")
        }
        guard let x = json?["response"] as? [String: Any] else { throw FlightAPIError.http((resp as? HTTPURLResponse)?.statusCode ?? 0) }
        APISpace.airlabs.add(1)
        return await map(x, airline: airline, number: number).map { [$0] } ?? []
    }

    static func map(_ x: [String: Any], airline: String, number flightNumber: String) async -> Flight? {
        func text(_ k: String) -> String? { (x[k] as? String)?.nilIfEmpty ?? (x[k] as? NSNumber)?.stringValue }
        func number(_ k: String) -> Double? { (x[k] as? NSNumber)?.doubleValue ?? (x[k] as? String).flatMap { Double($0) } }
        guard let d = text("dep_iata"), let a = text("arr_iata"),
              let dep = await AirportDirectory.place(d), let arr = await AirportDirectory.place(a) else { return nil }
        /// Times come as a Unix time, or as local airport time without seconds.
        func time(_ k: String, _ tz: TimeZone) -> Date? {
            if let t = number(k + "_ts"), t > 0 { return Date(timeIntervalSince1970: t) }
            return text(k).flatMap { APIDate.wallClock($0.replacingOccurrences(of: " ", with: "T") + ($0.count == 16 ? ":00" : ""), tz: tz) }
        }
        guard let depSched = time("dep_time", dep.timeZone),
              let arrSched = time("arr_time", arr.timeZone) ?? number("duration").map({ depSched.addingTimeInterval($0 * 60) }) else { return nil }
        let status: FlightStatus = switch text("status") ?? "" {
        case "scheduled": .scheduled
        case "en-route", "active": .enroute
        case "landed": .landed
        case "cancelled": .cancelled
        default: .unknown
        }
        var live: LivePosition?
        if status == .enroute, let lat = number("lat"), let lon = number("lng") {
            live = LivePosition(lat: lat, lon: lon, altitudeFt: number("alt").map { $0 * 3.28084 }, speedKt: number("speed").map { $0 * 0.539957 },
                                heading: number("dir"), updated: number("updated").map { Date(timeIntervalSince1970: $0) } ?? .now, source: "airlabs")
        }
        return Flight(
            id: flightId(airline, flightNumber, dep, depSched), airline: airline, number: flightNumber, dep: dep, arr: arr,
            depSched: depSched, depEst: time("dep_estimated", dep.timeZone) ?? number("dep_delayed").map { depSched.addingTimeInterval($0 * 60) },
            depActual: time("dep_actual", dep.timeZone),
            arrSched: arrSched, arrEst: time("arr_estimated", arr.timeZone) ?? number("arr_delayed").map { arrSched.addingTimeInterval($0 * 60) },
            arrActual: time("arr_actual", arr.timeZone),
            depTerminal: text("dep_terminal"), depGate: text("dep_gate"), arrTerminal: text("arr_terminal"), arrGate: text("arr_gate"), baggage: text("arr_baggage"),
            aircraftModel: text("model") ?? text("aircraft_icao"), aircraftReg: text("reg_number"), icao24: text("hex")?.lowercased(),
            apiStatus: status, live: live, distanceKm: nil, source: .airlabs, updatedAt: .now)
    }
}
