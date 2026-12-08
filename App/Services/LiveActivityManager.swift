import Foundation
import ActivityKit

/// Starts, updates and ends Live Activities (Lock Screen + Dynamic Island).
/// Without paid push notifications, the app updates them itself whenever it refreshes;
/// the countdown and progress bar animate on their own between updates.
enum LiveActivityManager {
    static var enabled: Bool { ActivityAuthorizationInfo().areActivitiesEnabled }

    /// Show a Live Activity from 4 hours before departure until 30 minutes after landing.
    static func shouldShow(_ f: Flight, now: Date = .now) -> Bool {
        guard f.liveActivity else { return false }
        let p = f.phase(at: now)
        if p == .cancelled { return false }
        if p == .landed { return now.timeIntervalSince(f.arrTime) < 30 * 60 }
        return f.depTime.timeIntervalSince(now) < 4 * 3600
    }

    static func current(_ id: String) -> Activity<FlightActivityAttributes>? {
        Activity<FlightActivityAttributes>.activities.first { $0.attributes.flightId == id }
    }

    static func start(_ f: Flight) {
        guard enabled, current(f.id) == nil else { return }
        let content = ActivityContent(state: FlightActivityAttributes.ContentState(flight: f), staleDate: f.arrTime.addingTimeInterval(3600))
        _ = try? Activity.request(attributes: FlightActivityAttributes(flightId: f.id), content: content, pushType: nil)
    }

    static func end(_ id: String) {
        guard let a = current(id) else { return }
        Task { await a.end(nil, dismissalPolicy: .immediate) }
    }

    /// Bring all activities in line with the flight list.
    static func sync(_ flights: [Flight], now: Date = .now) {
        let byId = Dictionary(flights.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        for a in Activity<FlightActivityAttributes>.activities {
            guard let f = byId[a.attributes.flightId] else {
                Task { await a.end(nil, dismissalPolicy: .immediate) }
                continue
            }
            if !shouldShow(f, now: now) {
                Task { await a.end(ActivityContent(state: FlightActivityAttributes.ContentState(flight: f), staleDate: nil), dismissalPolicy: .after(now.addingTimeInterval(15 * 60))) }
            } else if a.content.state.flight != f {
                Task { await a.update(ActivityContent(state: FlightActivityAttributes.ContentState(flight: f), staleDate: f.arrTime.addingTimeInterval(3600))) }
            }
        }
        for f in flights where shouldShow(f, now: now) && current(f.id) == nil && f.phase(at: now) != .landed {
            start(f)
        }
    }
}
