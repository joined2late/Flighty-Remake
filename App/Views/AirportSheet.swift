import SwiftUI

/// Airport page: code and local time, how the airport is running, weather, punctuality and the busiest airlines and routes,
/// then a floating bar with the departures and arrivals boards. Airport figures come from one real listing, loaded on a tap.
struct AirportSheet: View {
    @EnvironmentObject private var store: FlightStore
    @Environment(\.dismiss) private var dismiss
    let place: Place
    @State private var weather: Weather?
    @State private var loaded = false
    @State private var board: AirportBoard?
    @State private var noBoard = false
    @State private var looking = false
    @State private var side: BoardSide?
    @State private var icao: String?

    enum BoardSide: String, Identifiable { case departures, arrivals; var id: String { rawValue } }

    var body: some View {
        NavigationStack {
            TimelineView(.periodic(from: .now, by: 30)) { ctx in
                let now = ctx.date
                let here = (store.flights + store.friends.flatMap(\.flights))
                    .filter { ($0.dep.iata == place.iata || $0.arr.iata == place.iata) && $0.isActive(at: now) }
                    .sorted { $0.depTime < $1.depTime }

                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        header(now)
                        if let board { AirportDelayCard(iata: place.iata, board: board, tz: place.timeZone) }
                        if let board { PunctualityCards(board: board) } else { loadCard }
                        weatherCard
                        if let board { AirportFigures(board: board) }
                        if !here.isEmpty {
                            AirHeader("Your flights here")
                            VStack(spacing: 0) {
                                ForEach(Array(here.enumerated()), id: \.element.id) { i, f in
                                    FlightCard(flight: f, now: now, divider: i < here.count - 1)
                                }
                            }
                            .glassCard(padding: 12)
                        }
                        RunwayRegulars(place: place)
                        Text("Airport figures come from AeroDataBox.").font(.caption).foregroundStyle(.secondary)
                    }
                    .padding(18)
                    .padding(.bottom, 70)
                }
            }
            .overlay(alignment: .bottom) { bottomBar }
            .toolbar(.hidden, for: .navigationBar)
            .task { weather = await WeatherService.current(at: place); loaded = true }
            .task {
                guard !ScreenshotMode.isOn, FlightService.hasKey(.aerodatabox) else { return }
                looking = board == nil
                if let fresh = await AirportBoard.automatic(place) { board = fresh }
                looking = false
            }
            .onAppear {
                board = AirportBoard.saved(place.iata)
                #if DEBUG
                if ScreenshotMode.isOn { board = .sample(place) }
                if UserDefaults.standard.string(forKey: "screen") == "airportBoard" { side = .departures }
                #endif
            }
            .sheet(item: $side) { s in
                BoardView(place: place, departing: s == .departures, board: $board).environmentObject(store)
            }
        }
        // Tall enough to cover the home card under it, like the reference, with the map still showing above.
        .presentationDetents([.fraction(0.62), .large])
        // Solid, so the home card's title doesn't show through the glass in light mode.
        .presentationBackground(Color(.systemGroupedBackground))
    }

    private func header(_ now: Date) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Color.clear.frame(height: 0).task(id: place.iata) { icao = await AirportDirectory.icao(place.iata) }
            HStack(spacing: 8) {
                chip(place.iata)
                if let icao { chip(icao) }
                chip(Fmt.time(now, place.timeZone) + " " + (place.timeZone.abbreviation(for: now) ?? ""))
                Spacer()
                Button { dismiss() } label: { Image(systemName: "xmark").font(.system(size: 15, weight: .bold)).frame(width: 30, height: 30) }
                    .buttonStyle(.glass).buttonBorderShape(.circle).accessibilityLabel("Close")
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(place.name).font(.title2.weight(.heavy)).lineLimit(2)
                HStack(spacing: 6) {
                    let land = Countries.code(place)
                    if land != "??" { CountryDot(code: land, size: 18) }
                    Text((land == "??" ? place.city : "\(place.city), \(Countries.name(land))").uppercased())
                        .font(.caption.weight(.bold)).kerning(0.5).foregroundStyle(.secondary)
                }
            }
        }
    }

    private var loadCard: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Departures, arrivals and airport stats").font(.body.weight(.semibold))
            if noBoard {
                Text("No flights listed for this airport right now.").font(.subheadline).foregroundStyle(.secondary).padding(.top, 6)
            } else {
                if looking { ProgressView().frame(maxWidth: .infinity).padding(.vertical, 14) } else {
                    LookupButton(label: "Load Airport", run: { try await AirportBoard.load(place) }) { board = $0; noBoard = $0 == nil }
                }
            }
        }
        .detailCard()
    }

    private var weatherCard: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Current Weather").font(.body.weight(.semibold))
            HStack {
                VStack(alignment: .leading, spacing: 0) {
                    Text(weather?.temperature(SharedStore.unit) ?? "–").font(.system(size: 44, weight: .semibold, design: .rounded))
                    Text(weather.map { $0.summary + $0.age } ?? (loaded ? "Not available offline" : "Loading…")).font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: weather?.symbol ?? "cloud").symbolRenderingMode(.multicolor).font(.system(size: 46))
            }
        }
        .detailCard()
    }

    private var bottomBar: some View {
        let on = store.isFavourite(place.iata)
        return HStack {
            HStack(spacing: 2) {
                barButton("airplane.departure", "Departures") { side = .departures }
                barButton("airplane.arrival", "Arrivals") { side = .arrivals }
                barButton(on ? "star.fill" : "star", on ? "Remove from favourites" : "Add to favourites", on ? .yellow : .primary) { store.toggleFavourite(place) }
                    .sensoryFeedback(.selection, trigger: on)
                Menu {
                    Link(destination: AppleMaps.directions(place)) { Label("Directions", systemImage: "car") }
                    Link(destination: website) { Label("Airport Website", systemImage: "safari") }
                    Link(destination: AppleMaps.airport(place)) { Label("Open in Apple Maps", systemImage: "map") }
                } label: { Image(systemName: "ellipsis").font(.system(size: 18, weight: .semibold)).frame(width: 48, height: 48).contentShape(.rect) }
                .foregroundStyle(.primary)
            }
            .padding(.horizontal, 6)
            .glassEffect(.regular.interactive(), in: .capsule)
            Spacer()
            ShareLink(item: shareText) { Image(systemName: "square.and.arrow.up").font(.system(size: 18, weight: .bold)).frame(width: 34, height: 36) }
                .buttonStyle(.glassProminent).buttonBorderShape(.circle)
        }
        .padding(.horizontal, 18).padding(.bottom, 4)
    }

    private func barButton(_ symbol: String, _ label: String, _ tint: Color = .primary, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol).font(.system(size: 18, weight: .semibold)).foregroundStyle(tint).frame(width: 48, height: 48).contentShape(.rect) }
            .buttonStyle(.plain).accessibilityLabel(label)
    }

    /// There is no free list of airport websites, so this opens a web search for it.
    private var website: URL {
        URL(string: "https://duckduckgo.com/?q=" + ("\(place.name) airport \(place.iata) official site".addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""))!
    }

    private var shareText: String {
        var t = "\(place.name) (\(place.iata)), \(Fmt.time(.now, place.timeZone)) local time"
        if let weather { t += ", \(weather.temperature(SharedStore.unit)) \(weather.summary.lowercased())" }
        return t
    }

    private func chip(_ text: String) -> some View {
        Text(text).font(.footnote.weight(.bold)).monospacedDigit()
            .padding(.horizontal, 9).padding(.vertical, 4)
            .background(Color(.tertiarySystemFill), in: .rect(cornerRadius: 7, style: .continuous))
    }
}

