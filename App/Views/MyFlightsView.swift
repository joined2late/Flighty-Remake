import SwiftUI

/// Home: map on top, flight list below. Upcoming trips (with connections) or past flights.
struct MyFlightsView: View {
    enum Section: String, CaseIterable, Identifiable {
        case upcoming = "Upcoming", past = "Past"
        var id: String { rawValue }
    }

    @EnvironmentObject private var store: FlightStore
    @Binding var path: [Route]
    @Binding var showSettings: Bool
    var onAdd: () -> Void = {}
    @State private var section: Section = .upcoming

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { ctx in
            let now = ctx.date
            let upcoming = SharedStore.upcoming(store.flights, now: now)
            let past = store.flights.filter { !$0.isActive(at: now) }.sorted { $0.depTime > $1.depTime }

            MapScaffold(flights: section == .upcoming ? upcoming : Array(past.prefix(30)),
                        mode: section == .upcoming ? .live : .history,
                        onSelect: { path = [.flight($0)] }) {
                header(upcoming: upcoming.count, past: past.count)

                Picker("Flights", selection: $section) {
                    ForEach(Section.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .padding(.bottom, 4)

                switch section {
                case .upcoming:
                    if upcoming.isEmpty {
                        EmptyFlights(onAdd: onAdd)
                    }
                    ForEach(Trip.group(upcoming)) { trip in
                        TripCard(trip: trip, now: now) { path.append(.flight($0)) }
                    }
                case .past:
                    if past.isEmpty {
                        Text("Flights you've taken appear here.")
                            .font(.subheadline).foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity).glassCard(padding: 28)
                    }
                    ForEach(monthGroups(past), id: \.title) { group in
                        AirHeader(group.title, trailing: "\(group.flights.count)")
                        ForEach(group.flights) { f in
                            Button { path.append(.flight(f.id)) } label: { FlightCard(flight: f, now: now) }
                                .buttonStyle(.plain)
                        }
                    }
                }
            }
            .refreshable { await store.refresh(manual: true) }
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    private func header(upcoming: Int, past: Int) -> some View {
        HStack(alignment: .center, spacing: 10) {
            AirTitle(title: "My Flights",
                     subtitle: upcoming == 0 ? "No upcoming flights" : "\(upcoming) upcoming")
            Button { showSettings = true } label: {
                Image(systemName: "gearshape").font(.system(size: 16, weight: .medium)).frame(width: 28, height: 28)
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            Button(action: onAdd) {
                Image(systemName: "plus").font(.system(size: 16, weight: .semibold)).frame(width: 28, height: 28)
            }
            .buttonStyle(.glassProminent)
            .buttonBorderShape(.circle)
        }
        .padding(.bottom, 2)
    }

    private func monthGroups(_ flights: [Flight]) -> [(title: String, flights: [Flight])] {
        var groups: [(title: String, flights: [Flight])] = []
        for f in flights {
            let title = Fmt.date(f.depTime, f.dep.timeZone, "MMMM yyyy")
            if let i = groups.firstIndex(where: { $0.title == title }) { groups[i].flights.append(f) } else { groups.append((title, [f])) }
        }
        return groups
    }
}

private struct EmptyFlights: View {
    let onAdd: () -> Void
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "airplane.departure").font(.system(size: 34, weight: .light)).foregroundStyle(.blue)
            Text("No upcoming flights").font(.headline)
            Text("Add a flight number to start tracking it.").font(.subheadline).foregroundStyle(.secondary)
            Button("Add Flight", systemImage: "plus", action: onAdd)
                .buttonStyle(.glassProminent)
                .padding(.top, 4)
        }
        .frame(maxWidth: .infinity)
        .glassCard(padding: 26)
    }
}

/// One trip: a single flight, or connecting legs with the layovers between them.
struct TripCard: View {
    let trip: Trip
    let now: Date
    let open: (String) -> Void

    var body: some View {
        if trip.isMultiLeg {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(trip.title).font(.subheadline.weight(.semibold))
                    Spacer()
                    Text("\(trip.flights.count) flights · \(Fmt.duration(trip.totalTime))")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                .padding(.horizontal, 6)
                ForEach(Array(trip.flights.enumerated()), id: \.element.id) { i, f in
                    Button { open(f.id) } label: { FlightCard(flight: f, now: now) }
                        .buttonStyle(.plain)
                    if i < trip.connections.count {
                        ConnectionRow(connection: trip.connections[i])
                    }
                }
            }
        } else {
            Button { open(trip.first.id) } label: { FlightCard(flight: trip.first, now: now) }
                .buttonStyle(.plain)
        }
    }
}

