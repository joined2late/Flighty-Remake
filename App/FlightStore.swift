import Foundation
import SwiftUI
import WidgetKit
import BackgroundTasks

@MainActor
final class FlightStore: ObservableObject {
    @Published private(set) var flights: [Flight] = []
    @Published private(set) var friends: [Friend] = []
    /// Airports the user starred, shown first in Airports.
    @Published private(set) var favourites: [Place] = SharedStore.loadFavourites() {
        didSet { SharedStore.saveFavourites(favourites) }
    }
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
        // The app starts empty. Sample flights appear only in the screenshot job, or from Settings.
        // If saved data can't be read, keep a backup instead of overwriting it.
        if ScreenshotMode.isOn && !SharedStore.hasSavedFlights {
            let seed = Demo.seed()
            flights = seed.flights; friends = seed.friends
            // Screenshot job only: a position, so the speed and altitude show.
            for i in flights.indices where flights[i].phase().isAirborne {
                let p = flights[i].planePosition()
                flights[i].live = LivePosition(lat: p.coordinate.latitude, lon: p.coordinate.longitude, altitudeFt: 34000, speedKt: 463, heading: p.heading, updated: .now, source: "sample")
            }
            persist()
        } else if SharedStore.hasSavedFlights {
            flights = SharedStore.loadFlights() ?? []
            // Up to 1.0.62 a forecast was saved as the expected time. Without a real update it is taken out again.
            for i in flights.indices where flights[i].depActual == nil {
                if flights[i].depEst != nil, flights[i].depEst == flights[i].depPredicted { flights[i].depEst = nil }
                if flights[i].arrActual == nil, flights[i].arrEst != nil, flights[i].arrEst == flights[i].arrPredicted { flights[i].arrEst = nil }
            }
            friends = SharedStore.loadFriends() ?? []
        }
    }

    // MARK: Editing

    func isFavourite(_ iata: String) -> Bool { favourites.contains { $0.iata == iata } }
    func removeFavourites(_ codes: Set<String>) { favourites.removeAll { codes.contains($0.iata) } }
    func toggleFavourite(_ p: Place) {
        if isFavourite(p.iata) { favourites.removeAll { $0.iata == p.iata } } else { favourites.append(p) }
    }

    /// Returns the id the flight is saved under.
    @discardableResult func add(_ f: Flight) -> String {
        var f = f
        // Adding a flight you already track keeps your seat, booking and notes.
        // One typed in, imported or scanned before is replaced by the one with live data.
        if let old = flights.first(where: { $0.id == f.id || $0.tripKey == f.tripKey }) {
            if old.isReal && !f.isReal {
                update(old.id) { $0.fillDetails(from: f); $0.archived = nil }
                return old.id
            }
            if old.id != f.id { LiveActivityManager.end(old.id); flights.removeAll { $0.id == old.id } }
            let new = f
            f.keepDetails(of: old)
            f.seat = new.seat ?? old.seat; f.booking = new.booking ?? old.booking; f.notes = new.notes ?? old.notes
            f.seatType = new.seatType ?? old.seatType; f.cabin = new.cabin ?? old.cabin
            f.archived = nil
        }
        flights.removeAll { $0.id == f.id }
        flights.insert(f, at: 0)
        persist()
        return f.id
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
    func updateFriend(_ id: String, _ change: (inout Friend) -> Void) {
        guard let i = friends.firstIndex(where: { $0.id == id }) else { return }
        change(&friends[i])
        persist()
    }

    /// Adds a flight to a friend. A flight of mine that moves to a friend leaves My Flights.
    func addFriendFlight(_ friendId: String, _ f: Flight) {
        var f = f
        f.liveActivity = false
        remove(f.id)
        updateFriend(friendId) { fr in
            fr.flights.removeAll { $0.id == f.id }
            fr.flights.append(f)
        }
    }

    func removeFriendFlight(_ flightId: String) {
        for i in friends.indices { friends[i].flights.removeAll { $0.id == flightId } }
        persist()
    }

    func friend(of flightId: String) -> Friend? { friends.first { $0.flights.contains { $0.id == flightId } } }

    /// Adds imported flights. Ones already saved (same flight number, day and route) only get details they didn't have.
    /// Returns how many are new.
    func importFlights(_ list: [Flight]) -> Int {
        var have = Set(flights.map(\.tripKey)), new: [Flight] = []
        for f in list {
            if have.insert(f.tripKey).inserted { new.append(f) }
            else if let i = flights.firstIndex(where: { $0.tripKey == f.tripKey }) { flights[i].fillDetails(from: f) }
        }
        flights.insert(contentsOf: new, at: 0)
        persist()
        return new.count
    }

    func removeFriend(_ id: String) { friends.removeAll { $0.id == id }; persist() }

    /// Removes the sample flights and friends so only real flights remain.
    func removeDemo() {
        flights.removeAll { $0.source == .demo }
        for i in friends.indices { friends[i].flights.removeAll { $0.source == .demo } }
        friends.removeAll { $0.flights.isEmpty && ["f1", "f2", "f3", "f4"].contains($0.id) }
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
        flights.first { $0.id == id } ?? friends.lazy.flatMap(\.flights).first { $0.id == id }
    }

    // MARK: Refreshing

    /// Refresh flights. Automatic refreshes only touch flights that are due under the free-plan budgets;
    /// manual ones (pull to refresh, Refresh buttons) update real flights within a day of departure or in the air.
    func refresh(only id: String? = nil, manual: Bool = false) async {
        // Never run two refreshes at once (double-spending calls). One the user asked for waits its turn.
        if isRefreshing {
            guard manual || id != nil else { return }
            for _ in 0..<60 where isRefreshing { try? await Task.sleep(for: .milliseconds(500)) }
            guard !isRefreshing else { return }
        }
        isRefreshing = true
        defer { isRefreshing = false }
        let isManual = manual || id != nil
        let now = Date.now
        let targets = flights.filter { f in
            if id == nil && f.archived == true { return false }
            if let id { return f.id == id }
            if isManual && f.isReal { return f.isActive(at: now) && f.depTime.timeIntervalSince(now) < 24 * 3600 }
            return f.source != .demo && (FlightService.isDue(f, now: now) || f.phase(at: now).isAirborne)
        }
        var changed = 0
        for f in targets {
            do {
                var next = try await FlightService.refresh(f, manual: isManual)
                guard let i = flights.firstIndex(where: { $0.id == f.id }) else { continue }
                // Keep edits the user made while the request was running.
                let current = flights[i]
                next.keepDetails(of: current)
                if next != current {
                    next.updates = Array(((current.updates ?? []) + current.changes(to: next)).suffix(40))
                    if !Monitor.dayBefore(old: current, new: next) { Notifications.notifyChanges(old: current, new: next) }
                    flights[i] = next
                    changed += 1
                }
            } catch {
                // Count the attempt, so a failing source isn't retried (and charged) on every app open.
                // Being offline isn't an attempt: nothing was charged, so try again as soon as there's a connection.
                if !(error is URLError), let i = flights.firstIndex(where: { $0.id == f.id }) {
                    flights[i].dataAt = flights[i].dataAt ?? flights[i].updatedAt
                    flights[i].updatedAt = .now
                }
                if isManual { lastError = error.localizedDescription }
            }
        }
        // Friends' flights: same budget rules, but only while they're near departure or in the air.
        let friendTargets = friends.flatMap(\.flights).filter { f in
            guard f.source != .demo else { return false }
            if let id { return f.id == id }
            if isManual && f.isReal { return f.isActive(at: now) && f.depTime.timeIntervalSince(now) < 24 * 3600 }
            return FlightService.isDue(f, now: now) || f.phase(at: now).isAirborne
        }
        for f in friendTargets {
            var next: Flight?
            var offline = false
            do { next = try await FlightService.refresh(f, manual: isManual) } catch {
                offline = error is URLError
                if id == f.id { lastError = error.localizedDescription }
            }
            guard let i = friends.firstIndex(where: { $0.flights.contains { $0.id == f.id } }),
                  let j = friends[i].flights.firstIndex(where: { $0.id == f.id }) else { continue }
            if var next {
                next.keepDetails(of: f)
                next.liveActivity = false
                if next != f {
                    next.updates = Array(((f.updates ?? []) + f.changes(to: next)).suffix(40))
                    Notifications.notifyChanges(old: f, new: next, friend: friends[i])
                    friends[i].flights[j] = next
                    changed += 1
                }
            } else if !offline {
                friends[i].flights[j].dataAt = f.dataAt ?? f.updatedAt
                friends[i].flights[j].updatedAt = .now
            }
        }
        await runMonitors()
        if isManual && id == nil && lastError == nil {
            statusMessage = targets.isEmpty ? "No real flights due for an update" : changed == 0 ? "Everything is up to date" : "\(changed) flight\(changed == 1 ? "" : "s") updated"
        }
        persist(now: true)
        scheduleBackgroundRefresh()
    }

    /// The inbound plane and the departure airport for flights close to departure, then tight connections.
    private func runMonitors() async {
        for f in flights where Monitor.inboundDue(f) && Quota.canSpend(.aerodatabox, manual: false) {
            UserDefaults.standard.set(Date.now, forKey: "monitor.inb.\(f.id)")
            let found = await InboundService.lookup(f)
            guard let i = flights.firstIndex(where: { $0.id == f.id }) else { continue }
            if let found { flights[i].inbound = Monitor.leg(found, reg: f.aircraftReg) }
            else if flights[i].inbound?.reg != f.aircraftReg { flights[i].inbound = nil }
            Monitor.notifyInbound(flights[i])
        }
        for f in flights where Monitor.airportDue(f) { await Monitor.checkAirport(f) }
        Monitor.notifyConnections(flights)
        await FavouriteAlerts.run(favourites)
    }

    func scheduleBackgroundRefresh() {
        let req = BGAppRefreshTaskRequest(identifier: Self.refreshTaskId)
        let soonest = (flights + friends.flatMap(\.flights)).compactMap { f -> Date? in
            guard let wait = FlightService.refreshInterval(for: f) else { return nil }
            // Checks get closer together 36, 24, 8 and 3 hours before departure, so don't sleep past the next of these.
            let steps: [Date] = f.isReal ? [36.0, 24, 8, 3].map { f.depTime.addingTimeInterval(-$0 * 3600) }.filter { $0 > .now } : []
            return ([f.updatedAt.addingTimeInterval(wait)] + steps).min()
        }.min()
        req.earliestBeginDate = max(Date.now.addingTimeInterval(15 * 60), soonest ?? .now.addingTimeInterval(3600))
        try? BGTaskScheduler.shared.submit(req)
    }

    // MARK: Saving

    private var publishing: Task<Void, Never>?

    /// Saves at once. Widgets, Live Activities and reminders follow half a second later, so typing a note
    /// doesn't redo them for every letter (iOS limits how often widgets may reload).
    private func persist(now: Bool = false) {
        SharedStore.saveFlights(flights)
        SharedStore.saveFriends(friends)
        publishing?.cancel()
        if now { publish(); return }
        publishing = Task {
            try? await Task.sleep(for: .milliseconds(500))
            if !Task.isCancelled { publish() }
        }
    }

    private func publish() {
        WidgetCenter.shared.reloadAllTimelines()
        LiveActivityManager.sync(flights.filter { $0.archived != true })
        Notifications.schedule(flights.filter { $0.isActive() && $0.archived != true }, friends: friends)
        // Logos for widgets and Live Activities, downloaded once per airline: tracked flights first,
        // then the rest of the list, so every logo is there without a connection.
        let airlines = (flights + friends.flatMap(\.flights)).map(\.airline)
        Task {
            await AirlineLogos.shared.fetch(airlines)
            await AirlineLogos.shared.fetch(Airlines.all.map(\.iata))
        }
    }
}
