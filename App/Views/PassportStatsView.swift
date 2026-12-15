import SwiftUI
import MapKit

/// Period shown on the Passport: all time or one calendar year.
enum PassportPeriod: Hashable, Identifiable {
    case all
    case year(Int)

    var id: String { label }
    var label: String {
        switch self {
        case .all: "All-Time"
        case .year(let y): String(y)
        }
    }
    var caps: String { label.uppercased() }

    /// Finished, not cancelled, flights in this period.
    func filter(_ flights: [Flight], now: Date = .now) -> [Flight] {
        flights.filter { f in
            // Landed early without a landing time yet still counts; a cancelled flight never does.
            guard f.phase(at: now) == .landed || f.phase(at: now) == .diverted && f.arrTime <= now else { return false }
            switch self {
            case .all: return true
            case .year(let y): return Calendar.current.component(.year, from: f.depSched) == y
            }
        }
    }

    /// All-Time, then every year with a past flight, newest first.
    static func options(_ flights: [Flight], now: Date = .now) -> [PassportPeriod] {
        let years = Set(PassportPeriod.all.filter(flights, now: now).map { Calendar.current.component(.year, from: $0.depSched) })
        return [.all] + years.sorted(by: >).map { PassportPeriod.year($0) }
    }
}

/// Which full-screen stats page is open.
enum FullStats: String, Identifiable {
    case flights, delays, aircraft
    var id: String { rawValue }
}

// MARK: - Countries

/// Country of an airport (from the airport list, else from its time zone), with name, region and flag colour.
enum Countries {
    private static let byAirport: [String: String] = [
        "SYD": "AU", "MEL": "AU", "BNE": "AU", "PER": "AU", "ADL": "AU", "OOL": "AU", "CBR": "AU", "HBA": "AU", "CNS": "AU", "DRW": "AU",
        "AKL": "NZ", "WLG": "NZ", "CHC": "NZ", "ZQN": "NZ", "NAN": "FJ", "NOU": "NC", "DPS": "ID", "CGK": "ID", "SIN": "SG", "KUL": "MY",
        "BKK": "TH", "HKT": "TH", "SGN": "VN", "HAN": "VN", "DAD": "VN", "MNL": "PH", "HKG": "HK", "TPE": "TW", "PVG": "CN", "PEK": "CN", "CAN": "CN",
        "ICN": "KR", "NRT": "JP", "HND": "JP", "KIX": "JP", "DEL": "IN", "BOM": "IN", "DXB": "AE", "AUH": "AE", "DOH": "QA", "IST": "TR",
        "LHR": "GB", "LGW": "GB", "MAN": "GB", "DUB": "IE", "CDG": "FR", "AMS": "NL", "FRA": "DE", "MUC": "DE", "ZRH": "CH", "VIE": "AT",
        "MAD": "ES", "BCN": "ES", "FCO": "IT", "ATH": "GR", "CPH": "DK", "HEL": "FI", "JNB": "ZA", "CPT": "ZA", "ADD": "ET", "CAI": "EG",
        "LAX": "US", "SFO": "US", "SEA": "US", "LAS": "US", "HNL": "US", "DEN": "US", "DFW": "US", "ORD": "US", "ATL": "US", "MIA": "US",
        "JFK": "US", "EWR": "US", "BOS": "US", "IAD": "US", "YVR": "CA", "YYZ": "CA", "MEX": "MX", "GRU": "BR", "SCL": "CL", "EZE": "AR",
    ]

    private static let byZone: [String: String] = [
        "Pacific/Auckland": "NZ", "Pacific/Fiji": "FJ", "Pacific/Noumea": "NC", "Pacific/Honolulu": "US", "Asia/Singapore": "SG",
        "Asia/Kuala_Lumpur": "MY", "Asia/Bangkok": "TH", "Asia/Jakarta": "ID", "Asia/Makassar": "ID", "Asia/Jayapura": "ID",
        "Asia/Ho_Chi_Minh": "VN", "Asia/Manila": "PH", "Asia/Hong_Kong": "HK", "Asia/Taipei": "TW", "Asia/Shanghai": "CN",
        "Asia/Seoul": "KR", "Asia/Tokyo": "JP", "Asia/Kolkata": "IN", "Asia/Dubai": "AE", "Asia/Qatar": "QA", "Europe/Istanbul": "TR",
        "Europe/London": "GB", "Europe/Dublin": "IE", "Europe/Paris": "FR", "Europe/Amsterdam": "NL", "Europe/Berlin": "DE",
        "Europe/Zurich": "CH", "Europe/Vienna": "AT", "Europe/Madrid": "ES", "Europe/Rome": "IT", "Europe/Athens": "GR",
        "Europe/Copenhagen": "DK", "Europe/Helsinki": "FI", "Africa/Johannesburg": "ZA", "Africa/Cairo": "EG",
        "America/New_York": "US", "America/Chicago": "US", "America/Denver": "US", "America/Los_Angeles": "US", "America/Phoenix": "US",
        "America/Anchorage": "US", "America/Toronto": "CA", "America/Vancouver": "CA", "America/Mexico_City": "MX",
        "America/Sao_Paulo": "BR", "America/Santiago": "CL", "America/Argentina/Buenos_Aires": "AR",
    ]

    static func code(_ p: Place) -> String {
        if let c = byAirport[p.iata] { return c }
        if p.tz.hasPrefix("Australia/") { return "AU" }
        return byZone[p.tz] ?? AirportDirectory.countries[p.iata] ?? "??"
    }

