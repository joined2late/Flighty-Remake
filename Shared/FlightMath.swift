import Foundation
import CoreLocation

enum Phase: String, Codable, Hashable {
    case scheduled, boarding, departed, enroute, landed, cancelled, diverted

    var label: String {
        switch self {
        case .scheduled: "Scheduled"
        case .boarding: "Boarding"
        case .departed: "Departed"
        case .enroute: "In the air"
        case .landed: "Landed"
        case .cancelled: "Cancelled"
        case .diverted: "Diverted"
        }
    }

    var isAirborne: Bool { self == .departed || self == .enroute }
}

enum Tone: String, Codable, Hashable {
    case green, orange, red, blue, neutral
}

struct Headline: Hashable {
    var title: String
    var countdown: String
    var label: String
    var tone: Tone
}

extension Flight {
    var code: String { "\(airline) \(number)" }
    var compactCode: String { "\(airline)\(number)" }
    var airlineName: String { Airlines.find(airline).name }

    var depTime: Date { depActual ?? depEst ?? depSched }
    /// Without an arrival estimate, a late departure moves the arrival by the same time, so the flight doesn't look landed while it's still flying.
    var arrTime: Date { arrActual ?? arrEst ?? arrSched.addingTimeInterval(max(0, depTime.timeIntervalSince(depSched))) }
    var duration: TimeInterval { arrTime.timeIntervalSince(depTime) }

    /// Minutes late (positive) or early (negative).
    var depDelay: Int { Int((depTime.timeIntervalSince(depSched) / 60).rounded()) }
    var arrDelay: Int { Int((arrTime.timeIntervalSince(arrSched) / 60).rounded()) }

    var routeKm: Double { distanceKm ?? Geo.distanceKm(dep, arr) }

    func phase(at now: Date = .now) -> Phase {
        switch apiStatus {
        case .cancelled: return .cancelled
        case .diverted: return .diverted
        case .landed, .arrived: return .landed
        // Saved API statuses age: once the clock passes the next milestone, trust the clock.
        case .enroute, .approaching, .departed: return now < arrTime ? .enroute : .landed
        case .boarding, .gateClosed:
            if now < depTime.addingTimeInterval(15 * 60) { return .boarding }
        default: break
        }
        if arrActual != nil || now >= arrTime { return .landed }
        if now >= depTime.addingTimeInterval(15 * 60) { return .enroute }
        if now >= depTime { return .departed }
        if now >= depTime.addingTimeInterval(-40 * 60) { return .boarding }
        return .scheduled
    }

    func progress(at now: Date = .now) -> Double {
        let p = phase(at: now)
        if p == .landed { return 1 }
        if !p.isAirborne { return 0 }
        if let live, live.source != "estimate", now.timeIntervalSince(live.updated) < 20 * 60 {
            let total = Geo.distanceKm(dep, arr)
            let left = Geo.distanceKm((live.lat, live.lon), (arr.lat, arr.lon))
            if total > 0 { return min(1, max(0, 1 - left / total)) }
        }
        let span = arrTime.timeIntervalSince(depTime)
        guard span > 0 else { return 0 }
        return min(1, max(0, now.timeIntervalSince(depTime) / span))
    }

    /// Plane position: live when recent, otherwise estimated along the great circle.
    func planePosition(at now: Date = .now) -> (coordinate: CLLocationCoordinate2D, heading: Double, isLive: Bool) {
        let t = progress(at: now)
        let p = Geo.interpolate(dep, arr, t)
        let ahead = Geo.interpolate(dep, arr, min(1, t + 0.01))
        let heading = Geo.bearing(p, ahead)
        if let live, now.timeIntervalSince(live.updated) < 20 * 60 {
            return (CLLocationCoordinate2D(latitude: live.lat, longitude: live.lon), live.heading ?? heading, true)
        }
        return (p, heading, false)
    }

    func headline(at now: Date = .now) -> Headline {
        switch phase(at: now) {
        case .cancelled:
            return Headline(title: "Cancelled", countdown: "Cancelled", label: "check with airline", tone: .red)
        case .diverted:
            return Headline(title: "Diverted", countdown: "Diverted", label: "check with airline", tone: .red)
        case .landed:
            let ago = now.timeIntervalSince(arrTime)
            return Headline(title: ago < 60 ? "Landed just now" : "Landed \(Fmt.duration(ago)) ago",
                            countdown: Fmt.duration(ago), label: "since landing", tone: Tone.forDelay(arrDelay))
        case .enroute, .departed:
            let left = arrTime.timeIntervalSince(now)
            return Headline(title: "Landing in \(Fmt.duration(left))", countdown: Fmt.duration(left),
                            label: "until landing", tone: Tone.forDelay(arrDelay))
        case .boarding:
            return Headline(title: "Boarding", countdown: Fmt.duration(max(0, depTime.timeIntervalSince(now))),
                            label: "until departure", tone: Tone.forDelay(depDelay))
        case .scheduled:
            let until = depTime.timeIntervalSince(now)
            return Headline(title: "Gate Departure in \(Fmt.duration(until))", countdown: Fmt.duration(until),
                            label: "until departure", tone: depDelay >= 15 ? Tone.forDelay(depDelay) : .neutral)
        }
    }