/// One thin bar split into on time, late and cancelled.
struct ScoreBar: View {
    let score: AirportBoard.Score
    var body: some View {
        GeometryReader { g in
            HStack(spacing: 2) {
                part(score.onTime, .green, g.size.width)
                part(score.late, .red, g.size.width)
                part(score.cancelled, Color.primary.opacity(0.35), g.size.width)
            }
        }
        .frame(height: 9)
        .clipShape(.capsule)
        .background(Color(.tertiarySystemFill), in: .capsule)
    }
    @ViewBuilder private func part(_ n: Int, _ c: Color, _ w: CGFloat) -> some View {
        if n > 0 { c.frame(width: max(3, (w - 4) * CGFloat(n) / CGFloat(max(1, score.total)))) }
    }
}

private struct PunctualityCards: View {
    let board: AirportBoard
    var body: some View {
        card("Departure Performance", board.score(board.departures))
        card("Arrival Performance", board.score(board.arrivals))
    }

    private func card(_ title: String, _ s: AirportBoard.Score) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.body.weight(.semibold))
                Text(s.total == 0 ? "No times reported yet" : "Last \(AirportBoard.hoursBack) hours, \(s.total) flights with a reported time").font(.caption).foregroundStyle(.secondary)
            }
            if s.total > 0 {
                HStack {
                    figure("On Time", s.onTime, s, .green)
                    figure("Delayed 15m+", s.late, s, .red)
                    figure("Cancelled", s.cancelled, s, .primary)
                }
                ScoreBar(score: s)
            }
        }
        .detailCard()
    }

    private func figure(_ label: String, _ n: Int, _ s: AirportBoard.Score, _ c: Color) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label).font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
            Text("\(s.percent(n))%").font(.title2.weight(.bold)).foregroundStyle(n == 0 ? Color.primary : c)
            Text("\(n)").font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Counts, busiest airlines and busiest routes in the loaded listing.
