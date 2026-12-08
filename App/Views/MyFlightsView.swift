import SwiftUI

struct MyFlightsView: View {
    @EnvironmentObject private var store: FlightStore
    @Binding var path: [Route]
    @Binding var showSettings: Bool

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { ctx in
            let now = ctx.date
            let active = SharedStore.upcoming(store.flights, now: now)
            let airborne = active.first { $0.phase(at: now).isAirborne }
            let trips = Trip.group(active.filter { $0.id != airborne?.id })
            let recent = store.flights
                .filter { !$0.isActive(at: now) && $0.arrTime > now.addingTimeInterval(-14 * 86400) }
                .sorted { $0.arrTime > $1.arrTime }.prefix(3)

            MapScaffold(flights: active, onSelect: { path = [.flight($0)] }) {
                header(active: active, now: now)

                if let f = airborne {
                    Button { path.append(.flight(f.id)) } label: { AirborneHero(flight: f, now: now) }
                        .buttonStyle(.plain)
                }

                if active.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: "airplane.departure").font(.system(size: 40, weight: .light)).foregroundStyle(.blue)
                        Text("Ready for your next adventure?").font(.headline)
                        Text("Tap the search button and type a flight number. We'll keep an eye on it for you.")
                            .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .glassCard(padding: 28)
                }

                if !trips.isEmpty { AirHeader("Upcoming", trailing: "\(trips.count) trip\(trips.count == 1 ? "" : "s")") }
                ForEach(trips) { trip in
                    TripCard(trip: trip, now: now) { path.append(.flight($0)) }
                }

                if !recent.isEmpty { AirHeader("Recently landed") }
                ForEach(Array(recent)) { f in
                    Button { path.append(.flight(f.id)) } label: { FlightRow(flight: f, now: now) }
                        .buttonStyle(.plain)
                }
            }
            .refreshable { await store.refresh() }
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    private func header(active: [Flight], now: Date) -> some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 2) {
                Text(Friendly.greeting(at: now))
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 6)
                AirTitle(title: "My Flights", subtitle: Friendly.summary(store.flights, now: now))
            }
            Button { showSettings = true } label: {
                Image(systemName: "gearshape").font(.system(size: 17, weight: .medium)).frame(width: 30, height: 30)
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
        }
        .padding(.bottom, 4)
    }
}

/// Big glass card for the flight that's in the air right now.
struct AirborneHero: View {
    let flight: Flight
    let now: Date

    var body: some View {
        let f = flight
        let h = f.headline(at: now)
        let tint: Color = h.tone == .neutral ? .blue : h.tone.color
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                GlassPill(text: "In the air", tone: h.tone, icon: "airplane")
                Spacer()
                Text(f.code).font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
            }
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(f.dep.iata).font(.system(size: 40, weight: .semibold, design: .rounded))
                    Text(f.dep.city).font(.footnote).foregroundStyle(.secondary)
                }
                Spacer()
                VStack(spacing: 2) {
                    Text(h.countdown).font(.system(size: 22, weight: .semibold, design: .rounded)).foregroundStyle(tint).monospacedDigit()
                    Text("to landing").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 0) {
                    Text(f.arr.iata).font(.system(size: 40, weight: .semibold, design: .rounded))
                    Text(f.arr.city).font(.footnote).foregroundStyle(.secondary)
                }
            }
            FlightProgressBar(progress: f.progress(at: now), tint: tint)
            HStack {
                Text("Departed \(Fmt.time(f.depTime, f.dep.timeZone))")
                Spacer()
                Text("Lands \(Fmt.time(f.arrTime, f.arr.timeZone))").foregroundStyle(Tone.forDelay(f.arrDelay).color)
            }
            .font(.footnote.weight(.medium))
            Text(Friendly.status(f, now: now))
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .glassButtonCard(radius: 32, padding: 20)
    }
}

/// One trip: a single flight, or connecting legs with the layovers between them.
struct TripCard: View {
    let trip: Trip
    let now: Date
    let open: (String) -> Void

    var body: some View {
        if trip.isMultiLeg {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(trip.title).font(.headline)
                        Text("\(trip.flights.count) flights · \(Fmt.duration(trip.totalTime)) door to door")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    Spacer()
                    let d = trip.first.daysUntil(now: now)
                    if d > 0 { GlassPill(text: d == 1 ? "Tomorrow" : "\(d) days") }
                }
                ForEach(Array(trip.flights.enumerated()), id: \.element.id) { i, f in
                    Button { open(f.id) } label: { FlightRow(flight: f, now: now, compact: true) }
                        .buttonStyle(.plain)
                    if i < trip.connections.count {
                        ConnectionRow(connection: trip.connections[i])
                    }
                }
            }
            .glassCard(radius: 32, padding: 14)
        } else {
            Button { open(trip.first.id) } label: { FlightRow(flight: trip.first, now: now) }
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
                Text("\(Fmt.duration(connection.time)) in \(connection.airport.city)").font(.subheadline.weight(.semibold))
                Text(connection.verdict).font(.caption).foregroundStyle(connection.tone.color)
            }
            Spacer()
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
    }
}

struct FlightRow: View {
    let flight: Flight
    let now: Date
    var subtitle: String?
    /// Inside a trip card: no glass of its own.
    var compact = false

    var body: some View {
        let h = flight.headline(at: now)
        let p = flight.phase(at: now)
        let row = VStack(spacing: 12) {
            HStack(spacing: 14) {
                AirlineBadge(code: flight.airline, size: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(flight.dep.iata)  →  \(flight.arr.iata)")
                        .font(.system(size: 19, weight: .semibold, design: .rounded))
                    Text(subtitle ?? "\(flight.code) · \(Fmt.relativeDay(flight.depSched, flight.dep.timeZone, now: now)) \(Fmt.time(flight.depTime, flight.dep.timeZone))")
                        .font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 4)
                VStack(alignment: .trailing, spacing: 2) {
                    Text(h.countdown)
                        .font(.system(size: 18, weight: .semibold, design: .rounded))
                        .foregroundStyle(h.tone.color)
                        .monospacedDigit()
                    Text(flight.depDelay >= 15 && p == .scheduled ? Fmt.delay(flight.depDelay) : h.label)
                        .font(.caption)
                        .foregroundStyle(flight.depDelay >= 15 && p == .scheduled ? Tone.forDelay(flight.depDelay).color : Color.secondary)
                }
            }
            if p.isAirborne {
                FlightProgressBar(progress: flight.progress(at: now), tint: h.tone == .neutral ? .blue : h.tone.color, showPlane: false)
                    .frame(height: 4)
            }
        }
        .foregroundStyle(.primary)

        if compact {
            row.padding(.vertical, 6).padding(.horizontal, 4).contentShape(.rect)
        } else {
            row.glassButtonCard(radius: 28, padding: 16)
        }
    }
}
