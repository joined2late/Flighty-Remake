import Foundation
import ActivityKit

/// Starts, updates and ends Live Activities (Lock Screen + Dynamic Island).
/// Without paid push notifications, the app updates them itself whenever it refreshes;
/// the countdown and progress bar animate on their own between updates.
enum LiveActivityManager {
    static var enabled: Bool { ActivityAuthorizationInfo().areActivitiesEnabled }

    /// Flights already given a Live Activity. Each flight starts one automatically only once, so an
    /// activity the user swipes away doesn't come back. Toggling it on again on the flight page resets this.
    private static let startedKey = "liveActivity.started"
    private static var started: Set<String> {
        get { Set(UserDefaults.standard.stringArray(forKey: startedKey) ?? []) }
        set { UserDefaults.standard.set(Array(newValue.suffix(200)), forKey: startedKey) }
    }

    static func allowRestart(_ id: String) { started.remove(id) }

    /// Show a Live Activity from 4 hours before departure until 30 minutes after landing.
    static func shouldShow(_ f: Flight, now: Date = .now) -> Bool {
        guard f.liveActivity else { return false }
        let p = f.phase(at: now)
        if p == .cancelled { return false }
        if p == .landed { return now.timeIntervalSince(f.arrTime) < 30 * 60 }
        return f.depTime.timeIntervalSince(now) < 4 * 3600
    }

    static func current(_ id: String) -> Activity<FlightActivityAttributes>? {
        Activity<FlightActivityAttributes>.activities.first { $0.attributes.flightId == id && $0.activityState == .active }
    }

    /// Live Activity content is capped at 4 KB, so leave out free text the activity never shows.
    /// The booking code stays: the Lock Screen shows it (it's at most 12 characters).
    private static func state(_ f: Flight) -> FlightActivityAttributes.ContentState {
        var slim = f
        slim.notes = nil
        slim.updates = nil; slim.leave = nil
        slim.booking = f.booking.map { String($0.prefix(12)) }
        return FlightActivityAttributes.ContentState(flight: slim)
    }

    static func start(_ f: Flight) {
        guard enabled, current(f.id) == nil, !started.contains(f.id) else { return }
        let content = ActivityContent(state: state(f), staleDate: f.arrTime.addingTimeInterval(3600))
        if (try? Activity.request(attributes: FlightActivityAttributes(flightId: f.id), content: content, pushType: nil)) != nil {
            started.insert(f.id)
        }
    }

    static func end(_ id: String) {
        guard let a = current(id) else { return }
        Task { await a.end(nil, dismissalPolicy: .immediate) }
    }

    /// Bring all activities in line with the flight list.
    static func sync(_ flights: [Flight], now: Date = .now) {
        let byId = Dictionary(flights.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        for a in Activity<FlightActivityAttributes>.activities where a.activityState == .active {
            guard let f = byId[a.attributes.flightId] else {
                Task { await a.end(nil, dismissalPolicy: .immediate) }
                continue
            }
            if !f.liveActivity {
                // Turned off by the user: remove it straight away.
                Task { await a.end(nil, dismissalPolicy: .immediate) }
            } else if !shouldShow(f, now: now) {
                Task { await a.end(ActivityContent(state: state(f), staleDate: nil), dismissalPolicy: .after(now.addingTimeInterval(15 * 60))) }
            } else if a.content.state != state(f) {
                Task { await a.update(ActivityContent(state: state(f), staleDate: f.arrTime.addingTimeInterval(3600))) }
            }
        }
        for f in flights where shouldShow(f, now: now) && current(f.id) == nil && f.phase(at: now) != .landed {
            start(f)
        }
    }
}
