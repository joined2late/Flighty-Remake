import SwiftUI
import Charts

/// "All Aircraft Stats": full screen, worked out from the flights in the log. Ages come from one lookup per plane, kept on the phone.
struct AircraftStatsView: View {
    @Environment(\.dismiss) private var dismiss
    let all: [Flight]
    @State var period: PassportPeriod
    @State private var measure: Measure = .flights
    @State private var allTypes = false

    private enum Measure: String, CaseIterable, Identifiable { case flights = "Flights", time = "Time", distance = "Distance"; var id: String { rawValue } }
    private static let sky = [Color(red: 0.42, green: 0.68, blue: 0.96), Color(red: 0.72, green: 0.87, blue: 1)]

    private struct TypeRow: Identifiable {
        let model: String, flights: [Flight]
        var id: String { model }
        var seconds: Double { flights.reduce(0) { $0 + max(0, $1.duration) } }
        var km: Double { flights.reduce(0) { $0 + $1.routeKm } }
    }

    init(all: [Flight], period: PassportPeriod) {
        self.all = all
        _period = State(initialValue: period)
    }

    var body: some View {
        let list = period.filter(all)
        let known = list.filter { !($0.aircraftModel ?? "").isEmpty }
        let types = rows(known)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                top(list, known, types)
                if types.isEmpty {
                    VStack(spacing: 4) {
                        Text("No Aircraft Yet").font(.headline).foregroundStyle(.secondary)
                        Text("Past flights with a known aircraft appear here.").font(.subheadline).foregroundStyle(.tertiary)
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 80)
                } else {
                    typeSection(types)
                    tailSection(known)
                    AircraftAgesSection(regs: Array(Set(known.compactMap { AircraftAges.clean($0.aircraftReg) })).sorted())
                }
                if !list.isEmpty { cabinPanel(list); seatSection(list) }
                Color.clear.frame(height: 50)
            }
        }
        .background(Color(.systemBackground))
        .ignoresSafeArea(edges: .top)
        .scrollIndicators(.hidden)
    }

    private func model(of reg: String, in list: [Flight]) -> String {
        list.first { AircraftAges.clean($0.aircraftReg) == reg }.map { PassportNumbers.shortType($0.aircraftModel ?? "") } ?? reg
    }

    private func rows(_ known: [Flight]) -> [TypeRow] {
        let groups = Dictionary(grouping: known) { PassportNumbers.shortType($0.aircraftModel ?? "") }
        var all: [TypeRow] = []
        for (model, flights) in groups { all.append(TypeRow(model: model, flights: flights)) }
        all.sort { (a: TypeRow, b: TypeRow) -> Bool in a.flights.count == b.flights.count ? a.seconds > b.seconds : a.flights.count > b.flights.count }
        return all
    }

    private static func percent(_ n: Int, _ total: Int) -> Int { Int((Double(n) / Double(max(1, total)) * 100).rounded()) }
    private static func flights(_ n: Int) -> String { "\(n) flight\(n == 1 ? "" : "s")" }

    // MARK: Sky header

    /// "73% Airbus"
    private func maker(_ known: [Flight]) -> String? {
        let makers = Dictionary(grouping: known) { f in f.aircraftModel?.split(separator: " ").first.map(String.init) ?? "" }
        guard let top = makers.max(by: { $0.value.count < $1.value.count }), !top.key.isEmpty else { return nil }
        return "\(Self.percent(top.value.count, known.count))% \(top.key)"
    }

    private func top(_ list: [Flight], _ known: [Flight], _ types: [TypeRow]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Button { dismiss() } label: { circle("xmark") }.accessibilityLabel("Close")
                Spacer()
                Text("Aircraft Stats").font(.system(size: 20, weight: .bold))
                Spacer()
                ShareLink(item: summary(known, types)) { circle("square.and.arrow.up") }
            }
            .buttonStyle(.plain)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(PassportPeriod.options(all)) { p in
                        Button { period = p } label: {
                            Text(p.label).font(.system(size: 16, weight: .semibold)).padding(.horizontal, 14).frame(height: 38)
                                .background(period == p ? Color.white.opacity(0.4) : Color.clear, in: .capsule)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.top, 12)
            HStack(alignment: .top) {
                let regs = Set(known.compactMap { AircraftAges.clean($0.aircraftReg) })
                let aged = AircraftAges.ages(Array(regs))
                let newest = aged.min { $0.years < $1.years }, oldest = aged.max { $0.years < $1.years }
                figure("Total Aircraft", "\(regs.isEmpty ? types.count : regs.count)", maker(known))
                figure("Newest Aircraft", newest.map { String(format: "%.1f yrs", $0.years) } ?? "–", newest.map { model(of: $0.reg, in: known) } ?? "No ages yet")
                figure("Oldest Aircraft", oldest.map { String(format: "%.1f yrs", $0.years) } ?? "–", oldest.map { model(of: $0.reg, in: known) } ?? "Look up below")
            }
            .padding(.top, 18)
            if let first = types.first { mostFlown(first, types) }
        }
        .foregroundStyle(Color(hex: "#12315f"))
        .padding(.horizontal, 20).padding(.top, 62).padding(.bottom, 26)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(LinearGradient(colors: Self.sky, startPoint: .top, endPoint: .bottom))
        .clipped()
    }

    private func circle(_ symbol: String) -> some View {
        Image(systemName: symbol).font(.system(size: 16, weight: .bold)).frame(width: 44, height: 44).background(Color.white.opacity(0.35), in: .circle)
    }

    private func mostFlown(_ first: TypeRow, _ types: [TypeRow]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Most flown aircraft").font(.system(size: 17)).opacity(0.75).padding(.top, 26)
            Text(first.model).font(.system(size: 44, weight: .regular)).lineLimit(1).minimumScaleFactor(0.5)
            Text("\(Self.flights(first.flights.count)) • \(Fmt.duration(first.seconds))").font(.system(size: 17)).opacity(0.75)
            AircraftArt(model: first.flights[0].aircraftModel, tail: .white).padding(.top, 10)
            // The next two run off the right edge.
            if types.count > 1 {
                HStack(alignment: .bottom, spacing: 18) {
                    ForEach(Array(types.dropFirst().prefix(2))) { t in
                        VStack(alignment: .leading, spacing: 2) {
                            AircraftArt(model: t.flights[0].aircraftModel, tail: .white).frame(width: 220)
                            Text(t.model).font(.system(size: 19, weight: .semibold)).lineLimit(1)
                            Text(Self.flights(t.flights.count)).font(.subheadline).opacity(0.75)
                        }
                    }
                }
                .frame(width: 340, alignment: .leading)
                .padding(.top, 18)
            }
        }
    }

    private func figure(_ label: String, _ value: String, _ detail: String?) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label).font(.system(size: 13)).opacity(0.75).lineLimit(1).minimumScaleFactor(0.7)
            Text(value).font(.system(size: 34, weight: .semibold))
            if let detail { Text(detail).font(.system(size: 13)).opacity(0.75).lineLimit(1).minimumScaleFactor(0.7) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func summary(_ known: [Flight], _ types: [TypeRow]) -> String {
        guard let first = types.first else { return "Aircraft Stats" }
        return "\(types.count) aircraft types on \(Self.flights(known.count)). Most flown: \(first.model), \(Self.flights(first.flights.count))."
    }

    // MARK: Types and tails

    private func value(_ t: TypeRow) -> Double {
        switch measure {
        case .flights: Double(t.flights.count)
        case .time: t.seconds
        case .distance: t.km
        }
    }

    private func text(_ t: TypeRow) -> String {
        switch measure {
        case .flights: "\(t.flights.count)"
        case .time: Fmt.duration(t.seconds)
        case .distance: Fmt.distance(t.km, SharedStore.unit)
        }
    }

    private func typeSection(_ types: [TypeRow]) -> some View {
        let sorted = types.sorted { value($0) > value($1) }
        let most = max(1, sorted.first.map(value) ?? 1)
        return StatsSection(title: "Aircraft Types", share: types.map { "\($0.model): \($0.flights.count)" }.joined(separator: "\n")) {
            bigNumber("\(types.count)", types.count == 1 ? "type" : "types")
            Picker("", selection: $measure) { ForEach(Measure.allCases) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented).padding(.top, 12)
            VStack(spacing: 9) {
                ForEach(Array(sorted.prefix(allTypes ? 40 : 8))) { t in
                    HStack(spacing: 10) {
                        Text(t.model).font(.system(size: 16)).lineLimit(1).minimumScaleFactor(0.7).frame(width: 96, alignment: .leading)
                        GeometryReader { g in
                            RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color.blue).frame(width: max(6, g.size.width * CGFloat(value(t) / most)))
                        }
                        .frame(height: 22)
                        Text(text(t)).font(.system(size: 14)).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7).frame(width: 66, alignment: .leading)
                    }
                }
            }
            .padding(.top, 14)
            if types.count > 8 {
                Button(allTypes ? "Show Less" : "Show More") { withAnimation { allTypes.toggle() } }.buttonStyle(.plain).foregroundStyle(.blue).padding(.top, 10)
            }
        }
    }

    private struct Tail: Identifiable { let id: String; let flights: [Flight] }

    private func tailSection(_ known: [Flight]) -> some View {
        let groups = Dictionary(grouping: known.filter { $0.aircraftReg != nil }) { $0.aircraftReg ?? "" }
        var all: [Tail] = []
        for (reg, flights) in groups where flights.count > 1 { all.append(Tail(id: reg, flights: flights)) }
        all.sort { (a: Tail, b: Tail) -> Bool in a.flights.count == b.flights.count ? a.id < b.id : a.flights.count > b.flights.count }
        let tails: [Tail] = Array(all.prefix(5))
        let share = tails.isEmpty ? "No repeat planes yet" : tails.map { "\($0.id): \($0.flights.count)" }.joined(separator: "\n")
        return StatsSection(title: "Most Frequent Tails", share: share) {
            if tails.isEmpty { Text("None, no repeat planes yet").foregroundStyle(.secondary).padding(.top, 12) }
            ForEach(tails) { t in
                HStack(spacing: 12) {
                    AirlineBadge(code: t.flights[0].airline, size: 30)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(t.id).font(.system(size: 18, weight: .semibold))
                        Text(t.flights[0].aircraftModel ?? "").font(.system(size: 15)).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text(Self.flights(t.flights.count)).foregroundStyle(.secondary)
                }
                .padding(.top, 12)
            }
        }
    }

    // MARK: Cabin

    private struct Count: Identifiable { let id: String; let n: Int }

    private func count(_ list: [Flight], _ key: KeyPath<Flight, String?>) -> [Count] {
        let values = list.compactMap { $0[keyPath: key] }
        var n: [String: Int] = [:]
        for v in values { n[v, default: 0] += 1 }
        var all: [Count] = []
        for (k, v) in n { all.append(Count(id: k, n: v)) }
        all.sort { (a: Count, b: Count) -> Bool in a.n == b.n ? a.id < b.id : a.n > b.n }
        return all
    }

    /// Blueprint panel: cabin outline with the class counts, then the favourite seat.
    private func cabinPanel(_ list: [Flight]) -> some View {
        let cabins = count(list, \.cabin), seats = count(list, \.seat), kinds = count(list, \.seatType)
        func number(_ from: [Count], _ key: String) -> String { "\(from.first { $0.id == key }?.n ?? 0)" }
        return VStack(alignment: .leading, spacing: 18) {
            CabinOutline().frame(height: 110).accessibilityHidden(true)
            HStack {
                cell("Eco", number(cabins, "Economy"))
                cell("Eco+", number(cabins, "Premium Economy"))
                cell("Business", number(cabins, "Business"))
                cell("First", number(cabins, "First Class"))
            }
            Rectangle().fill(Color.white.opacity(0.35)).frame(height: 1)
            HStack {
                cell("Favourite Seat", seats.first?.id ?? "–")
                cell("Aisle", number(kinds, "Aisle"))
                cell("Middle", number(kinds, "Middle"))
                cell("Window", number(kinds, "Window"))
            }
            if cabins.isEmpty && seats.isEmpty { Text("Add your seat and class on a flight's page to fill this in.").font(.footnote).opacity(0.8) }
        }
        .foregroundStyle(.white)
        .padding(20)
        .background(Color(hex: "#1b4fa8"))
    }

    private func cell(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.system(size: 12)).opacity(0.8).lineLimit(1).minimumScaleFactor(0.6)
            Text(value).font(.system(size: 26, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.5)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private struct Donut: Identifiable {
        let id: String, rows: [Count]
        var line: String { id + ": " + rows.map { "\($0.id) \($0.n)" }.joined(separator: ", ") }
    }

    private func donuts(_ list: [Flight]) -> [Donut] {
        let all: [Donut] = [Donut(id: "Class", rows: count(list, \.cabin)), Donut(id: "Seat", rows: count(list, \.seatType)), Donut(id: "Reason", rows: count(list, \.reason))]
        return all.filter { !$0.rows.isEmpty }
    }

    @ViewBuilder private func seatSection(_ list: [Flight]) -> some View {
        let donuts = donuts(list)
        if !donuts.isEmpty {
            StatsSection(title: "Class and Seat", share: donuts.map(\.line).joined(separator: "\n")) {
                ForEach(donuts) { d in DonutRow(title: d.id, rows: d.rows.map { ($0.id, $0.n) }) }
            }
        }
    }
}

