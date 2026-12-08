import SwiftUI

struct FlightDetailView: View {
    @EnvironmentObject private var store: FlightStore
    @Environment(\.dismiss) private var dismiss
    let flightId: String
    @State private var refreshing = false
    @State private var weather: Weather?
    @State private var inbound: Flight?
    @State private var inboundLoaded = false
    @State private var message: String?
    @State private var airport: Place?

    private var isMine: Bool { store.flights.contains { $0.id == flightId } }

    var body: some View {
        Group {
            if let f = store.flight(flightId) {
                TimelineView(.periodic(from: .now, by: 15)) { ctx in
                    MapScaffold(flights: [f], mapHeight: 280) {
                        content(f, now: ctx.date)
                    }
                }
                .task(id: f.arr.iata) { weather = await WeatherService.current(at: f.arr) }
            } else {
                ContentUnavailableView("Flight removed", systemImage: "airplane")
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $airport) { AirportSheet(place: $0).environmentObject(store) }
        .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK", role: .cancel) {}
        }
    }

    @ViewBuilder
    private func content(_ f: Flight, now: Date) -> some View {
        let h = f.headline(at: now)
        let p = f.phase(at: now)
        let tint: Color = h.tone == .neutral ? .blue : h.tone.color

        // Header, status band, then the departure and arrival blocks
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 12) {
                AirlineBadge(code: f.airline, size: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(f.code) • \(Fmt.date(f.depSched, f.dep.timeZone, "EEE, d MMM"))".uppercased())
                        .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    Text("\(f.dep.city) to \(f.arr.city)")
                        .font(.title2.weight(.semibold))
                        .lineLimit(2).minimumScaleFactor(0.8)
                }
                Spacer(minLength: 0)
            }
            .padding([.horizontal, .top], 18)
            .padding(.bottom, 12)

            actionChips(f)
                .padding(.bottom, 14)

            // Status: plain text when things are normal, a tinted band when something needs attention
            let alert = h.tone == .red || h.tone == .orange
            VStack(alignment: .leading, spacing: 2) {
                Text(h.title).font(.title3.weight(.semibold)).foregroundStyle(alert ? tint : .primary)
                    .monospacedDigit()
                Text(Friendly.status(f, now: now)).font(.subheadline)
                    .foregroundStyle(alert ? AnyShapeStyle(tint.opacity(0.9)) : AnyShapeStyle(.secondary))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 18).padding(.vertical, alert ? 12 : 4)
            .background(alert ? tint.opacity(0.14) : .clear)