private struct AirportFigures: View {
    let board: AirportBoard
    @State private var departing = true
    @State private var more = false

    var body: some View {
        let list = departing ? board.departures : board.arrivals
        let airlines = count(list.map(\.airline)), routes = count(list.map(\.iata).filter { !$0.isEmpty })
        let top = Array(airlines.prefix(5))
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Airport Stats").font(.title3.weight(.bold))
                    Text("\(AirportBoard.hoursBack) hours back to \(AirportBoard.hoursAhead) ahead, loaded \(Fmt.time(board.at, .current))").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
            }
            Picker("", selection: $departing) { Text("Departures").tag(true); Text("Arrivals").tag(false) }.pickerStyle(.segmented)
            HStack {
                KV("Flights", "\(list.count)")
                KV("Airlines", "\(airlines.count)")
                KV("Airports", "\(routes.count)")
                KV("Countries", "\(countries(routes.map { $0.0 }))")
            }
            Text("Busiest Airlines").font(.body.weight(.semibold))
            GeometryReader { g in
                HStack(spacing: 2) {
                    ForEach(Array(top.enumerated()), id: \.offset) { i, a in
                        Color.blue.opacity(1 - Double(i) * 0.17).frame(width: max(2, (g.size.width - 10) * CGFloat(a.1) / CGFloat(max(1, list.count))))
                    }
                    Color.blue.opacity(0.12)
                }
            }
            .frame(height: 22).clipShape(.rect(cornerRadius: 7, style: .continuous))
            HStack(spacing: 0) {
                ForEach(top, id: \.0) { a in
                    VStack(spacing: 4) {
                        AirlineBadge(code: a.0, size: 26)
                        Text("\(Int((Double(a.1) / Double(max(1, list.count)) * 100).rounded()))%").font(.caption).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            let worst = disrupted(list)
            if !worst.isEmpty {
                Text("Most Disrupted Airlines").font(.body.weight(.semibold))
                ForEach(worst, id: \.0) { w in
                    HStack(spacing: 10) {
                        AirlineBadge(code: w.0, size: 22)
                        GeometryReader { g in
                            RoundedRectangle(cornerRadius: 4).fill(Color.red.opacity(0.8)).frame(width: max(4, g.size.width * CGFloat(w.1) / CGFloat(max(1, worst[0].1))))
                        }
                        .frame(height: 12)
                        Text("\(w.1) of \(w.2)").font(.caption).foregroundStyle(.secondary).frame(width: 60, alignment: .trailing)
                    }
                }
                Text("Cancelled or 15 minutes late or more").font(.caption).foregroundStyle(.secondary)
            }
            Text("Busiest Routes").font(.body.weight(.semibold))
            ForEach(routes.prefix(more ? 15 : 5), id: \.0) { r in
                HStack(spacing: 12) {
                    Text(r.0).font(.callout.weight(.bold)).frame(width: 44, alignment: .leading)
                    Text(list.first { $0.iata == r.0 }?.city ?? "").font(.callout).lineLimit(1)
                    Spacer()
                    Text("\(r.1) FLIGHT\(r.1 == 1 ? "" : "S")").font(.caption).foregroundStyle(.secondary)
                }
            }
            if routes.count > 5 {
                Button(more ? "Show Less" : "Show More") { withAnimation { more.toggle() } }.buttonStyle(.plain).foregroundStyle(.blue)
            }
        }
        .detailCard()
    }

    private func count(_ keys: [String]) -> [(String, Int)] {
        var n: [String: Int] = [:]
        for k in keys { n[k, default: 0] += 1 }
        return n.map { ($0.key, $0.value) }.sorted { $0.1 == $1.1 ? $0.0 < $1.0 : $0.1 > $1.1 }
    }

    private func countries(_ codes: [String]) -> Int {
        var seen = Set<String>()
        for c in codes {
            if let p = Airports.find(c) { seen.insert(Countries.code(p)) } else if let land = AirportDirectory.countries[c] { seen.insert(land) }
        }
        return seen.count
    }

    /// Airlines with the most late or cancelled flights: code, how many, out of how many reported.
    private func disrupted(_ list: [BoardFlight]) -> [(String, Int, Int)] {
        var out: [(String, Int, Int)] = []
        for (airline, flights) in Dictionary(grouping: list.filter { $0.reported }, by: { $0.airline }) {
            let bad = flights.filter { $0.cancelled || $0.late >= 15 }.count
            if bad > 0 { out.append((airline, bad, flights.count)) }
        }
        return Array(out.sorted { $0.1 == $1.1 ? $0.0 < $1.0 : $0.1 > $1.1 }.prefix(5))
    }
}

/// Who uses this airport most: you and your friends, from saved flights.
private struct RunwayRegulars: View {
    @EnvironmentObject private var store: FlightStore
    @AppStorage("userName") private var userName = ""
    let place: Place

