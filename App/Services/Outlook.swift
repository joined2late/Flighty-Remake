import Foundation
import UserNotifications

// MARK: - Aircraft ages (AeroDataBox, 1 unit per plane, looked up once and kept)

struct AircraftInfo: Codable, Hashable {
    var reg: String
    var found: Bool
    var firstFlight: Date?
    var delivery: Date?
    /// The provider's own figure, kept for planes without dates.
    var ageYears: Double?
    var typeName: String?
    var airline: String?
    var checkedAt: Date

    /// Age from the first flight (else delivery), so it stays right in later years without another lookup.
    func years(at now: Date = .now) -> Double? {
        if let start = firstFlight ?? delivery { return max(0, now.timeIntervalSince(start) / (365.25 * 86400)) }
        return ageYears.map { $0 + now.timeIntervalSince(checkedAt) / (365.25 * 86400) }
    }

    var ageText: String? {
        guard let y = years() else { return nil }
        return y < 1 ? "Under 1 year old" : String(format: "%.1f years old", y)
    }

    var builtText: String? {
        guard let d = firstFlight ?? delivery else { return nil }
        return "\(firstFlight != nil ? "First flew" : "Delivered") \(Fmt.date(d, TimeZone(identifier: "UTC")!, "MMM yyyy"))"
    }
}

@MainActor
enum AircraftAges {
    static let cost = 1
    private static let key = "aircraft.ages.v1"
    private static var all: [String: AircraftInfo] = UserDefaults.standard.data(forKey: key)
        .flatMap { try? JSONDecoder().decode([String: AircraftInfo].self, from: $0) } ?? [:]
    private static var running: [String: Task<AircraftInfo?, Error>] = [:]

    static func clean(_ reg: String?) -> String? {
        let r = (reg ?? "").uppercased().replacingOccurrences(of: " ", with: "")
        return r.count >= 3 ? r : nil
    }

    static func known(_ reg: String?) -> AircraftInfo? { clean(reg).flatMap { all[$0] } }

    /// Planes whose age is known.
    static func ages(_ regs: [String]) -> [(reg: String, years: Double, built: Date?)] {
        regs.compactMap { r in known(r).flatMap { i in i.years().map { (r, $0, i.firstFlight ?? i.delivery) } } }
    }

    /// A plane is looked up once. One the provider didn't know is tried again after 30 days.
    static func needsLookup(_ reg: String?) -> Bool {
        guard let r = clean(reg) else { return false }
        guard let hit = all[r] else { return true }
        return !hit.found && Date.now.timeIntervalSince(hit.checkedAt) > 30 * 86400
    }

    /// Looks the plane up (1 unit) unless it is already known.
    static func lookup(_ reg: String?) async throws -> AircraftInfo? {
        guard let r = clean(reg) else { return nil }
        if !needsLookup(r) { return all[r] }
        let task = running[r] ?? Task { try await fetch(r) }
        running[r] = task
        defer { running[r] = nil }
        let info = try await task.value
        if let info {
            all[r] = info
            UserDefaults.standard.set(try? JSONEncoder().encode(all), forKey: key)
        }
        return info
    }

    /// Only while plenty is left for tracking flights; never in screenshots or for sample flights.
    static func automatic(_ reg: String?) async -> AircraftInfo? {
        if let hit = known(reg), !needsLookup(reg) { return hit }
        guard needsLookup(reg), Quota.canSpendOnExtras(cost), FlightService.hasKey(.aerodatabox) else { return known(reg) }
        return (try? await lookup(reg)) ?? known(reg)
    }

    private static func fetch(_ r: String) async throws -> AircraftInfo? {
        let path = "/aircrafts/reg/\(r.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? r)"
        do {
            guard let json = try await AeroDataBox.get(path, cost: cost) as? [String: Any] else {
                return AircraftInfo(reg: r, found: false, checkedAt: .now)
            }
            return AircraftInfo(reg: r, found: true, firstFlight: day(json["firstFlightDate"]), delivery: day(json["deliveryDate"] ?? json["rolloutDate"]),
                                ageYears: (json["ageYears"] as? NSNumber)?.doubleValue, typeName: json["typeName"] as? String,
                                airline: json["airlineName"] as? String, checkedAt: .now)
        } catch FlightAPIError.provider(_) {
            // A 400 for an unknown or badly formed registration: remember it, so it isn't asked again soon.
            return AircraftInfo(reg: r, found: false, checkedAt: .now)
        }
    }

    private static func day(_ v: Any?) -> Date? {
        guard let s = v as? String, s.count >= 10 else { return nil }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyy-MM-dd"
        return f.date(from: String(s.prefix(10)))
    }
}

// MARK: - Weather forecast at a given hour (Open-Meteo, free, no key)

