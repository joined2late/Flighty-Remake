import SwiftUI

/// Home: map behind, one sheet with upcoming flights. Past flights live in the Passport tab's flight log.
struct MyFlightsView: View {
    @EnvironmentObject private var store: FlightStore
    @Binding var path: [Route]
    @Binding var showSettings: Bool
    var onAdd: () -> Void = {}

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { ctx in
            let now = ctx.date
            let upcoming = SharedStore.upcoming(store.flights, now: now)

            MapScaffold(flights: upcoming, onSelect: { path = [.flight($0)] }) {
                SheetHeader(title: "My Flights",
                            shareText: upcoming.isEmpty ? "My Flights" : upcoming.map { "\($0.code) \($0.dep.city) to \($0.arr.city)" }.joined(separator: ", "))
                if upcoming.isEmpty {
                    EmptyFlights()
                }
                ForEach(Trip.group(upcoming)) { trip in
                    TripCard(trip: trip, now: now) { path.append(.flight($0)) }
                }
            }
            .refreshable { await store.refresh(manual: true) }
        }
        .toolbar(.hidden, for: .navigationBar)
    }
}

private struct EmptyFlights: View {
    var body: some View {
        VStack(spacing: 4) {
            Text("Let's Fly Somewhere").font(.headline).foregroundStyle(.secondary)
            (Text("Tap ") + Text(Image(systemName: "magnifyingglass.circle.fill")) + Text(" Search to add your next flight"))
                .font(.subheadline).foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 140)
    }
}

/// One trip: a single flight, or connecting legs with the layovers between them.
struct TripCard: View {
    let trip: Trip
    let now: Date
    let open: (String) -> Void

    var body: some View {
        if trip.isMultiLeg {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text(trip.title).font(.subheadline.weight(.semibold))
                    Spacer()
                    Text("\(trip.flights.count) flights · \(Fmt.duration(trip.totalTime))")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                .padding(.top, 8)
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
    var inset: CGFloat = 70
    var body: some View {
        let tint = connection.tone.color
        HStack(spacing: 8) {
            Text("\(Fmt.duration(connection.time)) at \(connection.airport.iata)")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(tint)
            Spacer(minLength: 6)
            Label(connection.label, systemImage: "figure.walk")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(tint)
            Image(systemName: "chevron.right").font(.caption2.weight(.bold)).foregroundStyle(tint.opacity(0.7))
        }
        .padding(.leading, inset)
        .padding(.vertical, 6)
    }
}

extension Connection {
    /// One-word connection state, as shown on the list.
    var label: String {
        switch tone {
        case .red: "At risk"
        case .orange: "Tight"
        default: "Relaxed"
        }
    }
}

/// Flight row: countdown column, airline and code with the status on the right,
/// "City to City", then departure and arrival times with coloured arrow icons.
struct FlightCard: View {
    let flight: Flight
    let now: Date
    var divider = true
    /// Replaces the countdown column (Friends shows the friend's avatar there).
    var lead: AnyView?

    var body: some View {
        let f = flight
        let p = f.phase(at: now)
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 12) {
                Group {
                    if let lead { lead } else { LeadColumn(flight: f, phase: p, now: now) }
                }
                .frame(width: 68)
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 6) {
                        AirlineBadge(code: f.airline, size: 18)
                        Text(f.code).font(.footnote).foregroundStyle(.secondary)
                        Spacer(minLength: 6)
                        status(f, p)
                            .font(.footnote)
                            .lineLimit(1)
                    }
                    (Text(f.dep.city).fontWeight(.semibold) + Text(" to ") + Text(f.arr.city).fontWeight(.semibold))
                        .font(.body)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    HStack(spacing: 14) {
                        point(icon: "arrow.up.right.circle.fill", place: f.dep, time: f.depTime, tone: depTone(f, p))
                        point(icon: "arrow.down.right.circle.fill", place: f.arr, time: f.arrTime, tone: arrTone(f, p))
                    }
                }
            }
            .padding(.vertical, 12)
            if divider { Divider().padding(.leading, 80) }
        }
        .contentShape(.rect)
        .foregroundStyle(.primary)
    }

    private func point(icon: String, place: Place, time: Date, tone: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon).foregroundStyle(tone)
            Text(place.iata).foregroundStyle(.secondary)
            Text(Fmt.time(time, place.timeZone)).monospacedDigit().fontWeight(.medium).foregroundStyle(tone == .secondary ? Color.secondary : tone)
        }
        .font(.subheadline)
    }

    /// Live flights (within a day, or flying) are coloured by delay; later ones stay grey.
    private func isLive(_ f: Flight, _ p: Phase) -> Bool {
        p != .scheduled || f.depTime.timeIntervalSince(now) < 24 * 3600
    }

    private func depTone(_ f: Flight, _ p: Phase) -> Color {
        if p == .cancelled || p == .diverted { return .red }
        return isLive(f, p) ? Tone.forDelay(f.depDelay).color : .secondary
    }

    private func arrTone(_ f: Flight, _ p: Phase) -> Color {
        if p == .cancelled || p == .diverted { return .red }
        return isLive(f, p) ? Tone.forDelay(f.arrDelay).color : .secondary
    }

    @ViewBuilder private func status(_ f: Flight, _ p: Phase) -> some View {
        switch p {
        case .cancelled: Text("Cancelled").fontWeight(.semibold).foregroundStyle(.red)
        case .diverted: Text("Diverted").fontWeight(.semibold).foregroundStyle(.red)
        case .landed:
            let late = f.arrDelay >= 15
            (Text("Landed ").foregroundStyle(.secondary) + Text(late ? Fmt.delay(f.arrDelay).lowercased() : "on time").fontWeight(.semibold).foregroundStyle(Tone.forDelay(f.arrDelay).color))
        case .departed, .enroute:
            (Text("Landing in ").foregroundStyle(.secondary) + Text(Fmt.duration(f.arrTime.timeIntervalSince(now))).fontWeight(.semibold).foregroundStyle(Tone.forDelay(f.arrDelay).color))
        case .boarding, .scheduled:
            if isLive(f, p) {
                let late = f.depDelay >= 15
                (Text("Departs ").foregroundStyle(.secondary) + Text(late ? "\(Fmt.duration(Double(f.depDelay) * 60)) late" : "On Time").fontWeight(.semibold).foregroundStyle(Tone.forDelay(f.depDelay).color))
            } else {
                Text(Fmt.relativeDay(f.depTime, f.dep.timeZone, now: now)).foregroundStyle(.secondary)
            }
        }
    }
}