private struct DonutRow: View {
    let title: String
    let rows: [(String, Int)]
    private static let colors: [Color] = [.blue, .cyan, .purple, .orange, .green, .pink]

    var body: some View {
        let total = max(1, rows.reduce(0) { $0 + $1.1 })
        HStack(spacing: 20) {
            Chart {
                ForEach(rows.indices, id: \.self) { i in
                    SectorMark(angle: .value(rows[i].0, rows[i].1), innerRadius: .ratio(0.64), angularInset: 1.5)
                        .cornerRadius(3)
                        .foregroundStyle(Self.colors[i % Self.colors.count])
                }
            }
            .frame(width: 112, height: 112)
            .overlay { Text(title).font(.subheadline.weight(.semibold)) }
            VStack(alignment: .leading, spacing: 7) {
                ForEach(rows.indices, id: \.self) { i in
                    HStack(spacing: 8) {
                        Circle().fill(Self.colors[i % Self.colors.count]).frame(width: 9, height: 9)
                        Text(rows[i].0).lineLimit(1).minimumScaleFactor(0.7)
                        Spacer()
                        Text("\(Int((Double(rows[i].1) / Double(total) * 100).rounded()))%").fontWeight(.semibold)
                        Text("\(rows[i].1)").foregroundStyle(.secondary).frame(minWidth: 20, alignment: .trailing)
                    }
                    .font(.subheadline)
                }
            }
        }
        .padding(.top, 18)
    }
}