struct ConnectionRow: View {
    let connection: Connection
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "arrow.triangle.swap")
                .foregroundStyle(connection.tone.color)
                .frame(width: 34)
            VStack(alignment: .leading, spacing: 0) {
                Text("\(Fmt.duration(connection.time)) connection in \(connection.airport.city)").font(.subheadline.weight(.semibold))
                Text(connection.verdict).font(.caption).foregroundStyle(connection.tone.color)
            }
            Spacer()
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
    }
}

/// Flight card: route with big times, duration and progress, then a status strip.
struct FlightCard: View {
    let flight: Flight
    let now: Date

    var body: some View {
        let f = flight
        let p = f.phase(at: now)
        let h = f.headline(at: now)
        let tone = statusTone(f, p)
        VStack(spacing: 14) {
            HStack(spacing: 8) {
                AirlineBadge(code: f.airline, size: 26)
                Text(f.code).font(.subheadline.weight(.semibold))
                Text(f.airlineName).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                Spacer(minLength: 4)
                Text(Fmt.relativeDay(f.depTime, f.dep.timeZone, now: now))
                    .font(.subheadline).foregroundStyle(.secondary)
            }

            HStack(alignment: .top, spacing: 8) {
                endpoint(f.dep, time: f.depTime, delay: f.depDelay, alignment: .leading)
                VStack(spacing: 6) {
                    Text(Fmt.duration(f.duration)).font(.caption).foregroundStyle(.secondary)
                    FlightProgressBar(progress: f.progress(at: now), tint: tone == .neutral ? .blue : tone.color,
                                      showPlane: p.isAirborne)
                }
                .padding(.top, 10)
                endpoint(f.arr, time: f.arrTime, delay: f.arrDelay, alignment: .trailing)
            }

            HStack(spacing: 8) {
                Circle().fill(tone == .neutral ? Color.secondary : tone.color).frame(width: 8, height: 8)
                Text(statusText(f, p, h)).font(.subheadline.weight(.medium)).lineLimit(1)
                Spacer(minLength: 4)
                Text(placeText(f, p)).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background((tone == .neutral ? Color.secondary : tone.color).opacity(0.12), in: .rect(cornerRadius: 14, style: .continuous))
        }
        .foregroundStyle(.primary)
        .glassButtonCard(radius: 26, padding: 16)
    }

    private func endpoint(_ place: Place, time: Date, delay: Int, alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 1) {
            Text(place.iata).font(.system(size: 30, weight: .semibold, design: .rounded))
            Text(Fmt.time(time, place.timeZone))
                .font(.subheadline.weight(.semibold)).monospacedDigit()
                .foregroundStyle(abs(delay) >= 15 ? Tone.forDelay(delay).color : Color.primary)
            Text(place.city).font(.caption).foregroundStyle(.secondary).lineLimit(1)
        }
        .frame(minWidth: 84, alignment: alignment == .leading ? .leading : .trailing)
    }

    private func statusTone(_ f: Flight, _ p: Phase) -> Tone {
        switch p {
        case .cancelled, .diverted: return .red
        case .landed: return Tone.forDelay(f.arrDelay)
        case .enroute, .departed: return Tone.forDelay(f.arrDelay)
        case .boarding: return Tone.forDelay(f.depDelay)
        case .scheduled: return f.depDelay >= 15 ? Tone.forDelay(f.depDelay) : .neutral
        }
    }

    private func statusText(_ f: Flight, _ p: Phase, _ h: Headline) -> String {
        switch p {
        case .cancelled: return "Cancelled"
        case .diverted: return "Diverted"
        case .landed: return "Landed \(f.arrDelay >= 15 ? Fmt.delay(f.arrDelay).lowercased() : "on time")"
        case .enroute, .departed: return "In the air · lands in \(h.countdown)"
        case .boarding: return "Boarding"
        case .scheduled:
            return f.depDelay >= 15 ? "Delayed \(Fmt.duration(Double(f.depDelay) * 60)) · departs in \(h.countdown)" : "Departs in \(h.countdown)"
        }
    }

    private func placeText(_ f: Flight, _ p: Phase) -> String {
        if p == .landed || p.isAirborne {
            if let b = f.baggage { return "Belt \(b)" }
            if let g = f.arrGate { return "Gate \(g)" }
            return f.arrTerminal.map(Fmt.terminalShort) ?? ""
        }
        if let g = f.depGate { return [f.depTerminal.map(Fmt.terminalShort), "Gate \(g)"].compactMap { $0 }.joined(separator: " · ") }
        return f.depTerminal.map(Fmt.terminalShort) ?? ""
    }
}
