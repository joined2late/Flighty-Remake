import Foundation
import CoreLocation
import MapKit
import EventKit

// MARK: - Delay statistics (AeroDataBox, 6 units each, only looked up when the user taps)

/// How a flight number arrived over the last 90 days. `buckets` are percentages:
/// early, on time, 15 min late, 30 min late, 45 min or more late.
struct Forecast: Codable, Hashable {
    var flights: Int
    var median: Int
    var buckets: [Int]
    var latePercent: Int { buckets.dropFirst(2).reduce(0, +) }
    static let labels = ["Early", "On Time", "15m Late", "30m Late", "45m+ Late"]
}

/// Delays at an airport over the last two hours.
struct AirportDelay: Codable, Hashable {
    struct Side: Codable, Hashable {
        var total: Int, cancelled: Int, median: Int
        /// 0 (none) to 5 (severe).
        var index: Double
        var tone: Tone { index >= 3.5 ? .red : index >= 2 ? .orange : .green }
        var word: String { index >= 3.5 ? "Major" : index >= 2 ? "Some" : "Normal" }
    }
    var dep: Side
    var arr: Side
}

enum DelayStats {
    static let cost = 6

    static func savedForecast(_ f: Flight) -> Forecast? { saved(forecastKey(f), hours: 72) }
    static func savedAirport(_ iata: String) -> AirportDelay? { saved("ap-\(iata)", hours: 0.5) }

    static func forecast(_ f: Flight) async throws -> Forecast? {
        if let hit = savedForecast(f) { return hit }
        guard let json = try await AeroDataBox.get("/flights/\(f.airline)\(f.number)/delays", cost: cost) as? [String: Any],
              let all = json["destinations"] as? [[String: Any]] else { return nil }
        let icao = await AirportDirectory.icao(f.arr.iata)
        let here = all.filter { $0["airportIcao"] as? String == icao }
        let rows = !here.isEmpty ? here : all.count == 1 ? all : []
        var n = [0, 0, 0, 0, 0]
        for r in rows {
            for b in r["numFlightsDelayedBrackets"] as? [[String: Any]] ?? [] {
                let from = minutes(b["delayedFrom"]), to = minutes(b["delayedTo"]), count = (b["num"] as? NSNumber)?.intValue ?? 0
                let start: Double = from ?? 0
                let i: Int
                if let to, to <= 0 { i = 0 } else if start < 15 { i = 1 } else if start < 30 { i = 2 } else if start < 45 { i = 3 } else { i = 4 }
                n[i] += count
            }
        }
        let sum = n.reduce(0, +)
        guard sum > 0 else { return nil }
        func flights(_ r: [String: Any]) -> Int { (r["numConsideredFlights"] as? NSNumber)?.intValue ?? 0 }
        let total = rows.reduce(0) { $0 + flights($1) }
        let biggest = rows.max { flights($0) < flights($1) }
        let result = Forecast(flights: total > 0 ? total : sum, median: Int((minutes(biggest?["medianDelay"]) ?? 0).rounded()),
                              buckets: n.map { Int((Double($0) / Double(sum) * 100).rounded()) })
        save(result, forecastKey(f))
        return result
    }

    static func airport(_ iata: String) async throws -> AirportDelay? {
        if let hit = savedAirport(iata) { return hit }
        let json = try await AeroDataBox.get("/airports/iata/\(iata)/delays", cost: cost)
        guard let x = json as? [String: Any] ?? (json as? [[String: Any]])?.first else { return nil }
        func side(_ key: String) -> AirportDelay.Side {
            let d = x[key] as? [String: Any] ?? [:]
            func number(_ k: String) -> Double { (d[k] as? NSNumber)?.doubleValue ?? 0 }
            return .init(total: Int(number("numTotal")), cancelled: Int(number("numCancelled")),
                         median: Int((minutes(d["medianDelay"]) ?? 0).rounded()), index: number("delayIndex"))
        }
        let result = AirportDelay(dep: side("departuresDelayInformation"), arr: side("arrivalsDelayInformation"))
        save(result, "ap-\(iata)")
        return result
    }

