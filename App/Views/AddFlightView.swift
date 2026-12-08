import SwiftUI

/// The Search tab: type a flight number in the glass search field at the bottom.
struct SearchFlightsView: View {
    let onAdd: (Flight) -> Void

    @State private var query = ""
    @State private var dayOffset = 0
    @State private var customDate = Date.now
    @State private var results: [Flight] = []
    @State private var error: String?
    @State private var loading = false
    @State private var picked: Flight?
    @State private var showManual = false
    /// With real data, look up only when the user presses Search (each lookup is one API call).
    @State private var submitted = ""
    /// Last lookup, so coming back to this screen doesn't spend another API call.
    @State private var lastKey = ""

    private var date: Date { dayOffset == 99 ? customDate : Calendar.current.date(byAdding: .day, value: dayOffset, to: .now)! }
    private var dateString: String { Fmt.localDay(date, .current) }
    private var parsed: (airline: String, number: String)? { Airlines.parseFlightNumber(query) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                AirTitle(title: "Add a flight", subtitle: sourceNote)
                    .padding(.top, 8)

                ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(0..<7, id: \.self) { i in
                                chip(i == 0 ? "Today" : i == 1 ? "Tomorrow" : Fmt.date(Calendar.current.date(byAdding: .day, value: i, to: .now)!, .current, "EEE d"),
                                     on: dayOffset == i) { dayOffset = i }
                            }
                            DatePicker("", selection: $customDate, displayedComponents: .date)
                                .labelsHidden()
                                .onChange(of: customDate) { _, _ in dayOffset = 99 }
                        }
                        .padding(.vertical, 6)
                        .padding(.horizontal, 2)
                }
                .scrollClipDisabled()

                if query.isEmpty {
                    AirHeader("Popular from Australia")
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                        ForEach(["QF1", "QF11", "VA815", "NZ104", "EK413", "SQ222"], id: \.self) { s in
                            Button { query = s } label: {
                                HStack(spacing: 10) {
                                    AirlineBadge(code: String(s.prefix(2)), size: 30)
                                    Text(s).font(.subheadline.weight(.semibold))
                                    Spacer()
                                }
                                .glassButtonCard(radius: 20, padding: 12)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                } else if parsed == nil {
                    Text("Try an airline code and a number, like QF11 or VA815.").foregroundStyle(.secondary).glassCard()
                } else if let p = parsed {
                    AirHeader("\(Airlines.find(p.airline).name) \(p.airline) \(p.number)")
                    if loading { HStack(spacing: 10) { ProgressView(); Text("Searching…").foregroundStyle(.secondary) }.glassCard() }
                    if let error { Text(error).foregroundStyle(.red).glassCard() }
                    if FlightService.isLive && submitted != query {
                        Label("Press Search to look up \(p.airline)\(p.number). Each lookup uses one API call.", systemImage: "magnifyingglass")
                            .font(.subheadline).foregroundStyle(.secondary).glassCard()
                    } else if !loading && error == nil && results.isEmpty {
                        Text("No flights found on this date.").foregroundStyle(.secondary).glassCard()
                    }
                    ForEach(results) { f in
                        Button { picked = f } label: {
                            FlightCard(flight: f, now: .now, divider: false)
                                .glassButtonCard(radius: 26, padding: 12)
                        }
                        .buttonStyle(.plain)
                    }
                }

                Button { showManual = true } label: {
                    Label("Can't find it? Add manually", systemImage: "square.and.pencil")
                        .font(.subheadline.weight(.medium))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.glass)
                .padding(.top, 8)
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 160)
        }
        .scrollDismissesKeyboard(.interactively)
        .sensoryFeedback(.selection, trigger: dayOffset)
        .searchable(text: $query, prompt: "Flight number, e.g. QF11")
        .textInputAutocapitalization(.characters)
        .autocorrectionDisabled()
        .onSubmit(of: .search) { submitted = query }
        .task(id: "\(FlightService.isLive ? submitted : query)|\(dateString)") { await search() }
        .sheet(isPresented: $showManual) { ManualFlightView(prefill: parsed.map { "\($0.airline)\($0.number)" } ?? "") }
        .navigationDestination(item: $picked) { f in
            ConfirmAddView(flight: f, onAdd: onAdd)
        }
    }

    private var sourceNote: String {
        switch FlightService.preferred {
        case .demo, .manual: "Search any flight number"
        case .aviationstack: "AviationStack · today's flights · \(Quota.remaining(.aviationstack)) calls left"
        case .aerodatabox: "AeroDataBox · any date · \(Quota.remaining(.aerodatabox)) calls left"
        }
    }

    private func chip(_ title: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.subheadline.weight(.medium)).padding(.horizontal, 4)
        }
        .buttonStyle(on ? AnyPrimitiveButtonStyle(.glassProminent) : AnyPrimitiveButtonStyle(.glass))
    }

    private func search() async {
        error = nil
        let text = FlightService.isLive ? submitted : query
        guard !text.isEmpty, let p = Airlines.parseFlightNumber(text) else { results = []; return }
        let key = "\(FlightService.preferred.rawValue)|\(p.airline)\(p.number)|\(dateString)"
        if key == lastKey && (!results.isEmpty || error != nil) { return }
        try? await Task.sleep(for: .milliseconds(150))
        if Task.isCancelled { return }
        loading = true
        defer { loading = false }
        do {
            let r = try await FlightService.search(airline: p.airline, number: p.number, date: dateString)
            if !Task.isCancelled { results = r; lastKey = key }
        } catch {
            if !Task.isCancelled { results = []; self.error = error.localizedDescription }
        }
    }
}

