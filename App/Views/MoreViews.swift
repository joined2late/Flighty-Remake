import SwiftUI
import MapKit
import UniformTypeIdentifiers

// MARK: - Cards that look something up when tapped

/// A button that runs one lookup (which costs monthly units) and shows why it failed, if it did.
struct LookupButton<T>: View {
    let label: String
    var cost = DelayStats.cost
    let run: () async throws -> T
    let done: (T) -> Void
    @EnvironmentObject private var store: FlightStore
    @State private var busy = false
    @State private var error: String?
    @State private var needsKey = false
    @State private var showKeys = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                if needsKey { showKeys = true; return }
                Task { await go() }
            } label: {
                Text(busy ? "Loading…" : needsKey ? "Add a Free Key" : label)
                    .font(.callout.weight(.semibold)).foregroundStyle(.white)
                    .frame(maxWidth: .infinity).frame(height: 46)
                    .background(Color.blue, in: .capsule)
            }
            .buttonStyle(.plain).disabled(busy)
            if let error {
                Text(error).font(.footnote).foregroundStyle(needsKey ? Color.secondary : Color.red)
            }
        }
        .padding(.top, 10)
        .sheet(isPresented: $showKeys, onDismiss: { needsKey = false; error = nil }) { KeysSheet().environmentObject(store) }
    }

    private func go() async {
        busy = true; error = nil
        defer { busy = false }
        do { done(try await run()) } catch {
            if case FlightAPIError.noKey = error { needsKey = true }
            self.error = error.localizedDescription
        }
    }
}

/// The Developer page (API keys) as a sheet.
struct KeysSheet: View {
    @EnvironmentObject private var store: FlightStore
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            DeveloperView().environmentObject(store)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}

/// Arrival Forecast: how this flight number did over the last 90 days.
struct ForecastCard: View {
    let f: Flight
    @State private var forecast: Forecast?
    @State private var asked = false
    private static let colors = ["#1e9e48", "#34c759", "#ffcc00", "#ff9500", "#ff3b30"]

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Arrival Forecast").font(.title2.weight(.semibold))
            Text("\(f.code) over the last 90 days").font(.subheadline).foregroundStyle(.secondary)
            if let v = forecast {
                HStack {
                    KV("Late", "\(v.latePercent)%")
                    KV("Median", abs(v.median) < 2 ? "On time" : "\(abs(v.median))m \(v.median > 0 ? "late" : "early")")
                    KV("Observed", "\(v.flights) flights")
                }
                .padding(.top, 10)
                VStack(spacing: 9) {
                    ForEach(Array(zip(Forecast.labels, v.buckets).enumerated()), id: \.offset) { i, row in
                        HStack(spacing: 10) {
                            Text(row.0).frame(width: 78, alignment: .leading)
                            GeometryReader { g in
                                ZStack(alignment: .leading) {
                                    Capsule().fill(Color(.tertiarySystemFill))
                                    Capsule().fill(Color(hex: Self.colors[i])).frame(width: g.size.width * Double(row.1) / 100)
                                }
                            }
                            .frame(height: 8)
                            Text("\(row.1)%").monospacedDigit().foregroundStyle(.secondary).frame(width: 42, alignment: .trailing)
                        }
                        .font(.subheadline)
                    }
                }
                .padding(.top, 12)
            } else if asked {
                Text("Not enough recent flights to make a forecast.").font(.subheadline).foregroundStyle(.secondary).padding(.top, 10)
            } else {
                LookupButton(label: "Show Forecast", run: { try await DelayStats.forecast(f) }) { forecast = $0; asked = true }
            }
        }
        .detailCard()
        .onAppear { if forecast == nil { forecast = DelayStats.savedForecast(f) } }
    }
}