struct HourWeather: Hashable {
    var code: Int
    /// Strongest gusts, km/h.
    var gust: Double
}

@MainActor
enum ForecastWeather {
    private static var cache: [String: (at: Date, hours: [Int: HourWeather])] = [:]

    /// The forecast for the hour nearest to `time`, up to 15 days ahead.
    static func at(_ p: Place, _ time: Date) async -> HourWeather? {
        let ahead = time.timeIntervalSinceNow
        guard ahead > -3600, ahead < 15 * 86400 else { return nil }
        let hour = Int((time.timeIntervalSince1970 / 3600).rounded()) * 3600
        if let c = cache[p.iata], Date.now.timeIntervalSince(c.at) < 3600 { return c.hours[hour] }
        let url = URL(string: "https://api.open-meteo.com/v1/forecast?latitude=\(p.lat)&longitude=\(p.lon)&hourly=weather_code,wind_gusts_10m&timeformat=unixtime&forecast_days=16")!
        struct R: Decodable { struct H: Decodable { let time: [Int]; let weather_code: [Int?]; let wind_gusts_10m: [Double?] }; let hourly: H }
        guard let (data, _) = try? await URLSession.shared.data(from: url), let r = try? JSONDecoder().decode(R.self, from: data) else { return nil }
        var hours: [Int: HourWeather] = [:]
        for (i, t) in r.hourly.time.enumerated() {
            guard i < r.hourly.weather_code.count, let code = r.hourly.weather_code[i] else { continue }
            hours[t] = HourWeather(code: code, gust: i < r.hourly.wind_gusts_10m.count ? (r.hourly.wind_gusts_10m[i] ?? 0) : 0)
        }
        cache[p.iata] = (.now, hours)
        return hours[hour]
    }

    /// Weather that is known to slow airports down. Nil when nothing stands out.
    static func concern(_ w: HourWeather) -> (String, Tone)? {
        switch w.code {
        case 95...99: return ("Thunderstorms", .red)
        case 75, 86: return ("Heavy snow", .red)
        case 56, 57, 66, 67: return ("Freezing rain", .orange)
        case 71...77, 85: return ("Snow", .orange)
        case 45, 48: return ("Fog", .orange)
        case 65, 82: return ("Heavy rain", .orange)
        default: break
        }
        if w.gust >= 75 { return ("Gusts to \(Int(w.gust)) km/h", .red) }
        if w.gust >= 50 { return ("Gusts to \(Int(w.gust)) km/h", .orange) }
        return nil
    }
}

// MARK: - Delay outlook: real signals only

struct OutlookFactor: Hashable, Identifiable {
    var title: String
    var detail: String
    var source: String
    var tone: Tone
    var id: String { title + detail }
}

/// What the data says about a delay before the airline says it. The likelihood is the strongest signal found;
/// nothing here is a guessed number of minutes.
struct DelayOutlook {
    var factors: [OutlookFactor]

    var tone: Tone? {
        if factors.contains(where: { $0.tone == .red }) { return .red }
        if factors.contains(where: { $0.tone == .orange }) { return .orange }
        return factors.isEmpty ? nil : .green
    }
    var word: String {
        switch tone {
        case .red: "High"
        case .orange: "Medium"
        case .green: "Low"
        default: "Not enough data"
        }
    }

