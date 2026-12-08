import SwiftUI

enum Route: Hashable {
    case flight(String)
    case friends
    case passport
}

/// Apple Maps across the whole screen with a draggable sheet on top, like Maps and flight trackers.
struct RootView: View {
    @EnvironmentObject private var store: FlightStore
    @State private var path: [Route] = []
    @State private var detent: PresentationDetent = .fraction(0.45)
    @State private var passportRange: PassportRange = .thisYear

    private var mapFlights: [Flight] {
        switch path.last {
        case .flight(let id): return store.flight(id).map { [$0] } ?? []
        case .friends: return store.friends.compactMap(\.flight).filter { $0.isActive() }
        case .passport: return passportRange.filter(store.flights)
        case nil: return store.flights.filter { $0.isActive() }
        }
    }

    var body: some View {
        FlightMap(flights: mapFlights,
                  mode: path.last == .passport ? .history : .live,
                  sheetFraction: detent == .large ? 0.9 : (detent == .height(110) ? 0.15 : 0.45)) { id in
            if store.flight(id) != nil { path = [.flight(id)]; detent = .fraction(0.45) }
        }
        .ignoresSafeArea()
        .sheet(isPresented: .constant(true)) {
            NavigationStack(path: $path) {
                MyFlightsView(path: $path)
                    .navigationDestination(for: Route.self) { route in
                        switch route {
                        case .flight(let id): FlightDetailView(flightId: id)
                        case .friends: FriendsView(path: $path)
                        case .passport: PassportView(range: $passportRange, path: $path)
                        }
                    }
            }
            .presentationDetents([.height(110), .fraction(0.45), .large], selection: $detent)
            .presentationBackgroundInteraction(.enabled(upThrough: .fraction(0.45)))
            .presentationCornerRadius(32)
            .presentationDragIndicator(.visible)
            .interactiveDismissDisabled()
            .environmentObject(store)
            .onAppear { openScreenFromLaunchArguments() }
            .alert("Couldn't update", isPresented: Binding(get: { store.lastError != nil }, set: { if !$0 { store.lastError = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(store.lastError ?? "")
            }
        }
    }

    /// Screenshot mode: `-screen detail|friends|passport` (launch arguments land in UserDefaults).
    private func openScreenFromLaunchArguments() {
        let d = UserDefaults.standard
        if d.string(forKey: "detent") == "large" { detent = .large }
        switch d.string(forKey: "screen") {
        case "detail":
            if let f = store.flights.first(where: { $0.phase().isAirborne }) ?? store.flights.first {
                path = [.flight(f.id)]
            }
        case "friends": path = [.friends]
        case "passport": path = [.passport]
        default: break
        }
    }
}

enum ScreenshotMode {
    /// True when launched by the screenshot job, so no permission prompts cover the UI.
    static var isOn: Bool { UserDefaults.standard.string(forKey: "screen") != nil }
}
