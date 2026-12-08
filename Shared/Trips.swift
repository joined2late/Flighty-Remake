import Foundation

/// A trip: flights that connect (next leg leaves from where the last one landed within 24 hours).
struct Trip: Identifiable, Hashable {
    var flights: [Flight]
    var id: String { flights.first?.id ?? UUID().uuidString }

    var first: Flight { flights[0] }
    var last: Flight { flights[flights.count - 1] }
    var origin: Place { first.dep }
    var destination: Place { last.arr }
    var isMultiLeg: Bool { flights.count > 1 }
    var totalTime: TimeInterval { last.arrTime.timeIntervalSince(first.depTime) }

    var title: String {
        isMultiLeg ? "\(origin.city) to \(destination.city)" : "\(first.code) to \(destination.city)"
    }

    /// Layover between each pair of legs.
    var connections: [Connection] {
        zip(flights, flights.dropFirst()).map { Connection(inbound: $0.0, outbound: $0.1) }
    }

    static func group(_ flights: [Flight]) -> [Trip] {
        let sorted = flights.sorted { $0.depTime < $1.depTime }
        var trips: [Trip] = []
        for f in sorted {
            if var t = trips.last,
               t.last.arr.iata == f.dep.iata,
               f.depTime > t.last.arrTime,
               f.depTime.timeIntervalSince(t.last.arrTime) < 24 * 3600 {
                t.flights.append(f)
                trips[trips.count - 1] = t
            } else {
                trips.append(Trip(flights: [f]))
            }
        }
        return trips
    }
}

/// Connection assistant: how long you have between flights and whether that's tight.
struct Connection: Hashable {
    var inbound: Flight
    var outbound: Flight

    var airport: Place { inbound.arr }
    var time: TimeInterval { outbound.depTime.timeIntervalSince(inbound.arrTime) }
    /// Minimum connection times: domestic-style legs need less than international ones.
    var minimum: TimeInterval {
        let sameCountryish = inbound.dep.tz.split(separator: "/").first == outbound.arr.tz.split(separator: "/").first
        return (sameCountryish ? 40 : 75) * 60
    }

    var tone: Tone {
        if time < minimum { return .red }
        if time < minimum + 30 * 60 { return .orange }
        return .green
    }

    var verdict: String {
        switch tone {
        case .red: "Tight connection"
        case .orange: "Short connection"
        default: "Comfortable connection"
        }
    }
}

/// One step of a flight's day, from check-in to bags.
struct TimelineEvent: Identifiable, Hashable {
    var id: String { title }
    var title: String
    var detail: String
    var time: Date
    var tz: TimeZone
    var symbol: String
    var isEstimate: Bool
}

extension Flight {
    /// The flight's day as a timeline. Times without live data are estimates based on the schedule.
    var timeline: [TimelineEvent] {
        let dz = dep.timeZone, az = arr.timeZone
        let gate = [depTerminal.map { "Terminal \($0)" }, depGate.map { "Gate \($0)" }].compactMap { $0 }.joined(separator: ", ")
        let arrGateText = [arrTerminal.map { "Terminal \($0)" }, arrGate.map { "Gate \($0)" }].compactMap { $0 }.joined(separator: ", ")
        let takeoff = depActual ?? depTime.addingTimeInterval(15 * 60)
        let landing = arrActual ?? arrTime.addingTimeInterval(-8 * 60)
        return [
            TimelineEvent(title: "Check-in closes", detail: dep.name, time: depTime.addingTimeInterval(-60 * 60), tz: dz, symbol: "person.badge.clock", isEstimate: true),
            TimelineEvent(title: "Boarding", detail: gate.isEmpty ? "Gate to be announced" : gate, time: depTime.addingTimeInterval(-40 * 60), tz: dz, symbol: "figure.walk", isEstimate: true),
            TimelineEvent(title: "Gate closes", detail: depGate.map { "Gate \($0)" } ?? "", time: depTime.addingTimeInterval(-15 * 60), tz: dz, symbol: "door.left.hand.closed", isEstimate: true),
            TimelineEvent(title: "Pushback", detail: Fmt.delay(depDelay), time: depTime, tz: dz, symbol: "arrow.uturn.backward", isEstimate: depActual == nil),
            TimelineEvent(title: "Takeoff", detail: dep.city, time: takeoff, tz: dz, symbol: "airplane.departure", isEstimate: depActual == nil),
            TimelineEvent(title: "Landing", detail: arr.city, time: landing, tz: az, symbol: "airplane.arrival", isEstimate: arrActual == nil),
            TimelineEvent(title: "At the gate", detail: arrGateText.isEmpty ? Fmt.delay(arrDelay) : arrGateText, time: arrTime, tz: az, symbol: "door.right.hand.open", isEstimate: arrActual == nil),
            TimelineEvent(title: "Bags", detail: baggage.map { "Belt \($0)" } ?? "Belt to be announced", time: arrTime.addingTimeInterval(25 * 60), tz: az, symbol: "suitcase.rolling", isEstimate: true),
        ]
    }

    /// "+3h" / "−18h" / "Same time zone" for jet-lag planning.
    var timeZoneChange: String {
        let d = arr.timeZone.secondsFromGMT(for: arrTime) - dep.timeZone.secondsFromGMT(for: depTime)
        if d == 0 { return "Same time zone" }
        let h = Double(d) / 3600
        let text = h == h.rounded() ? String(format: "%+.0fh", h) : String(format: "%+.1fh", h)
        return "\(text) time change"
    }

    /// Days until departure, for trip countdowns.
    func daysUntil(now: Date = .now) -> Int {
        Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: now), to: Calendar.current.startOfDay(for: depTime)).day ?? 0
    }
}