    static func name(_ code: String) -> String {
        Locale(identifier: "en_AU").localizedString(forRegionCode: code) ?? code
    }

    static let regions = ["Asia", "Oceania", "Africa", "C. America", "Caribbean", "Europe", "Middle East", "N. America", "S. America"]

    private static let regionOf: [String: String] = [
        "AU": "Oceania", "NZ": "Oceania", "FJ": "Oceania", "PG": "Oceania", "NC": "Oceania",
        "SG": "Asia", "MY": "Asia", "JP": "Asia", "VN": "Asia", "HK": "Asia", "CN": "Asia", "TH": "Asia", "ID": "Asia", "IN": "Asia", "KR": "Asia", "PH": "Asia", "TW": "Asia",
        "AE": "Middle East", "QA": "Middle East", "SA": "Middle East", "IL": "Middle East", "TR": "Europe",
        "GB": "Europe", "FR": "Europe", "DE": "Europe", "NL": "Europe", "IT": "Europe", "ES": "Europe", "IE": "Europe", "CH": "Europe", "AT": "Europe",
        "DK": "Europe", "SE": "Europe", "NO": "Europe", "FI": "Europe", "PT": "Europe", "GR": "Europe", "BE": "Europe", "PL": "Europe",
        "US": "N. America", "CA": "N. America", "MX": "C. America", "PA": "C. America", "CR": "C. America", "CU": "Caribbean", "JM": "Caribbean", "BS": "Caribbean",
        "BR": "S. America", "CL": "S. America", "AR": "S. America", "PE": "S. America", "CO": "S. America",
        "ZA": "Africa", "EG": "Africa", "KE": "Africa", "MA": "Africa", "ET": "Africa", "NG": "Africa",
    ]

    static func region(_ code: String) -> String? { regionOf[code] }

    private static let colors: [String: String] = [
        "AU": "#012169", "NZ": "#00247d", "US": "#3c3b6e", "GB": "#012169", "SG": "#ef3340", "MY": "#010066", "JP": "#bc002d",
        "VN": "#da251d", "AE": "#00732f", "HK": "#de2910", "CN": "#de2910", "FR": "#0055a4", "DE": "#000000", "CA": "#d52b1e",
        "IN": "#ff9933", "TH": "#2d2a4a", "ID": "#ce1126", "FJ": "#68bfe5", "QA": "#8a1538",
    ]

    static func color(_ code: String) -> Color { Color(hex: colors[code] ?? "#6b7280") }
}

/// Round "flag": the country code on its main colour.
struct CountryDot: View {
    let code: String
    var size: CGFloat = 32
    var body: some View {
        Text(code)
            .font(.system(size: size * 0.34, weight: .heavy, design: .rounded))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(Countries.color(code), in: .circle)
    }
}

// MARK: - Numbers

/// Everything the Passport and Delay Report show, worked out once per period.
struct PassportNumbers {
    let flights: [Flight]
    let km: Double
    let seconds: Double
    let airports: [(String, Int)]
    let airlines: [(String, Int)]
    let routes: [(String, Int)]
    let countries: [(String, Int)]
    let types: [(String, Int)]
    let domestic: Int
    let longHaul: Int
    let late: [Flight]
    let lostMin: Int
    let avgLate: Int
    let byDistance: [Flight]
    let byTime: [Flight]

    init(_ list: [Flight]) {
        func count(_ key: (Flight) -> [String]) -> [(String, Int)] {
            var m: [String: Int] = [:]
            for f in list { for k in key(f) { m[k, default: 0] += 1 } }
            return m.map { ($0.key, $0.value) }.sorted { $0.1 == $1.1 ? $0.0 < $1.0 : $0.1 > $1.1 }
        }
        flights = list
        km = list.reduce(0) { $0 + $1.routeKm }
        seconds = list.reduce(0) { $0 + max(0, $1.duration) }
        airports = count { Array(Set([$0.dep.iata, $0.arr.iata])) }
        airlines = count { [$0.airline] }
        routes = count { ["\($0.dep.iata)-\($0.arr.iata)"] }
        countries = count { Array(Set([Countries.code($0.dep), Countries.code($0.arr)])) }
        types = count { f in (f.aircraftModel ?? "").isEmpty ? [] : [f.aircraftModel!] }
        domestic = list.filter { Countries.code($0.dep) == Countries.code($0.arr) }.count
        longHaul = list.filter { $0.routeKm > 3940 }.count
        let lateList = list.filter { $0.arrDelay >= 15 }
        late = lateList
        lostMin = list.reduce(0) { $0 + max(0, $1.arrDelay) }
        avgLate = lateList.isEmpty ? 0 : lateList.reduce(0) { $0 + $1.arrDelay } / lateList.count
        byDistance = list.sorted { $0.routeKm < $1.routeKm }
        byTime = list.sorted { $0.duration < $1.duration }
    }

    /// "1d 11h" for a day or more, else "34h 53m".
    static func dayHours(_ s: Double) -> String {
        let m = Int((s / 60).rounded())
        return m >= 1440 ? "\(m / 1440)d \((m % 1440) / 60)h" : "\(m / 60)h \(m % 60)m"
    }

