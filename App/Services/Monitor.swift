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
        // Past its expected time and still not reported as landed: it can't be here before now.
        let late = max(i.arrTime, .now).addingTimeInterval(turnaround(f)).timeIntervalSince(f.depTime)
        return late >= 10 * 60 ? late : nil
    }

    /// Due for an automatic inbound lookup (2 units): from 8 hours before departure, every 90 minutes, every 45 in the last 3 hours.
    static func inboundDue(_ f: Flight, now: Date = .now) -> Bool {
        guard f.isReal, f.archived != true, f.aircraftReg != nil,
              [.scheduled, .boarding].contains(f.phase(at: now)) else { return false }
        let untilDep = f.depTime.timeIntervalSince(now)
        guard untilDep > 15 * 60, untilDep < 8 * 3600 else { return false }
        // Another aircraft was assigned: what is known about the old one says nothing any more.
        if let i = f.inbound, i.reg != f.aircraftReg { return true }
        guard f.inbound?.landed != true else { return false }
        guard let last = UserDefaults.standard.object(forKey: "monitor.inb.\(f.id)") as? Date else { return true }
        return now.timeIntervalSince(last) >= (untilDep < 3 * 3600 ? 45 : 90) * 60
    }

    /// Landed only when the provider says so, not because the expected time has passed.
    static func leg(_ i: Flight, reg: String?) -> InboundLeg {
        InboundLeg(code: i.code, from: i.dep, arrSched: i.arrSched, arrTime: i.arrTime,
                   landed: i.apiStatus == .landed || i.apiStatus == .arrived, cancelled: i.phase() == .cancelled, checkedAt: .now, reg: reg)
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

    /// My flights that connect, paired by their planned times, so a pair stays a pair when the first one
    /// is now expected to land after the second one leaves.
    static func connections(_ flights: [Flight]) -> [Connection] {
        let list = flights.filter { $0.isActive() && $0.archived != true && $0.phase() != .cancelled }.sorted { $0.depSched < $1.depSched }
        return zip(list, list.dropFirst()).compactMap { a, b in
            let gap = b.depSched.timeIntervalSince(a.arrSched)
            return a.arr.iata == b.dep.iata && gap > 0 && gap < 24 * 3600 ? Connection(inbound: a, outbound: b) : nil
        }
    }

    /// One alert per connection when it gets too short, and again each time it loses another 15 minutes.
    static func notifyConnections(_ flights: [Flight]) {
        for c in connections(flights) where c.tone == .red && c.inbound.notify && [.scheduled, .boarding].contains(c.outbound.phase()) {
            guard !Notifications.alreadyTold("\(c.outbound.id)-conn-\(Int((c.time / 900).rounded(.down)))") else { continue }
            Notifications.post(c.outbound, "Connection at risk",
                               c.time <= 0 ? "\(c.inbound.code) is now expected to land after \(c.outbound.code) leaves."
                               : "\(Fmt.duration(c.time)) at \(c.airport.iata) between \(c.inbound.code) and \(c.outbound.code). A change of planes like this usually needs about \(Fmt.duration(c.minimum)).")
        }
    }

    // MARK: Day-before check

    /// The refresh 8 to 36 hours before departure says what it found, once, even when nothing changed.
    /// True when it said so, changes included.
    static func dayBefore(old: Flight, new: Flight) -> Bool {
        let untilDep = new.depTime.timeIntervalSinceNow
        // Only when the provider answered just now; a refresh that found nothing checked nothing.
        guard let at = new.dataAt, at.timeIntervalSinceNow > -60,
              new.notify, new.isReal, untilDep > 8 * 3600, untilDep < 36 * 3600, new.phase() == .scheduled,
              !Notifications.alreadyTold("\(new.id)-daybefore") else { return false }
        let changes = old.changes(to: new).map(\.text)
        var parts = ["Departs \(Fmt.date(new.depTime, new.dep.timeZone, "EEE")) \(Fmt.time(new.depTime, new.dep.timeZone))"]
        if let t = new.depTerminal { parts.append("Terminal \(t)") }
        parts.append(new.depDelay >= 5 ? "\(Fmt.duration(Double(new.depDelay) * 60)) late" : "on time")
        let body = parts.joined(separator: ", ") + ". " + (changes.isEmpty ? "No changes found." : "Changed: " + changes.joined(separator: "; ") + ".")
        Notifications.post(new, "Day-before check", body)
        return true
    }

    // MARK: Departure airport

    /// Delays at the departure airport, told once 2 to 4 hours before departure (2 units, shared with the airport page).
    static func airportDue(_ f: Flight, now: Date = .now) -> Bool {
        let untilDep = f.depTime.timeIntervalSince(now)
        return f.isReal && f.notify && f.archived != true && f.phase(at: now) == .scheduled
            && untilDep > 2 * 3600 && untilDep < 4 * 3600
            && !UserDefaults.standard.bool(forKey: "monitor.ap.\(f.id)")
            && (AirportBoard.saved(f.dep.iata, hours: 1) != nil || Quota.canSpend(.aerodatabox, manual: false, cost: AirportBoard.cost))
    }

    static func checkAirport(_ f: Flight) async {
        let board: AirportBoard?
        if let hit = AirportBoard.saved(f.dep.iata, hours: 1) { board = hit } else {
            do { board = try await AirportBoard.load(f.dep) } catch {
                // No connection: nothing was charged, so try again at the next refresh.
                if !(error is URLError) { UserDefaults.standard.set(true, forKey: "monitor.ap.\(f.id)") }
                return
            }
        }
        UserDefaults.standard.set(true, forKey: "monitor.ap.\(f.id)")
        guard let side = board.flatMap({ $0.recent($0.departures) }), side.tone != .green else { return }
        var body = "\(side.word) delays at \(f.dep.iata) over the last two hours"
        if side.median >= 5 { body += ", departures typically \(Fmt.duration(Double(side.median) * 60)) late" }
        if side.cancelled > 0 { body += ", \(side.cancelled) of \(side.total) cancelled" }
        Notifications.post(f, "Delays at \(f.dep.city)", body + ".")
    }
}
