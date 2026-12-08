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
        let seconds = past.reduce(0) { $0 + $1.duration }
        let airports = Dictionary(grouping: past.flatMap { [$0.dep, $0.arr] }, by: \.iata)
        let regions = Set(past.flatMap { [$0.dep.tz, $0.arr.tz] }.map { $0.components(separatedBy: "/").first ?? $0 })
        let longest = past.max { $0.duration < $1.duration }
        let shortest = past.min { $0.duration < $1.duration }
        let topAirport = airports.max { $0.value.count < $1.value.count }
        let routes = Dictionary(grouping: past) { "\($0.dep.iata) → \($0.arr.iata)" }
            .map { (key: $0.key, flights: $0.value) }
            .sorted { $0.flights.count > $1.flights.count }
            .prefix(5)
        let airlines = Dictionary(grouping: past, by: \.airline).map { ($0.key, $0.value.count) }.sorted { $0.1 > $1.1 }
        let onTime = past.filter { $0.arrDelay < 15 }.count

        MapScaffold(flights: past, mode: .history, onSelect: { path = [.flight($0)] }) {
            AirTitle(title: "Passport", subtitle: "\(past.count) flights · \(Fmt.distance(km, SharedStore.unit))")

            Picker("Range", selection: $range) {
                ForEach(PassportRange.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)
            .padding(.vertical, 4)

            if past.isEmpty {
                Text("Flights you've taken in this period appear here.")
                    .foregroundStyle(.secondary).frame(maxWidth: .infinity).glassCard(padding: 28)
            } else {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    Stat(value: "\(past.count)", label: "Flights", symbol: "airplane")
                    Stat(value: Fmt.distance(km, SharedStore.unit), label: "Distance", symbol: "point.topleft.down.to.point.bottomright.curvepath")
                    Stat(value: "\(Int(seconds / 3600))h \(String(format: "%02d", Int(seconds.truncatingRemainder(dividingBy: 3600) / 60)))m", label: "In the air", symbol: "clock")
                    Stat(value: "\(airports.count)", label: "Airports", symbol: "building.2")
                    Stat(value: "\(airlines.count)", label: "Airlines", symbol: "airplane.circle")
                    Stat(value: "\(Int((Double(onTime) / Double(max(1, past.count)) * 100).rounded()))%", label: "On time", symbol: "checkmark.seal")
                }

                HStack(spacing: 14) {
                    Image(systemName: "globe.asia.australia.fill").font(.system(size: 30)).foregroundStyle(.blue)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(String(format: "%.1f", km / 40075))× around the Earth").font(.headline)
                        Text("\(String(format: "%.2f", km / 384400))× the way to the Moon · \(regions.count) regions")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
                .glassCard()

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