    static func shortType(_ m: String) -> String {
        m.replacingOccurrences(of: #"^(Airbus|Boeing|Embraer|Bombardier|De Havilland)\s+"#, with: "", options: [.regularExpression, .caseInsensitive])
    }
}

// MARK: - Shared pieces

private let statsPurple = Color(red: 0.357, green: 0.173, blue: 0.878)

/// Close, title and share, then the period chips, on the page's dark colour.
private struct FullStatsTop: View {
    let title: String
    let options: [PassportPeriod]
    @Binding var period: PassportPeriod
    let buttonFill: Color
    let shareText: String
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Button(action: close) {
                    Image(systemName: "xmark").font(.system(size: 15, weight: .heavy))
                        .frame(width: 44, height: 44).background(buttonFill, in: .circle)
                }
                .accessibilityLabel("Close")
                Spacer()
                Text(title).font(.system(size: 20, weight: .bold)).lineLimit(1)
                Spacer()
                ShareLink(item: shareText) {
                    Image(systemName: "square.and.arrow.up").font(.system(size: 17, weight: .bold))
                        .frame(width: 44, height: 44).background(buttonFill, in: .circle)
                }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(options) { p in
                        Button { period = p } label: {
                            Text(p.caps).font(.system(size: 15)).kerning(0.3)
                                .padding(.horizontal, 14).frame(height: 38)
                                .foregroundStyle(period == p ? Color.white : Color.white.opacity(0.75))
                                .background(period == p ? Color.white.opacity(0.12) : Color.clear, in: .capsule)
                        }
                    }
                }
            }
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white)
        .padding(.horizontal, 18)
        .padding(.top, 6)
        .padding(.bottom, 14)
    }
}

/// Small "Share" capsule next to a section title.
struct ShareChip: View {
    let text: String
    var body: some View {
        ShareLink(item: text) {
            Label("Share", systemImage: "square.and.arrow.up")
                .font(.system(size: 15))
                .foregroundStyle(.primary)
                .padding(.horizontal, 14).frame(height: 36)
                .background(Color(.systemBackground), in: .capsule)
                .overlay(Capsule().stroke(Color.primary.opacity(0.1)))
                .shadow(color: .black.opacity(0.06), radius: 4, y: 2)
        }
    }
}

struct StatsSection<Content: View>: View {
    let title: String
    let share: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(title).font(.system(size: 22, weight: .bold))
                Spacer()
                ShareChip(text: share)
            }
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.vertical, 26)
        .overlay(alignment: .bottom) { Divider() }
    }
}

/// Big number with an optional grey unit after it.
func bigNumber(_ value: String, _ unit: String? = nil) -> some View {
    (Text(value) + Text(unit.map { " " + $0 } ?? "").font(.system(size: 42)).foregroundStyle(.secondary))
        .font(.system(size: 56, weight: .bold))
        .kerning(-1)
        .lineLimit(1).minimumScaleFactor(0.5)
        .padding(.top, 10)
}

/// Horizontal purple bars: label, bar, count.
private struct HBars: View {
    let rows: [(String, Int)]
    var labelWidth: CGFloat = 54
    var badges = false

    var body: some View {
        let top = max(1, rows.map { $0.1 }.max() ?? 1)
        VStack(spacing: 7) {
            ForEach(rows, id: \.0) { row in
                HStack(spacing: 8) {
                    Group {
                        if badges { AirlineBadge(code: row.0, size: 26) } else { Text(row.0).font(.system(size: 17)).lineLimit(1).minimumScaleFactor(0.7) }
                    }
                    .frame(width: labelWidth, alignment: .leading)
                    GeometryReader { g in
                        RoundedRectangle(cornerRadius: 6, style: .continuous).fill(statsPurple)
                            .frame(width: max(g.size.width * 0.08, g.size.width * CGFloat(row.1) / CGFloat(top)))
                    }
                    .frame(height: 22)
                    Text("\(row.1)").font(.system(size: 15)).foregroundStyle(.secondary).frame(width: 30, alignment: .leading)
                }
            }
        }
        .padding(.top, 14)
    }
}

/// Shortest or longest flight: logo, route, code and date, value on the right.
private struct RecordRow: View {
    let flight: Flight?
    let value: String
    let open: (String) -> Void

