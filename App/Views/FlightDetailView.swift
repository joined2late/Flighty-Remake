import SwiftUI

struct FlightDetailView: View {
    @EnvironmentObject private var store: FlightStore
    @Environment(\.dismiss) private var dismiss
    private let opened: String
    /// The id changes when a flight typed in by hand gets live data.
    @State private var current: String?
    private var flightId: String { current ?? opened }
    init(flightId: String) { opened = flightId }
    @State private var refreshing = false
    @State private var inbound: Flight?
    @State private var inboundLoaded = false
    @State private var message: String?
    @State private var airport: Place?
    @State private var confirmDelete = false
    @State private var showBooking = false
    @State private var showShare = false
    @State private var moving = false
    @State private var alternates = false
    /// Detailed Timetable open or closed, remembered for every flight.
    @AppStorage("timetableOpen") private var timetableOpen = false

    private var isMine: Bool { store.flights.contains { $0.id == flightId } }

    var body: some View {
        Group {
            if let f = store.flight(flightId) {
                TimelineView(.periodic(from: .now, by: 15)) { ctx in
                    MapScaffold(flights: [f], mapHeight: 330, fitButton: true, tracked: f) {
                        content(f, now: ctx.date)
                    }
                }
                .overlay(alignment: .bottom) { bottomBar(f) }
                .confirmationDialog("Are you sure you want to delete this flight?", isPresented: $confirmDelete, titleVisibility: .visible) {
                    Button("Delete Flight", role: .destructive) {
                        if isMine { store.remove(f.id) } else { store.removeFriendFlight(f.id) }
                        dismiss()
                    }
                    Button("Cancel", role: .cancel) {}
                }
                .sheet(isPresented: $showBooking) { BookingDetailsSheet(flightId: f.id).environmentObject(store) }
                .sheet(isPresented: $showShare) { FlightShareSheet(flight: f) }
                .sheet(isPresented: $moving) { ChooseFriendSheet(flight: f) { dismiss() }.environmentObject(store) }
                .sheet(isPresented: $alternates) {
                    RouteSearchSheet(title: "Alternate Flights", from: f.dep, to: f.arr, date: localDate(f)) { new in
                        store.add(new)
                        message = "\(new.code) added to My Flights"
                    }
                    .environmentObject(store)
                }
                .onAppear { if UserDefaults.standard.string(forKey: "screen") == "share" { showShare = true } }
            } else {
                ContentUnavailableView("Flight removed", systemImage: "airplane")
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
        .sheet(item: $airport) { AirportSheet(place: $0).environmentObject(store) }
        .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK", role: .cancel) {}
        }
    }

    @ViewBuilder
    private func content(_ f: Flight, now: Date) -> some View {
        let p = f.phase(at: now)
        let overnight = Fmt.localDay(f.arrTime, f.arr.timeZone) != Fmt.localDay(f.depTime, f.dep.timeZone)

        // Header: logo, "CODE • DAY, DATE", "City to City", close
        HStack(alignment: .center, spacing: 12) {
            AirlineBadge(code: f.airline, size: 38)
            VStack(alignment: .leading, spacing: 1) {
                Text("\(f.code) • \(Fmt.date(f.depSched, f.dep.timeZone, "EEE, d MMM"))".uppercased())
                    .font(.subheadline).foregroundStyle(.secondary)
                Text("\(f.dep.city) to \(f.arr.city)")
                    .font(.title3.weight(.bold)).lineLimit(1).minimumScaleFactor(0.75)
            }
            Spacer(minLength: 0)
            Button { dismiss() } label: {
                Image(systemName: "xmark").font(.system(size: 16, weight: .bold)).frame(width: 30, height: 30)
            }
            .buttonStyle(.glass).buttonBorderShape(.circle)
            .accessibilityLabel("Close")
        }

        StatusBox(f: f, now: now)

        // Screenshot job only: the checklist and the Updated line at the top, where the picture can see them.
        if UserDefaults.standard.string(forKey: "screen") == "checklist" {
            LastUpdatedRow(f: f, now: now)
            TripChecklist(f: f, now: now)
        }
        if UserDefaults.standard.string(forKey: "screen") == "outlook" { DelayOutlookCard(f: f, now: now) }

        VStack(alignment: .leading, spacing: 16) {
            TimeBlock(arriving: false, place: f.dep, time: f.depTime, sched: f.depSched, delay: f.depDelay,
                      cancelled: p == .cancelled, now: now,
                      terminal: f.depTerminal, gate: f.depGate, belt: nil, onAirport: { airport = f.dep })
            HStack(spacing: 6) {
                Image(systemName: "clock")
                Text("\(Fmt.duration(f.duration)) • \(Fmt.distance(f.routeKm, SharedStore.unit))")
                if overnight { Text("•"); Image(systemName: "moon"); Text("Overnight") }
                Rectangle().fill(.quaternary).frame(height: 1)
            }
            .font(.subheadline).foregroundStyle(.secondary)
            TimeBlock(arriving: true, place: f.arr, time: f.arrTime, sched: f.arrSched, delay: f.arrDelay,
                      cancelled: p == .cancelled, now: now,
                      terminal: f.arrTerminal, gate: f.arrGate, belt: f.baggage, onAirport: { airport = f.arr })
        }

        // Booking code and seat
        if isMine {
            HStack(spacing: 12) {
                BookingCodeCard(code: f.booking, onEdit: { showBooking = true }) { v in store.update(f.id) { $0.booking = v } }
                Button { showBooking = true } label: {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack {
                            Image(systemName: "carseat.right").font(.title2)
                            Spacer()
                            if let t = f.seatType { Text(t).font(.caption).foregroundStyle(.secondary) }
                        }
                        Spacer(minLength: 16)
                        Text(f.seat.map { "Seat \($0)" } ?? "Seat").font(.headline)
                        Text(f.seat == nil ? "Tap to Edit" : (f.cabin ?? "Economy")).font(.subheadline).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, minHeight: 92, alignment: .leading)
                    .detailCard()
                }
                .buttonStyle(.plain)
            }
            .padding(.top, 8)
        }

        if f.isReal && !ScreenshotMode.isOn { LastUpdatedRow(f: f, now: now) }

        if isMine, LeaveCard.fits(f, now: now) { LeaveCard(f: f, now: now) }

        if isMine, TripChecklist.fits(f, now: now) { TripChecklist(f: f, now: now) }

        Text("Good to Know").font(.title2.weight(.heavy)).padding(.top, 10)
        VStack(spacing: 12) {
            AirportStatusCard(place: f.dep, delay: f.depDelay, live: f.isReal && f.isActive(at: now)) { airport = f.dep }
            WeatherCard(title: "Departure Weather", place: f.dep)
            AirportStatusCard(place: f.arr, delay: f.arrDelay, arriving: true, live: f.isReal && f.isActive(at: now)) { airport = f.arr }
            WeatherCard(title: "Arrival Weather", place: f.arr)
            if isMine, let c = connection(for: f) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Connection Assistant").font(.body.weight(.bold))
                        Spacer()
                        Text(c.tone == .red ? "At Risk" : c.tone == .orange ? "Tight" : "Relaxed")
                            .font(.body.weight(.bold)).foregroundStyle(c.tone.color)
                    }
                    Text("\(Fmt.duration(c.time)) at \(c.airport.iata) before \(c.outbound.code) to \(c.outbound.arr.city).")
                        .font(.subheadline).foregroundStyle(.secondary)
                    Divider().opacity(0.5)
                    ConnectionSteps(connection: c)
                }
                .detailCard()
            }
            let shift = f.arr.timeZone.secondsFromGMT(for: f.arrTime) - f.dep.timeZone.secondsFromGMT(for: f.depTime)
            if shift != 0 {
                HStack(spacing: 16) {
                    IconTile(symbol: "clock.arrow.circlepath", color: .indigo)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(shift > 0 ? "+" : "-")\(Fmt.hours(abs(shift))) Hours Timezone Change").font(.body.weight(.semibold))
                        Text("\(Fmt.time(f.arrTime, f.arr.timeZone)) arrival is \(Fmt.time(f.arrTime, f.dep.timeZone)) \(f.dep.city) time")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }
                .detailCard()
            }
        }

        if f.source != .demo || ScreenshotMode.isOn, p == .scheduled || p == .boarding { DelayOutlookCard(f: f, now: now) }
        if f.source != .demo || ScreenshotMode.isOn, p != .landed, p != .cancelled { ForecastCard(f: f) }

        // Where's My Plane?
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Where's My Plane?").font(.title2.weight(.bold)).foregroundStyle(.white)
                Text(f.aircraftModel ?? "Aircraft not assigned yet").font(.title3).foregroundStyle(Color(red: 0.84, green: 0.91, blue: 1))
            }
            .padding([.horizontal, .top], 18)
            AircraftArt(model: f.aircraftModel, tail: Color(hex: Airlines.find(f.airline).color), airline: f.airline)
                .padding(.horizontal, 6).padding(.vertical, 12)
            VStack(alignment: .leading, spacing: 10) {
                if let late = Monitor.inboundLate(f), let i = f.inbound {
                    Label("\(i.code) from \(i.from.city) is due at \(Fmt.time(i.arrTime, f.dep.timeZone)). With a normal turnaround this flight would leave about \(Fmt.duration(late)) late.", systemImage: "exclamationmark.triangle.fill")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(.red)
                }
                AircraftAgeLine(reg: f.aircraftReg)
                HStack {
                    Image(systemName: "airplane.departure")
                    Text("This Flight")
                    Spacer()
                    Text(f.depDelay >= 2 ? "\(Fmt.duration(Double(f.depDelay) * 60)) late" : "On Time")
                        .fontWeight(.semibold).foregroundStyle(f.depDelay >= 2 ? Color.red : Color.green)
                }
                .padding(12)
                .background(Color(.tertiarySystemFill), in: .rect(cornerRadius: 14, style: .continuous))
                if let i = inbound {
                    HStack {
                        Image(systemName: "airplane.arrival").foregroundStyle(.secondary)
                        Text("Inbound \(i.dep.city) to \(i.arr.city)").lineLimit(1)
                        Spacer()
                        Text(i.arrTime > now ? "Lands in \(Fmt.duration(i.arrTime.timeIntervalSince(now)))" : "Arrived")
                            .foregroundStyle(.secondary)
                    }
                    .font(.subheadline)
                    .padding(.horizontal, 12)
                } else if let i = f.inbound, i.reg == f.aircraftReg {
                    HStack {
                        Image(systemName: "airplane.arrival").foregroundStyle(.secondary)
                        Text("Inbound \(i.from.city) to \(f.dep.city)").lineLimit(1)
                        Spacer()
                        Text(i.cancelled ? "Cancelled" : i.landed ? "Arrived" : "Due \(Fmt.time(i.arrTime, f.dep.timeZone))").foregroundStyle(.secondary)
                    }
                    .font(.subheadline)
                    .padding(.horizontal, 12)
                } else if inboundLoaded {
                    Text(f.aircraftReg == nil ? "The aircraft isn't assigned yet." : FlightService.hasKey(.aerodatabox) ? "No inbound flight found. It can be looked up from a day before departure." : "Finding the inbound flight needs an AeroDataBox key.")
                        .font(.footnote).foregroundStyle(.secondary)
                } else {
                    Button {
                        Task { inbound = await InboundService.find(for: f); inboundLoaded = true }
                    } label: {
                        Label("Find the plane flying in for this flight", systemImage: "binoculars").font(.subheadline.weight(.semibold))
                    }
                    .buttonStyle(.plain).foregroundStyle(.blue)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(.secondarySystemGroupedBackground))
        }
        .background(LinearGradient(colors: [Color(red: 0.18, green: 0.44, blue: 0.82), Color(red: 0.37, green: 0.6, blue: 0.9),
                                            Color(red: 0.78, green: 0.86, blue: 0.96), Color(red: 0.93, green: 0.96, blue: 0.98)],
                                   startPoint: .top, endPoint: .bottom))
        .clipShape(.rect(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(.quaternary, lineWidth: 1))
        .padding(.top, 8)

        // Detailed Timetable
        VStack(alignment: .leading, spacing: 4) {
            Button { withAnimation(.snappy) { timetableOpen.toggle() } } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Detailed Timetable").font(.title2.weight(.bold))
                        Text("Scheduled, Estimated, Predicted and Actual").font(.subheadline).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.down").font(.body.weight(.bold)).foregroundStyle(.tertiary)
                        .rotationEffect(.degrees(timetableOpen ? 180 : 0))
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityValue(timetableOpen ? "Expanded" : "Collapsed")
            if timetableOpen {
                TimetableGrid(f: f)
                if f.takeOff == nil || f.landing == nil { Text("Estimated take off and landing use typical taxi times.").font(.caption).foregroundStyle(.secondary).padding(.top, 6) }
            }
        }
        .detailCard()

        // Airline
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                AirlineBadge(code: f.airline, size: 40)
                Text(Airlines.find(f.airline).name).font(.title3.weight(.bold))
            }
            Grid(horizontalSpacing: 10, verticalSpacing: 10) {
                GridRow {
                    airlineLink("CONTACT", "https://duckduckgo.com/?q=", f, " customer service phone number")
                    airlineLink("WEBSITE", "https://duckduckgo.com/?q=!ducky+", f, " official site")
                }
                GridRow {
                    airlineLink("X / TWITTER", "https://x.com/search?q=", f, "")
                    airlineLink("FACEBOOK", "https://www.facebook.com/search/pages/?q=", f, "")
                }
            }
            .font(.subheadline).foregroundStyle(.primary)
            .tint(.primary)
            HStack {
                KV("IATA", f.airline)
                KV("Flight", "\(f.airline)\(f.number)")
                KV("Aircraft", shortModel(f.aircraftModel))
            }
        }
        .detailCard()

        // My History on This Route
        let route = store.flights.filter { $0.id != f.id && $0.phase(at: now) != .cancelled && $0.dep.iata == f.dep.iata && $0.arr.iata == f.arr.iata && $0.arrTime < now }
            .sorted { $0.depTime > $1.depTime }
        VStack(alignment: .leading, spacing: 4) {
            Text("My History on This Route").font(.title2.weight(.bold))
            Text("\(f.dep.iata) → \(f.arr.iata)").font(.subheadline).foregroundStyle(.secondary)
            HStack {
                KV("Flights", "\(route.count)")
                KV("Distance", Fmt.distance(route.reduce(0) { $0 + $1.routeKm }, SharedStore.unit))
                KV("Flight Time", Fmt.duration(route.reduce(0) { $0 + $1.duration }))
            }
            .padding(.top, 10)
            if route.isEmpty {
                Text("No past flights on this route").font(.subheadline).foregroundStyle(.secondary).padding(.top, 10)
            } else {
                Text("Most recent flights").font(.subheadline).foregroundStyle(.secondary).padding(.top, 10)
                ForEach(route.prefix(3)) { x in
                    HStack(spacing: 12) {
                        AirlineBadge(code: x.airline, size: 28)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(Fmt.date(x.depSched, x.dep.timeZone, "d MMM yyyy"))
                            Text(Fmt.duration(x.duration)).font(.subheadline).foregroundStyle(.secondary)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 1) {
                            Text(x.code)
                            Text([x.aircraftReg, x.aircraftModel].compactMap { $0 }.joined(separator: " • ")).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .padding(.top, 8)
                }
            }
        }
        .detailCard()

        if f.source != .demo { UpdatesCard(f: f) }

        if isMine {
            VStack(alignment: .leading, spacing: 10) {
                Text("Notes").font(.title2.weight(.bold))
                Divider()
                TextField("Tap to Edit", text: Binding(get: { f.notes ?? "" }, set: { v in store.update(f.id) { $0.notes = v.isEmpty ? nil : v } }), axis: .vertical)
                    .lineLimit(4...10)
            }
            .detailCard()
        }
        Text(f.isReal ? "Flight data: \(f.source.label)"
             : f.source == .manual ? "Added by hand. The times don't update." : "Sample flight, not real data.")
            .font(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity)
        Color.clear.frame(height: 70)
    }

    /// Floating bar at the bottom: the ··· menu and Share.
    @ViewBuilder
    private func bottomBar(_ f: Flight) -> some View {
        HStack {
            Menu {
                Button { UIPasteboard.general.string = "\(f.airline)\(f.number)" } label: { Label("Copy Flight Number", systemImage: "doc.on.doc") }
                Button { alternates = true } label: { Label("Alternate Flights", systemImage: "arrow.triangle.swap") }
                Divider()
                Link(destination: AppleMaps.airport(f.dep)) { Label("Open \(f.dep.iata) In Maps", systemImage: "map") }
                Link(destination: AppleMaps.directions(f.dep)) { Label("Directions to \(f.dep.iata)", systemImage: "car") }
                if isMine, f.source == .manual, f.isActive(), f.depTime.timeIntervalSinceNow < 300 * 86_400 {
                    Button { Task { await goLive(f) } } label: { Label("Look Up Live Data", systemImage: "antenna.radiowaves.left.and.right") }
                }
                if f.isReal {
                    Button { Task { refreshing = true; await store.refresh(only: f.id); refreshing = false } } label: { Label("Refresh", systemImage: "arrow.clockwise") }
                }
                if isMine {
                    Divider()
                    Button { store.update(f.id) { $0.notify.toggle() } } label: {
                        Label(f.notify ? "Disable Alerts" : "Enable Alerts", systemImage: f.notify ? "bell.slash" : "bell")
                    }
                    Button {
                        let v = !f.liveActivity
                        if v { LiveActivityManager.allowRestart(f.id) }
                        store.update(f.id) { $0.liveActivity = v }
                    } label: {
                        Label(f.liveActivity ? "Disable Live Activities" : "Enable Live Activities", systemImage: f.liveActivity ? "bolt.slash" : "bolt")
                    }
                    Button {
                        Task {
                            switch await CalendarExport.add(f) {
                            case .added: message = "Added to your calendar"
                            case .denied: message = "Allow calendar access in Settings to add flights."
                            case .failed: message = "Couldn't add to calendar"
                            }
                        }
                    } label: { Label("Add to Calendar", systemImage: "calendar.badge.plus") }
                    Button { moving = true } label: { Label("Move To Friends", systemImage: "person.2") }
                }
                Divider()
                if isMine {
                    Button {
                        let on = f.archived != true
                        store.update(f.id) { $0.archived = on ? true : nil }
                        if on { LiveActivityManager.end(f.id); dismiss() } else { message = "Back on My Flights" }
                    } label: { Label(f.archived == true ? "Unarchive Flight" : "Archive Flight", systemImage: f.archived == true ? "tray.and.arrow.up" : "archivebox") }
                }
                Button(role: .destructive) { confirmDelete = true } label: { Label("Delete Flight", systemImage: "trash") }
            } label: {
                Image(systemName: "ellipsis").font(.system(size: 20, weight: .bold)).frame(width: 50, height: 50)
            }
            .buttonStyle(.glass).buttonBorderShape(.circle)
            Spacer()
            Button { showShare = true } label: {
                Label("Share", systemImage: "square.and.arrow.up").font(.headline).padding(.horizontal, 10).frame(height: 40)
            }
            .buttonStyle(.glassProminent)
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 6)
    }

    /// Swaps a flight that was typed in, imported or scanned for the same one with live data.
    private func goLive(_ f: Flight) async {
        do {
            let legs = try await FlightService.search(airline: f.airline, number: f.number, date: Fmt.localDay(f.depSched, f.dep.timeZone))
            guard let found = legs.first(where: { $0.tripKey == f.tripKey }) else { message = "No live data for this flight on this date."; return }
            current = store.add(found)
        } catch { message = error.localizedDescription }
    }

    private func airlineLink(_ title: String, _ base: String, _ f: Flight, _ extra: String) -> some View {
        let words = (Airlines.find(f.airline).name + extra).addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
        return Link(destination: URL(string: base + words)!) {
            Text(title).frame(maxWidth: .infinity, minHeight: 44).background(Color(.tertiarySystemFill), in: .rect(cornerRadius: 10, style: .continuous))
        }
    }

    /// The departure day at the airport, as the same calendar day on this phone.
    private func localDate(_ f: Flight) -> Date {
        var there = Calendar(identifier: .gregorian)
        there.timeZone = f.dep.timeZone
        var day = there.dateComponents([.year, .month, .day], from: f.depSched)
        day.hour = 12
        return Calendar(identifier: .gregorian).date(from: day) ?? f.depSched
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
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(isPast ? Color.white : Color.secondary)
                    .frame(width: 30, height: 30)
                    .background(isPast ? AnyShapeStyle(Color.green) : AnyShapeStyle(.quaternary), in: Circle())
                if !isLast {
                    Rectangle().fill(isPast ? Color.green.opacity(0.6) : Color.secondary.opacity(0.25))
                        .frame(width: 2).frame(minHeight: 18)
                }
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(event.title).font(.subheadline.weight(.bold)).foregroundStyle(isPast ? .primary : .secondary)
                if !event.detail.isEmpty {
                    Text(event.detail).font(.caption).foregroundStyle(.secondary)
                }
            }
            .padding(.top, 5)
            Spacer()
            Text((event.isEstimate ? "~" : "") + Fmt.time(event.time, event.tz))
                .font(.footnote.weight(.semibold)).monospacedDigit()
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
            Text(kind.uppercased()).font(.caption2.weight(.bold)).kerning(0.6).foregroundStyle(.secondary)
            Text(place.iata).font(.system(size: 32, weight: .bold, design: .rounded))
            Text(place.city).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
            Text(Fmt.time(time, place.timeZone))
                .font(.system(size: 22, weight: .bold, design: .rounded)).foregroundStyle(tone)
                .monospacedDigit().padding(.top, 10)
            Text(Fmt.delay(delay) + (abs(delay) >= 2 ? " · was \(Fmt.time(sched, place.timeZone))" : ""))
                .font(.caption.weight(.semibold)).foregroundStyle(tone).lineLimit(1).minimumScaleFactor(0.75)
            Divider().opacity(0.5).padding(.vertical, 8)
            Text(line1).font(.subheadline.weight(.bold))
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
                Text(label).font(.caption.weight(.semibold))
            }
            .foregroundStyle(.secondary)
            Text(value).font(.system(size: 19, weight: .bold, design: .rounded)).lineLimit(1).minimumScaleFactor(0.7)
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
        // Any lateness shows red on the big time; early and on time show green.
        let color: Color = cancelled || delay >= 2 ? .red : .green
        VStack(alignment: .leading, spacing: 4) {
            Button { onAirport?() } label: {
            HStack(spacing: 6) {
                Image(systemName: arriving ? "arrow.down.right.circle.fill" : "arrow.up.right.circle.fill")
                    .foregroundStyle(time > now ? AnyShapeStyle(.secondary) : AnyShapeStyle(color))
                Text("\(place.iata) • \(place.name)").lineLimit(1)
                if onAirport != nil { Image(systemName: "chevron.right").font(.caption2.weight(.heavy)).foregroundStyle(.tertiary) }
            }
            .font(.subheadline.weight(.bold))
            .foregroundStyle(.primary)
            }
            .buttonStyle(.plain)
            .disabled(onAirport == nil)

            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(Fmt.time(time, place.timeZone))
                            .font(.system(size: 44, weight: .heavy, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(color)
                            .lineLimit(1).minimumScaleFactor(0.6)
                        if abs(delay) >= 2 {
                            Text(Fmt.time(sched, place.timeZone))
                                .font(.footnote).strikethrough().foregroundStyle(.secondary)
                        }
                    }
                    (Text(cancelled ? "Cancelled" : statusWord).foregroundStyle(color).fontWeight(.semibold)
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
                .font(.system(size: 17, weight: .heavy, design: .rounded))
                .foregroundStyle(.black)
                .padding(.horizontal, 9).padding(.vertical, 4)
                .background(Color(hex: "#FFC81E"), in: .rect(cornerRadius: 9, style: .continuous))
        }
    }
}

