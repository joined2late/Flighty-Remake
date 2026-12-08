import Foundation

enum FlightAPIError: LocalizedError {
    case noKey(DataSource)
    case quota(DataSource)
    case badKey(DataSource)
    case rateLimited(DataSource)
    case http(Int)
    case provider(String)

    var errorDescription: String? {
        switch self {
        case .noKey(let s): "Add your \(s.label) key in Settings."
        case .quota(let s): "\(s.label) monthly limit reached. Switch source in Settings or wait until next month."
        case .badKey(let s): "\(s.label) rejected the API key. Check it in Settings."
        case .rateLimited(let s): "\(s.label) is rate limiting requests. Try again in a minute."
        case .http(let code): "Flight lookup failed (HTTP \(code))."
        case .provider(let msg): msg
        }
    }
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

// MARK: - AviationStack (free plan: HTTP only, 100 calls/month, current flights only)

enum AviationStack {
    struct Response: Decodable { let data: [Item]?; let error: APIErr? }
    struct APIErr: Decodable { let code: String?; let message: String? }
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
        var c = URLComponents(string: "http://api.aviationstack.com/v1/flights")!
        c.queryItems = [URLQueryItem(name: "access_key", value: key),
                        URLQueryItem(name: "flight_iata", value: "\(airline)\(number)"),
                        URLQueryItem(name: "limit", value: "10")]
        let (data, resp) = try await URLSession.shared.data(from: c.url!)
        Quota.record(.aviationstack)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        let decoded = try? JSONDecoder().decode(Response.self, from: data)
        if let err = decoded?.error {
            switch err.code {
            case "invalid_access_key", "missing_access_key", "inactive_user": throw FlightAPIError.badKey(.aviationstack)
            case "usage_limit_reached": Quota.set(.aviationstack, used: Quota.limit(.aviationstack)); throw FlightAPIError.quota(.aviationstack)
            case "rate_limit_reached": throw FlightAPIError.rateLimited(.aviationstack)
            default: throw FlightAPIError.provider(err.message ?? "AviationStack error")
            }
        }
        guard code == 200, let items = decoded?.data else { throw FlightAPIError.http(code) }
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

    /// All legs of a flight number on a local departure date ("yyyy-MM-dd").
    static func search(airline: String, number: String, date: String) async throws -> [Flight] {
        guard let key = Keychain.get(APIKey.aerodatabox) else { throw FlightAPIError.noKey(.aerodatabox) }
        let url = URL(string: "https://\(host)/flights/number/\(airline)\(number)/\(date)?withAircraftImage=false&withLocation=true&dateLocalRole=Departure")!
        var req = URLRequest(url: url)
        req.setValue(key, forHTTPHeaderField: "X-RapidAPI-Key")
        req.setValue(host, forHTTPHeaderField: "X-RapidAPI-Host")
        let (data, resp) = try await URLSession.shared.data(for: req)
        Quota.record(.aerodatabox)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        switch code {
        case 200: break
        case 204, 404: return []
        case 401, 403: throw FlightAPIError.badKey(.aerodatabox)
        case 429: throw FlightAPIError.rateLimited(.aerodatabox)
        default: throw FlightAPIError.http(code)
        }
        let items = try JSONDecoder().decode([Item].self, from: data)
        return items.compactMap { map($0, airline: airline, number: number) }
    }

    /// Decodes legs whose airline and number come from the response (e.g. a by-registration search).
    static func decodeLegs(_ data: Data) -> [Flight] {
        guard let items = try? JSONDecoder().decode([Item].self, from: data) else { return [] }
        return items.compactMap { i in
            let parsed = i.number.flatMap { Airlines.parseFlightNumber($0) }
            let airline = parsed?.airline ?? i.airline?.iata ?? "??"
            return map(i, airline: airline, number: parsed?.number ?? "")
        }
    }

    private static func place(_ s: Side) -> Place {
        makePlace(iata: s.airport?.iata, name: s.airport?.shortName ?? s.airport?.name, city: s.airport?.municipalityName,
                  lat: s.airport?.location?.lat, lon: s.airport?.location?.lon, tz: s.airport?.timeZone)
    }

    private static func map(_ i: Item, airline: String, number: String) -> Flight? {
        let dep = place(i.departure), arr = place(i.arrival)
        guard let depSched = APIDate.utc(i.departure.scheduledTime?.utc) else { return nil }
        let arrSched = APIDate.utc(i.arrival.scheduledTime?.utc) ?? depSched.addingTimeInterval(2 * 3600)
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
        let depRev = APIDate.utc(i.departure.revisedTime?.utc) ?? APIDate.utc(i.departure.predictedTime?.utc)
        let arrRev = APIDate.utc(i.arrival.revisedTime?.utc) ?? APIDate.utc(i.arrival.predictedTime?.utc)
        var live: LivePosition?
        if let l = i.location, let lat = l.lat, let lon = l.lon {
            live = LivePosition(lat: lat, lon: lon, altitudeFt: l.altitude?.feet, speedKt: l.groundSpeed?.kt,
                                heading: l.trueTrack?.deg, updated: APIDate.utc(l.reportedAtUtc) ?? .now, source: "aerodatabox")
        }
        return Flight(
            id: flightId(airline, number, dep, depSched), airline: airline, number: number, dep: dep, arr: arr,
            depSched: depSched, depEst: depRev,
            depActual: departed ? (APIDate.utc(i.departure.runwayTime?.utc) ?? depRev) : nil,
            arrSched: arrSched, arrEst: arrRev,
            arrActual: landed ? (APIDate.utc(i.arrival.runwayTime?.utc) ?? arrRev) : nil,
            depTerminal: i.departure.terminal, depGate: i.departure.gate,
            arrTerminal: i.arrival.terminal, arrGate: i.arrival.gate, baggage: i.arrival.baggageBelt,
            aircraftModel: i.aircraft?.model, aircraftReg: i.aircraft?.reg, icao24: i.aircraft?.modeS?.lowercased(),
            apiStatus: status, live: live, distanceKm: i.greatCircleDistance?.km,
            source: .aerodatabox, updatedAt: .now)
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
