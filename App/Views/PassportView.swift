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

/// Your flying stats: distance, time aloft, airports, airlines, routes.
struct PassportView: View {
    @EnvironmentObject private var store: FlightStore
    @Environment(\.dismiss) private var dismiss
    @Binding var range: PassportRange
    @Binding var path: [Route]

    var body: some View {
        let past = range.filter(store.flights)
        let km = past.reduce(0) { $0 + $1.routeKm }
        let seconds = past.reduce(0) { $0 + $1.duration }
        let airports = Set(past.flatMap { [$0.dep.iata, $0.arr.iata] })
        let countries = Set(past.flatMap { [$0.dep.tz, $0.arr.tz] }.map { $0.components(separatedBy: "/").last ?? $0 })
        let longest = past.max { $0.duration < $1.duration }
        let routes = Dictionary(grouping: past) { "\($0.dep.iata) → \($0.arr.iata)" }
            .map { (key: $0.key, flights: $0.value) }
            .sorted { $0.flights.count > $1.flights.count }
            .prefix(5)
        let airlines = Dictionary(grouping: past, by: \.airline).map { ($0.key, $0.value.count) }.sorted { $0.1 > $1.1 }

        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Passport").font(.system(size: 32, weight: .bold, design: .rounded))
                    Spacer()
                    CircleButton("xmark") { dismiss() }
                }
                .padding(.top, 18)

                Picker("Range", selection: $range) {
                    ForEach(PassportRange.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented)

                if past.isEmpty {
                    ContentUnavailableView("No flights yet", systemImage: "airplane", description: Text("Flights you've taken in this period appear here."))
                } else {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                        Stat(value: "\(past.count)", label: "Flights")
                        Stat(value: Fmt.distance(km, SharedStore.unit), label: "Distance")
                        Stat(value: "\(Int(seconds / 3600))h \(String(format: "%02d", Int(seconds.truncatingRemainder(dividingBy: 3600) / 60)))m", label: "In the air")
                        Stat(value: "\(airports.count)", label: "Airports")
                        Stat(value: "\(airlines.count)", label: "Airlines")
                        Stat(value: "\(countries.count)", label: "Cities & regions")
                    }
                    Text("That's \(String(format: "%.1f", km / 40075))× around the Earth, or \(String(format: "%.2f", km / 384400))× to the Moon.")
                        .font(.footnote).foregroundStyle(.secondary).padding(.horizontal, 6)

                    if let l = longest {
                        Button { path.append(.flight(l.id)) } label: {
                            HStack(spacing: 14) {
                                Image(systemName: "airplane").font(.title3.weight(.bold))
                                    .frame(width: 44, height: 44).background(.white.opacity(0.2), in: Circle())
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("LONGEST FLIGHT").font(.caption2.weight(.semibold)).opacity(0.85)
                                    Text("\(l.dep.iata) → \(l.arr.iata) · \(Fmt.duration(l.duration))").font(.system(size: 17, weight: .bold, design: .rounded))
                                    Text("\(l.code) · \(Fmt.distance(l.routeKm, SharedStore.unit))").font(.footnote).opacity(0.85)
                                }
                                Spacer()
                            }
                            .foregroundStyle(.white)
                            .padding(16)
                            .background(LinearGradient(colors: [Color(hex: "#0A51BF"), Color(hex: "#5933BF")], startPoint: .leading, endPoint: .trailing),
                                        in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                        }
                        .buttonStyle(PressableStyle())
                    }

                    SectionTitle("Top routes")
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
                            .padding(12)
                            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        }
                        .buttonStyle(PressableStyle())
                        .foregroundStyle(.primary)
                    }

                    SectionTitle("Airlines")
                    GroupBox {
                        ForEach(airlines, id: \.0) { item in
                            let (code, n) = item
                            HStack(spacing: 12) {
                                AirlineBadge(code: code, size: 30)
                                Text(Airlines.find(code).name)
                                Spacer()
                                Text("\(n)").foregroundStyle(.secondary)
                            }
                        }
                    }
                    .groupBoxStyle(CardGroupStyle())
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 40)
        }
        .toolbar(.hidden, for: .navigationBar)
    }
}

private struct Stat: View {
    let value: String
    let label: String
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.system(size: 26, weight: .bold, design: .rounded)).lineLimit(1).minimumScaleFactor(0.6)
            Text(label).font(.footnote.weight(.medium)).foregroundStyle(.secondary)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}