/// Booking reference: tap to type it, or paste it from the clipboard.
struct BookingCodeCard: View {
    let code: String?
    var onEdit: () -> Void = {}
    let onChange: (String?) -> Void

    var body: some View {
        Button(action: onEdit) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top) {
                    Image(systemName: "ticket.fill").font(.title2)
                    Spacer()
                    if let code {
                        Button { UIPasteboard.general.string = code } label: { Text("COPY").font(.caption.weight(.bold)) }
                            .buttonStyle(.bordered).buttonBorderShape(.roundedRectangle(radius: 8)).controlSize(.mini).tint(.blue)
                    } else {
                        PasteButton(payloadType: String.self) { items in
                            guard let first = items.first else { return }
                            let cleaned = Self.clean(first)
                            Task { @MainActor in if !cleaned.isEmpty { onChange(cleaned) } }
                        }
                        .labelStyle(.titleOnly).buttonBorderShape(.capsule).controlSize(.mini).tint(.blue)
                    }
                }
                Spacer(minLength: 16)
                Text(code ?? "Booking Code").font(code == nil ? .headline : .headline.monospaced())
                Text(code == nil ? "Tap to Edit" : "Booking Code").font(.subheadline).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, minHeight: 92, alignment: .leading)
            .detailCard()
        }
        .buttonStyle(.plain)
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
                    Text("~\(s.minutes)m").font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(.secondary)
                }
            }
            HStack {
                Text("Estimated need").font(.subheadline.weight(.bold))
                Spacer()
                Text("~\(Fmt.duration(Double(need) * 60)) of \(Fmt.duration(Double(max(0, have)) * 60))")
                    .font(.subheadline.weight(.bold)).monospacedDigit()
                    .foregroundStyle(have >= need + 20 ? Color.green : have >= need ? Color.orange : Color.red)
            }
            Text("Typical times, not live airport data.").font(.caption).foregroundStyle(.secondary)
        }
    }
}