/// Real delays at an airport over the last two hours.
struct AirportDelayCard: View {
    let iata: String
    @State private var delay: AirportDelay?
    @State private var asked = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(iata) delays, last 2 hours").font(.body.weight(.medium))
            if let d = delay {
                side("Departures", d.dep)
                side("Arrivals", d.arr)
            } else if asked {
                Text("No delay data for this airport right now.").font(.subheadline).foregroundStyle(.secondary).padding(.top, 6)
            } else {
                LookupButton(label: "Check Delays", run: { try await DelayStats.airport(iata) }) { delay = $0; asked = true }
            }
        }
        .detailCard()
        .onAppear { if delay == nil { delay = DelayStats.savedAirport(iata) } }
    }

    private func side(_ title: String, _ s: AirportDelay.Side) -> some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.caption).foregroundStyle(.secondary)
                Text(s.word).font(.body.weight(.medium)).foregroundStyle(s.tone.color)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            KV("Typical delay", "\(max(0, s.median))m")
            KV("Cancelled", "\(s.total > 0 ? Int((Double(s.cancelled) / Double(s.total) * 100).rounded()) : 0)%")
        }
        .padding(.top, 8)
    }
}

/// Everything that changed on this flight since it was added.
struct UpdatesCard: View {
    let f: Flight
    @State private var all = false

    var body: some View {
        let list = Array((f.updates ?? []).reversed())
        VStack(alignment: .leading, spacing: 4) {
            Text("Updates").font(.title2.weight(.semibold))
            Text(list.isEmpty ? "Gate, time and status changes appear here" : "\(list.count) update\(list.count == 1 ? "" : "s") for this flight")
                .font(.subheadline).foregroundStyle(.secondary)
            ForEach(Array(list.prefix(all ? 40 : 4).enumerated()), id: \.offset) { _, u in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Circle().fill(u.tone.color).frame(width: 10, height: 10)
                    Text(u.text)
                    Spacer(minLength: 8)
                    Text("\(Fmt.date(u.at, .current, "d MMM")), \(Fmt.time(u.at, .current))").font(.caption).foregroundStyle(.secondary)
                }
                .font(.callout)
                .padding(.top, 10)
            }
            if list.count > 4 {
                Button(all ? "Show Less" : "Show More") { withAnimation { all.toggle() } }
                    .buttonStyle(.plain).foregroundStyle(.blue).padding(.top, 10)
            }
        }
        .detailCard()
    }
}

/// Time to Leave: drive time with traffic from Apple Maps, plus the time the user wants at the airport.
struct LeaveCard: View {
    @EnvironmentObject private var store: FlightStore
    let f: Flight
    let now: Date
    @State private var busy = false
    @State private var error: String?

    static func fits(_ f: Flight, now: Date) -> Bool {
        [.scheduled, .boarding].contains(f.phase(at: now)) && f.depTime.timeIntervalSince(now) < 72 * 3600
    }

