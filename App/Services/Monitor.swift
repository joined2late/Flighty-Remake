import Foundation
import UserNotifications

/// Checks that run with every refresh, beyond the provider's own status: check-in, the inbound plane,
/// tight connections, the day-before check and delays at the departure airport. All from real data;
/// nothing here guesses a delay the data doesn't show.
enum Monitor {

    // MARK: Check-in

    /// Hours before departure that online check-in usually opens. 24 unless the airline is known to open earlier.
    static func checkInHours(_ airline: String) -> Int {
        ["EK", "SQ", "CX"].contains(airline) ? 48 : 24
    }

    static func checkInOpens(_ f: Flight) -> Date {
        f.depSched.addingTimeInterval(-Double(checkInHours(f.airline)) * 3600)
    }

    /// A web search for the airline's own check-in page (the app has no list of airline check-in addresses).
    static func checkInURL(_ f: Flight) -> URL {
        let q = "\(Airlines.find(f.airline).name) online check-in".addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        return URL(string: "https://www.google.com/search?q=\(q)")!
    }

    static func isInternational(_ f: Flight) -> Bool {
        let a = Countries.code(f.dep), b = Countries.code(f.arr)
        if a != "??" && b != "??" { return a != b }
        return f.dep.tz.split(separator: "/").first != f.arr.tz.split(separator: "/").first
    }

    // MARK: Inbound plane

    /// Shortest usual time on the ground between two flights: about 30 minutes for narrow-body jets, 60 for wide-bodies.
    static func turnaround(_ f: Flight) -> TimeInterval {
        let m = (f.aircraftModel ?? "").lowercased()
        let wide = ["330", "340", "350", "380", "747", "767", "777", "787"].contains { m.contains($0) }
        return Double(wide ? 60 : 30) * 60
    }

    /// How late this flight would leave if the inbound plane lands when expected and has a normal turnaround.
    /// Nil when the inbound plane is on time for it, already landed, or unknown.
    static func inboundLate(_ f: Flight) -> TimeInterval? {
        guard let i = f.inbound, !i.landed, !i.cancelled, f.phase() == .scheduled || f.phase() == .boarding else { return nil }
        let late = i.arrTime.addingTimeInterval(turnaround(f)).timeIntervalSince(f.depTime)
        return late >= 10 * 60 ? late : nil
    }

    /// Due for an automatic inbound lookup (2 units): from 8 hours before departure, every 90 minutes, every 45 in the last 3 hours.
    static func inboundDue(_ f: Flight, now: Date = .now) -> Bool {
        guard f.source == .aerodatabox, f.archived != true, f.aircraftReg != nil,
              [.scheduled, .boarding].contains(f.phase(at: now)) else { return false }
        let untilDep = f.depTime.timeIntervalSince(now)
        guard untilDep > 15 * 60, untilDep < 8 * 3600, f.inbound?.landed != true else { return false }
        guard let last = UserDefaults.standard.object(forKey: "monitor.inb.\(f.id)") as? Date else { return true }
        return now.timeIntervalSince(last) >= (untilDep < 3 * 3600 ? 45 : 90) * 60
    }

    static func leg(_ i: Flight) -> InboundLeg {
        let p = i.phase()
        return InboundLeg(code: i.code, from: i.dep, arrSched: i.arrSched, arrTime: i.arrTime,
                          landed: p == .landed || i.apiStatus == .arrived, cancelled: p == .cancelled, checkedAt: .now)
    }

    /// Tells about a late or arrived inbound plane once (again only if it gets 15 minutes later).
    static func notifyInbound(_ f: Flight) {
        guard f.notify, let i = f.inbound else { return }
        if let late = inboundLate(f), !Notifications.alreadyTold("\(f.id)-inb-\(Int(late / 900))") {
            Notifications.post(f, "Your plane is running late",
                               "\(i.code) from \(i.from.city) is due at \(Fmt.time(i.arrTime, f.dep.timeZone)). At that time \(f.code) would leave about \(Fmt.duration(late)) late. The airline may not have announced a delay yet.")
        } else if i.landed, f.depTime > .now, !Notifications.alreadyTold("\(f.id)-inb-landed") {
            Notifications.post(f, "Your plane has arrived", "\(i.code) from \(i.from.city) landed at \(f.dep.iata).")
        }
    }

    // MARK: Connections

    /// One alert per connection when it falls below the usual minimum connection time.
    static func notifyConnections(_ flights: [Flight]) {
        for trip in Trip.group(flights.filter { $0.isActive() && $0.archived != true }) {
            for c in trip.connections where c.tone == .red && c.inbound.notify {
                let key = "\(c.outbound.id)-conn-\(Int(c.time / 900))"
                guard !Notifications.alreadyTold(key) else { continue }
                Notifications.post(c.outbound, "Connection at risk",
                                   c.time <= 0 ? "\(c.inbound.code) now lands after \(c.outbound.code) is due to leave."
                                   : "\(Fmt.duration(c.time)) at \(c.airport.iata) between \(c.inbound.code) and \(c.outbound.code). The usual minimum is \(Fmt.duration(c.minimum)).")
            }
        }
    }

    // MARK: Day-before check

    /// The refresh 8 to 36 hours before departure says what it found, once, even when nothing changed.
    static func dayBefore(old: Flight, new: Flight) {
        let untilDep = new.depTime.timeIntervalSinceNow
        guard new.notify, new.isReal, untilDep > 8 * 3600, untilDep < 36 * 3600, new.phase() == .scheduled,
              !Notifications.alreadyTold("\(new.id)-daybefore") else { return }
        let changes = old.changes(to: new).map(\.text)
        var parts = ["Departs \(Fmt.date(new.depTime, new.dep.timeZone, "EEE")) \(Fmt.time(new.depTime, new.dep.timeZone))"]
        if let t = new.depTerminal { parts.append("Terminal \(t)") }
        parts.append(new.depDelay >= 5 ? "\(Fmt.duration(Double(new.depDelay) * 60)) late" : "on time")
        let body = parts.joined(separator: ", ") + ". " + (changes.isEmpty ? "No changes found." : "Changed: " + changes.joined(separator: "; ") + ".")
        Notifications.post(new, "Day-before check", body)
    }

    // MARK: Departure airport

    /// Delays at the departure airport, looked up once 2 to 4 hours before departure (6 units).
    static func airportDue(_ f: Flight, now: Date = .now) -> Bool {
        let untilDep = f.depTime.timeIntervalSince(now)
        return f.source == .aerodatabox && f.notify && f.archived != true && f.phase(at: now) == .scheduled
            && untilDep > 2 * 3600 && untilDep < 4 * 3600
            && !UserDefaults.standard.bool(forKey: "monitor.ap.\(f.id)")
            && Quota.canSpend(.aerodatabox, manual: false, cost: DelayStats.cost)
    }

    static func checkAirport(_ f: Flight) async {
        UserDefaults.standard.set(true, forKey: "monitor.ap.\(f.id)")
        guard let d = try? await DelayStats.airport(f.dep.iata) else { return }
        let side = d.dep
        guard side.index >= 2 || side.cancelled >= 3 else { return }
        var body = "\(side.word) delays at \(f.dep.iata) over the last two hours"
        if side.median >= 5 { body += ", departures about \(Fmt.duration(Double(side.median) * 60)) late" }
        if side.cancelled > 0 { body += ", \(side.cancelled) cancelled" }
        Notifications.post(f, "Delays at \(f.dep.city)", body + ".")
    }
}
