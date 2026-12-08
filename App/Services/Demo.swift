import Foundation

/// Demo mode: realistic flights on real routes, timed relative to now so they board, fly and land.
enum Demo {
    private static let H: TimeInterval = 3600
    private static let M: TimeInterval = 60

    static func hash(_ s: String) -> UInt32 {
        var h: UInt32 = 2166136261
        for b in s.utf8 { h = (h ^ UInt32(b)) &* 16777619 }
        return h
    }

    /// flight -> (from, to, local departure "HH:mm", aircraft)
    private static let schedule: [String: (String, String, String, String)] = [
        "QF1": ("SYD", "LHR", "15:55", "Airbus A380-800"), "QF2": ("LHR", "SYD", "20:15", "Airbus A380-800"),
        "QF11": ("SYD", "LAX", "09:50", "Airbus A380-800"), "QF12": ("LAX", "SYD", "22:40", "Airbus A380-800"),
        "QF9": ("PER", "LHR", "18:05", "Boeing 787-9"), "QF25": ("SYD", "NRT", "08:55", "Airbus A330-300"),
        "QF401": ("SYD", "MEL", "06:00", "Boeing 737-800"), "QF500": ("SYD", "BNE", "07:00", "Boeing 737-800"),
        "VA1": ("SYD", "LAX", "10:00", "Boeing 777-300ER"), "VA815": ("SYD", "MEL", "19:25", "Boeing 737-800"),
        "JQ501": ("SYD", "OOL", "11:45", "Airbus A321neo"), "NZ104": ("SYD", "AKL", "13:15", "Airbus A321neo"),
        "NZ124": ("MEL", "AKL", "06:40", "Airbus A320neo"), "EK413": ("SYD", "DXB", "21:15", "Airbus A380-800"),
        "SQ222": ("SYD", "SIN", "16:05", "Airbus A350-900"), "UA863": ("SYD", "SFO", "11:00", "Boeing 787-9"),
        "DL40": ("SYD", "LAX", "22:15", "Airbus A350-900"), "CX100": ("SYD", "HKG", "10:00", "Airbus A350-1000"),
    ]
    private static let aircraft = ["Airbus A320neo", "Boeing 737-800", "Airbus A321neo", "Boeing 787-9", "Airbus A350-900", "Boeing 777-300ER"]

    private static func route(_ airline: String, _ number: String) -> (Place, Place, String, String) {
        if let s = schedule[airline + number], let a = Airports.find(s.0), let b = Airports.find(s.1) {
            return (a, b, s.2, s.3)
        }
        let h = Int(hash(airline + number))
        let home = Airports.all.filter { ["Australia", "Pacific"].contains($0.tz.components(separatedBy: "/").first ?? "") }
        let from = h % 3 == 0 ? Airports.all[h % Airports.all.count] : home[h % home.count]
        var to = Airports.all[(h >> 7) % Airports.all.count]
        if to.iata == from.iata { to = Airports.all[((h >> 7) + 1) % Airports.all.count] }
        let hh = 6 + (h >> 3) % 16, mm = ((h >> 11) % 12) * 5
        return (from, to, String(format: "%02d:%02d", hh, mm), aircraft[(h >> 5) % aircraft.count])
    }

    static func blockTime(_ a: Place, _ b: Place) -> TimeInterval {
        (Geo.distanceKm(a, b) / 830) * H + 35 * M
    }

    static func zoned(_ date: String, _ hhmm: String, _ tz: TimeZone) -> Date {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = tz
        f.dateFormat = "yyyy-MM-dd HH:mm"
        return f.date(from: "\(date) \(hhmm)") ?? .now
    }

    static func build(_ airline: String, _ number: String, _ from: Place, _ to: Place, dep: Date) -> Flight {
        let h = Int(hash(airline + number + Fmt.localDay(dep, from.timeZone)))
        let delay: TimeInterval = h % 6 == 0 ? 25 * M : (h % 11 == 0 ? 55 * M : 0)
        let arrSched = dep.addingTimeInterval(blockTime(from, to))
        let early: TimeInterval = delay == 0 && h % 4 == 0 ? -8 * M : 0
        let letters = (0..<3).map { String(UnicodeScalar(UInt8(65 + (h >> ($0 * 5)) % 26))) }.joined()
        return Flight(
            id: "\(airline)\(number)-\(Fmt.localDay(dep, from.timeZone))-\(from.iata)",
            airline: airline, number: number, dep: from, arr: to,
            depSched: dep, depEst: dep.addingTimeInterval(delay), depActual: nil,
            arrSched: arrSched, arrEst: arrSched.addingTimeInterval(delay + early), arrActual: nil,
            depTerminal: Geo.distanceKm(from, to) < 2500 && from.iata == "SYD" ? (airline == "QF" ? "3" : "2") : "1",
            depGate: "\(8 + h % 50)", arrTerminal: ["B", "1", "2", "3", "A"][(h >> 4) % 5],
            arrGate: "\(1 + (h >> 9) % 160)", baggage: "\(1 + (h >> 13) % 12)",
            aircraftModel: route(airline, number).3, aircraftReg: "VH-\(letters)", icao24: nil,
            apiStatus: nil, live: nil, distanceKm: Geo.distanceKm(from, to),
            source: .demo, updatedAt: .now)
    }