// MARK: - Flight page cards

extension View {
    /// White card with a light border, as used on the flight page.
    func detailCard(padding: CGFloat = 16) -> some View {
        self.padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Color.primary.opacity(0.1), lineWidth: 1.5))
            .shadow(color: .black.opacity(0.07), radius: 8, y: 3)
    }
}

/// A white symbol on a coloured tile, in front of a card's title.
struct IconTile: View {
    let symbol: String
    var color: Color = .blue
    var size: CGFloat = 38
    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.46, weight: .bold)).foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(color.gradient, in: .rect(cornerRadius: size * 0.28, style: .continuous))
    }
}

/// Tinted box under the header: "Gate Departure in 3h 48m", "Landing in…", "Arrived 20m Early".
struct StatusBox: View {
    let f: Flight
    let now: Date

    var body: some View {
        let p = f.phase(at: now)
        let delay = (p == .landed || p.isAirborne) ? f.arrDelay : f.depDelay
        let tone: Tone = (p == .cancelled || p == .diverted) ? .red : Tone.forDelay(delay)
        let c = tone.color
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                IconTile(symbol: symbol(p), color: c, size: 42)
                VStack(alignment: .leading, spacing: 1) {
                    title(p, c).font(.title3.weight(.bold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.75)
                    Text(line(p)).font(.callout.weight(.medium)).foregroundStyle(.secondary)
                }
            }
            if p.isAirborne { FlightProgressBar(progress: f.progress(at: now), tint: c) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16).padding(.vertical, 13)
        .background(LinearGradient(colors: [c.opacity(0.2), c.opacity(0.08)], startPoint: .topLeading, endPoint: .bottomTrailing), in: .rect(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(c.opacity(0.45), lineWidth: 1.5))
    }

    private func symbol(_ p: Phase) -> String {
        switch p {
        case .cancelled: "xmark"
        case .diverted: "arrow.triangle.branch"
        case .landed: "checkmark"
        case .boarding: "figure.walk"
        case _ where p.isAirborne: "airplane"
        default: "airplane.departure"
        }
    }

    private func word(_ m: Int) -> String {
        m >= 2 ? "\(Fmt.duration(Double(m) * 60)) Late" : m <= -2 ? "\(Fmt.duration(Double(-m) * 60)) Early" : "On Time"
    }

    private func title(_ p: Phase, _ c: Color) -> Text {
        switch p {
        case .cancelled: return Text("Cancelled").foregroundStyle(c)
        case .diverted: return Text("Diverted").foregroundStyle(c)
        case .landed: return Text("Arrived ") + Text(word(f.arrDelay)).foregroundStyle(c)
        case _ where p.isAirborne: return Text("Landing in ") + Text(Fmt.duration(f.arrTime.timeIntervalSince(now))).foregroundStyle(c)
        case .boarding: return Text("Boarding ") + Text(f.depGate.map { "at Gate \($0)" } ?? "now").foregroundStyle(c)
        default: return Text("Gate Departure in ") + Text(Fmt.duration(f.depTime.timeIntervalSince(now))).foregroundStyle(c)
        }
    }

    private func line(_ p: Phase) -> String {
        switch p {
        case .cancelled: return "Contact the airline to rebook."
        case .diverted: return "Waiting for an update."
        case .landed: return "Total \(Fmt.duration(f.duration)) • \(Fmt.distance(f.routeKm, SharedStore.unit))"
        case _ where p.isAirborne: return "Arrives at gate \(word(f.arrDelay).lowercased())"
        case .boarding: return "Gate Departure in \(Fmt.duration(max(0, f.depTime.timeIntervalSinceNow)))"
        default:
            if f.depDelay >= 15 { return "Departs \(Fmt.duration(Double(f.depDelay) * 60)) late" }
            return f.depGate.map { "Departs from Gate \($0)" } ?? "Gate not announced yet"
        }
    }
}

/// An airport on this flight and how it is running: on time, usual delay and cancellations, loaded by itself.
struct AirportStatusCard: View {
    let place: Place
    let delay: Int
    var arriving = false
    /// Past flights only show what is already saved.
    var live = true
    let open: () -> Void
    @State private var board: AirportBoard?

