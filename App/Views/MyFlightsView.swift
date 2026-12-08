import SwiftUI

struct MyFlightsView: View {
    @EnvironmentObject private var store: FlightStore
    @Binding var path: [Route]
    @State private var showAdd = false
    @State private var showSettings = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { ctx in
            let now = ctx.date
            let active = SharedStore.upcoming(store.flights, now: now)
            let soon = active.filter { $0.phase(at: now) != .scheduled || $0.depTime.timeIntervalSince(now) < 24 * 3600 }
            let later = active.filter { a in !soon.contains { $0.id == a.id } }
            let recent = store.flights
                .filter { !$0.isActive(at: now) && $0.arrTime > now.addingTimeInterval(-14 * 86400) }
                .sorted { $0.arrTime > $1.arrTime }.prefix(3)

            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    header
                    if active.isEmpty {
                        ContentUnavailableView {
                            Label("No upcoming flights", systemImage: "airplane.departure")
                        } description: {
                            Text("Tap + to add your next flight.")
                        }
                        .padding(.top, 20)
                    }
                    section("Today", soon, now)
                    section("Upcoming", later, now)
                    section("Recently landed", Array(recent), now)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 40)
            }
            .refreshable { await store.refresh() }
        }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showAdd) {
            AddFlightView { f in
                store.add(f)
                showAdd = false
                path = [.flight(f.id)]
            }
            .environmentObject(store)
        }
        .sheet(isPresented: $showSettings) {
            SettingsView().environmentObject(store)
        }
        .onAppear {
            switch UserDefaults.standard.string(forKey: "screen") {
            case "add": showAdd = true
            case "settings": showSettings = true
            default: break
            }
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Text("My Flights")
                .font(.system(size: 32, weight: .bold, design: .rounded))
            Spacer()
            CircleButton("person.2.fill") { path.append(.friends) }
            CircleButton("globe.asia.australia.fill") { path.append(.passport) }
            CircleButton("gearshape.fill") { showSettings = true }
            CircleButton("plus", prominent: true) { showAdd = true }
        }
        .padding(.top, 18)
        .padding(.bottom, 4)
    }

    @ViewBuilder
    private func section(_ title: String, _ flights: [Flight], _ now: Date) -> some View {
        if !flights.isEmpty {
            SectionTitle(title)
            ForEach(flights) { f in
                Button { path.append(.flight(f.id)) } label: { FlightRow(flight: f, now: now) }
                    .buttonStyle(PressableStyle())
                    .contextMenu {
                        Button(role: .destructive) { store.remove(f.id) } label: { Label("Remove", systemImage: "trash") }
                    }
            }
        }
    }
}

struct FlightRow: View {
    let flight: Flight
    let now: Date
    var subtitle: String?

    var body: some View {
        let h = flight.headline(at: now)
        let p = flight.phase(at: now)
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                AirlineBadge(code: flight.airline)
                VStack(alignment: .leading, spacing: 1) {
                    Text("\(flight.dep.iata) → \(flight.arr.iata)")
                        .font(.system(size: 19, weight: .bold, design: .rounded))
                    Text(subtitle ?? "\(flight.code) · \(Fmt.relativeDay(flight.depSched, flight.dep.timeZone, now: now))\(flight.depDelay >= 15 && p == .scheduled ? " · \(Fmt.delay(flight.depDelay))" : "")")
                        .font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 4)
                VStack(alignment: .trailing, spacing: 1) {
                    Text(h.countdown)
                        .font(.system(size: 19, weight: .bold, design: .rounded))
                        .foregroundStyle(h.tone.color)
                        .monospacedDigit()
                    Text(h.label).font(.caption).foregroundStyle(.secondary)
                }
            }
            if p.isAirborne {
                FlightProgressBar(progress: flight.progress(at: now), tint: h.tone == .neutral ? .blue : h.tone.color, showPlane: false)
                    .frame(height: 4)
            }
        }
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .foregroundStyle(.primary)
    }
}

// MARK: - Small shared pieces

struct CircleButton: View {
    let symbol: String
    var prominent = false
    let action: () -> Void

    init(_ symbol: String, prominent: Bool = false, action: @escaping () -> Void) {
        self.symbol = symbol; self.prominent = prominent; self.action = action
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .frame(width: 36, height: 36)
                .foregroundStyle(prominent ? Color.white : Color.primary)
                .background(prominent ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.quaternary), in: Circle())
        }
        .buttonStyle(.plain)
    }
}

struct SectionTitle: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text.uppercased())
            .font(.footnote.weight(.semibold))
            .foregroundStyle(.secondary)
            .padding(.top, 12)
            .padding(.leading, 6)
    }
}

struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}
