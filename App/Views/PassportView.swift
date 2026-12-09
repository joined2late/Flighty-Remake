import SwiftUI

enum PassportRange: String, CaseIterable, Identifiable {
    case thisYear, lastYear, allTime
    var id: String { rawValue }

    var label: String {
        let y = Calendar.current.component(.year, from: .now)
        switch self {
        case .thisYear: return String(y)
        case .lastYear: return String(y - 1)
        case .allTime: return "All Time"
        }
    }

    func filter(_ flights: [Flight], now: Date = .now) -> [Flight] {
        let y = Calendar.current.component(.year, from: now)
        return flights.filter { f in
            guard f.arrTime <= now, f.phase(at: now) != .cancelled else { return false }
            let fy = Calendar.current.component(.year, from: f.depSched)
            switch self {
            case .thisYear: return fy == y
            case .lastYear: return fy == y - 1
            case .allTime: return true
            }
        }
    }
}

/// Your flying life: distance, hours aloft, airports, airlines, routes, records.
struct PassportView: View {
    @EnvironmentObject private var store: FlightStore
    @Binding var range: PassportRange
    @Binding var path: [Route]

    var body: some View {
        let past = range.filter(store.flights)
        let km = past.reduce(0) { $0 + $1.routeKm }
        let airports = Dictionary(grouping: past.flatMap { [$0.dep, $0.arr] }, by: \.iata)
        let longest = past.max { $0.duration < $1.duration }
        let shortest = past.min { $0.duration < $1.duration }
        let topAirport = airports.max { $0.value.count < $1.value.count }
        let routes = Dictionary(grouping: past) { "\($0.dep.iata) → \($0.arr.iata)" }
            .map { (key: $0.key, flights: $0.value) }
            .sorted { $0.flights.count > $1.flights.count }
            .prefix(5)
        let airlines = Dictionary(grouping: past, by: \.airline).map { ($0.key, $0.value.count) }.sorted { $0.1 > $1.1 }

        MapScaffold(flights: past, mode: .history, onSelect: { path = [.flight($0)] }) {
            SheetHeader(title: "Passport", shareText: "\(past.count) flights · \(Fmt.distance(km, SharedStore.unit))")

            Picker("Range", selection: $range) {
                ForEach(PassportRange.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)
            .padding(.vertical, 4)

            if past.isEmpty {
                Text("Flights you've taken in this period appear here.")
                    .foregroundStyle(.secondary).frame(maxWidth: .infinity).glassCard(padding: 28)
            } else {
                PassportCards(past: past, periodLabel: range.label)
                FlightsPerChart(past: past)

                AirHeader("Records")
                if let l = longest { record("Longest flight", l, symbol: "arrow.up.right") }
                if let s = shortest, s.id != longest?.id { record("Shortest flight", s, symbol: "arrow.down.right") }
                if let a = topAirport {
                    HStack(spacing: 14) {
                        Image(systemName: "star.fill").foregroundStyle(.yellow).frame(width: 34)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Most visited airport").font(.caption).foregroundStyle(.secondary)
                            Text("\(a.key) · \(a.value.first?.city ?? "")").font(.headline)
                        }
                        Spacer()
                        Text("\(a.value.count) visits").font(.footnote).foregroundStyle(.secondary)
                    }
                    .glassCard()
                }

                AirHeader("Top routes")
                ForEach(Array(routes), id: \.key) { r in
                    Button { if let f = r.flights.last { path.append(.flight(f.id)) } } label: {
                        HStack(spacing: 12) {
                            AirlineBadge(code: r.flights[0].airline, size: 34)
                            VStack(alignment: .leading) {
                                Text(r.key).font(.headline)
                                Text("\(r.flights.count) flight\(r.flights.count == 1 ? "" : "s")").font(.footnote).foregroundStyle(.secondary)
                            }
                            Spacer()
                        }
                        .glassButtonCard(radius: 24, padding: 14)
                    }
                    .buttonStyle(.plain)
                }

                AirHeader("Airlines")
                VStack(spacing: 12) {
                    ForEach(airlines, id: \.0) { item in
                        let (code, n) = item
                        HStack(spacing: 12) {
                            AirlineBadge(code: code, size: 30)
                            Text(Airlines.find(code).name)
                            Spacer()
                            Text("\(n)").foregroundStyle(.secondary).monospacedDigit()
                        }
                    }
                }
                .glassCard()

                PastFlightsLog(flights: past) { path.append(.flight($0)) }
            }
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    private func record(_ title: String, _ f: Flight, symbol: String) -> some View {
        Button { path.append(.flight(f.id)) } label: {
            HStack(spacing: 14) {
                Image(systemName: symbol).foregroundStyle(.blue).frame(width: 34)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.caption).foregroundStyle(.secondary)
                    Text("\(f.dep.iata) → \(f.arr.iata) · \(Fmt.duration(f.duration))").font(.headline)
                }
                Spacer()
                Text(f.code).font(.footnote).foregroundStyle(.secondary)
            }
            .glassButtonCard()
        }
        .buttonStyle(.plain)
    }
}