    var body: some View {
        let list = board.map { arriving ? $0.arrivals : $0.departures } ?? []
        let side = board?.recent(list)
        let tone = side?.tone ?? Tone.forDelay(delay)
        let text = side.map { $0.tone == .green ? "Normal Operations" : "\($0.word) Delays" } ?? (tone == .green ? "This flight is on time" : "Delays on this flight")
        Button(action: open) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    IconTile(symbol: arriving ? "airplane.arrival" : "airplane.departure", color: tone.color)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("\(place.iata) \(arriving ? "Arrivals" : "Departures")").font(.body.weight(.bold))
                        Text(text).font(.subheadline.weight(.semibold)).foregroundStyle(tone.color)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(.tertiary)
                }
                if let board {
                    let s = board.score(list)
                    if s.total > 0 {
                        HStack {
                            KV("On time", "\(s.percent(s.onTime))%")
                            KV("Late 15m+", "\(s.percent(s.late))%")
                            KV("Cancelled", "\(s.percent(s.cancelled))%")
                        }
                        ScoreBar(score: s)
                        Text("\(s.total) flights in the \(AirportBoard.hoursBack) hours to \(Fmt.time(board.at, place.timeZone)) local time").font(.caption.weight(.medium)).foregroundStyle(.secondary)
                    }
                }
            }
            .detailCard()
        }
        .buttonStyle(.plain)
        .task(id: place.iata) {
            #if DEBUG
            if ScreenshotMode.isOn { board = .sample(place); return }
            #endif
            board = live ? await AirportBoard.automatic(place) : AirportBoard.saved(place.iata)
        }
    }
}

