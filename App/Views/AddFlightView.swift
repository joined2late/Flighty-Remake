import SwiftUI

/// Add Flight: airline or flight number → departure date → tap the flight to add.
/// With real data, each date picked is one lookup (one API call); nothing is looked up while typing.
struct SearchFlightsView: View {
    let onAdd: (Flight) -> Void
    /// Opens a flight that is already saved (from a boarding pass).
    var onOpen: (String) -> Void = { _ in }

    private enum Step: Equatable { case query, date(String, String), results(String, String, Date) }

    @EnvironmentObject private var store: FlightStore
    @Environment(\.dismiss) private var dismiss
    @State private var step: Step = .query
    @State private var query = ""
    @State private var dateText = ""
    @State private var pickDate = Date.now
    @State private var showCalendar = false
    @State private var results: [Flight] = []
    @State private var error: String?
    @State private var loading = false
    @State private var needsKey = false
    @State private var showKeys = false
    /// Airports this flight number is known to serve, when there are no real times to show.
    @State private var known: [Place] = []
    @State private var manualRoute: (from: String, to: String)?
    @State private var showManual = false
    @State private var forFriend = false
    /// Find by Route, starting from an airport when one was tapped.
    private struct RouteStart: Identifiable { let from: Place?; var to: Place?; var date = Date.now; var id: String { from?.iata ?? "" } }
    @State private var routeStart: RouteStart?
    @State private var importing = false
    @State private var airports: [Place] = []
    /// A friend's flight waiting for "Whose flight?".
    @State private var friendFlight: Flight?
    @FocusState private var focused: Bool

    private var parsed: (airline: String, number: String)? { Airlines.parseFlightNumber(query) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Add Flight").font(.largeTitle.weight(.heavy))
                        subtitle.font(.body).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button { dismiss() } label: { Image(systemName: "xmark").font(.system(size: 16, weight: .bold)).frame(width: 30, height: 30) }
                        .buttonStyle(.glass).buttonBorderShape(.circle).accessibilityLabel("Close")
                }
                .padding(.top, 22).padding(.bottom, 14)

                field.padding(.bottom, 14)