    private func visits(_ list: [Flight]) -> Int {
        list.filter { $0.phase() == .landed && ($0.dep.iata == place.iata || $0.arr.iata == place.iata) }.count
    }

    private var podium: [(String, String, Int)] {
        var all: [(String, String, Int)] = [(userName.isEmpty ? "You" : userName, "#0A84FF", visits(store.flights))]
        for f in store.friends { all.append((f.name, f.colorHex, visits(f.flights))) }
        return Array(all.filter { $0.2 > 0 }.sorted { $0.2 > $1.2 }.prefix(3))
    }

    var body: some View {
        let rows = podium
        if !rows.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text("Runway Regulars").font(.title3.weight(.bold))
                ForEach(Array(rows.enumerated()), id: \.offset) { i, r in
                    HStack(spacing: 12) {
                        Text("\(i + 1)").font(.headline).foregroundStyle(.secondary).frame(width: 18)
                        Circle().fill(Color(hex: r.1)).frame(width: 30, height: 30).overlay { Text(String(r.0.prefix(1)).uppercased()).font(.footnote.weight(.heavy)).foregroundStyle(.white) }
                        Text(r.0)
                        Spacer()
                        Text("\(r.2) flight\(r.2 == 1 ? "" : "s")").font(.subheadline).foregroundStyle(.secondary)
                    }
                }
            }
            .detailCard()
        }
    }
}

/// Departures or arrivals, with filters and a line at the current time.
struct BoardView: View {
    @Environment(\.dismiss) private var dismiss
    let place: Place
    @State var departing: Bool
    @Binding var board: AirportBoard?
    @State private var city: String?
    @State private var airline: String?
    @State private var none = false