/// "Departure Weather / 25°C and clear" from Open-Meteo.
struct WeatherCard: View {
    let title: String
    let place: Place
    @State private var weather: Weather?
    @State private var loaded = false

    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: weather?.symbol ?? "cloud.fill").symbolRenderingMode(.multicolor).font(.title3.weight(.bold)).frame(width: 38, height: 38)
                .background(LinearGradient(colors: [Color(hex: "#1F5FB8"), Color(hex: "#5CA0E6")], startPoint: .top, endPoint: .bottom), in: .rect(cornerRadius: 11, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.body.weight(.semibold))
                Text(weather.map { "\($0.temperature(SharedStore.unit)) and \($0.summary.lowercased())\($0.age)" } ?? (loaded ? "Not available offline" : "Loading…"))
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .detailCard()
        .task(id: place.iata) { weather = await WeatherService.current(at: place); loaded = true }
    }
}

/// Small label over a value, used in three-column rows.
struct KV: View {
    let k: String, v: String
    init(_ k: String, _ v: String) { self.k = k; self.v = v }
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(k).font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
            Text(v).font(.body.weight(.bold)).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Scheduled vs estimated times: gate departure, take off, landing, gate arrival, air and total time.
struct TimetableGrid: View {
    let f: Flight
    private let taxiOut: TimeInterval = 15 * 60, taxiIn: TimeInterval = 8 * 60

