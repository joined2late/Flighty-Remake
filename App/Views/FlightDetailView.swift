import SwiftUI

struct FlightDetailView: View {
    @EnvironmentObject private var store: FlightStore
    @Environment(\.dismiss) private var dismiss
    let flightId: String
    @State private var refreshing = false

    private var isMine: Bool { store.flights.contains { $0.id == flightId } }

    var body: some View {
        if let f = store.flight(flightId) {
            TimelineView(.periodic(from: .now, by: 15)) { ctx in
                content(f, now: ctx.date)
            }
            .toolbar(.hidden, for: .navigationBar)
        } else {
            ContentUnavailableView("Flight removed", systemImage: "airplane")
        }
    }

    private func content(_ f: Flight, now: Date) -> some View {
        let h = f.headline(at: now)
        let p = f.phase(at: now)
        let tint: Color = h.tone == .neutral ? .blue : h.tone.color
        return ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // Header
                HStack(spacing: 12) {
                    AirlineBadge(code: f.airline, size: 44)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(f.code).font(.system(size: 26, weight: .bold, design: .rounded))
                        Text("\(f.airlineName) · \(Fmt.date(f.depSched, f.dep.timeZone, "EEEE d MMM"))")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    Spacer()
                    ShareLink(item: shareText(f, now)) {
                        Image(systemName: "square.and.arrow.up").font(.system(size: 15, weight: .semibold))
                            .frame(width: 34, height: 34).background(.quaternary, in: Circle())
                    }
                    .buttonStyle(.plain)
                    CircleButton("xmark") { dismiss() }
                }
                .padding(.top, 18)

                // Status
                VStack(alignment: .leading, spacing: 3) {
                    Text(h.title)
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                        .foregroundStyle(tint).monospacedDigit()
                    Text(statusLine(f, now)).font(.subheadline).foregroundStyle(.secondary)
                }

                HStack(spacing: 10) {
                    Text(f.dep.iata).font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                    FlightProgressBar(progress: f.progress(at: now), tint: tint)
                    Text(f.arr.iata).font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                }

                // Departure / arrival board
                HStack(alignment: .top, spacing: 10) {
                    BoardSide(kind: p == .scheduled || p == .boarding ? "DEPARTS" : "DEPARTED",
                              place: f.dep, time: f.depTime, sched: f.depSched, delay: f.depDelay,
                              line1: f.depTerminal.map { "Terminal \($0)" } ?? "Terminal —",
                              line2: f.depGate.map { "Gate \($0)" } ?? "Gate not yet assigned")
                    BoardSide(kind: p == .landed ? "ARRIVED" : "ARRIVES",
                              place: f.arr, time: f.arrTime, sched: f.arrSched, delay: f.arrDelay,
                              line1: f.arrTerminal.map { "Terminal \($0)" } ?? "Terminal —",
                              line2: [f.arrGate.map { "Gate \($0)" }, f.baggage.map { "Belt \($0)" }].compactMap { $0 }.joined(separator: " · ").nilIfEmpty ?? "Gate not yet assigned")
                }

                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                    Tile(label: "Seat", value: f.seat ?? "—")
                    Tile(label: "Aircraft", value: shortModel(f.aircraftModel))
                    if p.isAirborne {
                        Tile(label: "Altitude", value: f.live?.altitudeFt.map { "\(Int($0 / 1000))k ft" } ?? "Cruise")
                    } else {
                        Tile(label: "Duration", value: Fmt.duration(f.duration))
                    }
                }

