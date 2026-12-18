import SwiftUI

enum Route: Hashable {
    case flight(String)
}

enum AppTab: Hashable {
    case flights, friends, passport, search
}

/// Liquid Glass tab bar with a Search tab, and a "now flying" accessory above it.
struct RootView: View {
    @EnvironmentObject private var store: FlightStore
    @State private var tab: AppTab = .flights
    @State private var flightsPath: [Route] = []
    @State private var friendsPath: [Route] = []
    @State private var passportPath: [Route] = []
    @State private var showAdd = false
    @State private var showImport = false
    /// Screenshot mode only.
    @State private var airport: Place?
    @State private var showSettings = false
    @State private var showPreview = false
    @State private var passportRange: PassportPeriod = .all
    @State private var showPrefs = false
    @State private var shared: SharedItem?
    @State private var showReview = false
    /// Screenshot mode only; the app opens Airports from the map.
    @State private var showAirports = false

    private struct SharedItem: Identifiable { let flight: Flight; let name: String?; var id: String { flight.id } }

    @State private var showAircraft = false
    @State private var showKeys = false
    @State private var banner: String?
    @State private var addedCount = 0

    var body: some View {
        TabView(selection: $tab) {
            Tab("My Flights", systemImage: "airplane", value: AppTab.flights) {
                NavigationStack(path: $flightsPath) {
                    MyFlightsView(path: $flightsPath, showSettings: $showSettings, onAdd: { showAdd = true })
                        .navigationDestination(for: Route.self, destination: destination)
                }
            }
            Tab("Friends", systemImage: "person.2.fill", value: AppTab.friends) {
                NavigationStack(path: $friendsPath) {
                    FriendsView(path: $friendsPath)
                        .navigationDestination(for: Route.self, destination: destination)
                }
            }
            Tab("Passport", systemImage: "globe.asia.australia.fill", value: AppTab.passport) {
                NavigationStack(path: $passportPath) {
                    PassportView(range: $passportRange, path: $passportPath)
                        .navigationDestination(for: Route.self, destination: destination)
                }
            }
            // Search is a sheet over the map, so this tab only opens it.
            Tab(value: AppTab.search, role: .search) { Color.clear }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .onChange(of: tab) { old, new in
            if new == .search { tab = old == .search ? .flights : old; showAdd = true }
        }
        .sheet(isPresented: $showAdd) {
            NavigationStack {
                SearchFlightsView(onAdd: { f in open(store.add(f), "\(f.code) added") }, onOpen: { id in open(id, "\(store.flight(id)?.code ?? "Flight") saved") })
            }
            .environmentObject(store)
            .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showImport) { ImportSheet(open: { id in open(id, "Flight saved") }).environmentObject(store) }
        .sheet(item: $airport) { AirportSheet(place: $0).environmentObject(store) }
        .sensoryFeedback(.success, trigger: addedCount)
        .sensoryFeedback(.selection, trigger: tab)
        .environment(\.openProfile, { action in
            switch action {
            case .friends: tab = .friends
            case .log: tab = .passport
            case .settings: showPrefs = true
            case .refresh: Task { await store.refresh(manual: true) }
            }
        })
        .sheet(item: $shared) { s in
            SharedFlightSheet(flight: s.flight, name: s.name) { mine in
                tab = mine ? .flights : .friends
                show("\(s.flight.code) added")
            }
            .environmentObject(store)
        }
        .sheet(isPresented: $showAirports) { AirportsListSheet().environmentObject(store) }
        .fullScreenCover(isPresented: $showReview) {
            YearReviewView(year: 2026, flights: PassportPeriod.all.filter(store.flights))
        }
        .sheet(isPresented: $showPrefs) { SettingsView().environmentObject(store) }
        .fullScreenCover(isPresented: $showAircraft) { AircraftGallery() }
        .sheet(isPresented: $showKeys) { KeysSheet().environmentObject(store) }
        .fullScreenCover(isPresented: $showPreview) {
            PreviewGalleryView()
        }
        .overlay(alignment: .top) {
            if let banner {
                Text(banner)
                    .font(.subheadline.weight(.bold))
                    .padding(.horizontal, 18).padding(.vertical, 10)
                    .glassEffect(.regular, in: .capsule)
                    .padding(.top, 8)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .alert("Couldn't update", isPresented: Binding(get: { store.lastError != nil }, set: { if !$0 { store.lastError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(store.lastError ?? "")
        }
        .onOpenURL { url in Task { await openLink(url) } }
        .onChange(of: store.statusMessage) { _, msg in
            if let msg { show(msg); store.statusMessage = nil }
        }
        .onAppear(perform: openScreenFromLaunchArguments)
    }

    @ViewBuilder
    private func destination(_ route: Route) -> some View {
        switch route {
        case .flight(let id): FlightDetailView(flightId: id)
        }
    }

    /// Closes the sheets and shows a flight that was just added or changed.
    private func open(_ id: String, _ text: String) {
        showAdd = false
        showImport = false
        tab = .flights
        flightsPath = [.flight(id)]
        addedCount += 1
        show(text)
    }

    private func show(_ text: String) {
        withAnimation(.spring) { banner = text }
        Task {
            try? await Task.sleep(for: .seconds(2.2))
            // Only clear this banner, not a newer one shown since.
            if banner == text { withAnimation(.spring) { banner = nil } }
        }
    }

    /// windowseat://add?flight=QF11&date=2026-12-10 links shared by friends.
    private func openLink(_ url: URL) async {
        if let s = await WebLink.parse(url) { shared = SharedItem(flight: s.flight, name: s.name); return }
        guard let link = FlightLink.parse(url) else { return }
        do {
            let legs = try await FlightService.search(airline: link.airline, number: link.number, date: link.date)
            guard let f = legs.first(where: { $0.dep.iata == link.from }) ?? legs.first else { show("Flight not found"); return }
            open(store.add(f), "\(f.code) added")
        } catch {
            show(error.localizedDescription)
        }
    }

    /// Screenshot mode: `-screen flights|detail|search|friends|passport|settings`.
    private func openScreenFromLaunchArguments() {
        switch UserDefaults.standard.string(forKey: "screen") {
        case "detail", "share", "gates":
            if let f = store.flights.first(where: { $0.phase().isAirborne }) ?? store.flights.first {
                flightsPath = [.flight(f.id)]
            }
        case "checklist", "outlook":
            if let f = store.flights.first(where: { $0.phase() == .scheduled }) { flightsPath = [.flight(f.id)] }
        case "boarding":
            if let f = store.flights.first(where: { $0.phase() == .boarding }) { flightsPath = [.flight(f.id)] }
        case "landed":
            if let f = store.flights.first(where: { $0.phase() == .landed && $0.baggage != nil }) { flightsPath = [.flight(f.id)] }
        case "preview": showPreview = true
        case "search", "searchCity", "knownRoute", "route": showAdd = true
        case "import": showImport = true
        case "airport", "airportBoard": airport = Airports.find("SYD")
        case "airports": showAirports = true
        case "friends", "friendIntro", "editFriend": tab = .friends
        case "passportStats", "delayReport", "aircraftStats": tab = .passport
        case "prefs": showPrefs = true
        case "aircraft": showAircraft = true
        case "keys": showKeys = true
        case "passport": tab = .passport
        case "settings": showPrefs = true
        case "review": showReview = true
        case "sharedFlight": if let f = store.flights.first { shared = SharedItem(flight: f, name: "Alex") }
        default: break
        }
    }
}

enum ScreenshotMode {
    /// True when launched by the screenshot job, so no permission prompts cover the UI.
    static var isOn: Bool { UserDefaults.standard.string(forKey: "screen") != nil }
}

/// Mini "now playing"-style bar above the tab bar for the flight that matters right now.
struct NowFlyingAccessory: View {
    @EnvironmentObject private var store: FlightStore
    let open: (String) -> Void

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { ctx in
            if let f = SharedStore.featuredFlight(store.flights, now: ctx.date) {
                let h = f.headline(at: ctx.date)
                Button { open(f.id) } label: {
                    HStack(spacing: 10) {
                        AirlineBadge(code: f.airline, size: 26)
                        VStack(alignment: .leading, spacing: 0) {
                            Text("\(f.code) · \(f.dep.iata) → \(f.arr.iata)").font(.footnote.weight(.bold))
                            Text(h.title).font(.caption).foregroundStyle(h.tone == .neutral ? Color.secondary : h.tone.color)
                        }
                        Spacer()
                        if f.phase(at: ctx.date).isAirborne {
                            Gauge(value: f.progress(at: ctx.date)) { EmptyView() }
                                .gaugeStyle(.accessoryCircularCapacity)
                                .tint(h.tone == .neutral ? .blue : h.tone.color)
                                .scaleEffect(0.5)
                                .frame(width: 30, height: 30)
                        }
                    }
                    .padding(.horizontal, 14)
                }
                .buttonStyle(.plain)
            } else {
                Label("No flights coming up", systemImage: "airplane").font(.footnote).foregroundStyle(.secondary)
            }
        }
    }
}
