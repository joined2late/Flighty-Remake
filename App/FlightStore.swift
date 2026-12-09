import Foundation
import SwiftUI
import WidgetKit
import BackgroundTasks

@MainActor
final class FlightStore: ObservableObject {
    @Published private(set) var flights: [Flight] = []
    @Published private(set) var friends: [Friend] = []
    @Published var lastError: String?
    @Published var isRefreshing = false
    /// Short result of a manual refresh, shown as a banner ("2 flights updated").
    @Published var statusMessage: String?

    static let refreshTaskId = "com.windowseat.refresh"

    init() {
        // Testing scenarios from launch arguments: -scenario empty | showcase
        switch UserDefaults.standard.string(forKey: "scenario") {
        case "empty":
            flights = []; friends = []
            persist()
            return
        case "showcase":
            flights = Demo.showcase(); friends = Demo.seed().friends
            persist()
            return
        default:
            break
        }
        // Seed sample data only on a true first launch. If saved data can't be read, keep a backup
        // and start empty rather than replacing the user's flights with demo data.
        if !SharedStore.hasSavedFlights {
            let seed = Demo.seed()
            flights = seed.flights; friends = seed.friends
            persist()
        } else {
            if let f = SharedStore.loadFlights() { flights = f } else { SharedStore.backUpUnreadableData() }
            friends = SharedStore.loadFriends() ?? []
        }
    }

    // MARK: Editing

    func add(_ f: Flight) {
        var f = f
        // Adding a flight you already track keeps your seat, booking and notes.
        if let old = flights.first(where: { $0.id == f.id }) {
            f.seat = f.seat ?? old.seat; f.booking = f.booking ?? old.booking; f.notes = f.notes ?? old.notes
        }
        flights.removeAll { $0.id == f.id }
        flights.insert(f, at: 0)
        persist()
    }

    func update(_ id: String, _ change: (inout Flight) -> Void) {
        guard let i = flights.firstIndex(where: { $0.id == id }) else { return }
        change(&flights[i])
        persist()
    }

    func remove(_ id: String) {
        flights.removeAll { $0.id == id }
        LiveActivityManager.end(id)
        persist()
    }

    func addFriend(_ f: Friend) { friends.append(f); persist() }
    func removeFriend(_ id: String) { friends.removeAll { $0.id == id }; persist() }

    /// Removes the sample flights and friends so only real flights remain.
    func removeDemo() {
        flights.removeAll { $0.source == .demo }
        friends.removeAll { $0.flight?.source == .demo || $0.flight == nil && ["f1", "f2", "f3", "f4"].contains($0.id) }
        persist()
    }

    /// Removes every flight and friend.
    func removeAll() {
        flights.forEach { LiveActivityManager.end($0.id) }
        flights = []; friends = []
        persist()
    }

    func resetDemo() {
        let seed = Demo.seed()
        flights = seed.flights; friends = seed.friends
        persist()
    }

    func flight(_ id: String) -> Flight? {
        flights.first { $0.id == id } ?? friends.compactMap(\.flight).first { $0.id == id }
    }

    // MARK: Refreshing

    /// Refresh flights. Automatic refreshes only touch flights that are due under the free-plan budgets;
    /// manual ones (pull to refresh, Refresh buttons) update real flights within a day of departure or in the air.
    func refresh(only id: String? = nil, manual: Bool = false) async {
        guard !isRefreshing else { return }   // never run two refreshes at once (double-spending calls)
        isRefreshing = true
        defer { isRefreshing = false }
        let isManual = manual || id != nil
        let now = Date.now
        let targets = flights.filter { f in
            if let id { return f.id == id }
            if isManual { return f.source != .demo && f.source != .manual && f.isActive(at: now) && f.depTime.timeIntervalSince(now) < 24 * 3600 }
            return FlightService.isDue(f, now: now) || f.phase(at: now).isAirborne
        }
        var changed = 0
        for f in targets {
            do {
                var next = try await FlightService.refresh(f, manual: isManual)
                guard let i = flights.firstIndex(where: { $0.id == f.id }) else { continue }
                // Keep edits the user made while the request was running.
                let current = flights[i]
                next.seat = current.seat; next.booking = current.booking; next.notes = current.notes
                next.notify = current.notify; next.liveActivity = current.liveActivity
                if next != current {
                    Notifications.notifyChanges(old: current, new: next)
                    flights[i] = next
                    changed += 1
                }
            } catch {
                // Count the attempt, so a failing source isn't retried (and charged) on every app open.
                if let i = flights.firstIndex(where: { $0.id == f.id }) { flights[i].updatedAt = .now }
                if isManual { lastError = error.localizedDescription }
            }
        }
        // Friends' flights: same budget rules, but only while they're near departure or in the air.
        let friendTargets = friends.compactMap(\.flight).filter { f in
            guard f.source != .demo, f.source != .manual else { return false }
            if let id { return f.id == id }
            if isManual { return f.isActive(at: now) && f.depTime.timeIntervalSince(now) < 24 * 3600 }
            return FlightService.isDue(f, now: now) || f.phase(at: now).isAirborne
        }
        for f in friendTargets {
            let next = try? await FlightService.refresh(f, manual: isManual)
            guard let i = friends.firstIndex(where: { $0.flight?.id == f.id }) else { continue }
            if var next {
                next.seat = f.seat; next.booking = f.booking; next.notes = f.notes
                next.notify = f.notify; next.liveActivity = false
                if next != f { friends[i].flight = next; changed += 1 }
            } else {
                friends[i].flight?.updatedAt = .now
            }
        }
        if isManual && id == nil && lastError == nil {
            statusMessage = targets.isEmpty ? "No real flights due for an update" : changed == 0 ? "Everything is up to date" : "\(changed) flight\(changed == 1 ? "" : "s") updated"
        }
        persist()
        scheduleBackgroundRefresh()
    }

    func scheduleBackgroundRefresh() {
        let req = BGAppRefreshTaskRequest(identifier: Self.refreshTaskId)
        let soonest = flights.compactMap { f -> Date? in
            FlightService.refreshInterval(for: f).map { f.updatedAt.addingTimeInterval($0) }
        }.min()
        req.earliestBeginDate = max(Date.now.addingTimeInterval(15 * 60), soonest ?? .now.addingTimeInterval(3600))
        try? BGTaskScheduler.shared.submit(req)
    }

    // MARK: Saving

    private func persist() {
        SharedStore.saveFlights(flights)
        SharedStore.saveFriends(friends)
        WidgetCenter.shared.reloadAllTimelines()
        LiveActivityManager.sync(flights)
        Notifications.schedule(flights.filter { $0.isActive() })
        // Logos for widgets and Live Activities, downloaded once per airline.
        let airlines = flights.map(\.airline)
        Task { await AirlineLogos.shared.fetch(airlines) }
    }
}