    var body: some View {
        if let f = flight {
            Button { open(f.id) } label: {
                HStack(spacing: 12) {
                    AirlineBadge(code: f.airline, size: 30)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("\(f.dep.city) → \(f.arr.city)").font(.system(size: 18, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                        Text("\(f.code) • \(Fmt.date(f.depSched, f.dep.timeZone, "d MMM yyyy"))").font(.system(size: 15)).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 8)
                    Text(value).font(.system(size: 22))
                }
                .padding(.top, 12)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
    }
}

private func caption(_ t: String) -> some View {
    Text(t).font(.system(size: 17)).foregroundStyle(.secondary).padding(.top, 20)
}

private func moreButton(_ expanded: Binding<Bool>) -> some View {
    Button(expanded.wrappedValue ? "Show Less" : "Show More") { withAnimation { expanded.wrappedValue.toggle() } }
        .font(.system(size: 17, weight: .semibold))
        .foregroundStyle(.blue)
        .padding(.top, 10)
}

/// Routes on a flat map, tinted purple.
struct PassportRoutesMap: View {
    let flights: [Flight]

    private var airports: [Place] {
        var seen = Set<String>(), out: [Place] = []
        for p in flights.flatMap({ [$0.dep, $0.arr] }) where !seen.contains(p.iata) { seen.insert(p.iata); out.append(p) }
        return out
    }

    var body: some View {
        Map(initialPosition: .automatic, interactionModes: []) {
            ForEach(flights) { f in
                MapPolyline(coordinates: [CLLocationCoordinate2D(latitude: f.dep.lat, longitude: f.dep.lon),
                                          CLLocationCoordinate2D(latitude: f.arr.lat, longitude: f.arr.lon)],
                            contourStyle: .geodesic)
                    .stroke(.white.opacity(0.9), lineWidth: 1.5)
            }
            ForEach(airports, id: \.iata) { p in
                Annotation(p.iata, coordinate: CLLocationCoordinate2D(latitude: p.lat, longitude: p.lon)) {
                    Circle().fill(Color.orange).frame(width: 8, height: 8).overlay(Circle().stroke(.white, lineWidth: 1.5))
                }
                .annotationTitles(.hidden)
            }
        }
        .mapStyle(.standard(elevation: .flat, emphasis: .muted, pointsOfInterest: .excludingAll))
        .environment(\.colorScheme, .dark)
        .overlay(statsPurple.opacity(0.35).allowsHitTesting(false))
    }
}

// MARK: - Window Seat Passport (full screen)

struct PassportStatsView: View {
    let all: [Flight]
    @State var period: PassportPeriod
    let open: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var per: FlightsPerChartMode = .weekday
    @State private var moreAirports = false
    @State private var moreAirlines = false
    @State private var moreRoutes = false
    @State private var moreCountries = false

    enum FlightsPerChartMode: String, CaseIterable { case year = "Year", month = "Month", weekday = "Weekday" }

    private static let top = Color(red: 0.125, green: 0.039, blue: 0.369)

    var body: some View {
        let past = period.filter(all)
        let s = PassportNumbers(past)
        let unit = SharedStore.unit
        ScrollView {
            VStack(spacing: 0) {
                hero(s, unit)
                flightsSection(s)
                distanceSection(s, unit)
                timeSection(s)
                StatsSection(title: "Top Visited Airports", share: "\(period.label): \(s.airports.count) airports") {
                    bigNumber("\(s.airports.count)", "total airports")
                    Text("Each flight counts its two airports once.").font(.system(size: 15)).foregroundStyle(.secondary)
                    HBars(rows: Array(s.airports.prefix(moreAirports ? 50 : 8)))
                    if s.airports.count > 8 { moreButton($moreAirports) }
                }
                StatsSection(title: "Top Airlines", share: "\(period.label): \(s.airlines.count) airlines") {
                    bigNumber("\(s.airlines.count)", "total airlines")
                    HBars(rows: Array(s.airlines.prefix(moreAirlines ? 50 : 8)), labelWidth: 40, badges: true)
                    if s.airlines.count > 8 { moreButton($moreAirlines) }
                }
                StatsSection(title: "Top Routes", share: "\(period.label): \(s.routes.count) routes") {
                    bigNumber("\(s.routes.count)", "total routes")
                    HBars(rows: Array(s.routes.prefix(moreRoutes ? 50 : 8)), labelWidth: 84)
                    if s.routes.count > 8 { moreButton($moreRoutes) }
                }
                countriesSection(s)
                Color.clear.frame(height: 60)
            }
        }
        .background(Color(.systemBackground))
        .safeAreaInset(edge: .top, spacing: 0) {
            FullStatsTop(title: "Window Seat Passport", options: PassportPeriod.options(all), period: $period,
                         buttonFill: Color(red: 0.59, green: 0.43, blue: 1).opacity(0.55),
                         shareText: "\(period.label): \(past.count) flights, \(Fmt.distance(s.km, unit)), \(PassportNumbers.dayHours(s.seconds)) in the air",
                         close: { dismiss() })
                .background(Self.top.ignoresSafeArea(edges: .top))
        }
    }

    private func hero(_ s: PassportNumbers, _ unit: DistanceUnit) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            PassportRoutesMap(flights: s.flights)
                .frame(height: 230)
                .clipShape(.rect(cornerRadius: 16, style: .continuous))
            HStack(spacing: -6) {
                ForEach(s.countries.prefix(8), id: \.0) { c in
                    CountryDot(code: c.0, size: 32).overlay(Circle().stroke(Self.top, lineWidth: 2))
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            Text("MY WINDOW SEAT PASSPORT").font(.system(size: 21, weight: .semibold)).kerning(0.6)
            Text("▭ PASSPORT • PASS • PASAPORTE").font(.system(size: 12)).kerning(0.8).opacity(0.7)
            Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 14) {
                GridRow {
                    heroField("FLIGHTS", "\(s.flights.count)", 34)
                    heroField("FLIGHT DISTANCE", Fmt.distance(s.km, unit), 34)
                }
                GridRow {
                    heroField("FLIGHT TIME", PassportNumbers.dayHours(s.seconds), 28)
                    HStack(spacing: 24) {
                        heroField("AIRPORTS", "\(s.airports.count)", 28)
                        heroField("AIRLINES", "\(s.airlines.count)", 28)
                    }
                }
            }
            .padding(.top, 16)
            Text(mrz(s)).font(.system(size: 12, weight: .semibold, design: .monospaced)).opacity(0.6)
                .lineLimit(2).minimumScaleFactor(0.6)
                .padding(.top, 14)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 18)
        .padding(.top, 8)
        .padding(.bottom, 26)
        .background(Self.top)
    }

    private func heroField(_ label: String, _ value: String, _ size: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(label).font(.system(size: 13)).opacity(0.7)
            Text(value).font(.system(size: size, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.6)
        }
    }

    private func mrz(_ s: PassportNumbers) -> String {
        let line1 = ("\(period.caps)<<WINDOW<SEAT<<\(s.flights.count)FLT<<\(Int(s.km))KM<<\(s.airports.count)APT" + String(repeating: "<", count: 60)).prefix(46)
        let issued = Fmt.date(.now, TimeZone(identifier: "UTC")!, "yyyyMMdd")
        return "\(line1)\nISSUED\(issued)" + String(repeating: "<", count: 30)
    }

    // Flights

    private func flightsSection(_ s: PassportNumbers) -> some View {
        let buckets = flightsPer(s.flights)
        let maxB = max(1, buckets.map { $0.1 }.max() ?? 1)
        return StatsSection(title: "Flights", share: "\(period.label): \(s.flights.count) flights") {
            bigNumber("\(s.flights.count)")
            VStack(alignment: .leading, spacing: 4) {
                countLine(s.domestic, "domestic")
                countLine(s.flights.count - s.domestic, "international")
                countLine(s.longHaul, "long haul")
            }
            .font(.system(size: 18))
            HStack(spacing: 6) {
                Text("FLIGHTS PER").font(.system(size: 15, weight: .heavy)).kerning(0.4).padding(.trailing, 10)
                ForEach(FlightsPerChartMode.allCases, id: \.self) { m in
                    Button(m.rawValue) { per = m }
                        .font(.system(size: 15))
                        .foregroundStyle(per == m ? Color.primary : Color.secondary)
                        .padding(.horizontal, 14).frame(height: 36)
                        .background(per == m ? Color(.systemBackground) : Color.clear, in: .capsule)
                        .overlay(Capsule().stroke(per == m ? Color.primary.opacity(0.1) : Color.clear))
                        .shadow(color: .black.opacity(per == m ? 0.06 : 0), radius: 4, y: 2)
                        .buttonStyle(.plain)
                }
            }
            .padding(.top, 16)
            HStack(alignment: .bottom, spacing: 10) {
                ForEach(Array(buckets.enumerated()), id: \.offset) { _, b in
                    VStack {
                        Spacer(minLength: 0)
                        UnevenRoundedRectangle(topLeadingRadius: 3, topTrailingRadius: 3).fill(statsPurple)
                            .frame(height: 150 * CGFloat(b.1) / CGFloat(maxB))
                            .padding(.horizontal, 4)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 150)
            .overlay(alignment: .bottom) { Divider() }
            .padding(.top, 16)
            HStack(spacing: 10) {
                ForEach(Array(buckets.enumerated()), id: \.offset) { _, b in
                    Text(b.0).font(.system(size: 13)).frame(maxWidth: .infinity)
                }
            }
            .padding(.top, 6)
        }
    }

    private func countLine(_ n: Int, _ label: String) -> some View {
        (Text("\(n)").fontWeight(.semibold) + Text(" " + label).foregroundStyle(.secondary))
    }

    private func flightsPer(_ past: [Flight]) -> [(String, Int)] {
        let cal = Calendar.current
        switch per {
        case .weekday:
            var n = Array(repeating: 0, count: 7)
            for f in past { n[(cal.component(.weekday, from: f.depSched) + 5) % 7] += 1 }
            return zip(["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"], n).map { ($0, $1) }
        case .month:
            var n = Array(repeating: 0, count: 12)
            for f in past { n[cal.component(.month, from: f.depSched) - 1] += 1 }
            return zip(["J", "F", "M", "A", "M", "J", "J", "A", "S", "O", "N", "D"], n).map { ($0, $1) }
        case .year:
            let years = PassportPeriod.options(all).compactMap { p -> Int? in if case .year(let y) = p { return y } else { return nil } }.sorted()
            return years.map { y in (String(String(y).suffix(2)), past.filter { cal.component(.year, from: $0.depSched) == y }.count) }
        }
    }

    // Distance

    private func distanceSection(_ s: PassportNumbers, _ unit: DistanceUnit) -> some View {
        let other: DistanceUnit = unit == .km ? .mi : .km
        let avg = s.flights.isEmpty ? 0 : s.km / Double(s.flights.count)
        return StatsSection(title: "Flight Distance", share: "\(period.label): \(Fmt.distance(s.km, unit)) flown") {
            let parts = Fmt.distance(s.km, unit).split(separator: " ")
            bigNumber(String(parts.first ?? ""), unit.rawValue)
            Text(Fmt.distance(s.km, other)).font(.system(size: 20)).foregroundStyle(.secondary)
            Text("Average distance: \(Fmt.distance(avg, unit))").font(.system(size: 16)).padding(.bottom, 8)
            compare(s.km / 40075, "Around Earth", [Color(hex: "#4fc3f7"), Color(hex: "#1e88e5"), Color(hex: "#2e7d32")])
            compare(s.km / 384_400, "To the Moon", [Color(hex: "#e0e0e0"), Color(hex: "#9e9e9e")])
            compare(s.km / 940_000_000, "Around the Sun", [Color(hex: "#ffd54f"), Color(hex: "#ff9800")])
            caption("Shortest flight")
            RecordRow(flight: s.byDistance.first, value: Fmt.distance(s.byDistance.first?.routeKm ?? 0, unit), open: open)
            caption("Longest flight")
            RecordRow(flight: s.byDistance.last, value: Fmt.distance(s.byDistance.last?.routeKm ?? 0, unit), open: open)
        }
    }

    private func compare(_ x: Double, _ label: String, _ ball: [Color]) -> some View {
        let text = x >= 0.1 ? String(format: "%.1f", x) : x >= 0.01 ? String(format: "%.2f", x) : String(format: "%.3f", x)
        return ZStack(alignment: .leading) {
            Capsule().fill(Color(hex: "#c9b9f7"))
            GeometryReader { g in
                Capsule().fill(statsPurple).frame(width: g.size.width * min(1, max(0.12, x)))
            }
            HStack {
                Circle()
                    .fill(RadialGradient(colors: ball, center: UnitPoint(x: 0.35, y: 0.35), startRadius: 0, endRadius: 30))
                    .frame(width: 44, height: 44)
                    .shadow(color: .black.opacity(0.25), radius: 3, y: 2)
                    .padding(.leading, 5)
                Spacer()
                Text("\(text)x \(label)").font(.system(size: 18, weight: .semibold)).foregroundStyle(.white).padding(.trailing, 22)
            }
        }
        .frame(height: 54)
        .clipShape(.capsule)
        .padding(.vertical, 5)
    }

    // Time

    private func timeSection(_ s: PassportNumbers) -> some View {
        let h = Int(s.seconds / 3600), m = Int(s.seconds.truncatingRemainder(dividingBy: 3600) / 60)
        let avg = s.flights.isEmpty ? 0 : s.seconds / Double(s.flights.count)
        return StatsSection(title: "Flight Time", share: "\(period.label): \(h)h \(m)m in the air") {
            (Text("\(h)") + Text("h").font(.system(size: 34, weight: .medium)).foregroundStyle(.secondary)
             + Text(" \(m)") + Text("m").font(.system(size: 34, weight: .medium)).foregroundStyle(.secondary))
                .font(.system(size: 56, weight: .bold))
                .padding(.top, 10)
            Grid(alignment: .leading, horizontalSpacing: 20, verticalSpacing: 10) {
                GridRow { kv("Days", String(format: "%.1f", s.seconds / 86_400)); kv("Weeks", String(format: "%.1f", s.seconds / 604_800)) }
                GridRow { kv("Months", String(format: "%.2f", s.seconds / 2_630_000)); kv("Years", String(format: "%.3f", s.seconds / 31_560_000)) }
                GridRow { kv("Avg. Flight Time", Fmt.duration(avg)); kv("Longest", Fmt.duration(s.byTime.last?.duration ?? 0)) }
            }
            .padding(.top, 12)
            caption("Shortest flight")
            RecordRow(flight: s.byTime.first, value: Fmt.duration(s.byTime.first?.duration ?? 0), open: open)
            caption("Longest flight")
            RecordRow(flight: s.byTime.last, value: Fmt.duration(s.byTime.last?.duration ?? 0), open: open)
        }
    }

    private func kv(_ k: String, _ v: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(k).font(.system(size: 15)).foregroundStyle(.secondary)
            Text(v).font(.system(size: 26, weight: .semibold))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // Countries

    private func countriesSection(_ s: PassportNumbers) -> some View {
        StatsSection(title: "Countries & Territories", share: "\(period.label): \(s.countries.count) countries") {
            bigNumber("\(s.countries.count)", "total")
            ForEach(Array(s.countries.prefix(moreCountries ? 50 : 4)), id: \.0) { c in
                HStack(spacing: 14) {
                    CountryDot(code: c.0, size: 30)
                    Text(Countries.name(c.0)).font(.system(size: 18))
                    Spacer()
                    Text("\(c.1) flight\(c.1 == 1 ? "" : "s")").font(.system(size: 18)).foregroundStyle(.secondary)
                }
                .padding(.vertical, 12)
                .overlay(alignment: .bottom) { Divider() }
            }
            if s.countries.count > 4 { moreButton($moreCountries) }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                ForEach(Countries.regions, id: \.self) { r in
                    VStack(alignment: .leading, spacing: 0) {
                        Text(r).font(.system(size: 14)).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
                        Text("\(s.countries.filter { Countries.region($0.0) == r }.count)").font(.system(size: 22, weight: .semibold))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 10).padding(.vertical, 8)
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Color.primary.opacity(0.1)))
                }
            }
            .padding(.top, 16)
        }
    }
}

// MARK: - Delay Report (full screen)

struct DelayReportView: View {
    let all: [Flight]
    @State var period: PassportPeriod
    @Environment(\.dismiss) private var dismiss

    private static let top = Color(red: 0.165, green: 0.059, blue: 0.047)
    private static let soft = Color(hex: "#ff8a80")
    private static let amber = Color(hex: "#e0a03a")

    var body: some View {
        let past = period.filter(all)
        let s = PassportNumbers(past)
        let pct = past.isEmpty ? 0 : Int((Double(s.late.count) / Double(past.count) * 100).rounded())
        ScrollView {
            VStack(spacing: 0) {
                hero(s, pct)
                performance(s)
                airlinePerformance(s, pct)
                airportPerformance(s)
                arrivalDelays(s)
                Color.clear.frame(height: 60)
            }
        }
        .background(Color(.systemBackground))
        .safeAreaInset(edge: .top, spacing: 0) {
            FullStatsTop(title: "Delay Report", options: PassportPeriod.options(all), period: $period,
                         buttonFill: .white.opacity(0.18),
                         shareText: "\(period.label) delay report: \(pct)% of my flights delayed",
                         close: { dismiss() })
                .background(Self.top.ignoresSafeArea(edges: .top))
        }
    }

    // Hero

    private func hero(_ s: PassportNumbers, _ pct: Int) -> some View {
        let lostHours = s.lostMin >= 120
        let lostValue = lostHours ? "\(Int((Double(s.lostMin) / 60).rounded()))" : "\(s.lostMin)"
        let flap = Array((lostValue + (lostHours ? "HRS" : "MIN")).padding(toLength: 5, withPad: " ", startingAt: 0).prefix(5))
        let worst = s.flights.max { $0.arrDelay < $1.arrDelay }
        let worstAirline = airlineTotals(s).max { $0.lost < $1.lost }
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Window Seat")
                Spacer()
                Text("\(period.label) Delay Report")
            }
            .font(.system(size: 18, weight: .heavy))
            .foregroundStyle(Color(hex: "#f5b942"))
            .padding(.bottom, 8)
            .overlay(alignment: .bottom) { Rectangle().fill(Self.amber).frame(height: 2) }

            Text("\(pct)%").font(.system(size: 44, weight: .heavy)).padding(.top, 22)
            Text("My flights delayed").font(.system(size: 24, weight: .semibold))
            Text("\(s.late.count) of my \(s.flights.count) flights arrived 15m or more late").font(.system(size: 16)).foregroundStyle(Self.soft)

            HStack(spacing: 8) {
                ForEach(Array(flap.enumerated()), id: \.offset) { i, ch in
                    FlapTile(char: String(ch), lit: i < lostValue.count)
                }
            }
            .padding(.top, 14).padding(.bottom, 8)
            Text("Lost to Delays").font(.system(size: 24, weight: .semibold))
            Text(s.late.isEmpty ? "No delayed flights" : "Delayed flights averaged \(Fmt.duration(Double(s.avgLate) * 60)) late")
                .font(.system(size: 16)).foregroundStyle(Self.soft)

            if let w = worst, w.arrDelay > 0 {
                Text("Worst Delay").font(.system(size: 24, weight: .semibold)).padding(.top, 24)
                HStack {
                    Text("\(w.arrDelay) MIN").foregroundStyle(Color(hex: "#c8c8c8"))
                    Spacer()
                    Text(w.compactCode)
                    Spacer()
                    Text("\(w.dep.iata)-\(w.arr.iata)")
                }
                .font(.system(size: 22, weight: .bold, design: .monospaced))
                .kerning(1)
                .foregroundStyle(Self.amber)
                .lineLimit(1).minimumScaleFactor(0.6)
                .padding(.horizontal, 14).padding(.vertical, 12)
                .background(Color(hex: "#1a0606"), in: .rect(cornerRadius: 4))
                .padding(.top, 10)
            }

            if let wa = worstAirline, wa.lost > 0 {
                let a = Airlines.find(wa.code)
                Text("Worst Airline").font(.system(size: 24, weight: .semibold)).padding(.top, 24)
                Text("\(a.name) • \(Fmt.duration(Double(wa.lost) * 60)) late in total").font(.system(size: 16)).foregroundStyle(Self.soft)
                HStack(spacing: 0) {
                    Text(wa.code).font(.system(size: 20, weight: .heavy)).padding(.leading, 12)
                    Spacer()
                    Text(Fmt.duration(Double(wa.lost) * 60)).font(.system(size: 20, weight: .heavy))
                        .padding(.horizontal, 12).frame(maxHeight: .infinity)
                        .background(Color(hex: "#c62828"))
                }
                .frame(height: 60)
                .background(Color(hex: a.color))
                .clipShape(.rect(cornerRadius: 3))
                .padding(.top, 24)
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 18)
        .padding(.top, 8)
        .padding(.bottom, 26)
        .background(LinearGradient(colors: [Color(hex: "#3d120d"), Self.top], startPoint: .top, endPoint: .bottom))
    }

    private func airlineTotals(_ s: PassportNumbers) -> [(code: String, late: Int, total: Int, lost: Int)] {
        var m: [String: (Int, Int, Int)] = [:]
        for f in s.flights {
            let v = m[f.airline] ?? (0, 0, 0)
            m[f.airline] = (v.0 + (f.arrDelay >= 15 ? 1 : 0), v.1 + 1, v.2 + max(0, f.arrDelay))
        }
        let rows: [(code: String, late: Int, total: Int, lost: Int)] = m.map { (code: $0.key, late: $0.value.0, total: $0.value.1, lost: $0.value.2) }
        return rows.sorted { a, b in
            let ra = Double(a.late) / Double(a.total), rb = Double(b.late) / Double(b.total)
            return ra == rb ? a.code < b.code : ra > rb
        }
    }

    // Sections

    private func performance(_ s: PassportNumbers) -> some View {
        let cumulative = s.flights.reduce(0) { $0 + $1.arrDelay }
        let word = cumulative > 0 ? "late" : "early"
        let buckets: [(String, (Int) -> Bool, Color)] = [
            ("Early", { $0 <= -2 }, Color(hex: "#1e9e48")),
            ("On Time", { $0 > -2 && $0 < 15 }, Color(hex: "#34c759")),
            ("15m Late", { $0 >= 15 && $0 < 30 }, Color(hex: "#ffcc00")),
            ("30m Late", { $0 >= 30 && $0 < 45 }, Color(hex: "#ff9500")),
            ("45m+ Late", { $0 >= 45 }, Color(hex: "#ff3b30")),
            ("Canceled", { _ in false }, Color(hex: "#c62828")),
            ("Diverted", { _ in false }, Color(hex: "#8e1b1b")),
        ]
        return StatsSection(title: "My Performance", share: "\(period.label): \(Fmt.duration(Double(abs(cumulative)) * 60)) \(word) in total") {
            bigNumber(Fmt.duration(Double(abs(cumulative)) * 60), word)
            Text("cumulative arrival performance").font(.system(size: 18)).foregroundStyle(.secondary)
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 8) {
                ForEach(buckets, id: \.0) { b in
                    let n = s.flights.filter { b.1($0.arrDelay) }.count
                    let v = s.flights.isEmpty ? 0 : Double(n) / Double(s.flights.count)
                    GridRow {
                        Text(b.0).font(.system(size: 17))
                        Track(fraction: v, color: b.2, height: 20)
                        Text("\(Int((v * 100).rounded()))%").font(.system(size: 15)).foregroundStyle(.secondary)
                            .frame(minWidth: 36, alignment: .trailing)
                    }
                }
            }
            .padding(.top, 16)
        }
    }