    static func search(airline: String, number: String, date: String) -> [Flight] {
        let (from, to, hhmm, _) = route(airline, number)
        return [build(airline, number, from, to, dep: zoned(date, hhmm, from.timeZone))]
    }

    /// Screenshot / testing scenario: one flight boarding at its gate, one in the air,
    /// one that just landed with its baggage belt, and one later in the week.
    static func showcase(now: Date = .now) -> [Flight] {
        func ap(_ c: String) -> Place { Airports.find(c)! }
        var boarding = build("VA", "815", ap("SYD"), ap("MEL"), dep: now.addingTimeInterval(25 * M))
        boarding.depEst = boarding.depSched; boarding.arrEst = boarding.arrSched
        boarding.depTerminal = "2"; boarding.depGate = "41"; boarding.seat = "12F"
        var landed = build("JQ", "501", ap("SYD"), ap("OOL"), dep: now.addingTimeInterval(-blockTime(ap("SYD"), ap("OOL")) - 12 * M))
        landed.depEst = landed.depSched; landed.depActual = landed.depSched
        landed.arrEst = landed.arrSched; landed.arrActual = landed.arrSched
        landed.arrTerminal = "1"; landed.arrGate = "6"; landed.baggage = "4"; landed.seat = "7C"
        let base = seed(now: now).flights
        return [boarding, landed] + base
    }

    /// Starting data so every screen has something in it.
    static func seed(now: Date = .now) -> (flights: [Flight], friends: [Friend]) {
        func ap(_ c: String) -> Place { Airports.find(c)! }
        var qf11 = build("QF", "11", ap("SYD"), ap("LAX"), dep: now.addingTimeInterval(-6 * H - 8 * M))
        qf11.depEst = qf11.depSched.addingTimeInterval(8 * M); qf11.depActual = qf11.depEst
        qf11.arrEst = qf11.arrSched.addingTimeInterval(-8 * M); qf11.seat = "54A"; qf11.booking = "QX7J2P"
        var va = build("VA", "815", ap("SYD"), ap("MEL"), dep: now.addingTimeInterval(52 * H))
        va.depEst = va.depSched.addingTimeInterval(25 * M); va.arrEst = va.arrSched.addingTimeInterval(25 * M); va.seat = "12F"
        var nz = build("NZ", "124", ap("MEL"), ap("AKL"), dep: now.addingTimeInterval(8 * 24 * H + 3 * H))
        nz.depEst = nz.depSched; nz.arrEst = nz.arrSched; nz.seat = "3A"
        // Sample flights stay quiet on a real phone: no alerts or Live Activities.
        qf11.notify = false; qf11.liveActivity = false
        va.notify = false; va.liveActivity = false
        nz.notify = false; nz.liveActivity = false

        let past: [(String, String, String, String, Double)] = [
            ("VA", "815", "SYD", "MEL", 20), ("VA", "816", "MEL", "SYD", 22), ("QF", "11", "SYD", "LAX", 41),
            ("QF", "12", "LAX", "SYD", 55), ("VA", "815", "SYD", "MEL", 70), ("NZ", "124", "MEL", "AKL", 98),
            ("NZ", "123", "AKL", "MEL", 104), ("JQ", "501", "SYD", "OOL", 130), ("JQ", "504", "OOL", "SYD", 134),
            ("SQ", "222", "SYD", "SIN", 160), ("SQ", "211", "SIN", "SYD", 170), ("QF", "11", "SYD", "LAX", 260),
            ("QF", "12", "LAX", "SYD", 268), ("EK", "413", "SYD", "DXB", 330), ("EK", "412", "DXB", "SYD", 345),
            ("CX", "100", "SYD", "HKG", 470), ("CX", "101", "HKG", "SYD", 478), ("QF", "500", "SYD", "BNE", 560),
        ]
        let history = past.map { p -> Flight in
            var f = build(p.0, p.1, ap(p.2), ap(p.3), dep: now.addingTimeInterval(-p.4 * 24 * H - 3 * H))
            f.depActual = f.depEst; f.arrActual = f.arrEst
            return f
        }
        var ps = build("JQ", "501", ap("SYD"), ap("OOL"), dep: now.addingTimeInterval(-20 * M))
        ps.depEst = ps.depSched; ps.depActual = ps.depSched; ps.arrEst = ps.arrSched
        let friends = [
            Friend(id: "f1", name: "Jamie Lee", colorHex: "#30D158", flight: build("QF", "1", ap("SYD"), ap("SIN"), dep: now.addingTimeInterval(-3 * H))),
            Friend(id: "f2", name: "Priya Shah", colorHex: "#64D2FF", flight: ps),
            Friend(id: "f3", name: "Tom Nguyen", colorHex: "#FF9F0A", flight: build("VA", "1", ap("SYD"), ap("LAX"), dep: now.addingTimeInterval(22 * H))),
            Friend(id: "f4", name: "Mia Chen", colorHex: "#BF5AF2", flight: build("NZ", "104", ap("SYD"), ap("AKL"), dep: now.addingTimeInterval(3 * 24 * H))),
        ]
        return ([qf11, va, nz] + history, friends)
    }
}