    private var off: Date { f.takeOff ?? f.depTime + taxiOut }
    private var down: Date { f.landing ?? f.arrTime - taxiIn }

    var body: some View {
        let dz = f.dep.timeZone, az = f.arr.timeZone
        Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 10) {
            cap("DEPART")
            row("Gate Departure", Fmt.time(f.depSched, dz), Fmt.time(f.depTime, dz), f.depDelay, f.depActual != nil ? "Actual" : "Estimated")
            if let p = f.depPredicted, f.depActual == nil { predicted(Fmt.time(p, dz)) }
            row("Take Off", Fmt.time(f.depSched + taxiOut, dz), Fmt.time(off, dz), f.depDelay, f.takeOff != nil ? "Actual" : "Estimated")
            cap("ARRIVE")
            row("Landing", Fmt.time(f.arrSched - taxiIn, az), Fmt.time(down, az), f.arrDelay, f.landing != nil ? "Actual" : "Estimated")
            row("Gate Arrival", Fmt.time(f.arrSched, az), Fmt.time(f.arrTime, az), f.arrDelay, f.arrActual != nil ? "Actual" : "Estimated")
            if let p = f.arrPredicted, f.arrActual == nil { predicted(Fmt.time(p, az)) }
            cap("TOTALS")
            row("Air Time", Fmt.duration(f.arrSched.timeIntervalSince(f.depSched) - taxiOut - taxiIn), Fmt.duration(down.timeIntervalSince(off)), 0,
                f.takeOff != nil && f.landing != nil ? "Actual" : "Estimated")
            row("Total Time", Fmt.duration(f.arrSched.timeIntervalSince(f.depSched)), Fmt.duration(f.duration), f.arrDelay, f.arrActual != nil ? "Actual" : "Estimated")
        }
        .padding(.top, 8)
    }