/// Left column of a flight row: time to Gate Departure, or the flight's state.
private struct LeadColumn: View {
    let flight: Flight
    let phase: Phase
    let now: Date

    var body: some View {
        switch phase {
        case .departed, .enroute: state("airplane", "IN AIR")
        case .cancelled, .diverted: state("xmark", phase == .cancelled ? "CANCELLED" : "DIVERTED")
        case .landed:
            if now.timeIntervalSince(flight.arrTime) < 6 * 3600 { state("checkmark", "LANDED") } else { date }
        case .scheduled, .boarding:
            countdown(flight.depTime.timeIntervalSince(now))
        }
    }

    private func state(_ icon: String, _ label: String) -> some View {
        VStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: 34, height: 34)
                .background(.quaternary, in: .circle)
            Text(label).font(.system(size: 9, weight: .semibold)).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7)
        }
    }

    private var date: some View {
        VStack(spacing: 0) {
            Text(Fmt.date(flight.depTime, flight.dep.timeZone, "d")).font(.system(size: 26, weight: .semibold, design: .rounded))
            Text(Fmt.date(flight.depTime, flight.dep.timeZone, "MMM").uppercased()).font(.system(size: 9, weight: .semibold)).foregroundStyle(.secondary)
        }
    }

    private func countdown(_ seconds: TimeInterval) -> some View {
        let mins = max(0, Int((seconds / 60).rounded(.up)))
        let (big, small): (String, String) =
            mins >= 48 * 60 ? ("\(mins / 1440)", "DAYS")
            : mins >= 10 * 60 ? ("\(mins / 60)", "HOURS")
            : mins >= 60 ? ("\(mins / 60)h", "\(mins % 60) MINUTES")
            : ("\(mins)", mins == 1 ? "MINUTE" : "MINUTES")
        return VStack(spacing: 0) {
            Text(big).font(.system(size: 32, weight: .medium)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.6)
            Text(small).font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7)
        }
    }
}
