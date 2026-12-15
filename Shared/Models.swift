import Foundation

/// An airport as used by a flight.
struct Place: Codable, Hashable {
    var iata: String
    var name: String
    var city: String
    var lat: Double
    var lon: Double
    /// IANA time zone, e.g. "Australia/Sydney".
    var tz: String

    var timeZone: TimeZone { TimeZone(identifier: tz) ?? .current }
}

enum FlightStatus: String, Codable, Hashable {
    case scheduled, checkin, boarding, gateClosed, departed, enroute, approaching, landed, arrived, cancelled, diverted, unknown
}

enum DataSource: String, Codable, Hashable, CaseIterable, Identifiable {
    case demo, aviationstack, aerodatabox, manual, airlabs
    var id: String { rawValue }
    var label: String {
        switch self {
        case .demo: "Demo"
        case .manual: "Entered by hand"
        case .aviationstack: "AviationStack"
        case .airlabs: "AirLabs"
        case .aerodatabox: "AeroDataBox"
        }
    }
}

struct LivePosition: Codable, Hashable {
    var lat: Double
    var lon: Double
    var altitudeFt: Double?
    var speedKt: Double?
    var heading: Double?
    var updated: Date
    var source: String
}

struct Flight: Codable, Identifiable, Hashable {
    var id: String
    /// IATA airline code, e.g. "QF".
    var airline: String
    /// Flight number without the airline, e.g. "11".
    var number: String
    var dep: Place
    var arr: Place

    var depSched: Date
    var depEst: Date?
    var depActual: Date?
    var arrSched: Date
    var arrEst: Date?
    var arrActual: Date?

    var depTerminal: String?
    var depGate: String?
    var arrTerminal: String?
    var arrGate: String?
    var baggage: String?

    var aircraftModel: String?
    var aircraftReg: String?
    /// 24-bit ICAO hex address, used for live positions from OpenSky.
    var icao24: String?

    var apiStatus: FlightStatus?
    var live: LivePosition?
    var distanceKm: Double?

    // The user's own trip details.
    var seat: String?
    var booking: String?
    var notes: String?
    var seatType: String?
    var cabin: String?
    var reason: String?
    var notify: Bool = true
    var liveActivity: Bool = true

    var source: DataSource
    var updatedAt: Date

    /// What changed since the flight was added, oldest first.
    var updates: [FlightUpdate]?
    var leave: LeavePlan?

    /// Real take-off and landing times, once known. Gate times are `depActual` and `arrActual`.
    var takeOff: Date?
    var landing: Date?
    /// The provider's own forecast of the gate times, when it has one.
    var depPredicted: Date?
    var arrPredicted: Date?

    /// Put away by the user: off the home list, still in the flight log.
    var archived: Bool?

    /// Trip checklist items the user ticked (`ChecklistItem` ids).
    var checklist: [String]?
    /// When the provider last sent data for this flight (not when the app last tried).
    var dataAt: Date?
    /// The flight the same aircraft operates just before this one, from the automatic check.
    var inbound: InboundLeg?
}

/// The aircraft's previous flight into this flight's departure airport.
struct InboundLeg: Codable, Hashable {
    var code: String
    var from: Place
    var arrSched: Date
    var arrTime: Date
    var landed: Bool
    var cancelled: Bool
    var checkedAt: Date
    /// Registration of the aircraft this was looked up for.
    var reg: String?
}

/// One line in a flight's Updates list.
struct FlightUpdate: Codable, Hashable {
    var at: Date
    var text: String
    var tone: Tone
}

/// Time to Leave: minutes to be at the airport before departure, and the drive in minutes.
struct LeavePlan: Codable, Hashable {
    var buffer: Int
    var drive: Int
}

extension Flight {
    /// True for flights that come from a live data source (not samples, not typed in by hand).
    var isReal: Bool { source != .demo && source != .manual }