/// The front of a cabin seen from above, as a line drawing.
private struct CabinOutline: View {
    var body: some View {
        Canvas { c, size in
            let line = GraphicsContext.Shading.color(.white.opacity(0.5))
            let h = size.height, w = size.width
            var hull = Path()
            hull.move(to: CGPoint(x: w + 4, y: 2))
            hull.addLine(to: CGPoint(x: 95, y: 2))
            hull.addQuadCurve(to: CGPoint(x: 95, y: h - 2), control: CGPoint(x: -85, y: h / 2))
            hull.addLine(to: CGPoint(x: w + 4, y: h - 2))
            c.stroke(hull, with: line, lineWidth: 1.5)
            var x: CGFloat = 92
            var row = 0
            while x < w {
                let wide = row < 4
                let lanes = wide ? [0, 1, 3, 4] : [0, 1, 2, 4, 5, 6]
                let step = (h - 22) / (wide ? 5 : 7)
                for lane in lanes {
                    let seat = CGRect(x: x, y: 12 + CGFloat(lane) * step, width: wide ? 14 : 9, height: step - 4)
                    c.stroke(Path(roundedRect: seat, cornerRadius: 2.5), with: line, lineWidth: 1)
                }
                row += 1
                x += wide ? 22 : 14
                if row == 4 { x += 12 }
            }
        }
    }
}