    private var buffer: Int {
        f.leave?.buffer ?? (f.dep.tz.split(separator: "/").first == f.arr.tz.split(separator: "/").first ? 90 : 180)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 16) {
                Image(systemName: "car").font(.title2).frame(width: 32)
                VStack(alignment: .leading, spacing: 2) {
                    Text(f.leaveTime.map { "Leave by \(Fmt.time($0, f.dep.timeZone))" } ?? "Time to Leave").font(.body.weight(.medium))
                    Text(detail).font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            if let plan = f.leave {
                HStack(spacing: 8) {
                    ForEach([60, 90, 120, 180], id: \.self) { b in
                        Button { store.update(f.id) { $0.leave = LeavePlan(buffer: b, drive: plan.drive) } } label: {
                            Text(b % 60 == 0 ? "\(b / 60)h" : "1h 30m").font(.subheadline)
                                .foregroundStyle(plan.buffer == b ? Color.blue : Color.primary)
                                .padding(.horizontal, 12).frame(height: 36)
                                .background(plan.buffer == b ? Color.blue.opacity(0.1) : .clear, in: .capsule)
                                .overlay(Capsule().stroke(plan.buffer == b ? Color.blue.opacity(0.45) : Color.primary.opacity(0.12)))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            Button {
                Task {
                    busy = true; error = nil
                    defer { busy = false }
                    do {
                        let minutes = try await LeavePlanner.drive(to: f, buffer: buffer), b = buffer
                        store.update(f.id) { $0.leave = LeavePlan(buffer: b, drive: minutes) }
                    } catch { self.error = error.localizedDescription }
                }
            } label: {
                Text(busy ? "Finding the route…" : f.leave == nil ? "Plan from My Location" : "Update Drive Time").foregroundStyle(.blue)
            }
            .buttonStyle(.plain).disabled(busy)
            Text(error ?? (f.leave == nil ? "Uses Apple Maps driving time with expected traffic." : "The buttons set how early you want to be at the airport. You get an alert when it's time to go."))
                .font(.footnote).foregroundStyle(error == nil ? Color.secondary : Color.red)
        }
        .detailCard()
    }

    private var detail: String {
        guard let plan = f.leave, let at = f.leaveTime else { return "Plan the drive to \(f.dep.iata)" }
        return "\(at > now ? "In \(Fmt.duration(at.timeIntervalSince(now)))" : "Leave now") • \(Fmt.duration(Double(plan.drive) * 60)) drive to \(f.dep.iata)"
    }
}

// MARK: - Friends

enum FriendColors {
    static let all = ["#30D158", "#64D2FF", "#FF9F0A", "#BF5AF2", "#FF375F", "#5E5CE6"]
    static func next(_ count: Int) -> String { all[count % all.count] }
}

struct FriendAvatar: View {
    let name: String
    let colorHex: String
    var size: CGFloat = 46
    var body: some View {
        Text(FriendIntroSheet.initials(name.isEmpty ? "?" : name))
            .font(.system(size: size * 0.35, weight: .bold, design: .rounded)).foregroundStyle(.white)
            .frame(width: size, height: size).background(Color(hex: colorHex), in: .circle)
    }
}

/// Whose flight is this? An existing friend or a new one.
struct ChooseFriendSheet: View {
    @EnvironmentObject private var store: FlightStore
    @Environment(\.dismiss) private var dismiss
    let flight: Flight
    var done: () -> Void = {}
    @State private var name = ""

    var body: some View {
        NavigationStack {
            Form {
                if !store.friends.isEmpty {
                    Section("Friends") {
                        ForEach(store.friends) { fr in
                            Button { add(to: fr.id) } label: {
                                HStack(spacing: 14) { FriendAvatar(name: fr.name, colorHex: fr.colorHex, size: 36); Text(fr.name).foregroundStyle(.primary) }
                            }
                        }
                    }
                }
                Section("New friend") {
                    TextField("Name", text: $name).textInputAutocapitalization(.words)
                    Button("Add Friend") {
                        let fr = Friend(id: UUID().uuidString, name: name.trimmingCharacters(in: .whitespaces), colorHex: FriendColors.next(store.friends.count))
                        store.addFriend(fr)
                        add(to: fr.id)
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .navigationTitle("Whose flight?").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close", systemImage: "xmark") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }

    private func add(to id: String) {
        store.addFriendFlight(id, flight)
        dismiss()
        done()
    }
}

/// Name, colour and alert level of a friend.
struct EditFriendSheet: View {
    @EnvironmentObject private var store: FlightStore
    @Environment(\.dismiss) private var dismiss
    let friend: Friend
    @State private var name: String
    @State private var color: String
    @State private var alerts: FriendAlerts

    init(friend: Friend) {
        self.friend = friend
        _name = State(initialValue: friend.name); _color = State(initialValue: friend.colorHex); _alerts = State(initialValue: friend.alerts)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    FriendAvatar(name: name, colorHex: color, size: 84).frame(maxWidth: .infinity).listRowBackground(Color.clear)
                    TextField("Name", text: $name).textInputAutocapitalization(.words)
                    HStack {
                        ForEach(FriendColors.all, id: \.self) { c in
                            Button { color = c } label: {
                                Circle().fill(Color(hex: c)).frame(width: 34, height: 34)
                                    .overlay(Circle().stroke(Color.blue, lineWidth: c == color ? 3 : 0).padding(-5))
                            }
                            .buttonStyle(.plain).frame(maxWidth: .infinity)
                            .accessibilityLabel("Colour \(c)")
                        }
                    }
                    .padding(.vertical, 6)
                }
                Section {
                    Picker("Alerts", selection: $alerts) { ForEach(FriendAlerts.allCases) { Text($0.label).tag($0) } }
                } footer: { Text(alerts.detail) }
                Section { Button("Remove Friend", role: .destructive) { store.removeFriend(friend.id); dismiss() } }
            }
            .navigationTitle("Edit Friend").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let n = name.trimmingCharacters(in: .whitespaces), c = color, a = alerts
                        store.updateFriend(friend.id) { $0.name = n; $0.colorHex = c; $0.alerts = a }
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .presentationDetents([.large])
    }
}

/// A flight opened from a link.
struct SharedFlightSheet: View {
    @EnvironmentObject private var store: FlightStore
    @Environment(\.dismiss) private var dismiss
    let flight: Flight
    let name: String?
    /// True when it went to My Flights, false for Friends.
    let added: (Bool) -> Void
    @State private var choosing = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(name.map { "\($0)'s flight" } ?? "Shared flight").font(.title.weight(.bold))
                Text("\(flight.airlineName) \(flight.number) • \(Fmt.date(flight.depSched, flight.dep.timeZone))").foregroundStyle(.secondary)
            }
            AircraftArt(model: flight.aircraftModel, tail: Color(hex: Airlines.find(flight.airline).color), airline: flight.airline).padding(.vertical, 6)
            FlightCard(flight: flight, now: .now, divider: false)
            button("Add to Friends", .blue, .white) {
                guard let name else { choosing = true; return }
                let fr = store.friends.first { $0.name == name } ?? Friend(id: UUID().uuidString, name: name, colorHex: FriendColors.next(store.friends.count))
                if !store.friends.contains(where: { $0.id == fr.id }) { store.addFriend(fr) }
                store.addFriendFlight(fr.id, flight)
                dismiss(); added(false)
            }
            button("Add to My Flights", Color(.tertiarySystemFill), .primary) { store.add(flight); dismiss(); added(true) }
            Text("Times are from when the link was made.").font(.footnote).foregroundStyle(.secondary).frame(maxWidth: .infinity)
        }
        .padding(20).padding(.top, 10)
        .presentationDetents([.height(560), .large])
        .presentationBackground(Color(.systemBackground))
        .sheet(isPresented: $choosing) { ChooseFriendSheet(flight: flight) { dismiss(); added(false) }.environmentObject(store) }
    }

    private func button(_ title: String, _ fill: Color, _ ink: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.headline).foregroundStyle(ink).frame(maxWidth: .infinity).frame(height: 52).background(fill, in: .capsule)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Find by Route

/// Every flight from one airport to another on a day. Also opened as Alternate Flights from a flight.
struct RouteSearchSheet: View {
    @EnvironmentObject private var store: FlightStore
    @Environment(\.dismiss) private var dismiss
    @State private var from: Place?
    @State private var to: Place?
    @State private var date: Date
    let title: String
    let onAdd: (Flight) -> Void
    @State private var query = ""
    @State private var found: [Place] = []
    @State private var results: [Flight]?
    @State private var error: String?
    @State private var busy = false
    @State private var needsKey = false
    @State private var showKeys = false
    @FocusState private var focused: Bool

    init(title: String = "Find by Route", from: Place? = nil, to: Place? = nil, date: Date = .now, onAdd: @escaping (Flight) -> Void) {
        self.title = title; self.onAdd = onAdd
        _from = State(initialValue: from); _to = State(initialValue: to); _date = State(initialValue: date)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 10) {
                        end(from, "From") { from = nil }
                        Image(systemName: "arrow.right").foregroundStyle(.secondary)
                        end(to, "To") { to = nil }
                    }
                    if from == nil || to == nil {
                        TextField(from == nil ? "Departure city or airport" : "Arrival city or airport", text: $query)
                            .font(.title3).autocorrectionDisabled().focused($focused)
                            .padding(.horizontal, 14).frame(height: 50)
                            .background(Color(.tertiarySystemFill), in: .rect(cornerRadius: 14, style: .continuous))
                        ForEach(found, id: \.iata) { p in
                            Button { choose(p) } label: {
                                HStack(spacing: 14) {
                                    Text(p.iata).font(.headline).frame(width: 48, alignment: .leading)
                                    VStack(alignment: .leading, spacing: 1) { Text(p.city); Text(p.name).font(.subheadline).foregroundStyle(.secondary) }
                                    Spacer()
                                }
                                .padding(.vertical, 6).contentShape(.rect)
                            }
                            .buttonStyle(.plain)
                        }
                    } else {
                        DatePicker("Departure date", selection: $date, displayedComponents: .date)
                        Button { if needsKey { showKeys = true } else { Task { await search() } } } label: {
                            Text(busy ? "Searching…" : needsKey ? "Add a Free Key" : "Find Flights").font(.headline).foregroundStyle(.white)
                                .frame(maxWidth: .infinity).frame(height: 52).background(Color.blue, in: .capsule)
                        }
                        .buttonStyle(.plain).disabled(busy)
                        if let error {
                            Text(error).font(.footnote).foregroundStyle(needsKey ? Color.secondary : Color.red)
                        }
                        if let results {
                            if results.isEmpty { Text("No flights found on this date.").foregroundStyle(.secondary).padding(.top, 8) }
                            ForEach(results) { f in
                                Button { dismiss(); onAdd(f) } label: { FlightCard(flight: f, now: .now, divider: f.id != results.last?.id) }.buttonStyle(.plain)
                            }
                            if !results.isEmpty { Text("Flight data: AeroDataBox").font(.footnote).foregroundStyle(.secondary) }
                        }
                    }
                }
                .padding(20)
            }
            .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close", systemImage: "xmark") { dismiss() } } }
            .task(id: query) {
                try? await Task.sleep(for: .milliseconds(200))
                if !Task.isCancelled { found = await AirportDirectory.search(query) }
            }
            .onChange(of: date) { _, _ in results = nil; error = nil }
            .onAppear { focused = (from == nil || to == nil) && !ScreenshotMode.isOn }
            .sheet(isPresented: $showKeys, onDismiss: { needsKey = false; error = nil }) { KeysSheet().environmentObject(store) }
        }
    }

    private func end(_ p: Place?, _ label: String, clear: @escaping () -> Void) -> some View {
        Button { clear(); results = nil; query = ""; focused = true } label: {
            VStack(alignment: .leading, spacing: 1) {
                Text(label).font(.caption).foregroundStyle(.secondary)
                Text(p?.iata ?? "—").font(.title2.weight(.semibold))
                Text(p?.city ?? " ").font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            .padding(12).frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(.tertiarySystemFill), in: .rect(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func choose(_ p: Place) {
        if from == nil { from = p } else { to = p }
        query = ""; found = []
        focused = to == nil
    }

    private func search() async {
        guard let from, let to else { return }
        busy = true; error = nil
        defer { busy = false }
        do { results = try await AeroDataBox.route(from: from, to: to, date: Fmt.localDay(date, .current)) } catch {
            if case FlightAPIError.noKey = error { needsKey = true }
            self.error = error.localizedDescription
        }
    }
}

// MARK: - Import and export

struct ImportExportRows: View {
    var export = true
    @EnvironmentObject private var store: FlightStore
    @State private var picking = false
    @State private var busy = false
    @State private var message: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Import a CSV file (Flighty, myFlightradar24 or Window Seat export) or a calendar .ics file, or find flight numbers in this iPhone's calendars. Files are read on this iPhone and never uploaded.")
            Button { picking = true } label: { Label("Choose File", systemImage: "doc") }.foregroundStyle(.blue)
            Button { Task { await calendar() } } label: { Label("Import from Calendar", systemImage: "calendar") }.foregroundStyle(.blue)
            if export, let url = store.flights.isEmpty ? nil : FlightFiles.exportFile(store.flights) {
                ShareLink(item: url) { Label("Export CSV", systemImage: "square.and.arrow.up") }.foregroundStyle(.blue)
            }
            if busy { ProgressView() }
            if let message { Text(message).fontWeight(.semibold).foregroundStyle(.primary) }
        }
        .fileImporter(isPresented: $picking, allowedContentTypes: [.commaSeparatedText, .calendarEvent, .plainText, .text, .data]) { result in
            guard case .success(let url) = result else { return }
            Task { await file(url) }
        }
    }

    private func file(_ url: URL) async {
        let open = url.startAccessingSecurityScopedResource()
        defer { if open { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else { message = "Couldn't read this file"; return }
        busy = true
        defer { busy = false }
        // Most files are UTF-8; Excel also saves UTF-16 and older Windows text.
        let wide = data.starts(with: [0xFF, 0xFE]) || data.starts(with: [0xFE, 0xFF])
        let text = (wide ? String(data: data, encoding: .utf16) : String(data: data, encoding: .utf8)) ?? String(data: data, encoding: .windowsCP1252) ?? ""
        finish(await FlightFiles.read(text))
    }

    private func calendar() async {
        busy = true
        defer { busy = false }
        guard let r = await FlightFiles.phoneCalendars() else { message = "Allow calendar access in iOS Settings"; return }
        finish(r)
    }

    private func finish(_ r: FlightFiles.Result) {
        guard !r.flights.isEmpty else { message = r.skipped > 0 ? "No flights could be read. \(r.skipped) row\(r.skipped == 1 ? "" : "s") had no known airports or date." : "No flights found"; return }
        let n = store.importFlights(r.flights)
        var parts = ["\(n) flight\(n == 1 ? "" : "s") imported"]
        if r.flights.count > n { parts.append("\(r.flights.count - n) already here") }
        if r.skipped > 0 { parts.append("\(r.skipped) skipped (no known airports or date)") }
        message = parts.joined(separator: ", ")
    }
}

// MARK: - Year in Review

/// Full-screen pages about one year. Tap right for the next page, left to go back.
struct YearReviewView: View {
    let year: Int
    let flights: [Flight]
    @Environment(\.dismiss) private var dismiss
    @State private var page = 0

    private struct Page { let colors: [String]; let view: AnyView }

    private func plural(_ n: Int, _ word: String) -> String { "\(n) \(word)\(n == 1 ? "" : "s")" }

    private func top(_ key: (Flight) -> [String]) -> [(String, Int)] {
        var m: [String: Int] = [:]
        for f in flights { for k in key(f) where !k.isEmpty { m[k, default: 0] += 1 } }
        return m.sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }.map { ($0.key, $0.value) }
    }

    private func big(_ value: String, _ label: String, _ sub: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(value).font(.system(size: 64, weight: .bold, design: .rounded)).lineLimit(2).minimumScaleFactor(0.4)
            Text(label).font(.title2.weight(.semibold))
            if let sub { Text(sub).font(.body).opacity(0.75) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var pages: [Page] {
        let km = flights.reduce(0) { $0 + $1.routeKm }, air = flights.reduce(0) { $0 + $1.duration }, unit = SharedStore.unit
        let airports = top { [$0.dep.iata, $0.arr.iata] }, airlines = top { [$0.airline] }, types = top { [$0.aircraftModel ?? ""] }
        let month = top { [Fmt.date($0.depSched, $0.dep.timeZone, "MMMM")] }.first
        var out: [Page] = [
            Page(colors: ["#1d1f6b", "#3b1a8c"], view: AnyView(big(String(year), "Your year in the air", "\(plural(flights.count, "flight")) through \(plural(airports.count, "airport"))"))),
            Page(colors: ["#200a5e", "#5b2ce0"], view: AnyView(VStack(spacing: 24) {
                PassportRoutesMap(flights: flights).frame(height: 300).clipShape(.rect(cornerRadius: 20)).allowsHitTesting(false)
                big(Fmt.distance(km, unit), "flown", String(format: "%.1f times around the Earth", km / 40_075))
            })),
            Page(colors: ["#00466b", "#0a84ff"], view: AnyView(big(Fmt.duration(air), "in the air", month.map { "Busiest month: \($0.0), \(plural($0.1, "flight"))" }))),
        ]
        if let al = airlines.first {
            let type = types.first, flown = flights.first { $0.aircraftModel == type?.0 }?.airline ?? al.0
            out.append(Page(colors: ["#064d3b", "#12a37a"], view: AnyView(VStack(alignment: .leading, spacing: 34) {
                big(Airlines.find(al.0).name, "Most flown airline", plural(al.1, "flight"))
                if let type {
                    VStack(alignment: .leading, spacing: 10) {
                        AircraftArt(model: type.0, tail: Color(hex: Airlines.find(flown).color), airline: flown)
                        Text("Most flown aircraft: \(type.0)").opacity(0.75)
                    }
                }
            })))
        }
        if let a = airports.first {
            let city = flights.lazy.flatMap { [$0.dep, $0.arr] }.first { $0.iata == a.0 }?.city ?? a.0
            out.append(Page(colors: ["#7a3b00", "#ff9f0a"], view: AnyView(big(city, "Most visited airport", "\(a.0), \(plural(a.1, "flight"))"))))
        }
        if let l = flights.max(by: { $0.routeKm < $1.routeKm }) {
            out.append(Page(colors: ["#4a0d4f", "#bf5af2"], view: AnyView(big("\(l.dep.iata) to \(l.arr.iata)", "Longest flight", "\(l.code), \(Fmt.distance(l.routeKm, unit)) in \(Fmt.duration(l.duration))"))))
        }
        if let w = flights.max(by: { $0.arrDelay < $1.arrDelay }), w.arrDelay >= 15 {
            out.append(Page(colors: ["#3d120d", "#c62828"], view: AnyView(big(Fmt.duration(Double(w.arrDelay) * 60), "Longest delay", "\(w.code), \(w.dep.city) to \(w.arr.city)"))))
        }
        return out
    }

    var body: some View {
        let all = pages, p = all[min(page, all.count - 1)]
        ZStack {
            LinearGradient(colors: p.colors.map { Color(hex: $0) }, startPoint: .topLeading, endPoint: .bottomTrailing).ignoresSafeArea()
            HStack(spacing: 0) {
                Color.clear.contentShape(.rect).frame(maxWidth: 130).onTapGesture { page = max(0, page - 1) }
                Color.clear.contentShape(.rect).onTapGesture { if page < all.count - 1 { page += 1 } else { dismiss() } }
            }
            VStack(spacing: 16) {
                HStack(spacing: 5) {
                    ForEach(all.indices, id: \.self) { Capsule().fill(.white.opacity($0 <= page ? 0.95 : 0.3)).frame(height: 3) }
                }
                HStack {
                    Text("\(String(year)) Year in Review").font(.headline)
                    Spacer()
                    Button { dismiss() } label: { Image(systemName: "xmark").font(.system(size: 16, weight: .semibold)).frame(width: 40, height: 40) }
                        .accessibilityLabel("Close")
                }
                Spacer()
                p.view.id(page).transition(.opacity).allowsHitTesting(false)
                Spacer()
                ShareLink(item: "My \(String(year)) in the air: \(plural(flights.count, "flight")), \(Fmt.distance(flights.reduce(0) { $0 + $1.routeKm }, SharedStore.unit)), \(Fmt.duration(flights.reduce(0) { $0 + $1.duration })).") {
                    Label("Share", systemImage: "square.and.arrow.up").font(.headline).padding(.horizontal, 24).frame(height: 50).background(.white.opacity(0.2), in: .capsule)
                }
            }
            .padding(20)
        }
        .foregroundStyle(.white)
        .animation(.easeInOut(duration: 0.25), value: page)
        .sensoryFeedback(.selection, trigger: page)
        .onAppear {
            // Screenshot mode: start on the page with the aircraft.
            if UserDefaults.standard.string(forKey: "screen") == "review" { page = 3 }
        }
    }
}

// MARK: - Last updated

/// How old the flight's data is: the time the provider last answered, not the last attempt.
struct LastUpdatedRow: View {
    let f: Flight
    let now: Date

    static func ago(_ d: Date, now: Date) -> String {
        let s = max(0, now.timeIntervalSince(d))
        if s < 60 { return "just now" }
        if s < 3600 { return "\(Int(s / 60))m ago" }
        if s < 48 * 3600 { return "\(Int(s / 3600))h ago" }
        return "\(Int(s / 86400)) days ago"
    }

    var body: some View {
        let at = f.dataAt ?? f.updatedAt
        HStack(spacing: 6) {
            Image(systemName: "arrow.clockwise")
            Text("Updated \(Self.ago(at, now: now))")
            if let next = FlightService.refreshInterval(for: f, now: now) {
                let due = at.addingTimeInterval(next)
                Text("•")
                Text(due <= now ? "Next check when the app opens" : "Next check \(Fmt.time(due, TimeZone.current))")
            }
            Spacer(minLength: 0)
        }
        .font(.footnote).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
        .padding(.horizontal, 4)
    }
}

// MARK: - Trip checklist

/// Things to do before the flight. Ticks are saved with the flight.
struct TripChecklist: View {
    @EnvironmentObject private var store: FlightStore
    let f: Flight
    let now: Date

    static func fits(_ f: Flight, now: Date) -> Bool {
        [.scheduled, .boarding].contains(f.phase(at: now)) && f.depTime.timeIntervalSince(now) < 7 * 24 * 3600
    }

    private struct Item: Identifiable {
        var id: String
        var icon: String
        var title: String
        var detail: String
        var link: URL?
    }

    private var items: [Item] {
        let opens = Monitor.checkInOpens(f)
        let tz = f.dep.timeZone
        let checkIn = opens > now
            ? "Usually opens \(Fmt.date(opens, tz, "EEE")) \(Fmt.time(opens, tz)), \(Monitor.checkInHours(f.airline))h before"
            : "Usually open now. Find \(Airlines.find(f.airline).name) check-in"
        let intl = Monitor.isInternational(f)
        return [
            Item(id: "checkin", icon: "checkmark.seal", title: "Check In", detail: checkIn, link: opens > now ? nil : Monitor.checkInURL(f)),
            Item(id: "id", icon: intl ? "book.closed" : "person.text.rectangle", title: intl ? "Passport" : "Photo ID",
                 detail: intl ? "International flight" : "Domestic flight"),
            Item(id: "pass", icon: "qrcode", title: "Boarding Pass", detail: "In your wallet or printed"),
            Item(id: "bags", icon: "suitcase", title: "Bags Packed", detail: "Cabin and checked bags"),
            Item(id: "leave", icon: "car", title: "Leave for the Airport",
                 detail: f.leaveTime.map { "Leave by \(Fmt.time($0, tz))" } ?? "Plan it in Time to Leave"),
        ]
    }

    var body: some View {
        let done = Set(f.checklist ?? [])
        let list = items
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Trip Checklist").font(.title2.weight(.semibold))
                Spacer()
                Text("\(list.filter { done.contains($0.id) }.count) of \(list.count)").font(.subheadline).foregroundStyle(.secondary)
            }
            .padding(.bottom, 6)
            ForEach(list) { item in
                let on = done.contains(item.id)
                HStack(spacing: 14) {
                    Button { toggle(item.id) } label: {
                        Image(systemName: on ? "checkmark.circle.fill" : "circle")
                            .font(.title2).foregroundStyle(on ? Color.green : Color.secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(on ? "Done: \(item.title)" : item.title)
                    Image(systemName: item.icon).frame(width: 24).foregroundStyle(.secondary)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(item.title).strikethrough(on).foregroundStyle(on ? .secondary : .primary)
                        if let link = item.link, !on {
                            Link(item.detail, destination: link).font(.subheadline)
                        } else {
                            Text(item.detail).font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 8)
                .contentShape(.rect)
                .onTapGesture { toggle(item.id) }
                if item.id != list.last?.id { Divider().padding(.leading, 76) }
            }
        }
        .detailCard()
    }

    private func toggle(_ id: String) {
        store.update(f.id) { fl in
            var s = Set(fl.checklist ?? [])
            if s.contains(id) { s.remove(id) } else { s.insert(id) }
            fl.checklist = s.isEmpty ? nil : Array(s).sorted()
        }
    }
}
