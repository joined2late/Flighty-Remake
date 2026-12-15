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

    /// iOS ends every Live Activity after eight hours. On a longer flight it may start again;
    /// one the user swiped away earlier than that stays away.
    private static let sinceKey = "liveActivity.since"
    private static func endedBySystem(_ id: String, now: Date) -> Bool {
        guard let since = (UserDefaults.standard.dictionary(forKey: sinceKey) as? [String: Double])?[id] else { return false }
        return now.timeIntervalSince1970 - since > 7.8 * 3600
    }

    /// Show a Live Activity from 4 hours before departure until 30 minutes after landing.
    static func shouldShow(_ f: Flight, now: Date = .now) -> Bool {
        guard f.liveActivity else { return false }
        let p = f.phase(at: now)
        if p == .cancelled { return false }
        if p == .landed { return now.timeIntervalSince(f.arrTime) < 30 * 60 }
        return f.depTime.timeIntervalSince(now) < 4 * 3600
    }

    /// On the Lock Screen now. "Stale" ones are still there; they only passed their `staleDate`.
    private static func isShowing(_ a: Activity<FlightActivityAttributes>) -> Bool { a.activityState == .active || a.activityState == .stale }

    /// iOS draws the activity again at this moment, also when the app is closed and there's no connection. So it changes
    /// from "Departs in" to "Lands in" at departure, and to "Landed" at arrival, by itself.
    private static func redraw(_ f: Flight, now: Date = .now) -> Date? {
        if f.depTime > now { return f.depTime.addingTimeInterval(1) }
        return f.arrTime > now ? f.arrTime.addingTimeInterval(1) : nil
    }

    static func current(_ id: String) -> Activity<FlightActivityAttributes>? {
        Activity<FlightActivityAttributes>.activities.first { $0.attributes.flightId == id && isShowing($0) }
    }

    /// Live Activity content is capped at 4 KB, so leave out free text the activity never shows.
    /// The booking code stays: the Lock Screen shows it (it's at most 12 characters).
    private static func state(_ f: Flight) -> FlightActivityAttributes.ContentState {
        var slim = f
        slim.notes = nil
        slim.updates = nil; slim.leave = nil; slim.checklist = nil; slim.inbound = nil; slim.dataAt = nil
        slim.booking = f.booking.map { String($0.prefix(12)) }
        return FlightActivityAttributes.ContentState(flight: slim)
    }

    static func start(_ f: Flight) {
        guard enabled, current(f.id) == nil, !started.contains(f.id) || endedBySystem(f.id, now: .now) else { return }
        let content = ActivityContent(state: state(f), staleDate: redraw(f))
        if (try? Activity.request(attributes: FlightActivityAttributes(flightId: f.id), content: content, pushType: nil)) != nil {
            started.insert(f.id)
            var since = (UserDefaults.standard.dictionary(forKey: sinceKey) as? [String: Double] ?? [:]).filter { Date.now.timeIntervalSince1970 - $0.value < 3 * 86_400 }
            since[f.id] = Date.now.timeIntervalSince1970
            UserDefaults.standard.set(since, forKey: sinceKey)
        }
    }

    static func end(_ id: String) {
        guard let a = current(id) else { return }
        Task { await a.end(nil, dismissalPolicy: .immediate) }
    }

    /// Bring all activities in line with the flight list.
    static func sync(_ flights: [Flight], now: Date = .now) {
        let byId = Dictionary(flights.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        for a in Activity<FlightActivityAttributes>.activities where isShowing(a) {
            guard let f = byId[a.attributes.flightId] else {
                Task { await a.end(nil, dismissalPolicy: .immediate) }
                continue
            }
            if !f.liveActivity {
                // Turned off by the user: remove it straight away.
                Task { await a.end(nil, dismissalPolicy: .immediate) }
            } else if !shouldShow(f, now: now) {
                Task { await a.end(ActivityContent(state: state(f), staleDate: nil), dismissalPolicy: .after(now.addingTimeInterval(15 * 60))) }
            } else if a.content.state != state(f) || a.activityState == .stale && redraw(f, now: now) != nil {
                Task { await a.update(ActivityContent(state: state(f), staleDate: redraw(f))) }
            }
        }
        for f in flights where shouldShow(f, now: now) && current(f.id) == nil && f.phase(at: now) != .landed {
            start(f)
        }
    }
}
