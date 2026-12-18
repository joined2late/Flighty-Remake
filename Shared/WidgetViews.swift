import SwiftUI
import WidgetKit

// Widget views shared by the widget extension and the app's preview screen.

struct FlightEntry: TimelineEntry {
    let date: Date
    let flight: Flight?
    let upcoming: [Flight]
}

// MARK: - Sky

/// The sky behind the widgets and the Lock Screen banner: night, dawn, day or dusk where the flight is.
enum Sky {
    case night, dawn, day, dusk

    init(_ f: Flight?, at now: Date) {
        guard let f else { self = .day; return }
        // Before departure the departure airport's time counts, afterwards the arrival airport's.
        let p = f.phase(at: now)
        let place = p == .scheduled || p == .boarding ? f.dep : f.arr
        let moment = p == .scheduled ? f.depTime : now
        var cal = Calendar(identifier: .gregorian); cal.timeZone = place.timeZone
        switch cal.component(.hour, from: moment) {
        case 5..<8: self = .dawn
        case 8..<17: self = .day
        case 17..<20: self = .dusk
        default: self = .night
        }
    }

    var colors: [Color] {
        switch self {
        case .night: [Color(hex: "#070B22"), Color(hex: "#152A5E"), Color(hex: "#2F4F8F")]
        case .dawn: [Color(hex: "#23407F"), Color(hex: "#7A6BA8"), Color(hex: "#D98C73")]
        case .day: [Color(hex: "#0F4FA8"), Color(hex: "#2F7FD6"), Color(hex: "#6FAEE8")]
        case .dusk: [Color(hex: "#1B2457"), Color(hex: "#6B3F86"), Color(hex: "#C9645A")]
        }
    }
}

struct SkyBackground: View {
    let sky: Sky
    init(_ f: Flight?, at now: Date = .now) { sky = Sky(f, at: now) }

    var body: some View {
        ZStack {
            LinearGradient(colors: sky.colors, startPoint: .top, endPoint: .bottom)
            if sky == .night {
                Canvas { ctx, size in
                    // Fixed places, so the stars don't jump between updates.
                    for i in 0..<26 {
                        let x = CGFloat((i * 97 + 13) % 100) / 100 * size.width, y = CGFloat((i * 53 + 7) % 62) / 100 * size.height
                        let r: CGFloat = i % 5 == 0 ? 1.1 : 0.6
                        ctx.fill(Path(ellipseIn: CGRect(x: x, y: y, width: r * 2, height: r * 2)), with: .color(.white.opacity(i % 3 == 0 ? 0.8 : 0.4)))
                    }
                }
            } else {
                // Two soft bands of cloud.
                GeometryReader { g in
                    Ellipse().fill(.white.opacity(0.2)).frame(width: g.size.width * 0.9, height: g.size.height * 0.2)
                        .blur(radius: 16).offset(x: g.size.width * 0.35, y: g.size.height * 0.4)
                    Ellipse().fill(.white.opacity(0.14)).frame(width: g.size.width * 0.8, height: g.size.height * 0.16)
                        .blur(radius: 14).offset(x: -g.size.width * 0.3, y: g.size.height * 0.68)
                }
            }
        }
        .clipped()
    }
}

// MARK: - Parts

/// "On Time" or "12m Late", white on a solid colour so it reads on any sky.
struct StatusChip: View {
    let minutes: Int
    var body: some View {
        Text(liveDelayWord(minutes))
            .font(.system(size: 11, weight: .heavy, design: .rounded))
            .foregroundStyle(.white).lineLimit(1)
            .padding(.horizontal, 7).padding(.vertical, 3)
            .background(Color(hex: minutes >= 45 ? "#D92D20" : minutes >= 2 ? "#C2620A" : "#168A40"), in: .capsule)
    }
}

