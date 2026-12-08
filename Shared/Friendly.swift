import Foundation

/// Warm, human wording for the app. Keeps the tone in one place.
enum Friendly {
    static func greeting(at now: Date = .now) -> String {
        switch Calendar.current.component(.hour, from: now) {
        case 5..<12: "Good morning"
        case 12..<17: "Good afternoon"
        case 17..<22: "Good evening"
        default: "Hello, night owl"
        }
    }

    /// One friendly line for the top of My Flights.
    static func summary(_ flights: [Flight], now: Date = .now) -> String {
        let active = SharedStore.upcoming(flights, now: now)
        if let f = active.first(where: { $0.phase(at: now).isAirborne }) {
            return "\(f.code) is on its way to \(f.arr.city) – \(Fmt.duration(f.arrTime.timeIntervalSince(now))) to go."
        }
        if let f = active.first(where: { $0.phase(at: now) == .boarding }) {
            return "\(f.code) is boarding. Have a great flight!"
        }
        if let f = active.first(where: { $0.phase(at: now) == .scheduled }) {
            let d = f.daysUntil(now: now)
            let when = d <= 0 ? "later today" : d == 1 ? "tomorrow" : "in \(d) days"
            return "Next up: \(f.arr.city), \(when)."
        }
        return "No trips planned yet. Where to next?"
    }

    /// A short, kind status line for a flight.
    static func status(_ f: Flight, now: Date = .now) -> String {
        let p = f.phase(at: now)
        switch p {
        case .cancelled:
            return "Sorry, this flight has been cancelled. \(f.airlineName) can help you rebook."
        case .diverted:
            return "This flight has been diverted. Hang tight for an update from \(f.airlineName)."
        case .landed:
            let since = now.timeIntervalSince(f.arrTime)
            if since < 45 * 60, let belt = f.baggage { return "Welcome to \(f.arr.city)! Bags are heading to belt \(belt)." }
            return "Welcome to \(f.arr.city)!"
        case .enroute, .departed:
            let left = f.arrTime.timeIntervalSince(now)
            if left < 40 * 60 { return "Almost there. Descent into \(f.arr.city) starts soon." }
            if f.progress(at: now) < 0.1 { return "Wheels up! Sit back and enjoy the flight." }
            return "Cruising along. Sit back and enjoy the flight."
        case .boarding:
            return f.depGate.map { "Boarding now at gate \($0). Find your seat and settle in." } ?? "Boarding now. Find your seat and settle in."
        case .scheduled:
            let until = f.depTime.timeIntervalSince(now)
            if f.depDelay >= 15 { return "Running a little late, but you've got extra time to grab a coffee." }
            if until < 3 * 3600 { return "Time to head to the airport." }
            if until < 24 * 3600 { return "Flying soon. Don't forget your passport and charger!" }
            return "Relax, there's plenty of time."
        }
    }
}