    private func airlinePerformance(_ s: PassportNumbers, _ pct: Int) -> some View {
        StatsSection(title: "Airline Performance", share: "\(period.label): \(pct)% of arrivals late") {
            bigNumber("\(pct)%", "late arrivals")
            ForEach(airlineTotals(s), id: \.code) { a in
                perfRow(AnyView(AirlineBadge(code: a.code, size: 20)), Airlines.find(a.code).name, a.late, a.total)
            }
        }
    }

    private func airportPerformance(_ s: PassportNumbers) -> some View {
        var m: [String: (Place, Int, Int)] = [:]
        for f in s.flights {
            let v = m[f.dep.iata] ?? (f.dep, 0, 0)
            m[f.dep.iata] = (f.dep, v.1 + (f.depDelay >= 15 ? 1 : 0), v.2 + 1)
        }
        let rows: [(Place, Int, Int)] = m.values.sorted { a, b in
            let ra = Double(a.1) / Double(a.2), rb = Double(b.1) / Double(b.2)
            return ra == rb ? a.0.iata < b.0.iata : ra > rb
        }
        let lateDeps = rows.reduce(0) { $0 + $1.1 }
        let pct = s.flights.isEmpty ? 0 : Int((Double(lateDeps) / Double(s.flights.count) * 100).rounded())
        return StatsSection(title: "Airport Performance", share: "\(period.label): \(pct)% of departures late") {
            bigNumber("\(pct)%", "late departures")
            ForEach(rows, id: \.0.iata) { r in
                perfRow(AnyView(CountryDot(code: Countries.code(r.0), size: 20)), r.0.iata, r.1, r.2)
            }
        }
    }