/// A small labelled value: TERMINAL 1, GATE 35, SEAT 54A.
struct DetailTile: View {
    let label: String, value: String
    var yellow = false
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(label.uppercased()).font(.system(size: 8.5, weight: .heavy)).kerning(0.4).opacity(0.7)
            Text(value).font(.system(size: 16, weight: .heavy, design: .rounded)).lineLimit(1).minimumScaleFactor(0.6)
        }
        .foregroundStyle(yellow ? .black : .white)
        .padding(.horizontal, 8).padding(.vertical, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(yellow ? AnyShapeStyle(Color(hex: "#FFC81E")) : AnyShapeStyle(.white.opacity(0.17)), in: .rect(cornerRadius: 9, style: .continuous))
    }
}

/// What matters at this stage of the trip. Only details that are known.
struct DetailTiles: View {
    let f: Flight
    var date: Date = .now
    var body: some View {
        let p = f.phase(at: date), there = p.isAirborne || p == .landed
        let terminal = there ? f.arrTerminal : f.depTerminal, gate = there ? f.arrGate : f.depGate
        HStack(spacing: 6) {
            DetailTile(label: "Terminal", value: terminal?.replacingOccurrences(of: "Terminal ", with: "") ?? "–")
            DetailTile(label: "Gate", value: gate ?? "–", yellow: gate != nil)
            if there { DetailTile(label: "Bags", value: f.baggage ?? "–", yellow: f.baggage != nil) } else { DetailTile(label: "Seat", value: f.seat ?? "–") }
        }
    }
}

/// The route as a line with the aircraft's place on it.
struct RouteLine: View {
    let progress: Double
    var body: some View {
        GeometryReader { g in
            let w = g.size.width, x = min(max(w * progress, 7), w - 7)
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.3)).frame(height: 4)
                Capsule().fill(.white).frame(width: x, height: 4)
                Image(systemName: "airplane").font(.system(size: 15, weight: .black)).foregroundStyle(.white).offset(x: x - 8)
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: 16)
    }
}

// MARK: - Next flight

struct NextFlightView: View {
    let entry: FlightEntry
    /// Set by the in-app preview; the real widget reads its family from the environment.
    var familyOverride: WidgetFamily?
    @Environment(\.widgetFamily) private var envFamily

    var body: some View {
        let family = familyOverride ?? envFamily
        if let f = entry.flight {
            switch family {
            case .accessoryInline: inline(f)
            case .accessoryCircular: circular(f)
            case .accessoryRectangular: rectangular(f)
            case .systemMedium: medium(f).foregroundStyle(.white)
            default: small(f).foregroundStyle(.white)
            }
        } else if [.systemSmall, .systemMedium].contains(family) {
            EmptySky()
        } else {
            Label("No flights", systemImage: "airplane").font(.headline)
        }
    }

    private func delay(_ f: Flight) -> Int {
        let p = f.phase(at: entry.date)
        return p.isAirborne || p == .landed ? f.arrDelay : f.depDelay
    }

    private func plane(_ f: Flight) -> some View {
        AircraftArt(model: f.aircraftModel, tail: Color(hex: Airlines.find(f.airline).color), airline: f.airline, small: true)
            .shadow(color: .black.opacity(0.35), radius: 5, y: 4)
    }

