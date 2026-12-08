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
        if let f = SharedStore.loadFlights(), let fr = SharedStore.loadFriends() {
            flights = f; friends = fr
        } else {
            let seed = Demo.seed()
            flights = seed.flights; friends = seed.friends
            persist()
        }
    }

    // MARK: Editing

    func add(_ f: Flight) {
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

    func resetDemo() {
        let seed = Demo.seed()
        flights = seed.flights; friends = seed.friends
        persist()
    }

    func flight(_ id: String) -> Flight? {
        flights.first { $0.id == id } ?? friends.compactMap(\.flight).first { $0.id == id }
    }

    // MARK: Refreshing

    /// Refresh flights that are due under the free-plan budgets (or one flight now, when asked).
    func refresh(only id: String? = nil) async {
        isRefreshing = true
        defer { isRefreshing = false }
        let manual = id != nil
        for f in flights where (id == nil ? FlightService.isDue(f) || f.phase().isAirborne : f.id == id) {
            do {
                let next = try await FlightService.refresh(f, manual: manual)
                if next != f, let i = flights.firstIndex(where: { $0.id == f.id }) {
                    Notifications.notifyChanges(old: f, new: next)
                    flights[i] = next
                }
            } catch {
                if manual { lastError = error.localizedDescription }
            }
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
    }
}
