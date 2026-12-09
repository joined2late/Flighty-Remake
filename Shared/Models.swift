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
    case demo, aviationstack, aerodatabox, manual
    var id: String { rawValue }
    var label: String {
        switch self {
        case .demo: "Demo"
        case .manual: "Entered by hand"
        case .aviationstack: "AviationStack"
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
}

extension Flight {
    /// True for flights that come from a live data source (not samples, not typed in by hand).
    var isReal: Bool { source != .demo && source != .manual }

    /// Copies what the user entered (seat, booking, notes, switches) from an older copy of this flight.
    mutating func keepDetails(of old: Flight) {
        seat = old.seat; seatType = old.seatType; cabin = old.cabin; reason = old.reason
        booking = old.booking; notes = old.notes
        notify = old.notify; liveActivity = old.liveActivity
    }
}

struct Friend: Codable, Identifiable, Hashable {
    var id: String
    var name: String
    var colorHex: String
    var flight: Flight?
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