    private func small(_ f: Flight) -> some View {
        let h = f.headline(at: entry.date), p = f.phase(at: entry.date)
        let gate = p.isAirborne || p == .landed ? f.arrGate : f.depGate
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                AirlineBadge(code: f.airline, size: 24)
                Text(f.code).font(.system(size: 13, weight: .heavy, design: .rounded)).lineLimit(1).minimumScaleFactor(0.7).layoutPriority(0)
                Spacer(minLength: 0)
                // The gate wins the space: a three-digit gate ("135") must never be cut to "1...".
                if let gate { LiveGatePill(icon: p.isAirborne || p == .landed ? "arrow.down.right" : "arrow.up.right", text: gate).fixedSize().layoutPriority(1) }
            }
            plane(f).frame(maxWidth: .infinity).frame(maxHeight: .infinity).padding(.vertical, 2)
            Text(h.countdown).font(.system(size: 27, weight: .heavy, design: .rounded)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
            Text(h.label).font(.system(size: 11, weight: .bold)).opacity(0.8).lineLimit(1)
            HStack(spacing: 5) {
                Text(f.dep.iata)
                RouteLine(progress: f.progress(at: entry.date))
                Text(f.arr.iata)
            }
            .font(.system(size: 15, weight: .heavy, design: .rounded)).padding(.top, 4)
        }
    }

    private func medium(_ f: Flight) -> some View {
        let h = f.headline(at: entry.date)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 8) {
                AirlineBadge(code: f.airline, size: 30)
                VStack(alignment: .leading, spacing: 1) {
                    Text(f.code).font(.system(size: 16, weight: .heavy, design: .rounded))
                    StatusChip(minutes: delay(f))
                }
                Spacer(minLength: 4)
                VStack(alignment: .trailing, spacing: 0) {
                    Text(h.countdown).font(.system(size: 25, weight: .heavy, design: .rounded)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                    Text(h.label).font(.system(size: 11, weight: .bold)).opacity(0.8)
                }
            }
            RouteRow(f: f, date: entry.date, size: 25).frame(maxHeight: .infinity)
            DetailTiles(f: f, date: entry.date)
        }
    }

    private func rectangular(_ f: Flight) -> some View {
        let h = f.headline(at: entry.date)
        return VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Text(f.dep.iata)
                Image(systemName: "airplane").font(.caption.weight(.black))
                Text(f.arr.iata)
                Spacer(minLength: 2)
                Text(f.code).font(.system(size: 12, weight: .bold, design: .rounded)).opacity(0.8)
            }
            .font(.system(size: 17, weight: .heavy, design: .rounded)).widgetAccentable()
            Text(h.title).font(.system(size: 13, weight: .bold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.75)
            if f.phase(at: entry.date).isAirborne {
                ProgressView(value: f.progress(at: entry.date)).tint(.primary)
            } else {
                Text(gateLine(f)).font(.system(size: 12, weight: .semibold)).lineLimit(1)
            }
        }
    }

    private func circular(_ f: Flight) -> some View {
        Gauge(value: f.progress(at: entry.date)) {
            Image(systemName: "airplane").fontWeight(.heavy)
        } currentValueLabel: {
            Text(f.headline(at: entry.date).countdown.components(separatedBy: " ").first ?? "").font(.system(size: 14, weight: .heavy, design: .rounded))
        }
        .gaugeStyle(.accessoryCircular)
    }

    private func inline(_ f: Flight) -> some View {
        Text("✈︎ \(f.code) · \(f.headline(at: entry.date).title)")
    }

    private func gateLine(_ f: Flight) -> String {
        let p = f.phase(at: entry.date)
        if p == .landed || p.isAirborne {
            return [f.arrTerminal.map(Fmt.terminalShort), f.arrGate.map { "Gate \($0)" }, f.baggage.map { "Belt \($0)" }]
                .compactMap { $0 }.joined(separator: " · ").nilIfEmptyWidget ?? f.arr.city
        }
        return [f.depTerminal.map(Fmt.terminalShort), f.depGate.map { "Gate \($0)" }, f.seat.map { "Seat \($0)" }]
            .compactMap { $0 }.joined(separator: " · ").nilIfEmptyWidget ?? f.dep.city
    }
}

/// SYD 4:56 am, the aircraft over its route, LAX 1:03 am.
struct RouteRow: View {
    let f: Flight
    let date: Date
    let size: CGFloat

    var body: some View {
        HStack(spacing: 8) {
            end(f.dep, f.depTime, f.depSched, f.depDelay, .leading)
            VStack(spacing: 0) {
                AircraftArt(model: f.aircraftModel, tail: Color(hex: Airlines.find(f.airline).color), airline: f.airline, small: true)
                    .shadow(color: .black.opacity(0.35), radius: 4, y: 3)
                RouteLine(progress: f.progress(at: date))
            }
            .frame(maxWidth: .infinity)
            end(f.arr, f.arrTime, f.arrSched, f.arrDelay, .trailing)
        }
    }