            VStack(alignment: .leading, spacing: 14) {
                TimeBlock(arriving: false, place: f.dep, time: f.depTime, sched: f.depSched, delay: f.depDelay,
                          cancelled: p == .cancelled, now: now,
                          terminal: f.depTerminal, gate: f.depGate, belt: nil, onAirport: { airport = f.dep })
                HStack(spacing: 6) {
                    Image(systemName: "clock")
                    Text("\(Fmt.duration(f.duration)) • \(Fmt.distance(f.routeKm, SharedStore.unit))")
                    Rectangle().fill(.quaternary).frame(height: 1)
                }
                .font(.footnote).foregroundStyle(.secondary)
                TimeBlock(arriving: true, place: f.arr, time: f.arrTime, sched: f.arrSched, delay: f.arrDelay,
                          cancelled: p == .cancelled, now: now,
                          terminal: f.arrTerminal, gate: f.arrGate, belt: f.baggage, onAirport: { airport = f.arr })
                FlightProgressBar(progress: f.progress(at: now), tint: tint, showPlane: p.isAirborne)
                    .frame(height: 14)
            }
            .padding(18)
        }
        .glassCard(radius: 32, padding: 0)

        if isMine { BookingCodeCard(code: f.booking) { v in store.update(f.id) { $0.booking = v } } }

        // Quick facts
        HStack(spacing: 10) {
            Tile(label: "Seat", value: f.seat ?? "—", symbol: "carseat.right")
            Tile(label: "Aircraft", value: shortModel(f.aircraftModel), symbol: "airplane")
            if p.isAirborne {
                Tile(label: "Altitude", value: f.live?.altitudeFt.map { "\(Int($0 / 1000))k ft" } ?? "Cruise", symbol: "arrow.up.to.line")
            } else {
                Tile(label: "Flight time", value: Fmt.duration(f.duration), symbol: "clock")
            }
        }

        if p == .landed && now.timeIntervalSince(f.arrTime) < 6 * 3600 {
            HStack(spacing: 14) {
                Image(systemName: "suitcase.rolling.fill").font(.title2).foregroundStyle(.green).frame(width: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Arrived in \(f.arr.city)").font(.headline)
                    Text([f.arrTerminal.map { "Terminal \($0)" }, f.arrGate.map { "Gate \($0)" }, f.baggage.map { "Bags at belt \($0)" }]
                        .compactMap { $0 }.joined(separator: " · ").nilIfEmpty ?? "Baggage belt not announced yet")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
            }
            .glassCard(tint: .green)
        }

        // Arrival: weather + time zone
        HStack(spacing: 14) {
            Image(systemName: weather?.symbol ?? "cloud")
                .symbolRenderingMode(.multicolor)
                .font(.system(size: 30))
                .frame(width: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text("In \(f.arr.city)").font(.subheadline.weight(.semibold))
                Text(weather.map { "\($0.temperature(SharedStore.unit)) · \($0.summary)" } ?? "Loading weather…")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(Fmt.time(now, f.arr.timeZone)).font(.subheadline.weight(.semibold)).monospacedDigit()
                Text(f.timeZoneChange).font(.caption).foregroundStyle(.secondary)
            }
        }
        .glassCard()

        // Connection (if this flight is part of a trip)
        if isMine, let c = connection(for: f) {
            AirHeader("Connection")
            VStack(alignment: .leading, spacing: 6) {
                ConnectionRow(connection: c, inset: 0)
                Text("Next: \(c.outbound.code) to \(c.outbound.arr.city) at \(Fmt.time(c.outbound.depTime, c.outbound.dep.timeZone))\(c.outbound.depGate.map { ", gate \($0)" } ?? "")")
                    .font(.footnote).foregroundStyle(.secondary)
                Divider().opacity(0.5).padding(.vertical, 4)
                ConnectionSteps(connection: c)
            }
            .glassCard(tint: c.tone == .green ? nil : c.tone.color)
        }

        // Where's my plane?
        AirHeader("Where's My Plane?")
        VStack(alignment: .leading, spacing: 8) {
            AircraftArt(model: f.aircraftModel, tail: Color(hex: Airlines.find(f.airline).color))
                .frame(maxWidth: 300)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity)
                .background(LinearGradient(colors: [Color(red: 0.24, green: 0.5, blue: 0.88), Color(red: 0.56, green: 0.75, blue: 1)],
                                           startPoint: .top, endPoint: .bottom), in: .rect(cornerRadius: 16, style: .continuous))
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(f.aircraftModel ?? "Aircraft not assigned yet").font(.subheadline.weight(.semibold))
                    Text(f.aircraftReg.map { "Registration \($0)" } ?? "Registration not known yet")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            Divider().opacity(0.5)
            if let i = inbound {
                let ih = i.headline(at: now)
                HStack(spacing: 12) {
                    Image(systemName: "airplane.arrival").font(.title3).foregroundStyle(ih.tone.color).frame(width: 34)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("\(i.code) from \(i.dep.city)").font(.subheadline.weight(.semibold))
                        Text("\(i.phase(at: now).label) · arrives \(Fmt.time(i.arrTime, i.arr.timeZone)) · \(Fmt.delay(i.arrDelay))")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
                let turn = f.depTime.timeIntervalSince(i.arrTime)
                Text(turn < 30 * 60 ? "The plane is due late: your flight may be delayed." : "\(Fmt.duration(turn)) between its arrival and your departure.")
                    .font(.footnote).foregroundStyle(turn < 30 * 60 ? Color.orange : Color.secondary)
                    .padding(.leading, 46)
            } else if inboundLoaded {
                Text(f.aircraftReg == nil ? "The aircraft isn't assigned yet." : "Inbound flight not found. Live lookups need an AeroDataBox key.")
                    .font(.footnote).foregroundStyle(.secondary)
            } else {
                Button {
                    Task { inbound = await InboundService.find(for: f); inboundLoaded = true }
                } label: {
                    Label("Find the plane flying in for this flight", systemImage: "binoculars")
                        .font(.subheadline.weight(.medium))
                }
                .buttonStyle(.plain)
                .foregroundStyle(.blue)
            }
        }
        .glassCard()

        // Timeline
        AirHeader("Timeline", trailing: "Local times")
        VStack(alignment: .leading, spacing: 0) {
            let events = f.timeline
            ForEach(Array(events.enumerated()), id: \.element.id) { i, e in
                TimelineRow(event: e, isPast: e.time <= now, isLast: i == events.count - 1)
            }
        }
        .glassCard(padding: 16)

        if isMine {
            AirHeader("Live Activity")
            VStack(alignment: .leading, spacing: 6) {
                Toggle("Lock Screen & Dynamic Island", isOn: Binding(
                    get: { f.liveActivity },
                    set: { v in
                        if v { LiveActivityManager.allowRestart(f.id) }
                        store.update(f.id) { $0.liveActivity = v }
                    }))
                Text("Appears 4 hours before departure. The countdown and progress move on their own.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .glassCard()
        }

        AirHeader("Apple Maps")
        VStack(spacing: 12) {
            mapLink("\(f.dep.city) airport", "building.2", AppleMaps.airport(f.dep))
            Divider().opacity(0.5)
            mapLink("\(f.arr.city) airport", "building.2", AppleMaps.airport(f.arr))
            Divider().opacity(0.5)
            mapLink("Directions to \(f.dep.iata)", "car", AppleMaps.directions(f.dep))
            if p.isAirborne {
                let pos = f.planePosition(at: now)
                Divider().opacity(0.5)
                mapLink("Plane's position", "location", AppleMaps.point(pos.coordinate.latitude, pos.coordinate.longitude, f.code))
            }
        }
        .glassCard()

        if isMine {
            AirHeader("Your trip")
            VStack(spacing: 12) {
                EditField(label: "Seat", text: f.seat) { v in store.update(f.id) { $0.seat = v } }
                Divider().opacity(0.5)
                EditField(label: "Notes", text: f.notes) { v in store.update(f.id) { $0.notes = v } }
                Divider().opacity(0.5)
                Toggle("Notifications", isOn: Binding(get: { f.notify }, set: { v in store.update(f.id) { $0.notify = v } }))
            }
            .glassCard()
        }

        AirHeader("Aircraft")
        VStack(spacing: 10) {
            InfoRow("Type", f.aircraftModel ?? "Unknown")
            InfoRow("Registration", f.aircraftReg ?? "—")
            if let s = f.live?.speedKt { InfoRow("Ground speed", "\(Int(s)) kt") }
            InfoRow("Distance", Fmt.distance(f.routeKm, SharedStore.unit))
            InfoRow("Data", "\(f.source.label) · \(Fmt.time(f.updatedAt, .current))")
        }
        .glassCard()

        if isMine {
            GlassEffectContainer(spacing: 10) {
                VStack(spacing: 10) {
                    Button(role: .destructive) { store.remove(f.id); dismiss() } label: {
                        Label("Delete Flight", systemImage: "trash").frame(maxWidth: .infinity)
                    }
                }
                .buttonStyle(.glass)
                .controlSize(.large)
            }
            .padding(.top, 8)
            if f.source != .demo && f.source != .manual {
                Text("\(Quota.remaining(f.source)) \(f.source.label) calls left this month")
                    .font(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity)
            }
        }
    }

    /// Row of small capsule actions under the title.
    @ViewBuilder
    private func actionChips(_ f: Flight) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            GlassEffectContainer(spacing: 8) {
                HStack(spacing: 8) {
                    if isMine {
                        Button {
                            let v = !f.liveActivity
                            if v { LiveActivityManager.allowRestart(f.id) }
                            store.update(f.id) { $0.liveActivity = v }
                        } label: {
                            Label("Live Activity", systemImage: f.liveActivity ? "bolt.fill" : "bolt.slash")
                        }
                    }
                    ShareLink(item: FlightLink.url(for: f), subject: Text(f.code), message: Text(shareText(f, .now))) {
                        Label("Share", systemImage: "square.and.arrow.up")
                    }
                    if f.source != .demo && f.source != .manual {
                        Button {
                            Task { refreshing = true; await store.refresh(only: f.id); refreshing = false }
                        } label: {
                            Label(refreshing ? "Updating" : "Refresh", systemImage: "arrow.clockwise")
                        }
                        .disabled(refreshing)
                    }
                    Menu {
                        Link(destination: AppleMaps.directions(f.dep)) { Label("Directions to \(f.dep.iata)", systemImage: "car") }
                        Link(destination: AppleMaps.airport(f.arr)) { Label("\(f.arr.iata) in Apple Maps", systemImage: "map") }
                        if isMine {
                            Button {
                                Task {
                                    switch await CalendarExport.add(f) {
                                    case .added: message = "Added to your calendar"
                                    case .denied: message = "Allow calendar access in Settings to add flights."
                                    case .failed: message = "Couldn't add to calendar"
                                    }
                                }
                            } label: { Label("Add to Calendar", systemImage: "calendar.badge.plus") }
                            Divider()
                            Button(role: .destructive) { store.remove(f.id); dismiss() } label: {
                                Label("Delete Flight", systemImage: "trash")
                            }
                        }
                    } label: {
                        Label("More", systemImage: "ellipsis")
                    }
                }
                .font(.footnote.weight(.semibold))
                .labelStyle(.titleAndIcon)
                .buttonStyle(.glass)
                .controlSize(.small)
                .padding(.horizontal, 18)
            }
        }
        .scrollClipDisabled()
    }

    private func connection(for f: Flight) -> Connection? {
        let trip = Trip.group(store.flights.filter { $0.isActive() }).first { $0.flights.contains { $0.id == f.id } }
        return trip?.connections.first { $0.inbound.id == f.id }
    }

    private func statusLine(_ f: Flight, _ now: Date) -> String {
        var parts = [f.phase(at: now) == .landed ? Fmt.delay(f.arrDelay) : Fmt.delay(f.depDelay)]
        if f.phase(at: now).isAirborne {
            parts.append("\(Fmt.distance(f.routeKm * (1 - f.progress(at: now)), SharedStore.unit)) to go")
        } else {
            parts.append("\(Fmt.duration(f.duration)) flight")
        }
        return parts.joined(separator: " · ")
    }

    private func shareText(_ f: Flight, _ now: Date) -> String {
        "\(f.code) \(f.dep.iata)→\(f.arr.iata): \(f.headline(at: now).title). Departs \(Fmt.time(f.depTime, f.dep.timeZone)) \(f.dep.city), arrives \(Fmt.time(f.arrTime, f.arr.timeZone)) \(f.arr.city). Track it in Window Seat:"
    }

    private func mapLink(_ title: String, _ symbol: String, _ url: URL) -> some View {
        Link(destination: url) {
            HStack(spacing: 12) {
                Image(systemName: symbol).foregroundStyle(.blue).frame(width: 22)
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

struct TimelineRow: View {
    let event: TimelineEvent
    let isPast: Bool
    let isLast: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(spacing: 0) {
                Image(systemName: event.symbol)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(isPast ? Color.white : Color.secondary)
                    .frame(width: 30, height: 30)
                    .background(isPast ? AnyShapeStyle(Color.green) : AnyShapeStyle(.quaternary), in: Circle())
                if !isLast {
                    Rectangle().fill(isPast ? Color.green.opacity(0.6) : Color.secondary.opacity(0.25))
                        .frame(width: 2).frame(minHeight: 18)
                }
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(event.title).font(.subheadline.weight(.semibold)).foregroundStyle(isPast ? .primary : .secondary)
                if !event.detail.isEmpty {
                    Text(event.detail).font(.caption).foregroundStyle(.secondary)
                }
            }
            .padding(.top, 5)
            Spacer()
            Text((event.isEstimate ? "~" : "") + Fmt.time(event.time, event.tz))
                .font(.footnote.weight(.medium)).monospacedDigit()
                .foregroundStyle(isPast ? .primary : .secondary)
                .padding(.top, 6)
        }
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
            Text(kind.uppercased()).font(.caption2.weight(.semibold)).kerning(0.6).foregroundStyle(.secondary)
            Text(place.iata).font(.system(size: 32, weight: .semibold, design: .rounded))
            Text(place.city).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
            Text(Fmt.time(time, place.timeZone))
                .font(.system(size: 22, weight: .semibold, design: .rounded)).foregroundStyle(tone)
                .monospacedDigit().padding(.top, 10)
            Text(Fmt.delay(delay) + (abs(delay) >= 2 ? " · was \(Fmt.time(sched, place.timeZone))" : ""))
                .font(.caption.weight(.medium)).foregroundStyle(tone).lineLimit(1).minimumScaleFactor(0.75)
            Divider().opacity(0.5).padding(.vertical, 8)
            Text(line1).font(.subheadline.weight(.semibold))
            Text(line2).font(.footnote).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
        }
        .glassCard(radius: 26, padding: 16)
    }
}

