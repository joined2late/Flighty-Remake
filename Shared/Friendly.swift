import Foundation

/// Short, factual status lines. Kept in one place so the tone stays consistent.
enum Friendly {
    static func status(_ f: Flight, now: Date = .now) -> String {
        switch f.phase(at: now) {
        case .cancelled:
            return "Cancelled. Contact \(f.airlineName) to rebook."
        case .diverted:
            return "Diverted. Waiting for an update from \(f.airlineName)."
        case .landed:
            if let belt = f.baggage { return "Arrived. Bags at belt \(belt)." }
            return f.arrGate.map { "Arrived at gate \($0)." } ?? "Arrived."
        case .enroute, .departed:
            let left = f.arrTime.timeIntervalSince(now)
            if left < 40 * 60 { return "Descending into \(f.arr.city)." }
            return "En route to \(f.arr.city)."
        case .boarding:
            return f.depGate.map { "Boarding at gate \($0)." } ?? "Boarding."
        case .scheduled:
            if f.depDelay >= 15 { return "Delayed \(Fmt.duration(Double(f.depDelay) * 60))." }
            if let g = f.depGate { return "Departs from gate \(g)." }
            return "On schedule."
        }
    }
}