    private func end(_ p: Place, _ t: Date, _ sched: Date, _ delay: Int, _ side: HorizontalAlignment) -> some View {
        VStack(alignment: side, spacing: 0) {
            Text(p.iata).font(.system(size: size, weight: .heavy, design: .rounded))
            Text(Fmt.time(t, p.timeZone)).font(.system(size: 13, weight: .heavy, design: .rounded))
            if abs(delay) >= 2 { Text(Fmt.time(sched, p.timeZone)).font(.system(size: 10, weight: .bold)).strikethrough().opacity(0.7) }
        }
        .monospacedDigit().fixedSize()
    }
}

/// No flights: a plane in an empty sky.
struct EmptySky: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            AircraftArt(model: "Airbus A350-900", tail: Color(hex: "#0A84FF"), small: true)
                .shadow(color: .black.opacity(0.3), radius: 5, y: 4)
                .frame(maxWidth: 220).frame(maxWidth: .infinity, maxHeight: .infinity)
            Text("No flights yet").font(.system(size: 18, weight: .heavy, design: .rounded))
            Text("Add one in the app").font(.system(size: 12, weight: .bold)).opacity(0.8)
        }
        .foregroundStyle(.white)
    }
}

// MARK: - Upcoming list

struct UpcomingView: View {
    let entry: FlightEntry

    var body: some View {
        if let first = entry.upcoming.first {
            let h = first.headline(at: entry.date)
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top, spacing: 10) {
                    AirlineBadge(code: first.airline, size: 36)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("\(first.dep.city) to \(first.arr.city)").font(.system(size: 17, weight: .heavy, design: .rounded)).lineLimit(1).minimumScaleFactor(0.7)
                        Text("\(first.code) · \(Fmt.relativeDay(first.depSched, first.dep.timeZone, now: entry.date))").font(.system(size: 12, weight: .bold)).opacity(0.8)
                    }
                    Spacer(minLength: 4)
                    VStack(alignment: .trailing, spacing: 0) {
                        Text(h.countdown).font(.system(size: 22, weight: .heavy, design: .rounded)).monospacedDigit()
                        Text(h.label).font(.system(size: 11, weight: .bold)).opacity(0.8)
                    }
                    .fixedSize()
                }
                RouteRow(f: first, date: entry.date, size: 28).frame(maxHeight: 92)
                DetailTiles(f: first, date: entry.date)
                ForEach(entry.upcoming.dropFirst().prefix(2)) { row($0) }
                Spacer(minLength: 0)
            }
            .foregroundStyle(.white)
        } else {
            EmptySky()
        }
    }

    private func row(_ f: Flight) -> some View {
        let h = f.headline(at: entry.date)
        return HStack(spacing: 10) {
            AirlineBadge(code: f.airline, size: 32)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 5) {
                    Text(f.dep.iata)
                    Image(systemName: "airplane").font(.system(size: 11, weight: .black)).opacity(0.8)
                    Text(f.arr.iata)
                }
                .font(.system(size: 17, weight: .heavy, design: .rounded))
                Text("\(f.code) · \(Fmt.relativeDay(f.depSched, f.dep.timeZone, now: entry.date)) \(Fmt.time(f.depTime, f.dep.timeZone))")
                    .font(.system(size: 12, weight: .bold)).opacity(0.8).lineLimit(1)
            }
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 0) {
                Text(h.countdown).font(.system(size: 17, weight: .heavy, design: .rounded)).monospacedDigit()
                Text(h.label).font(.system(size: 10, weight: .bold)).opacity(0.8)
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 8)
        .background(.white.opacity(0.15), in: .rect(cornerRadius: 14, style: .continuous))
    }
}

extension String {
    var nilIfEmptyWidget: String? { isEmpty ? nil : self }
}