struct Tile: View {
    let label: String
    let value: String
    var symbol: String?
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                if let symbol { Image(systemName: symbol).font(.caption2) }
                Text(label).font(.caption.weight(.medium))
            }
            .foregroundStyle(.secondary)
            Text(value).font(.system(size: 19, weight: .semibold, design: .rounded)).lineLimit(1).minimumScaleFactor(0.7)
        }
        .glassCard(radius: 22, padding: 14)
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
        .font(.subheadline)
    }
}

struct EditField: View {
    let label: String
    @State private var value: String
    let onCommit: (String?) -> Void
    @FocusState private var focused: Bool
    private let original: String

    private func commit() {
        let v = value.trimmingCharacters(in: .whitespaces)
        if v != original { onCommit(v.nilIfEmpty) }
    }

    init(label: String, text: String?, onCommit: @escaping (String?) -> Void) {
        self.original = text ?? ""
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
                .onSubmit(commit)
                .onDisappear(perform: commit)
                .onChange(of: focused) { _, isFocused in if !isFocused { commit() } }
                .focused($focused)
        }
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

/// Departure or arrival: airport line, the big time coloured by delay (scheduled time struck through
/// when it changed), status and countdown, and gate / baggage-belt pills with the terminal.
struct TimeBlock: View {
    let arriving: Bool
    let place: Place
    let time: Date
    let sched: Date
    let delay: Int
    let cancelled: Bool
    let now: Date
    let terminal: String?
    let gate: String?
    let belt: String?
    var onAirport: (() -> Void)?

