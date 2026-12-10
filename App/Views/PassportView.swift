import SwiftUI

/// Passport tab: period chips, the passport, delay and aircraft cards (each opens full-screen stats), then the Past Flights log.
struct PassportView: View {
    @EnvironmentObject private var store: FlightStore
    @Binding var range: PassportPeriod
    @Binding var path: [Route]
    @State private var full: FullStats?
    @State private var review = false

    /// The chosen year, or the latest year with past flights.
    private var reviewYear: Int? {
        if case .year(let y) = range { return y }
        for case .year(let y) in PassportPeriod.options(store.flights) { return y }
        return nil
    }

    var body: some View {
        let past = range.filter(store.flights)
        let km = past.reduce(0) { $0 + $1.routeKm }

        MapScaffold(flights: past, mode: .history, onSelect: { path = [.flight($0)] }) {
            SheetHeader(title: "Passport", shareText: "\(past.count) flights • \(Fmt.distance(km, SharedStore.unit))")

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(PassportPeriod.options(store.flights)) { p in
                        Button { range = p } label: {
                            Text(p.label).font(.system(size: 17))
                                .padding(.horizontal, 16).frame(height: 40)
                                .foregroundStyle(range == p ? Color.primary : Color.secondary)
                                .overlay(Capsule().stroke(range == p ? Color.primary.opacity(0.15) : Color.clear))
                                .contentShape(.capsule)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.bottom, 4)

            if let year = reviewYear {
                Button { review = true } label: {
                    HStack(spacing: 14) {
                        Image(systemName: "sparkles").font(.title2)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Your \(String(year)) in Review").font(.headline)
                            Text("\(PassportPeriod.year(year).filter(store.flights).count) flights, page by page").font(.subheadline).opacity(0.8)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").font(.footnote.weight(.semibold))
                    }
                    .foregroundStyle(.white).padding(18)
                    .background(LinearGradient(colors: [Color(hex: "#1d1f6b"), Color(hex: "#7a3bd6")], startPoint: .leading, endPoint: .trailing), in: .rect(cornerRadius: 22, style: .continuous))
                }
                .buttonStyle(.plain)
            }

            if past.isEmpty {
                VStack(spacing: 4) {
                    Text("No Past Flights").font(.headline).foregroundStyle(.secondary)
                    Text("Flights you've taken appear here with your stats.").font(.subheadline).foregroundStyle(.tertiary)
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 80)
            } else {
                PassportCards(past: past, periodLabel: range.label) { full = $0 }
            }

            // The log also keeps cancelled and archived flights; they don't count in the stats.
            let log = store.flights.filter { $0.arrTime <= .now || $0.archived == true || $0.phase() == .landed }
            if !log.isEmpty {
                PastFlightsLog(flights: log) { path.append(.flight($0)) }
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .fullScreenCover(isPresented: $review) {
            if let y = reviewYear { YearReviewView(year: y, flights: PassportPeriod.year(y).filter(store.flights)) }
        }
        .fullScreenCover(item: $full) { which in
            Group {
                switch which {
                case .flights:
                    PassportStatsView(all: store.flights, period: range) { id in
                        full = nil
                        path.append(.flight(id))
                    }
                case .delays:
                    DelayReportView(all: store.flights, period: range)
                case .aircraft:
                    AircraftStatsView(all: store.flights, period: range)
                }
            }
        }
        .onAppear {
            // Screenshot mode opens the full-screen pages directly.
            switch UserDefaults.standard.string(forKey: "screen") {
            case "passportStats": full = .flights
            case "delayReport": full = .delays
            case "aircraftStats": full = .aircraft
            default: break
            }
        }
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
    @AppStorage("logCompact") private var compact = false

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
            HStack {
                Text("Past Flights").font(.title2.weight(.bold))
                Spacer()
                Button { withAnimation(.snappy) { compact.toggle() } } label: {
                    Image(systemName: compact ? "rectangle.grid.1x2" : "list.bullet").frame(width: 38, height: 38)
                        .overlay(Circle().stroke(Color.primary.opacity(0.12)))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(compact ? "Larger rows" : "Compact rows")
            }
            .padding(.top, 18)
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
                            AirlineBadge(code: f.airline, size: compact ? 20 : 30)
                            VStack(alignment: .leading, spacing: 2) {
                                HStack {
                                    Text("\(f.code)  \(f.dep.iata) → \(f.arr.iata)")
                                    Spacer()
                                    if f.phase() == .cancelled { Text("Cancelled").foregroundStyle(.red) } else if f.archived == true { Image(systemName: "archivebox").accessibilityLabel("Archived") }
                                    Text(Fmt.date(f.depSched, f.dep.timeZone, "d MMM yyyy"))
                                }
                                .font(.subheadline).foregroundStyle(.secondary)
                                if !compact {
                                    (Text(f.dep.city).fontWeight(.semibold) + Text(" to ") + Text(f.arr.city).fontWeight(.semibold))
                                        .lineLimit(1)
                                }
                            }
                        }
                        .padding(.vertical, compact ? 3 : 8)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}