    var body: some View {
        NavigationStack {
            Group {
                if let board { list(board) } else {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(place.name), \(AirportBoard.hoursBack) hours back to \(AirportBoard.hoursAhead) ahead").font(.body.weight(.semibold))
                        if none { Text("No flights listed for this airport right now.").font(.subheadline).foregroundStyle(.secondary) } else {
                            LookupButton(label: "Load Flights", run: { try await AirportBoard.load(place) }) { board = $0; none = $0 == nil }
                        }
                    }
                    .detailCard().padding(18)
                    .frame(maxHeight: .infinity, alignment: .top)
                }
            }
            .navigationTitle("\(place.iata) \(departing ? "Departures" : "Arrivals")").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close", systemImage: "xmark") { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    Button(departing ? "Arrivals" : "Departures", systemImage: departing ? "airplane.arrival" : "airplane.departure") { departing.toggle(); city = nil; airline = nil }
                }
            }
        }
    }

    private func list(_ board: AirportBoard) -> some View {
        let all = departing ? board.departures : board.arrivals
        let rows = all.filter { (city == nil || $0.city == city) && (airline == nil || $0.airline == airline) }
        let now = Date.now
        // The line goes before the first flight still to come.
        let next = rows.first { $0.time > now && !$0.done }?.id
        return ScrollViewReader { scroll in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0, pinnedViews: .sectionHeaders) {
                    Section {
                        if rows.isEmpty { Text("No flights match.").foregroundStyle(.secondary).padding(.vertical, 20) }
                        ForEach(rows) { f in
                            VStack(alignment: .leading, spacing: 0) {
                                if f.id == next { nowLine(now) }
                                row(f, now)
                                Divider()
                            }
                            .id(f.id)
                        }
                        refresh(board).padding(.vertical, 18)
                    } header: { chips(all) }
                }
                .padding(.horizontal, 18)
            }
            .task(id: departing) {
                // The rows are laid out lazily, so go to the line once the list is on screen.
                for wait in [150, 350] {
                    try? await Task.sleep(for: .milliseconds(wait))
                    if let next { scroll.scrollTo(next, anchor: .center) }
                }
            }
        }
    }

    private func chips(_ all: [BoardFlight]) -> some View {
        let cities = Array(Set(all.map(\.city))).sorted()
        let names = Dictionary(all.map { ($0.airline, $0.airlineName) }, uniquingKeysWith: { a, _ in a }).sorted { $0.value < $1.value }
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ShareLink(item: "\(place.name) \(departing ? "departures" : "arrivals"): \(all.count) flights, \(all.filter(\.cancelled).count) cancelled, \(all.filter { !$0.cancelled && $0.late >= 15 }.count) late") { chip(Label("Share", systemImage: "square.and.arrow.up"), false) }
                Menu {
                    Button("All") { city = nil }
                    ForEach(cities, id: \.self) { c in Button(c) { city = c } }
                } label: { chip(Text(city ?? (departing ? "To" : "From")), city != nil) }
                Menu {
                    Button("All") { airline = nil }
                    ForEach(names, id: \.key) { n in Button(n.value) { airline = n.key } }
                } label: { chip(Text(names.first { $0.key == airline }?.value ?? "Airlines"), airline != nil) }
            }
            .padding(.vertical, 10)
        }
        .buttonStyle(.plain)
        .background(Color(.systemBackground))
    }

    private func chip(_ label: some View, _ on: Bool) -> some View {
        label.font(.subheadline.weight(.semibold)).lineLimit(1)
            .foregroundStyle(on ? Color.blue : Color.primary)
            .padding(.horizontal, 14).frame(height: 36)
            .background(on ? Color.blue.opacity(0.12) : Color(.tertiarySystemFill), in: .capsule)
    }

    private func nowLine(_ now: Date) -> some View {
        HStack(spacing: 8) {
            Text("\(Fmt.time(now, place.timeZone)) LOCAL TIME").font(.caption.weight(.bold)).foregroundStyle(.secondary).fixedSize()
            Rectangle().fill(.tertiary).frame(height: 1)
            Text("NOW").font(.caption.weight(.bold)).foregroundStyle(.secondary)
        }
        .padding(.vertical, 8)
    }

    private func row(_ f: BoardFlight, _ now: Date) -> some View {
        let late = !f.cancelled && f.late >= 15
        let (word, colour) = state(f)
        return HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 1) {
                Text(Fmt.time(f.time, place.timeZone)).font(.callout.weight(.bold)).monospacedDigit()
                    .strikethrough(f.cancelled).foregroundStyle(late ? colour : .primary)
                if late { Text(Fmt.time(f.sched, place.timeZone)).font(.caption).strikethrough().foregroundStyle(.secondary) }
            }
            .frame(width: 78, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                Text(f.city).font(.callout.weight(.semibold)).lineLimit(1).strikethrough(f.cancelled)
                HStack(spacing: 5) { Circle().fill(colour).frame(width: 7, height: 7); Text(word).foregroundStyle(colour) }.font(.subheadline)
            }
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 2) {
                HStack(spacing: 5) { AirlineBadge(code: f.airline, size: 16); Text(f.code).font(.subheadline) }
                if let spot = spot(f) {
                    Text(spot).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 10)
        .opacity(f.done ? 0.6 : 1)
    }

    private func state(_ f: BoardFlight) -> (String, Color) {
        if f.cancelled { return ("Cancelled", .red) }
        if f.late >= 15 { return ("\(Fmt.duration(Double(f.late) * 60)) Late", Tone.forDelay(f.late).color) }
        if f.done { return (departing ? "Departed" : "Landed", .green) }
        if f.revised == nil { return ("Scheduled", .secondary) }
        if f.late <= -5 { return ("\(Fmt.duration(Double(-f.late) * 60)) Early", .green) }
        return ("On Time", .green)
    }

    private func spot(_ f: BoardFlight) -> String? {
        if let g = f.gate { return "Gate \(g)" }
        if let b = f.belt { return "Belt \(b)" }
        return f.terminal.map { Fmt.terminalShort($0) }
    }

    private func refresh(_ b: AirportBoard) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Loaded \(Fmt.duration(Date.now.timeIntervalSince(b.at))) ago. Flight data: AeroDataBox.").font(.caption).foregroundStyle(.secondary)
            LookupButton(label: "Load Again", run: { try await AirportBoard.load(place) }) { if let new = $0 { board = new } }
        }
    }
}