    var body: some View {
        let color: Color = cancelled ? .red : Tone.forDelay(delay).color
        VStack(alignment: .leading, spacing: 4) {
            Button { onAirport?() } label: {
            HStack(spacing: 6) {
                Image(systemName: arriving ? "arrow.down.right.circle.fill" : "arrow.up.right.circle.fill")
                    .foregroundStyle(time > now ? AnyShapeStyle(.secondary) : AnyShapeStyle(color))
                Text("\(place.iata) • \(place.name)").lineLimit(1)
                if onAirport != nil { Image(systemName: "chevron.right").font(.caption2.weight(.bold)).foregroundStyle(.tertiary) }
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.primary)
            }
            .buttonStyle(.plain)
            .disabled(onAirport == nil)

            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(Fmt.time(time, place.timeZone))
                            .font(.system(size: 42, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(color)
                            .lineLimit(1).minimumScaleFactor(0.6)
                        if abs(delay) >= 2 {
                            Text(Fmt.time(sched, place.timeZone))
                                .font(.footnote).strikethrough().foregroundStyle(.secondary)
                        }
                    }
                    (Text(cancelled ? "Cancelled" : statusWord).foregroundStyle(color).fontWeight(.medium)
                     + Text(" • \(countdown)").foregroundStyle(.secondary))
                        .font(.footnote)
                        .lineLimit(1).minimumScaleFactor(0.7)
                }
                Spacer(minLength: 4)
                VStack(alignment: .trailing, spacing: 4) {
                    HStack(spacing: 6) {
                        if let belt { Pill(icon: "suitcase.fill", text: belt) }
                        if let gate { Pill(icon: arriving ? "arrow.down.right" : "arrow.up.right", text: gate) }
                    }
                    if let terminal {
                        Text(terminal.lowercased().contains("terminal") ? terminal : "Terminal \(terminal)")
                            .font(.caption).foregroundStyle(.secondary)
                    } else if gate == nil {
                        Text("Gate not set").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private var statusWord: String {
        if delay <= -2 { return "\(Fmt.duration(Double(-delay) * 60)) Early" }
        if delay < 2 { return "On Time" }
        return "\(Fmt.duration(Double(delay) * 60)) Late"
    }

    private var countdown: String {
        let s = time.timeIntervalSince(now)
        if s > 0 { return arriving ? "Arrives in \(Fmt.duration(s))" : "Departs in \(Fmt.duration(s))" }
        return -s < 48 * 3600 ? "\(Fmt.duration(-s)) ago" : (arriving ? "Arrived" : "Departed")
    }

    /// Yellow gate / belt badge.
    private struct Pill: View {
        let icon: String
        let text: String
        var body: some View {
            Label(text, systemImage: icon)
                .labelStyle(.titleAndIcon)
                .font(.system(size: 17, weight: .bold, design: .rounded))
                .foregroundStyle(.black)
                .padding(.horizontal, 9).padding(.vertical, 4)
                .background(Color(hex: "#FFD60A"), in: .rect(cornerRadius: 8, style: .continuous))
        }
    }
}

/// Booking reference: tap to type it, or paste it from the clipboard.
struct BookingCodeCard: View {
    let code: String?
    let onChange: (String?) -> Void
    @State private var editing = false
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "ticket.fill").font(.title3).foregroundStyle(.secondary).frame(width: 28)
            VStack(alignment: .leading, spacing: 1) {
                Text("Booking Code").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                if editing {
                    TextField("ABC123", text: $text)
                        .font(.headline.monospaced())
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        .focused($focused)
                        .onSubmit(save)
                        .onChange(of: focused) { _, f in if !f { save() } }
                } else {
                    Text(code ?? "Tap to Edit")
                        .font(code == nil ? .subheadline : .headline.monospaced())
                        .foregroundStyle(code == nil ? .secondary : .primary)
                }
            }
            .contentShape(.rect)
            .onTapGesture { text = code ?? ""; editing = true; focused = true }
            Spacer()
            PasteButton(payloadType: String.self) { items in
                guard let first = items.first else { return }
                let cleaned = Self.clean(first)
                Task { @MainActor in if !cleaned.isEmpty { onChange(cleaned) } }
            }
            .labelStyle(.titleOnly)
            .buttonBorderShape(.capsule)
            .controlSize(.small)
            .tint(.blue)
        }
        .glassCard()
    }

    private func save() {
        editing = false
        let v = Self.clean(text)
        onChange(v.isEmpty ? nil : v)
    }

    /// Keeps letters and digits only, upper-cased, at most 12 characters.
    static func clean(_ s: String) -> String {
        String(s.uppercased().filter { $0.isLetter || $0.isNumber }.prefix(12))
    }
}

extension Place: Identifiable {
    var id: String { iata }
}

/// Connection Assistant: rough step-by-step estimate of the time needed between the two gates.
/// The minutes are typical values, not airport data, and the view says so.
struct ConnectionSteps: View {
    let connection: Connection