    /// Copies what the user entered (seat, booking, notes, switches) from an older copy of this flight.
    mutating func keepDetails(of old: Flight) {
        seat = old.seat; seatType = old.seatType; cabin = old.cabin; reason = old.reason
        booking = old.booking; notes = old.notes
        notify = old.notify; liveActivity = old.liveActivity
        updates = old.updates; leave = old.leave; archived = old.archived
        checklist = old.checklist; inbound = inbound ?? old.inbound
        dataAt = dataAt ?? old.dataAt
    }
}

extension Flight {
    /// The backup providers know less. What they don't mention stays as it was last known.
    mutating func keepKnown(from old: Flight) {
        depTerminal = depTerminal ?? old.depTerminal; depGate = depGate ?? old.depGate
        arrTerminal = arrTerminal ?? old.arrTerminal; arrGate = arrGate ?? old.arrGate; baggage = baggage ?? old.baggage
        if depEst == nil && depActual == nil { depEst = old.depEst; depActual = old.depActual }
        if arrEst == nil && arrActual == nil { arrEst = old.arrEst; arrActual = old.arrActual }
        takeOff = takeOff ?? old.takeOff; landing = landing ?? old.landing
        if apiStatus == .unknown { apiStatus = old.apiStatus }
    }
}

extension Flight {
    /// The same flight whatever it was added from: number, route and departure day.
    var tripKey: String { "\(compactCode)-\(dep.iata)-\(arr.iata)-\(Fmt.localDay(depSched, dep.timeZone))" }

    /// Fills in details this copy doesn't have from another copy of the same flight.
    mutating func fillDetails(from other: Flight) {
        seat = seat ?? other.seat; seatType = seatType ?? other.seatType; cabin = cabin ?? other.cabin
        reason = reason ?? other.reason; booking = booking ?? other.booking; notes = notes ?? other.notes
        checklist = checklist ?? other.checklist
    }
}

struct Friend: Codable, Identifiable, Hashable {
    var id: String
    var name: String
    var colorHex: String
    var flights: [Flight] = []
    var alerts: FriendAlerts = .basics

    /// The flight that matters now: in the air or next, else the latest one.
    var flight: Flight? {
        flights.filter { $0.isActive() }.min { $0.depTime < $1.depTime } ?? flights.max { $0.depTime < $1.depTime }
    }
}

extension Friend {
    private enum Keys: String, CodingKey { case id, name, colorHex, flights, alerts, flight }

    init(id: String, name: String, colorHex: String, flight: Flight?) {
        self.init(id: id, name: name, colorHex: colorHex, flights: flight.map { [$0] } ?? [])
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        colorHex = try c.decode(String.self, forKey: .colorHex)
        // Friends used to hold one flight.
        flights = try c.decodeIfPresent([Flight].self, forKey: .flights) ?? (try c.decodeIfPresent(Flight.self, forKey: .flight)).map { [$0] } ?? []
        alerts = try c.decodeIfPresent(FriendAlerts.self, forKey: .alerts) ?? .basics
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Keys.self)
        try c.encode(id, forKey: .id); try c.encode(name, forKey: .name); try c.encode(colorHex, forKey: .colorHex)
        try c.encode(flights, forKey: .flights); try c.encode(alerts, forKey: .alerts)
    }
}

/// Which alerts a friend's flights send.
enum FriendAlerts: String, Codable, Hashable, CaseIterable, Identifiable {
    case all, basics, landed, off
    var id: String { rawValue }
    var label: String { self == .all ? "Everything" : self == .basics ? "Basics" : self == .landed ? "Just Landed" : "Off" }
    var detail: String {
        switch self {
        case .all: "Gate, time and status changes"
        case .basics: "Take-off, landing and cancellation"
        case .landed: "Landing, cancellation and diversion"
        case .off: "No alerts"
        }
    }
}

enum AppearanceSetting: String, CaseIterable, Identifiable, Codable {
    case system, light, dark
    var id: String { rawValue }
    var label: String { rawValue.capitalized }
}

enum DistanceUnit: String, CaseIterable, Identifiable, Codable {
    case km, mi
    var id: String { rawValue }
}