/// Type-erased primitive button style, so a button can switch between glass styles.
struct AnyPrimitiveButtonStyle: PrimitiveButtonStyle {
    private let make: (Configuration) -> AnyView
    init<S: PrimitiveButtonStyle>(_ style: S) { make = { AnyView(style.makeBody(configuration: $0)) } }
    func makeBody(configuration: Configuration) -> some View { make(configuration) }
}

struct ConfirmAddView: View {
    @EnvironmentObject private var store: FlightStore
    @Environment(\.dismiss) private var dismiss
    let flight: Flight
    let onAdd: (Flight) -> Void
    @State private var forFriend = false
    @State private var friendName = ""
    @State private var seat = ""
    @State private var booking = ""
    @State private var notify = true
    @State private var liveActivity = true

    var body: some View {
        MapScaffold(flights: [flight], mapHeight: 260) {
            AirTitle(title: "Add \(flight.code)",
                     subtitle: "\(flight.airlineName) · \(Fmt.date(flight.depSched, flight.dep.timeZone, "EEEE d MMMM"))")
            FlightCard(flight: flight, now: .now, divider: false)
                .glassCard(padding: 12)
            Picker("Whose flight", selection: $forFriend) {
                Text("My Flight").tag(false)
                Text("Friend's Flight").tag(true)
            }
            .pickerStyle(.segmented)
            .padding(.vertical, 4)
            if forFriend {
                HStack { Text("Friend"); TextField("Name", text: $friendName).multilineTextAlignment(.trailing).textInputAutocapitalization(.words) }
                    .glassCard()
                Text("Friends' flights appear under Friends and don't count in your Passport.")
                    .font(.footnote).foregroundStyle(.secondary)
            } else {
            AirHeader("Your trip")
            VStack(spacing: 12) {
                HStack { Text("Seat"); TextField("Add", text: $seat).multilineTextAlignment(.trailing) }
                Divider().opacity(0.5)
                HStack { Text("Booking"); TextField("Add", text: $booking).multilineTextAlignment(.trailing).textInputAutocapitalization(.characters) }
                Divider().opacity(0.5)
                Toggle("Notifications", isOn: $notify)
                Divider().opacity(0.5)
                Toggle("Live Activity", isOn: $liveActivity)
            }
            .glassCard()
            }
            Button {
                if forFriend {
                    let palette = ["#FF9F0A", "#BF5AF2", "#64D2FF", "#FF375F", "#30D158", "#5E5CE6"]
                    let name = friendName.trimmingCharacters(in: .whitespaces)
                    store.addFriend(Friend(id: UUID().uuidString, name: name.isEmpty ? "Friend" : name,
                                           colorHex: palette[store.friends.count % palette.count], flight: flight))
                    dismiss()
                    return
                }
                var f = flight
                f.seat = seat.nilIfEmpty
                f.booking = booking.uppercased().nilIfEmpty
                f.notify = notify
                f.liveActivity = liveActivity
                onAdd(f)
            } label: {
                Text("Add Flight").font(.headline).frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent)
            .controlSize(.large)
            .padding(.top, 6)
            Text(flight.source == .demo ? "Demo flight: it boards, takes off and lands on schedule." : "Updates refresh automatically within your free-plan budget.")
                .font(.footnote).foregroundStyle(.secondary).frame(maxWidth: .infinity)
        }
        .navigationBarTitleDisplayMode(.inline)
    }
}