    private func perfRow(_ icon: AnyView, _ name: String, _ late: Int, _ total: Int) -> some View {
        let v = total == 0 ? 0 : Double(late) / Double(total)
        return VStack(spacing: 8) {
            HStack(spacing: 8) {
                icon
                Text(name).font(.system(size: 17)).lineLimit(1)
                Spacer()
                (Text("\(Int((v * 100).rounded()))%") + Text(" (\(late)/\(total))").font(.system(size: 15)).foregroundStyle(.secondary))
                    .font(.system(size: 17))
            }
            Track(fraction: v, color: Color(hex: "#ff3b30"), height: 12)
        }
        .padding(.vertical, 7)
    }

    private func arrivalDelays(_ s: PassportNumbers) -> some View {
        StatsSection(title: "Arrival Delays", share: "\(period.label): \(s.late.count) arrival delays") {
            bigNumber("\(s.late.count)", "total")
            Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 10) {
                ForEach(s.late.sorted { $0.arrDelay > $1.arrDelay }) { f in
                    GridRow {
                        HStack(spacing: 8) { AirlineBadge(code: f.airline, size: 20); Text(f.code) }
                        Text(Fmt.duration(Double(f.arrDelay) * 60)).foregroundStyle(.red)
                        Text("\(f.dep.iata)-\(f.arr.iata)").foregroundStyle(.secondary)
                        Text(Fmt.date(f.depSched, f.dep.timeZone, "d MMM yyyy")).foregroundStyle(.secondary)
                    }
                    .font(.system(size: 17))
                    .lineLimit(1).minimumScaleFactor(0.7)
                }
            }
            .padding(.top, 16)
        }
    }
}

/// One split-flap tile: a dark card split by a black line, the character white when lit.
private struct FlapTile: View {
    let char: String
    let lit: Bool
    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                Color(hex: "#3a0e0e")
                Color.black.frame(height: 2)
                Color(hex: "#2e0b0b")
            }
            Text(char).font(.system(size: 60, weight: .heavy)).foregroundStyle(lit ? Color.white : Color.white.opacity(0.18))
                .minimumScaleFactor(0.5).lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 86)
        .clipShape(.rect(cornerRadius: 8, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Color(hex: "#1c0606"), lineWidth: 2))
    }
}

/// Rounded bar on a grey track.
private struct Track: View {
    let fraction: Double
    let color: Color
    let height: CGFloat
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: height / 2 > 6 ? 6 : height / 2).fill(Color(.tertiarySystemFill))
                RoundedRectangle(cornerRadius: height / 2 > 6 ? 6 : height / 2).fill(color).frame(width: g.size.width * min(1, max(0, fraction)))
            }
        }
        .frame(height: height)
    }
}