    private static func forecastKey(_ f: Flight) -> String { "fc-\(f.compactCode)-\(f.arr.iata)" }

    /// "-00:12:30" is -12.5 minutes; a leading "1." is a day.
    static func minutes(_ value: Any?) -> Double? {
        guard let s = value as? String, let m = s.firstMatch(of: #/^(-?)(?:(\d+)\.)?(\d+):(\d+)(?::(\d+))?/#) else { return nil }
        func number(_ part: Substring?) -> Double { part.flatMap { Double(String($0)) } ?? 0 }
        let days: Double = number(m.2), hours: Double = number(m.3), mins: Double = number(m.4), seconds: Double = number(m.5)
        var total: Double = days * 1440
        total += hours * 60
        total += mins + seconds / 60
        return m.1.isEmpty ? total : -total
    }

    private struct Kept<T: Codable>: Codable { let at: Date; let value: T }
    private static func saved<T: Codable>(_ key: String, hours: Double) -> T? {
        guard let data = UserDefaults.standard.data(forKey: "delay.\(key)"), let k = try? JSONDecoder().decode(Kept<T>.self, from: data),
              Date.now.timeIntervalSince(k.at) < hours * 3600 else { return nil }
        return k.value
    }
    private static func save<T: Codable>(_ v: T, _ key: String) {
        UserDefaults.standard.set(try? JSONEncoder().encode(Kept(at: .now, value: v)), forKey: "delay.\(key)")
    }
}

// MARK: - Time to Leave (Apple Maps, with traffic)

@MainActor
final class LocationOnce: NSObject, @preconcurrency CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var waiting: CheckedContinuation<CLLocation?, Never>?

    func get() async -> CLLocation? {
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        return await withCheckedContinuation { c in
            waiting = c
            switch manager.authorizationStatus {
            case .notDetermined: manager.requestWhenInUseAuthorization()
            case .denied, .restricted: finish(nil)
            default: manager.requestLocation()
            }
        }
    }

    private func finish(_ l: CLLocation?) { waiting?.resume(returning: l); waiting = nil }

    func locationManagerDidChangeAuthorization(_ m: CLLocationManager) {
        guard waiting != nil else { return }
        switch m.authorizationStatus {
        case .notDetermined: break
        case .denied, .restricted: finish(nil)
        default: m.requestLocation()
        }
    }
    func locationManager(_ m: CLLocationManager, didUpdateLocations l: [CLLocation]) { finish(l.last) }
    func locationManager(_ m: CLLocationManager, didFailWithError error: Error) { finish(nil) }
}

enum LeavePlanner {
    enum Problem: LocalizedError {
        case location, route
        var errorDescription: String? {
            self == .location ? "Allow location in iOS Settings to plan the drive." : "No driving route to this airport from here."
        }
    }

    /// Drive time in minutes from here to the airport, arriving `buffer` minutes before departure.
    @MainActor
    static func drive(to f: Flight, buffer: Int) async throws -> Int {
        guard let here = await LocationOnce().get() else { throw Problem.location }
        let r = MKDirections.Request()
        r.source = MKMapItem(placemark: MKPlacemark(coordinate: here.coordinate))
        r.destination = MKMapItem(placemark: MKPlacemark(coordinate: CLLocationCoordinate2D(latitude: f.dep.lat, longitude: f.dep.lon)))
        r.transportType = .automobile
        let arrive = f.depTime.addingTimeInterval(-Double(buffer) * 60)
        if arrive > .now { r.arrivalDate = arrive }
        guard let eta = try? await MKDirections(request: r).calculateETA() else { throw Problem.route }
        return Int((eta.expectedTravelTime / 60).rounded(.up))
    }
}

// MARK: - Import and export

enum FlightFiles {
    struct Result { var flights: [Flight]; var skipped: Int }

    static func read(_ text: String) async -> Result {
        text.contains("BEGIN:VCALENDAR") ? await calendarFile(text) : await csv(text)
    }

    // MARK: CSV (Window Seat, Flighty, myFlightradar24 and similar; columns are matched by name)