    @MainActor static func make(_ f: Flight, depWeather: HourWeather?, arrWeather: HourWeather?, now: Date = .now) -> DelayOutlook {
        var list: [OutlookFactor] = []
        let tz = f.dep.timeZone

        if f.depDelay >= 5 {
            list.append(OutlookFactor(title: "Already late", detail: "\(f.code) is expected to leave \(Fmt.duration(Double(f.depDelay) * 60)) late.",
                                      source: "\(f.source.label), \(f.dataAt.map { "updated \(LastUpdatedRow.ago($0, now: now))" } ?? "latest update")",
                                      tone: f.depDelay >= 30 ? .red : .orange))
        }

        if let i = f.inbound, i.reg == f.aircraftReg {
            let src = "Inbound plane, AeroDataBox, checked \(LastUpdatedRow.ago(i.checkedAt, now: now))"
            if let late = Monitor.inboundLate(f) {
                list.append(OutlookFactor(title: "Inbound plane late", detail: "\(i.code) from \(i.from.city) is due \(Fmt.time(i.arrTime, tz)). With a normal turnaround, about \(Fmt.duration(late)) late.",
                                          source: src, tone: late >= 30 * 60 ? .red : .orange))
            } else if i.cancelled {
                list.append(OutlookFactor(title: "Inbound flight cancelled", detail: "\(i.code) was cancelled, so another aircraft may be needed.", source: src, tone: .orange))
            } else {
                list.append(OutlookFactor(title: i.landed ? "Inbound plane arrived" : "Inbound plane on time",
                                          detail: i.landed ? "\(i.code) from \(i.from.city) has landed." : "\(i.code) from \(i.from.city) is due \(Fmt.time(i.arrTime, tz)).",
                                          source: src, tone: .green))
            }
        }

        // Delays at the airport right now only say something about the next few hours.
        if f.depTime.timeIntervalSince(now) < 12 * 3600, let b = AirportBoard.saved(f.dep.iata, hours: 3), let d = b.recent(b.departures) {
            list.append(OutlookFactor(title: "\(d.word) delays at \(f.dep.iata)",
                                      detail: d.median >= 5 ? "Departures over the last two hours were typically \(Fmt.duration(Double(d.median) * 60)) late; \(d.cancelled) of \(d.total) cancelled."
                                      : "Departures over the last two hours were mostly on time.",
                                      source: "\(f.dep.iata) departures board, AeroDataBox, \(LastUpdatedRow.ago(b.at, now: now))", tone: d.tone))
        }

        if let v = DelayStats.savedForecast(f) {
            let late = v.latePercent
            list.append(OutlookFactor(title: "Recent history", detail: "\(late)% of \(v.flights) flights in the last 90 days arrived 15 minutes or more late.",
                                      source: "AeroDataBox delay statistics", tone: late >= 50 ? .red : late >= 30 ? .orange : .green))
        }

        for (w, place, time, word) in [(depWeather, f.dep, f.depTime, "departure"), (arrWeather, f.arr, f.arrTime, "arrival")] {
            guard let w else { continue }
            if let c = ForecastWeather.concern(w) {
                list.append(OutlookFactor(title: "\(c.0) at \(place.iata)", detail: "Forecast for around \(word), \(Fmt.time(time, place.timeZone)).",
                                          source: "Open-Meteo forecast", tone: c.1))
            } else if word == "departure" {
                list.append(OutlookFactor(title: "No weather problems", detail: "Nothing that usually slows airports is forecast at \(f.dep.iata) or \(f.arr.iata).",
                                          source: "Open-Meteo forecast", tone: .green))
            }
        }
        return DelayOutlook(factors: list)
    }
}

// MARK: - Favourite airports: delay alerts

/// Checks each favourite airport for delays once a day (2 units, the same listing as the airport page), only
/// while plenty is left for tracking flights. Off until turned on in Settings.
@MainActor
enum FavouriteAlerts {
    static let settingKey = "alerts.favourites"
    static var isOn: Bool { UserDefaults.standard.bool(forKey: settingKey) }
    static let every: TimeInterval = 24 * 3600

    static func run(_ places: [Place], now: Date = .now) async {
        guard isOn else { return }
        for p in places {
            let lastKey = "favalert.last.\(p.iata)"
            if let last = UserDefaults.standard.object(forKey: lastKey) as? Date, now.timeIntervalSince(last) < every - 1800 { continue }
            // Daytime at the airport, when its boards are busy enough to say something.
            let hour = Calendar.current.dateComponents(in: p.timeZone, from: now).hour ?? 12
            guard (7...21).contains(hour) else { continue }
            var board = AirportBoard.saved(p.iata, hours: 1)
            if board == nil {
                guard Quota.canSpendOnExtras(AirportBoard.cost) else { continue }
                do { board = try await AirportBoard.load(p) } catch {
                    if error is URLError { continue } // offline: nothing charged, try at the next refresh
                }
            }
            UserDefaults.standard.set(now, forKey: lastKey)
            guard let board else { continue }
            let sides = [("departures", board.recent(board.departures)), ("arrivals", board.recent(board.arrivals))].compactMap { s in s.1.map { (s.0, $0) } }
            guard let worst = sides.max(by: { rank($0.1.tone) < rank($1.1.tone) }), worst.1.tone != .green else { continue }
            let day = Fmt.localDay(now, p.timeZone)
            guard !Notifications.alreadyTold("fav-\(p.iata)-\(day)-\(worst.1.tone.rawValue)") else { continue }
            var body = "\(worst.1.word) delays over the last two hours"
            if worst.1.median >= 5 { body += ", \(worst.0) typically \(Fmt.duration(Double(worst.1.median) * 60)) late" }
            if worst.1.cancelled > 0 { body += ", \(worst.1.cancelled) of \(worst.1.total) cancelled" }
            let content = UNMutableNotificationContent()
            content.title = "\(p.iata) · Delays at \(p.city)"
            content.body = body + "."
            content.sound = .default
            try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "fav-\(p.iata)-\(day)", content: content, trigger: nil))
        }
    }

    private static func rank(_ t: Tone) -> Int { t == .red ? 2 : t == .orange ? 1 : 0 }
}