    /// What is different in newer data for the same flight, in words.
    func changes(to new: Flight, at: Date = .now) -> [FlightUpdate] {
        var out: [FlightUpdate] = []
        func add(_ text: String, _ tone: Tone = .blue) { out.append(FlightUpdate(at: at, text: text, tone: tone)) }
        if new.apiStatus != apiStatus {
            switch new.apiStatus {
            case .boarding: add("Boarding", .green)
            case .gateClosed: add("Gate closed", .green)
            case .departed: add("Departed", .green)
            case .landed: add("Landed", .green)
            case .arrived: add("Arrived at the gate", .green)
            case .cancelled: add("Cancelled", .red)
            case .diverted: add("Diverted", .red)
            default: break
            }
        }
        func late(_ m: Int) -> String { m >= 2 ? " (\(Fmt.duration(Double(m) * 60)) late)" : "" }
        if abs(new.depTime.timeIntervalSince(depTime)) >= 120 {
            add("Departure now \(Fmt.time(new.depTime, new.dep.timeZone))\(late(new.depDelay))", new.depDelay >= 15 ? .orange : .green)
        }
        if abs(new.arrTime.timeIntervalSince(arrTime)) >= 300 {
            add("Arrival now \(Fmt.time(new.arrTime, new.arr.timeZone))\(late(new.arrDelay))", new.arrDelay >= 15 ? .orange : .green)
        }
        func field(_ old: String?, _ now: String?, _ label: String) {
            guard let now, now != old else { return }
            add(old.map { "\(label) changed from \($0) to \(now)" } ?? "\(label) \(now)", old == nil ? .blue : .orange)
        }
        field(depTerminal, new.depTerminal, "Departure terminal"); field(depGate, new.depGate, "Departure gate")
        field(arrTerminal, new.arrTerminal, "Arrival terminal"); field(arrGate, new.arrGate, "Arrival gate")
        field(baggage, new.baggage, "Baggage belt"); field(aircraftReg, new.aircraftReg, "Aircraft")
        if abs(new.depSched.timeIntervalSince(depSched)) >= 300 {
            add("Schedule changed: departs \(Fmt.time(new.depSched, new.dep.timeZone)), was \(Fmt.time(depSched, dep.timeZone))", .orange)
        }
        if let a = aircraftModel, let b = new.aircraftModel, a != b { add("Aircraft changed to \(b)", .orange) }
        return out
    }

    /// When to leave for the airport, if a drive is planned.
    var leaveTime: Date? { leave.map { depTime.addingTimeInterval(-Double($0.buffer + $0.drive) * 60) } }

    /// Flights worth showing on the main list and widgets.
    func isActive(at now: Date = .now) -> Bool {
        arrTime > now.addingTimeInterval(-6 * 3600)
    }
}

extension Tone {
    static func forDelay(_ minutes: Int) -> Tone {
        if minutes >= 45 { return .red }
        if minutes >= 15 { return .orange }
        return .green
    }
}

enum Fmt {
    static func duration(_ seconds: TimeInterval) -> String {
        let m = max(0, Int((seconds / 60).rounded()))
        if m < 60 { return "\(m)m" }
        let h = m / 60
        if h < 48 { return "\(h)h \(m % 60)m" }
        let d = h / 24
        if d < 7 { return "\(d)d \(h % 24)h" }
        return "\(d) days"
    }

    /// Whole or half hours from seconds, e.g. 3 or 5.5.
    static func hours(_ seconds: Int) -> String {
        let h = Double(seconds) / 3600
        return h == h.rounded() ? String(Int(h)) : String(format: "%.1f", h)
    }

    static func delay(_ minutes: Int) -> String {
        if abs(minutes) < 2 { return "On time" }
        let v = duration(Double(abs(minutes)) * 60)
        return minutes > 0 ? "\(v) late" : "\(v) early"
    }

    /// Compact terminal label: numbered terminals stay short ("T1"), lettered or named ones are spelled out ("Terminal B").
    static func terminalShort(_ t: String) -> String {
        t.allSatisfy(\.isNumber) ? "T\(t)" : "Terminal \(t)"
    }

    static func time(_ date: Date, _ tz: TimeZone) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_AU")
        f.timeZone = tz
        f.dateFormat = "h:mm a"
        return f.string(from: date).lowercased()
    }

    static func date(_ date: Date, _ tz: TimeZone, _ format: String = "EEE d MMM") -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_AU")
        f.timeZone = tz
        f.dateFormat = format
        return f.string(from: date)
    }

    static func relativeDay(_ date: Date, _ tz: TimeZone, now: Date = .now) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = tz
        if cal.isDate(date, inSameDayAs: now) { return "Today" }
        if let t = cal.date(byAdding: .day, value: 1, to: now), cal.isDate(date, inSameDayAs: t) { return "Tomorrow" }
        if let y = cal.date(byAdding: .day, value: -1, to: now), cal.isDate(date, inSameDayAs: y) { return "Yesterday" }
        return self.date(date, tz)
    }

    static func distance(_ km: Double, _ unit: DistanceUnit) -> String {
        let v = unit == .mi ? km * 0.621371 : km
        let n = NumberFormatter()
        n.numberStyle = .decimal
        n.maximumFractionDigits = 0
        return "\(n.string(from: NSNumber(value: v)) ?? "\(Int(v))") \(unit.rawValue)"
    }

    static func localDay(_ date: Date, _ tz: TimeZone) -> String {
        self.date(date, tz, "yyyy-MM-dd")
    }
}