    static func csv(_ text: String) async -> Result {
        let rows = csvRows(text)
        guard let head = rows.first else { return Result(flights: [], skipped: 0) }
        let names = head.map { cell in
            String(cell.lowercased().map { c -> Character in c.isLetter ? c : " " }).split(separator: " ").joined(separator: " ")
        }
        func col(_ exact: [String], _ test: ((String) -> Bool)? = nil) -> Int? {
            for e in exact { if let i = names.firstIndex(of: e) { return i } }
            return test.flatMap { t in names.firstIndex(where: t) }
        }
        let date = col(["date"]) { $0.contains("date") || $0.contains("day") }
        let airline = col(["airline"]) { $0.contains("airline") }
        let number = col(["flight number", "flight", "flight no"]) { $0.hasPrefix("flight n") }
        let from = col(["from", "origin", "departure"]) { $0.hasPrefix("dep") && $0.contains("airport") }
        let to = col(["to", "destination", "arrival"]) { $0.hasPrefix("arr") && $0.contains("airport") }
        let dep = col(["gate departure scheduled", "dep time"]) { $0.contains("dep") && ($0.contains("sched") || $0.contains("time")) }
        let arr = col(["gate arrival scheduled", "arr time"]) { $0.contains("arr") && ($0.contains("sched") || $0.contains("time")) }
        let depActual = col(["gate departure actual"]), arrActual = col(["gate arrival actual"])
        let type = col(["aircraft type name", "aircraft"]) { $0.contains("aircraft type") || $0.contains("equipment") }
        let reg = col(["tail number", "registration"]) { $0.contains("tail") || $0.contains("regist") }
        let seat = col(["seat", "seat number"]), seatType = col(["seat type"]), cabin = col(["cabin class", "flight class", "class"])
        let pnr = col(["pnr", "booking code"]), notes = col(["notes", "note"])
        let depTerminal = col(["dep terminal", "departure terminal"]), depGate = col(["dep gate", "departure gate"])
        let arrTerminal = col(["arr terminal", "arrival terminal"]), arrGate = col(["arr gate", "arrival gate"])
        let cancelled = col(["canceled", "cancelled"]), reason = col(["flight reason", "reason"])
        let takeOff = col(["take off actual", "takeoff actual"]), landing = col(["landing actual"])

        var out = Result(flights: [], skipped: 0)
        for r in rows.dropFirst() {
            func v(_ i: Int?) -> String? { i.flatMap { $0 < r.count ? r[$0].trimmingCharacters(in: .whitespaces).nilIfEmpty : nil } }
            guard let a = await airport(in: v(from)), let b = await airport(in: v(to)), a.iata != b.iata,
                  let day = isoDay(v(date) ?? v(dep) ?? "") else { out.skipped += 1; continue }
            func at(_ s: String?, _ p: Place) -> Date? {
                guard let s, let t = clock(s) else { return nil }
                return moment(isoDay(s) ?? day, t, p.timeZone)
            }
            guard let depart = at(v(dep), a) ?? moment(day, "12:00", a.timeZone) else { out.skipped += 1; continue }
            var arrive = at(v(arr), b)
            if let x = arrive, x <= depart { arrive = x.addingTimeInterval(86_400) }
            let al = v(airline)?.firstMatch(of: #/\b([A-Z]{3}|[A-Z0-9]{2})\b/#).map { String($0.1) } ?? ""
            let num = v(number) ?? ""
            let code = !num.isEmpty && num.allSatisfy(\.isNumber) ? Airlines.find(al).iata + num : num.replacingOccurrences(of: " ", with: "")
            var f = make(code, a, b, depart, arrive)
            f.aircraftModel = v(type).map { String($0.prefix { $0 != "(" }).trimmingCharacters(in: .whitespaces) }
            f.aircraftReg = v(reg) ?? v(type)?.firstMatch(of: #/\(([^)]+)\)/#).map { String($0.1) }
            f.seat = v(seat); f.seatType = pick(v(seatType), ["Aisle", "Middle", "Window", "Pilot", "Captain", "Jumpseat"])
            f.cabin = pick(v(cabin), ["Premium Economy", "Economy", "Business", "First Class", "Private"])
            f.reason = pick(v(reason), ["Personal", "Business Trip", "Crew"]); f.booking = v(pnr); f.notes = v(notes)
            f.depTerminal = v(depTerminal); f.depGate = v(depGate); f.arrTerminal = v(arrTerminal); f.arrGate = v(arrGate)
            f.takeOff = at(v(takeOff), a); f.landing = at(v(landing), b)
            if ["true", "yes", "1"].contains(v(cancelled)?.lowercased() ?? "") { f.apiStatus = .cancelled }
            if let d = at(v(depActual), a) { f.depEst = d; f.depActual = d }
            if let d = at(v(arrActual), b) { f.arrEst = d; f.arrActual = d }
            out.flights.append(f)
        }
        return out
    }

    static func csvRows(_ text: String) -> [[String]] {
        let first = text.prefix { !$0.isNewline }
        let sep: Character = first.filter { $0 == ";" }.count > first.filter { $0 == "," }.count ? ";" : ","
        var rows: [[String]] = [], row: [String] = [], cell = "", quoted = false
        let chars = Array(text)
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if quoted {
                if c == "\"" {
                    if i + 1 < chars.count, chars[i + 1] == "\"" { cell.append("\""); i += 1 } else { quoted = false }
                } else { cell.append(c) }
            } else if c == "\"" { quoted = true
            } else if c == sep { row.append(cell); cell = ""
            } else if c.isNewline { row.append(cell); rows.append(row); row = []; cell = ""
            } else { cell.append(c) }
            i += 1
        }
        if !cell.isEmpty || !row.isEmpty { row.append(cell); rows.append(row) }
        return rows.filter { $0.contains { !$0.trimmingCharacters(in: .whitespaces).isEmpty } }
    }

    static func export(_ flights: [Flight]) -> String {
        func q(_ s: String?) -> String {
            guard let s else { return "" }
            return s.contains(where: { ",\"\n".contains($0) }) ? "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\"" : s
        }
        func t(_ d: Date, _ p: Place) -> String { Fmt.date(d, p.timeZone, "yyyy-MM-dd HH:mm") }
        let head = "Date,Airline,Flight,From,To,Gate Departure (Scheduled),Gate Departure (Actual),Gate Arrival (Scheduled),Gate Arrival (Actual),Aircraft Type Name,Tail Number,PNR,Seat,Seat Type,Cabin Class,Notes"
        return ([head] + flights.sorted { $0.depTime < $1.depTime }.map { f in
            let cells: [String?] = [Fmt.localDay(f.depSched, f.dep.timeZone), f.airline, f.number, f.dep.iata, f.arr.iata,
                                    t(f.depSched, f.dep), t(f.depTime, f.dep), t(f.arrSched, f.arr), t(f.arrTime, f.arr),
                                    f.aircraftModel, f.aircraftReg, f.booking, f.seat, f.seatType, f.cabin, f.notes]
            return cells.map(q).joined(separator: ",")
        }).joined(separator: "\n")
    }

    /// A temporary CSV file for the share sheet.
    static func exportFile(_ flights: [Flight]) -> URL? {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("window-seat-flights.csv")
        do { try export(flights).write(to: url, atomically: true, encoding: .utf8); return url } catch { return nil }
    }

    // MARK: Calendars

    /// An .ics file: events that mention a flight number.
    static func calendarFile(_ text: String) async -> Result {
        let flat = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\n ", with: "").replacingOccurrences(of: "\n\t", with: "")
        var out = Result(flights: [], skipped: 0)
        for event in flat.components(separatedBy: "BEGIN:VEVENT").dropFirst() {
            let lines = event.components(separatedBy: "\n")
            func get(_ key: String) -> String {
                guard let l = lines.first(where: { $0.hasPrefix(key) }), let i = l.firstIndex(of: ":") else { return "" }
                return String(l[l.index(after: i)...]).replacingOccurrences(of: "\\n", with: " ").replacingOccurrences(of: "\\", with: "")
            }
            let start = get("DTSTART")
            guard let m = start.firstMatch(of: #/(\d{4})(\d{2})(\d{2})(?:T(\d{2})(\d{2}))?/#) else { continue }
            let day = "\(m.1)-\(m.2)-\(m.3)", time = m.4.flatMap { h in m.5.map { "\(h):\($0)" } } ?? "12:00"
            await add("\(get("SUMMARY")) \(get("DESCRIPTION")) \(get("LOCATION"))", to: &out) { from in
                moment(day, time, start.hasSuffix("Z") ? TimeZone(identifier: "UTC")! : from.timeZone)
            }
        }
        return out
    }

    /// Flights in the phone's calendars, from a year ago to a year ahead. Returns nil without permission.
    static func phoneCalendars() async -> Result? {
        let store = EKEventStore()
        guard (try? await store.requestFullAccessToEvents()) == true else { return nil }
        var out = Result(flights: [], skipped: 0)
        let year: TimeInterval = 365 * 86_400
        let events = store.events(matching: store.predicateForEvents(withStart: .now.addingTimeInterval(-year), end: .now.addingTimeInterval(year), calendars: nil))
        for e in events {
            let start = e.startDate ?? .now
            await add([e.title, e.notes, e.location].compactMap { $0 }.joined(separator: " "), to: &out) { _ in start }
        }
        return out
    }

    /// Adds the flight a calendar entry mentions. Airports come from codes in the text, else the number's known route.
    private static func add(_ words: String, to out: inout Result, departure: (Place) -> Date?) async {
        let codes = words.matches(of: #/\b([A-Z][A-Z0-9]|[0-9][A-Z])\s?(\d{1,4})\b/#).map { String($0.1) + String($0.2) }
        guard let code = codes.first(where: { c in Airlines.parseFlightNumber(c).map { Airlines.find($0.airline).icao.count == 3 } ?? false }),
              let p = Airlines.parseFlightNumber(code) else { return }
        var places: [Place] = []
        for m in words.matches(of: #/\b[A-Z]{3}\b/#) {
            if let a = await AirportDirectory.place(String(m.0)), !places.contains(where: { $0.iata == a.iata }) { places.append(a) }
        }
        if places.count < 2 { places = await KnownRoute.find(airline: p.airline, number: p.number) }
        guard places.count >= 2, let depart = departure(places[0]) else { out.skipped += 1; return }
        out.flights.append(make(code, places[0], places[1], depart, nil))
    }

    // MARK: Pieces

    private static func make(_ code: String, _ a: Place, _ b: Place, _ dep: Date, _ arr: Date?) -> Flight {
        let p = Airlines.parseFlightNumber(code)
        let airline = p?.airline ?? "ZZ", number = p?.number ?? "\(a.iata)\(b.iata)"
        let km = Geo.distanceKm(a, b)
        let typical = dep.addingTimeInterval(km / 830 * 3600 + 35 * 60)
        let end = arr.flatMap { $0 > dep && $0.timeIntervalSince(dep) < 30 * 3600 ? $0 : nil } ?? typical
        return Flight(id: "manual-\(airline)\(number)-\(Fmt.localDay(dep, a.timeZone))-\(a.iata)", airline: airline, number: number, dep: a, arr: b,
                      depSched: dep, arrSched: end, distanceKm: km, source: .manual, updatedAt: .now)
    }

    /// The app's own word for a value from another app: "ECONOMY", "PREMIUM_ECONOMY", "First", "BUSINESS", "LEISURE".
    /// myFlightradar24 uses numbers, which mean nothing without its table, so they are left out.
    private static func pick(_ s: String?, _ options: [String]) -> String? {
        guard let s = s?.lowercased().replacingOccurrences(of: "_", with: " "), !s.isEmpty, Int(s) == nil else { return nil }
        if options.contains("Personal"), ["leisure", "personal"].contains(s) { return "Personal" }
        return options.first { $0.lowercased() == s } ?? options.first { $0.lowercased().hasPrefix(s) || s.hasPrefix($0.lowercased()) }
    }

    private static func airport(in s: String?) async -> Place? {
        guard let s else { return nil }
        for m in s.uppercased().matches(of: #/\b[A-Z]{3}\b/#) { if let p = await AirportDirectory.place(String(m.0)) { return p } }
        return nil
    }

    /// "2025-03-01", "01/03/2025" (day first when unclear) or "1 Mar 2025" to "2025-03-01".
    static func isoDay(_ s: String) -> String? {
        if let m = s.firstMatch(of: #/(\d{4})-(\d{2})-(\d{2})/#) { return String(m.0) }
        if let m = s.firstMatch(of: #/(\d{1,2})[\/.](\d{1,2})[\/.](\d{4})/#), let x = Int(m.1), let y = Int(m.2) {
            let (d, mo) = y > 12 ? (y, x) : (x, y)
            return String(format: "%@-%02d-%02d", String(m.3), mo, d)
        }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: "UTC")
        for format in ["d MMM yyyy", "MMM d, yyyy", "d MMMM yyyy", "yyyyMMdd"] {
            f.dateFormat = format
            if let d = f.date(from: s) { return Fmt.localDay(d, TimeZone(identifier: "UTC")!) }
        }
        return nil
    }

    private static func clock(_ s: String) -> String? {
        s.firstMatch(of: #/(\d{1,2}):(\d{2})/#).map { String(format: "%02d:%@", Int($0.1) ?? 0, String($0.2)) }
    }

    private static func moment(_ day: String, _ time: String, _ tz: TimeZone) -> Date? {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = tz; f.dateFormat = "yyyy-MM-dd HH:mm"
        return f.date(from: "\(day) \(time)")
    }
}

// MARK: - Flight links (the same links as the website; the flight travels inside the link)

enum WebLink {
    private struct Payload: Codable {
        var a: String, n: String, d: String, r: String
        /// Scheduled departure and arrival, then expected ones, in minutes since 1970.
        var s: [Int]
        var g: [String?]
        var m: String?, t: String?, o: String?, w: String?
    }

    /// Opens this flight on the website, or in the app from there. Seat, booking code and notes are never included.
    static func url(for f: Flight, name: String?) -> URL {
        let min = [f.depSched, f.arrSched, f.depTime, f.arrTime].map { Int(($0.timeIntervalSince1970 / 60).rounded()) }
        let p = Payload(a: f.airline, n: f.number, d: f.dep.iata, r: f.arr.iata, s: min,
                        g: [f.depTerminal, f.depGate, f.arrTerminal, f.arrGate, f.baggage],
                        m: f.aircraftModel, t: nil, o: f.source.rawValue, w: name?.nilIfEmpty)
        let data = (try? JSONEncoder().encode(p)) ?? Data()
        let text = data.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
        return URL(string: "https://joined2late.github.io/Flighty-Remake/#f=\(text)")!
    }

    /// Reads a website link or windowseat://open#f=…
    static func parse(_ url: URL) async -> (flight: Flight, name: String?)? {
        guard let part = url.absoluteString.components(separatedBy: "#f=").dropFirst().first else { return nil }
        var text = part.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while text.count % 4 != 0 { text += "=" }
        guard let data = Data(base64Encoded: text), let p = try? JSONDecoder().decode(Payload.self, from: data), p.s.count == 4,
              let a = await AirportDirectory.place(p.d), let b = await AirportDirectory.place(p.r) else { return nil }
        let t = p.s.map { Date(timeIntervalSince1970: Double($0) * 60) }
        func g(_ i: Int) -> String? { i < p.g.count ? p.g[i].map { String($0.prefix(8)) } : nil }
        let source = DataSource(rawValue: p.o ?? "") ?? .manual
        let airline = String(p.a.prefix(3)), number = String(p.n.prefix(6))
        let f = Flight(id: "\(airline)\(number)-\(Fmt.localDay(t[0], a.timeZone))-\(a.iata)", airline: airline, number: number, dep: a, arr: b,
                       depSched: t[0], depEst: t[2], arrSched: t[1], arrEst: t[3],
                       depTerminal: g(0), depGate: g(1), arrTerminal: g(2), arrGate: g(3), baggage: g(4),
                       aircraftModel: p.m.map { String($0.prefix(60)) }, distanceKm: Geo.distanceKm(a, b),
                       source: source == .demo ? .manual : source, updatedAt: .now)
        return (f, p.w.map { String($0.prefix(40)) })
    }
}