    private var steps: [(icon: String, title: String, minutes: Int)] {
        let c = connection
        var out: [(icon: String, title: String, minutes: Int)] = [("figure.walk.departure", "Leave the plane", 10)]
        let international = c.minimum > 50 * 60
        if international { out.append(("person.text.rectangle", "Transfer security and passport checks", 25)) }
        let changeTerminal = c.inbound.arrTerminal != nil && c.outbound.depTerminal != nil && c.inbound.arrTerminal != c.outbound.depTerminal
        if changeTerminal {
            out.append(("tram.fill", "Change to Terminal \(c.outbound.depTerminal!)", 15))
        }
        out.append(("figure.walk", c.outbound.depGate.map { "Walk to gate \($0)" } ?? "Walk to your gate", 10))
        // Boarding usually closes about 15 minutes before departure.
        out.append(("door.left.hand.closed", "Boarding closes", 15))
        return out
    }

    var body: some View {
        let need = steps.reduce(0) { $0 + $1.minutes }
        let have = Int(connection.time / 60)
        VStack(alignment: .leading, spacing: 8) {
            ForEach(steps, id: \.title) { s in
                HStack(spacing: 10) {
                    Image(systemName: s.icon).frame(width: 22).foregroundStyle(.secondary)
                    Text(s.title).font(.subheadline)
                    Spacer()
                    Text("~\(s.minutes)m").font(.subheadline.weight(.medium)).monospacedDigit().foregroundStyle(.secondary)
                }
            }
            HStack {
                Text("Estimated need").font(.subheadline.weight(.semibold))
                Spacer()
                Text("~\(Fmt.duration(Double(need) * 60)) of \(Fmt.duration(Double(max(0, have)) * 60))")
                    .font(.subheadline.weight(.semibold)).monospacedDigit()
                    .foregroundStyle(have >= need + 20 ? Color.green : have >= need ? Color.orange : Color.red)
            }
            Text("Typical times, not live airport data.").font(.caption).foregroundStyle(.secondary)
        }
    }
}