                switch step {
                case .query: queryList
                case .date: dateList
                case .results: resultList
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 160)
        }
        .scrollDismissesKeyboard(.interactively)
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showManual, onDismiss: { manualRoute = nil }) {
            if case .results(let a, let n, let d) = step {
                ManualFlightView(prefill: a + n, route: manualRoute, date: d, onAdded: onOpen)
            } else {
                ManualFlightView(prefill: parsed.map { "\($0.airline)\($0.number)" } ?? "", onAdded: onOpen)
            }
        }
        .sheet(isPresented: $showKeys, onDismiss: searchAgain) {
            NavigationStack {
                DeveloperView().environmentObject(store)
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { showKeys = false } } }
            }
        }
        .sheet(item: $routeStart) { start in RouteSearchSheet(title: start.to == nil ? "Find by Route" : "Return Flight", from: start.from, to: start.to, date: start.date) { add($0) }.environmentObject(store) }
        .task(id: query) {
            let q = query.trimmingCharacters(in: .whitespaces)
            guard q.count >= 2, parsed == nil else { airports = []; return }
            try? await Task.sleep(for: .milliseconds(200))
            if !Task.isCancelled { airports = await AirportDirectory.search(q) }
        }
        .sheet(isPresented: $importing) { ImportSheet(open: onOpen).environmentObject(store) }
        .sheet(item: $friendFlight) { ChooseFriendSheet(flight: $0).environmentObject(store) }
        .sheet(isPresented: $showCalendar) {
            DatePicker("Departure date", selection: $pickDate, displayedComponents: .date)
                .datePickerStyle(.graphical).padding()
                .onChange(of: pickDate) { _, d in showCalendar = false; choose(d) }
                .safeAreaInset(edge: .bottom) {
                    // Picking the day that is already marked changes nothing, so there is a button for it.
                    Button { showCalendar = false; choose(pickDate) } label: {
                        Text("Use \(Fmt.date(pickDate, .current, "EEE d MMM"))").font(.headline).frame(maxWidth: .infinity).frame(height: 40)
                    }
                    .buttonStyle(.glassProminent).padding(.horizontal, 20).padding(.bottom, 8)
                }
                .presentationDetents([.fraction(0.65), .large])
        }
        .onAppear {
            // Screenshot mode: a real search, as it looks before a key is added.
            if UserDefaults.standard.string(forKey: "screen") == "route" { routeStart = RouteStart(from: nil); return }
            if UserDefaults.standard.string(forKey: "screen") == "searchCity" { query = "Lond"; return }
            if UserDefaults.standard.string(forKey: "screen") == "knownRoute" {
                step = .date("QF", "1"); choose(.now)
            } else {
                focused = true
            }
        }
    }

    @ViewBuilder private var subtitle: some View {
        switch step {
        case .query: Text("Enter airline, airport, or flight")
        case .date: Text("Enter departure date")
        case .results:
            Menu {
                Button("My Flights") { forFriend = false }
                Button("Friends' Flights") { forFriend = true }
            } label: {
                (Text("Tap flight to add to ") + Text(forFriend ? "Friends' Flights" : "My Flights").foregroundStyle(.primary).fontWeight(.bold)
                 + Text(" ") + Text(Image(systemName: "chevron.down")).foregroundStyle(.primary))
            }
        }
    }

    @ViewBuilder private var field: some View {
        switch step {
        case .query:
            HStack {
                TextField("Qantas, SYD, or QF1", text: $query)
                    .font(.title3)
                    .textInputAutocapitalization(.characters).autocorrectionDisabled()
                    .focused($focused)
                    .onSubmit(submit)
                if !query.isEmpty {
                    Button { query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary) }
                }
            }
            .addField()
        case .date(let a, let n), .results(let a, let n, _):
            HStack(spacing: 10) {
                Button { query = a + " "; step = .query } label: { Text(a).font(.title3.weight(.semibold)).padding(.horizontal, 18).addField() }
                Button { query = a + n; step = .query } label: { Text(n).font(.title3.weight(.semibold)).padding(.horizontal, 18).addField() }
                    .fixedSize()
                if case .results(_, _, let d) = step {
                    Button { step = .date(a, n) } label: {
                        Text(Fmt.date(d, .current, "EEE, d MMM")).font(.title3).frame(maxWidth: .infinity, alignment: .leading).addField()
                    }
                } else {
                    TextField("10/5 or Friday", text: $dateText).font(.title3).focused($focused)
                        .onSubmit { if let d = Self.parseDay(dateText) { choose(d) } }
                        .addField()
                }
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: Steps

    @ViewBuilder private var queryList: some View {
        let q = query.trimmingCharacters(in: .whitespaces)
        if q.isEmpty {
            if let f = returnOf {
                row("arrow.uturn.backward", "Return Flight", "\(f.arr.iata) → \(f.dep.iata)") {
                    routeStart = RouteStart(from: f.arr, to: f.dep, date: max(.now, f.arrTime))
                }
                Divider()
            }
            caption("FREQUENTLY USED")
            ForEach(Array(frequentAirlines.enumerated()), id: \.offset) { item in
                airlineRow(Airlines.find(item.element), first: item.offset == 0)
            }
            caption("MORE")
            row("point.topleft.down.to.point.bottomright.curvepath", "Find by Route", "Every flight between two airports") { routeStart = RouteStart(from: nil) }
            row("number.square", "Find by Flight Number", nil) { focused = true }
            row("barcode.viewfinder", "Import Flights", "Boarding pass, Flighty file or calendar") { importing = true }
            row("square.and.pencil", "Add Manually", "For flights search can't find") { showManual = true }
        } else {
            if let p = parsed {
                Button { pick(p.airline, p.number) } label: {
                    HStack(spacing: 14) {
                        AirlineBadge(code: p.airline, size: 30)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("\(Airlines.find(p.airline).name) \(p.number)").font(.body)
                            Text("Detected flight number").font(.subheadline).foregroundStyle(.secondary)
                        }
                        Spacer()
                        goArrow
                    }
                    .padding(.vertical, 12).padding(.horizontal, 20)
                    .background(Color(.tertiarySystemFill))
                    .padding(.horizontal, -20)
                }
                .buttonStyle(.plain)
            }
            let up = q.uppercased()
            let airlines = parsed != nil ? [] : Airlines.all.filter { $0.name.uppercased().contains(up) || $0.iata.hasPrefix(up) || $0.icao.hasPrefix(up) }.prefix(5)
            ForEach(Array(airlines.enumerated()), id: \.element.iata) { item in airlineRow(item.element, first: item.offset == 0) }
            if parsed == nil {
                ForEach(airports, id: \.iata) { p in
                    Button { routeStart = RouteStart(from: p) } label: {
                        HStack(spacing: 14) {
                            Image(systemName: "building.columns").font(.title3).frame(width: 34)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(p.name).font(.body)
                                Text("\(p.iata) • \(p.city) • Flights from here").font(.subheadline).foregroundStyle(.secondary)
                            }
                            Spacer()
                        }
                        .padding(.vertical, 10)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
            }
            if parsed == nil && airlines.isEmpty && airports.isEmpty {
                Text("Type a flight number like QF1, an airline, or a city or airport.").foregroundStyle(.secondary).padding(.vertical, 14)
            }
            missing("Something missing?")
        }
    }

    @ViewBuilder private var dateList: some View {
        row("calendar", "Today", Fmt.date(.now, .current, "EEE, d MMM"), arrow: true) { choose(.now) }
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: .now)!
        row("calendar.badge.plus", "Tomorrow", Fmt.date(tomorrow, .current, "EEE, d MMM")) { choose(tomorrow) }
        row("calendar.day.timeline.left", "Pick from Calendar", nil) { showCalendar = true }
    }

    @ViewBuilder private var resultList: some View {
        if loading { HStack(spacing: 10) { ProgressView(); Text("Searching…").foregroundStyle(.secondary) }.padding(.vertical, 14) }
        if let error { Text(error).foregroundStyle(needsKey ? Color.primary : Color.red).padding(.vertical, 10) }
        if needsKey {
            Button { showKeys = true } label: {
                Text("Add a Free Key").font(.headline).foregroundStyle(.white)
                    .frame(maxWidth: .infinity).frame(height: 54).background(Color.blue, in: .capsule)
            }
            .buttonStyle(.plain)
        }
        if !loading && error == nil && results.isEmpty { Text("No flights found on this date.").foregroundStyle(.secondary).padding(.vertical, 14) }
        ForEach(Array(results.enumerated()), id: \.element.id) { item in
            Button { add(item.element) } label: { FlightCard(flight: item.element, now: .now, divider: item.offset < results.count - 1) }
                .buttonStyle(.plain)
        }
        if known.count > 1, case .results(let airline, _, _) = step {
            caption("KNOWN ROUTE")
            ForEach(Array(zip(known, known.dropFirst()).enumerated()), id: \.offset) { _, leg in
                Button { manualRoute = (leg.0.iata, leg.1.iata); showManual = true } label: {
                    HStack(spacing: 14) {
                        AirlineBadge(code: airline, size: 30).frame(width: 34)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("\(leg.0.city) to \(leg.1.city)").font(.body)
                            Text("\(leg.0.iata) → \(leg.1.iata) • Enter the times yourself").font(.subheadline).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").font(.footnote).foregroundStyle(.tertiary)
                    }
                    .padding(.vertical, 10)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
        }
        if !results.isEmpty {
            Text("Flight data: \((FlightService.current ?? .aerodatabox).label)").font(.footnote).foregroundStyle(.secondary).padding(.top, 12)
        }
        missing("Flight missing?")
    }

    // MARK: Pieces

    /// The last flight coming up, or a recent one, when nothing flies back yet.
    private var returnOf: Flight? {
        let mine = store.flights.filter { $0.phase() != .cancelled }
        let recent = mine.filter { $0.arrTime > .now.addingTimeInterval(-30 * 86_400) }.max { $0.depTime < $1.depTime }
        guard let f = recent, !mine.contains(where: { $0.dep.iata == f.arr.iata && $0.arr.iata == f.dep.iata && $0.depTime > f.depTime }) else { return nil }
        return f
    }

    /// The two airlines you fly most, else Qantas and Virgin Australia.
    private var frequentAirlines: [String] {
        var seen: [String] = []
        for f in store.flights where !seen.contains(f.airline) { seen.append(f.airline) }
        return seen.isEmpty ? ["QF", "VA"] : Array(seen.prefix(2))
    }

    private func caption(_ t: String) -> some View {
        Text(t).font(.footnote).foregroundStyle(.secondary).padding(.top, 14).padding(.bottom, 4)
    }

    private var goArrow: some View {
        Image(systemName: "arrow.right").font(.subheadline).foregroundStyle(.secondary)
            .frame(width: 50, height: 30)
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(.tertiary, lineWidth: 1.5))
    }

    private func airlineRow(_ a: Airline, first: Bool) -> some View {
        Button { query = a.iata + " "; focused = true } label: {
            HStack(spacing: 14) {
                AirlineBadge(code: a.iata, size: 30).frame(width: 34)
                VStack(alignment: .leading, spacing: 1) {
                    Text(a.name).font(.body)
                    Text("\(a.iata) • \(a.icao)").font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
                if first { goArrow }
            }
            .padding(.vertical, 10)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    private func row(_ symbol: String, _ title: String, _ sub: String?, arrow: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: symbol).font(.title3).frame(width: 34)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.body)
                    if let sub { Text(sub).font(.subheadline).foregroundStyle(.secondary) }
                }
                Spacer()
                if arrow { goArrow }
            }
            .padding(.vertical, 12)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    private func missing(_ text: String) -> some View {
        HStack {
            Text(text).font(.subheadline).foregroundStyle(.secondary)
            Spacer()
            Button { showManual = true } label: { Label("Add Manually", systemImage: "plus.circle.fill").font(.body.weight(.bold)) }
                .foregroundStyle(.blue)
        }
        .padding(.top, 14)
    }

    // MARK: Actions

    private func submit() {
        if let p = parsed { pick(p.airline, p.number) }
    }

    private func pick(_ airline: String, _ number: String) {
        dateText = ""
        step = .date(airline, number)
        focused = true
    }

    private func choose(_ d: Date) {
        guard case .date(let a, let n) = step else { return }
        step = .results(a, n, d)
        Task { await search(a, n, d) }
    }

    private func add(_ f: Flight) {
        if forFriend {
            friendFlight = f
        } else {
            onAdd(f)
        }
        step = .query
        query = ""
    }

    private func search(_ airline: String, _ number: String, _ d: Date) async {
        error = nil
        needsKey = false
        known = []
        results = []
        loading = true
        defer { loading = false }
        do {
            results = try await FlightService.search(airline: airline, number: number, date: Fmt.localDay(d, .current))
        } catch {
            if case FlightAPIError.noKey = error { needsKey = true }
            self.error = error.localizedDescription
        }
        if results.isEmpty { known = await KnownRoute.find(airline: airline, number: number) }
    }

    /// After adding a key, run the search that needed it.
    private func searchAgain() {
        if case .results(let a, let n, let d) = step, needsKey, FlightService.isLive { Task { await search(a, n, d) } }
    }

    /// "today", "tomorrow", a weekday name, or day/month like "10/5".
    static func parseDay(_ s: String) -> Date? {
        let t = s.trimmingCharacters(in: .whitespaces).lowercased()
        let cal = Calendar.current
        if t == "today" { return .now }
        if t == "tomorrow" { return cal.date(byAdding: .day, value: 1, to: .now) }
        let days = ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"]
        if t.count >= 3, let wd = days.firstIndex(where: { $0.hasPrefix(t) }) {
            let cur = cal.component(.weekday, from: .now) - 1
            let ahead = (wd - cur + 7) % 7
            return cal.date(byAdding: .day, value: ahead == 0 ? 7 : ahead, to: .now)
        }
        let parts = t.split(whereSeparator: { "/.-".contains($0) }).compactMap { Int($0) }
        if parts.count == 2 {
            var c = cal.dateComponents([.year], from: .now)
            c.day = parts[0]; c.month = parts[1]
            if let d = cal.date(from: c) { return d < cal.startOfDay(for: .now) ? cal.date(byAdding: .year, value: 1, to: d) : d }
        }
        return nil
    }
}

private extension View {
    func addField() -> some View {
        self.padding(.horizontal, 14).frame(height: 50)
            .background(Color(.tertiarySystemFill), in: .rect(cornerRadius: 14, style: .continuous))
    }
}

/// Type-erased primitive button style, so a button can switch between glass styles.
struct AnyPrimitiveButtonStyle: PrimitiveButtonStyle {
    private let make: (Configuration) -> AnyView
    init<S: PrimitiveButtonStyle>(_ style: S) { make = { AnyView(style.makeBody(configuration: $0)) } }
    func makeBody(configuration: Configuration) -> some View { make(configuration) }
}