#if DEBUG
extension AirportBoard {
    /// Made up, for the screenshot job only. Not in the released app.
    static func sample(_ p: Place) -> AirportBoard {
        let codes = ["QF", "VA", "JQ", "SQ", "NZ", "EK", "MU", "QF", "QF", "VA"]
        let ends = Airports.all.filter { $0.iata != p.iata }
        func side(_ seed: Int, departing: Bool) -> [BoardFlight] {
            (0..<72).map { i in
                let sched = Date.now.addingTimeInterval(Double(i * 10 - 300) * 60), al = codes[(i * 7 + seed) % codes.count], end = ends[(i * i + seed * 3) % 34]
                let late = i % 11 == 3 ? 24 : i % 17 == 5 ? 71 : i % 5 - 2, off = i % 23 == 8
                return BoardFlight(id: "\(seed)-\(i)", airline: al, airlineName: Airlines.find(al).name, code: "\(al) \(100 + i * 3)", iata: end.iata, city: end.city,
                                   sched: sched, revised: i % 9 == 4 || off ? nil : sched.addingTimeInterval(Double(late) * 60), cancelled: off, done: i < 29 && !off,
                                   terminal: "1", gate: i % 4 == 0 ? nil : "\(i % 40 + 1)", belt: nil)
            }
        }
        return AirportBoard(iata: p.iata, at: .now, departures: side(1, departing: true), arrivals: side(4, departing: false))
    }
}
#endif