    private func predicted(_ time: String) -> some View {
        GridRow {
            Text("")
            Text("")
            VStack(alignment: .leading, spacing: 0) {
                Text("Predicted").font(.caption).foregroundStyle(.secondary)
                Text(time).monospacedDigit()
            }
        }
    }

    private func cap(_ t: String) -> some View {
        GridRow { Text(t).font(.caption).foregroundStyle(.tertiary).gridCellColumns(3).padding(.top, 8) }
    }

    private func row(_ k: String, _ s: String, _ e: String, _ delay: Int, _ kind: String) -> some View {
        GridRow {
            Text(k)
            VStack(alignment: .leading, spacing: 0) { Text("Scheduled").font(.caption).foregroundStyle(.secondary); Text(s).monospacedDigit() }
            VStack(alignment: .leading, spacing: 0) {
                Text(kind).font(.caption).foregroundStyle(.secondary)
                Text(e).monospacedDigit().foregroundStyle(delay >= 15 ? Color.orange : Color.green)
            }
        }
    }
}

/// Booking Details: booking code, seat with position chips, class and reason.
struct BookingDetailsSheet: View {
    @EnvironmentObject private var store: FlightStore
    @Environment(\.dismiss) private var dismiss
    let flightId: String
    @State private var code = ""
    @State private var seat = ""
    @State private var seatType: String?
    @State private var cabin: String?
    @State private var reason: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    label("Booking Code")
                    HStack {
                        Image(systemName: "ticket").foregroundStyle(.secondary)
                        TextField("Booking Code", text: $code).textInputAutocapitalization(.characters).autocorrectionDisabled()
                        PasteButton(payloadType: String.self) { items in
                            if let first = items.first { Task { @MainActor in code = BookingCodeCard.clean(first) } }
                        }
                        .labelStyle(.titleOnly).buttonBorderShape(.capsule).controlSize(.mini)
                    }
                    .field()
                    label("Seat")
                    HStack { Image(systemName: "carseat.right").foregroundStyle(.secondary); TextField("Seat, e.g. 42K", text: $seat).textInputAutocapitalization(.characters) }
                        .field()
                    chips(["Aisle", "Middle", "Window", "Pilot", "Captain", "Jumpseat"], $seatType)
                    label("Class")
                    chips(["Economy", "Premium Economy", "Business", "First Class", "Private"], $cabin)
                    label("Reason")
                    chips(["Personal", "Business Trip", "Crew"], $reason)
                }
                .padding(20)
            }
            .navigationTitle("Booking Details")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done", action: save) } }
        }
        .onAppear {
            guard let f = store.flight(flightId) else { return }
            code = f.booking ?? ""; seat = f.seat ?? ""; seatType = f.seatType; cabin = f.cabin; reason = f.reason
        }
    }

    private func save() {
        store.update(flightId) {
            let c = BookingCodeCard.clean(code)
            $0.booking = c.isEmpty ? nil : c
            let s = seat.trimmingCharacters(in: .whitespaces).uppercased()
            $0.seat = s.isEmpty ? nil : s
            $0.seatType = seatType; $0.cabin = cabin; $0.reason = reason
        }
        dismiss()
    }

    private func label(_ t: String) -> some View { Text(t).font(.title3.weight(.bold)).padding(.top, 12) }

    private func chips(_ options: [String], _ value: Binding<String?>) -> some View {
        FlowChips(options: options, value: value)
    }
}

private extension View {
    func field() -> some View {
        self.font(.title3).padding(.horizontal, 16).frame(height: 54)
            .background(Color(.tertiarySystemFill), in: .rect(cornerRadius: 14, style: .continuous))
    }
}

/// Wrapping row of selectable capsules.
struct FlowChips: View {
    let options: [String]
    @Binding var value: String?

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { buttons }
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) { ForEach(options.prefix(3), id: \.self, content: chip) }
                HStack(spacing: 8) { ForEach(options.dropFirst(3), id: \.self, content: chip) }
            }
        }
    }

    @ViewBuilder private var buttons: some View { ForEach(options, id: \.self, content: chip) }

    private func chip(_ o: String) -> some View {
        let on = value == o
        return Button { value = on ? nil : o } label: {
            Text(o).font(.body).padding(.horizontal, 14).frame(height: 40)
                .foregroundStyle(on ? Color.blue : Color.primary)
                .background(on ? Color.blue.opacity(0.1) : Color(.secondarySystemGroupedBackground), in: .capsule)
                .overlay(Capsule().stroke(on ? Color.blue.opacity(0.5) : Color.primary.opacity(0.12), lineWidth: on ? 1.5 : 1))
        }
        .buttonStyle(.plain)
    }
}