                if isMine {
                    SectionTitle("Live Activity")
                    GroupBox {
                        Toggle("Show on Lock Screen & Dynamic Island", isOn: Binding(
                            get: { f.liveActivity },
                            set: { v in store.update(f.id) { $0.liveActivity = v } }))
                        Text("Appears 4 hours before departure. Countdown and progress update by themselves.")
                            .font(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .groupBoxStyle(CardGroupStyle())
                }

                SectionTitle("Apple Maps")
                GroupBox {
                    mapLink("\(f.dep.city) airport", AppleMaps.airport(f.dep))
                    Divider()
                    mapLink("\(f.arr.city) airport", AppleMaps.airport(f.arr))
                    Divider()
                    mapLink("Directions to \(f.dep.iata)", AppleMaps.directions(f.dep))
                    if p.isAirborne {
                        Divider()
                        let pos = f.planePosition(at: now)
                        mapLink("Plane's position", AppleMaps.point(pos.coordinate.latitude, pos.coordinate.longitude, f.code))
                    }
                }
                .groupBoxStyle(CardGroupStyle())

                if isMine {
                    SectionTitle("Your trip")
                    GroupBox {
                        EditField(label: "Seat", text: f.seat) { v in store.update(f.id) { $0.seat = v } }
                        Divider()
                        EditField(label: "Booking reference", text: f.booking) { v in store.update(f.id) { $0.booking = v?.uppercased() } }
                        Divider()
                        EditField(label: "Notes", text: f.notes) { v in store.update(f.id) { $0.notes = v } }
                        Divider()
                        Toggle("Notifications", isOn: Binding(get: { f.notify }, set: { v in store.update(f.id) { $0.notify = v } }))
                    }
                    .groupBoxStyle(CardGroupStyle())
                }

                SectionTitle("Aircraft & flight")
                GroupBox {
                    InfoRow("Type", f.aircraftModel ?? "Unknown")
                    Divider(); InfoRow("Registration", f.aircraftReg ?? "—")
                    if let s = f.live?.speedKt { Divider(); InfoRow("Ground speed", "\(Int(s)) kt") }
                    Divider(); InfoRow("Distance", Fmt.distance(f.routeKm, SharedStore.unit))
                    Divider(); InfoRow("Data", "\(f.source.label) · \(Fmt.time(f.updatedAt, .current))")
                }
                .groupBoxStyle(CardGroupStyle())

                if isMine {
                    HStack(spacing: 10) {
                        Button {
                            Task { refreshing = true; await store.refresh(only: f.id); refreshing = false }
                        } label: {
                            Label(refreshing ? "Updating…" : "Refresh", systemImage: "arrow.clockwise")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .disabled(refreshing || f.source == .demo)
                        Button(role: .destructive) { store.remove(f.id); dismiss() } label: {
                            Label("Remove", systemImage: "trash").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                    }
                    .controlSize(.large)
                    .padding(.top, 6)
                    if f.source != .demo {
                        Text("\(Quota.remaining(f.source)) \(f.source.label) calls left this month")
                            .font(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 40)
        }
    }

    private func statusLine(_ f: Flight, _ now: Date) -> String {
        var parts = [f.phase(at: now).label]
        parts.append(f.phase(at: now) == .landed ? Fmt.delay(f.arrDelay) : Fmt.delay(f.depDelay))
        if f.phase(at: now).isAirborne {
            parts.append("\(Fmt.distance(f.routeKm * (1 - f.progress(at: now)), SharedStore.unit)) to go")
        }
        return parts.joined(separator: " · ")
    }

    private func shareText(_ f: Flight, _ now: Date) -> String {
        "\(f.code) \(f.dep.iata)→\(f.arr.iata): \(f.headline(at: now).title). Departs \(Fmt.time(f.depTime, f.dep.timeZone)) \(f.dep.city), arrives \(Fmt.time(f.arrTime, f.arr.timeZone)) \(f.arr.city)."
    }

    private func mapLink(_ title: String, _ url: URL) -> some View {
        Link(destination: url) {
            HStack {
                Image(systemName: "map.fill").foregroundStyle(.blue)
                Text(title).foregroundStyle(.primary)
                Spacer()
                Image(systemName: "arrow.up.right").font(.caption).foregroundStyle(.tertiary)
            }
        }
    }

    private func shortModel(_ m: String?) -> String {
        guard let m, !m.isEmpty else { return "—" }
        if let r = m.firstMatch(of: #/(A\d{3}|7\d7|E\d{3}|ATR ?\d+|Q\d{3}|CRJ\d+)/#) { return String(r.1).replacingOccurrences(of: " ", with: "") }
        return m.components(separatedBy: " ").last ?? m
    }
}

struct BoardSide: View {
    let kind: String
    let place: Place
    let time: Date
    let sched: Date
    let delay: Int
    let line1: String
    let line2: String

    var body: some View {
        let tone = Tone.forDelay(delay).color
        VStack(alignment: .leading, spacing: 2) {
            Text(kind).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
            Text(place.iata).font(.system(size: 30, weight: .bold, design: .rounded))
            Text(place.city).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
            Text(Fmt.time(time, place.timeZone))
                .font(.system(size: 22, weight: .bold, design: .rounded)).foregroundStyle(tone)
                .monospacedDigit().padding(.top, 8)
            Text(Fmt.delay(delay) + (abs(delay) >= 2 ? " · sched \(Fmt.time(sched, place.timeZone))" : ""))
                .font(.caption.weight(.medium)).foregroundStyle(tone).lineLimit(1).minimumScaleFactor(0.8)
            Divider().padding(.vertical, 6)
            Text(line1).font(.subheadline.weight(.semibold))
            Text(line2).font(.footnote).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

struct Tile: View {
    let label: String
    let value: String
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.caption.weight(.medium)).foregroundStyle(.secondary)
            Text(value).font(.system(size: 20, weight: .bold, design: .rounded)).lineLimit(1).minimumScaleFactor(0.7)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

struct InfoRow: View {
    let label: String
    let value: String
    init(_ label: String, _ value: String) { self.label = label; self.value = value }
    var body: some View {
        HStack {
            Text(label)
            Spacer()
            Text(value).foregroundStyle(.secondary).multilineTextAlignment(.trailing)
        }
    }
}

struct EditField: View {
    let label: String
    @State private var value: String
    let onCommit: (String?) -> Void

    init(label: String, text: String?, onCommit: @escaping (String?) -> Void) {
        self.label = label
        _value = State(initialValue: text ?? "")
        self.onCommit = onCommit
    }

    var body: some View {
        HStack {
            Text(label)
            TextField("Add", text: $value)
                .multilineTextAlignment(.trailing)
                .foregroundStyle(.secondary)
                .onSubmit { onCommit(value.trimmingCharacters(in: .whitespaces).nilIfEmpty) }
        }
    }
}

struct CardGroupStyle: GroupBoxStyle {
    func makeBody(configuration: Configuration) -> some View {
        VStack(alignment: .leading, spacing: 10) { configuration.content }
            .padding(14)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}

enum AppleMaps {
    static func airport(_ p: Place) -> URL {
        var c = URLComponents(string: "https://maps.apple.com/")!
        c.queryItems = [URLQueryItem(name: "q", value: "\(p.name) Airport"), URLQueryItem(name: "ll", value: "\(p.lat),\(p.lon)"), URLQueryItem(name: "z", value: "13")]
        return c.url!
    }
    static func directions(_ p: Place) -> URL {
        URL(string: "https://maps.apple.com/?daddr=\(p.lat),\(p.lon)&dirflg=d")!
    }
    static func point(_ lat: Double, _ lon: Double, _ label: String) -> URL {
        var c = URLComponents(string: "https://maps.apple.com/")!
        c.queryItems = [URLQueryItem(name: "ll", value: "\(lat),\(lon)"), URLQueryItem(name: "q", value: label), URLQueryItem(name: "t", value: "k"), URLQueryItem(name: "z", value: "6")]
        return c.url!
    }
}