private struct Stat: View {
    let value: String
    let label: String
    let symbol: String
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: symbol).font(.footnote).foregroundStyle(.secondary)
            Text(value).font(.system(size: 24, weight: .semibold, design: .rounded)).lineLimit(1).minimumScaleFactor(0.6)
            Text(label).font(.footnote).foregroundStyle(.secondary)
        }
        .glassCard(radius: 24, padding: 16)
    }
}


/// "Past Flights": every past flight, sorted by date, airport, airline, aircraft or tail, grouped by year or key.
struct PastFlightsLog: View {
    enum Sort: String, CaseIterable, Identifiable {
        case date = "Date", from = "From", to = "To", airline = "Airline", aircraft = "Aircraft", tail = "Tail"
        var id: String { rawValue }
    }

    let flights: [Flight]
    let open: (String) -> Void
    @State private var sort: Sort = .date
    @State private var descending = true
    @State private var search = ""
    @State private var searching = false

    private func key(_ f: Flight) -> String {
        switch sort {
        case .date: Fmt.date(f.depSched, f.dep.timeZone, "yyyy")
        case .from: f.dep.city
        case .to: f.arr.city
        case .airline: Airlines.find(f.airline).name
        case .aircraft: f.aircraftModel ?? "Unknown aircraft"
        case .tail: f.aircraftReg ?? "Unknown tail"
        }
    }

    var body: some View {
        let shown = flights
            .filter { f in
                search.isEmpty || "\(f.code) \(f.dep.city) \(f.arr.city) \(f.dep.iata) \(f.arr.iata) \(f.aircraftModel ?? "") \(f.aircraftReg ?? "")"
                    .localizedCaseInsensitiveContains(search)
            }
            .sorted { a, b in
                if sort == .date { return descending ? a.depTime > b.depTime : a.depTime < b.depTime }
                let ka = key(a), kb = key(b)
                return ka == kb ? a.depTime > b.depTime : (descending ? ka < kb : ka > kb)
            }
        var groups: [(String, [Flight])] = []
        for f in shown {
            let k = key(f)
            if let i = groups.firstIndex(where: { $0.0 == k }) { groups[i].1.append(f) } else { groups.append((k, [f])) }
        }
        return VStack(alignment: .leading, spacing: 8) {
            Text("Past Flights").font(.title2.weight(.bold)).padding(.top, 18)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    Button { searching.toggle() } label: {
                        Image(systemName: "magnifyingglass").frame(width: 38, height: 38)
                            .overlay(Circle().stroke(Color.primary.opacity(0.12)))
                    }
                    ForEach(Sort.allCases) { s in
                        Button {
                            if sort == s { descending.toggle() } else { sort = s; descending = s == .date }
                        } label: {
                            Text(s.rawValue + (sort == s ? (descending ? " ↓" : " ↑") : ""))
                                .padding(.horizontal, 12).frame(height: 38)
                                .foregroundStyle(sort == s ? Color.primary : Color.secondary)
                                .overlay(Capsule().stroke(sort == s ? Color.primary.opacity(0.12) : .clear))
                        }
                    }
                }
                .buttonStyle(.plain)
            }
            if searching {
                TextField("Flight, city, aircraft or tail", text: $search)
                    .padding(.horizontal, 12).frame(height: 40)
                    .background(Color(.tertiarySystemFill), in: .rect(cornerRadius: 12, style: .continuous))
            }
            ForEach(groups, id: \.0) { group in
                HStack {
                    Text(group.0)
                    Spacer()
                    Text("\(group.1.count) FLIGHT\(group.1.count == 1 ? "" : "S")").font(.subheadline).foregroundStyle(.secondary)
                }
                .padding(.top, 14)
                Divider()
                ForEach(group.1) { f in
                    Button { open(f.id) } label: {
                        HStack(spacing: 14) {
                            AirlineBadge(code: f.airline, size: 30)
                            VStack(alignment: .leading, spacing: 2) {
                                HStack {
                                    Text("\(f.code)  \(f.dep.iata) → \(f.arr.iata)")
                                    Spacer()
                                    Text(Fmt.date(f.depSched, f.dep.timeZone, "d MMM yyyy"))
                                }
                                .font(.subheadline).foregroundStyle(.secondary)
                                (Text(f.dep.city).fontWeight(.semibold) + Text(" to ") + Text(f.arr.city).fontWeight(.semibold))
                                    .lineLimit(1)
                            }
                        }
                        .padding(.vertical, 8)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}
