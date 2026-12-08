import WidgetKit
import SwiftUI

@main
struct WindowSeatWidgets: WidgetBundle {
    var body: some Widget {
        NextFlightWidget()
        UpcomingFlightsWidget()
        FlightLiveActivity()
    }
}

// MARK: - Timeline

struct FlightEntry: TimelineEntry {
    let date: Date
    let flight: Flight?
    let upcoming: [Flight]
}

struct FlightProvider: TimelineProvider {
    func placeholder(in context: Context) -> FlightEntry {
        FlightEntry(date: .now, flight: nil, upcoming: [])
    }

    func getSnapshot(in context: Context, completion: @escaping (FlightEntry) -> Void) {
        completion(entry(at: .now))
    }

    /// Entries every 5 minutes for 2 hours: countdowns and progress are computed locally, no API calls.
    func getTimeline(in context: Context, completion: @escaping (Timeline<FlightEntry>) -> Void) {
        let now = Date.now
        let entries = (0..<24).map { entry(at: now.addingTimeInterval(Double($0) * 300)) }
        completion(Timeline(entries: entries, policy: .after(now.addingTimeInterval(2 * 3600))))
    }

    private func entry(at date: Date) -> FlightEntry {
        let flights = SharedStore.loadFlights() ?? []
        return FlightEntry(date: date,
                           flight: SharedStore.featuredFlight(flights, now: date),
                           upcoming: Array(SharedStore.upcoming(flights, now: date).filter { $0.phase(at: date) != .landed }.prefix(3)))
    }
}

// MARK: - Next flight (Home Screen + Lock Screen)

struct NextFlightWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "NextFlight", provider: FlightProvider()) { entry in
            NextFlightView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Next Flight")
        .description("Countdown, gate and progress for your next or current flight.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryCircular, .accessoryInline])
    }
}

struct NextFlightView: View {
    let entry: FlightEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        if let f = entry.flight {
            switch family {
            case .accessoryInline: inline(f)
            case .accessoryCircular: circular(f)
            case .accessoryRectangular: rectangular(f)
            case .systemMedium: medium(f)
            default: small(f)
            }
        } else {
            VStack(spacing: 4) {
                Image(systemName: "airplane").font(.title2)
                Text("No upcoming flights").font(.caption).multilineTextAlignment(.center)
            }
            .foregroundStyle(.secondary)
        }
    }

    private func toneTint(_ f: Flight) -> Color {
        let t = f.headline(at: entry.date).tone
        return t == .neutral ? .blue : t.color
    }

    private func small(_ f: Flight) -> some View {
        let h = f.headline(at: entry.date)
        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                AirlineBadge(code: f.airline, size: 26)
                Spacer()
                Text(f.code).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Text("\(f.dep.iata) → \(f.arr.iata)").font(.system(size: 18, weight: .bold, design: .rounded))
            Text(h.countdown).font(.system(size: 22, weight: .bold, design: .rounded)).foregroundStyle(toneTint(f)).monospacedDigit()
                .minimumScaleFactor(0.7).lineLimit(1)
            Text(h.label).font(.caption2).foregroundStyle(.secondary)
            if f.phase(at: entry.date).isAirborne {
                FlightProgressBar(progress: f.progress(at: entry.date), tint: toneTint(f), showPlane: false).frame(height: 4)
            } else {
                Text(gateLine(f)).font(.caption2.weight(.semibold)).lineLimit(1)
            }
        }
    }

    private func medium(_ f: Flight) -> some View {
        let h = f.headline(at: entry.date)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                AirlineBadge(code: f.airline, size: 32)
                VStack(alignment: .leading, spacing: 0) {
                    Text(f.code).font(.subheadline.weight(.semibold))
                    Text(f.airlineName).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 0) {
                    Text(h.countdown).font(.system(size: 20, weight: .bold, design: .rounded)).foregroundStyle(toneTint(f)).monospacedDigit()
                    Text(h.label).font(.caption2).foregroundStyle(.secondary)
                }
            }
            HStack(alignment: .bottom) {
                endpoint(f.dep.iata, Fmt.time(f.depTime, f.dep.timeZone), f.depDelay, alignment: .leading)
                FlightProgressBar(progress: f.progress(at: entry.date), tint: toneTint(f)).padding(.bottom, 6)
                endpoint(f.arr.iata, Fmt.time(f.arrTime, f.arr.timeZone), f.arrDelay, alignment: .trailing)
            }
            Text(gateLine(f)).font(.caption.weight(.medium)).foregroundStyle(.secondary).lineLimit(1)
        }
    }

    private func endpoint(_ code: String, _ time: String, _ delay: Int, alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 0) {
            Text(code).font(.system(size: 22, weight: .bold, design: .rounded))
            Text(time).font(.caption.weight(.semibold)).foregroundStyle(Tone.forDelay(delay).color)
        }
    }

    private func rectangular(_ f: Flight) -> some View {
        let h = f.headline(at: entry.date)
        return VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 4) {
                Image(systemName: "airplane")
                Text("\(f.code) \(f.dep.iata)→\(f.arr.iata)").font(.headline).widgetAccentable()
            }
            Text(h.title).font(.caption).monospacedDigit()
            if f.phase(at: entry.date).isAirborne {
                ProgressView(value: f.progress(at: entry.date)).tint(.primary)
            } else {
                Text(gateLine(f)).font(.caption2).lineLimit(1)
            }
        }
    }

    private func circular(_ f: Flight) -> some View {
        Gauge(value: f.progress(at: entry.date)) {
            Image(systemName: "airplane")
        } currentValueLabel: {
            Text(f.headline(at: entry.date).countdown.components(separatedBy: " ").first ?? "").font(.caption2)
        }
        .gaugeStyle(.accessoryCircular)
    }

    private func inline(_ f: Flight) -> some View {
        Text("✈︎ \(f.code) · \(f.headline(at: entry.date).title)")
    }

    private func gateLine(_ f: Flight) -> String {
        let p = f.phase(at: entry.date)
        if p == .landed || p.isAirborne {
            return [f.arrTerminal.map { "T\($0)" }, f.arrGate.map { "Gate \($0)" }, f.baggage.map { "Belt \($0)" }]
                .compactMap { $0 }.joined(separator: " · ").nilIfEmptyWidget ?? f.arr.city
        }
        return [f.depTerminal.map { "T\($0)" }, f.depGate.map { "Gate \($0)" }, f.seat.map { "Seat \($0)" }]
            .compactMap { $0 }.joined(separator: " · ").nilIfEmptyWidget ?? f.dep.city
    }
}

// MARK: - Upcoming list (Home Screen large)

struct UpcomingFlightsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "UpcomingFlights", provider: FlightProvider()) { entry in
            UpcomingView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Upcoming Flights")
        .description("Your next three flights at a glance.")
        .supportedFamilies([.systemLarge])
    }
}

struct UpcomingView: View {
    let entry: FlightEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("My Flights").font(.system(size: 20, weight: .bold, design: .rounded))
            if entry.upcoming.isEmpty {
                Spacer()
                Text("No upcoming flights").foregroundStyle(.secondary).frame(maxWidth: .infinity)
                Spacer()
            }
            ForEach(entry.upcoming) { f in
                let h = f.headline(at: entry.date)
                let tint: Color = h.tone == .neutral ? .blue : h.tone.color
                VStack(spacing: 8) {
                    HStack(spacing: 10) {
                        AirlineBadge(code: f.airline, size: 34)
                        VStack(alignment: .leading, spacing: 0) {
                            Text("\(f.dep.iata) → \(f.arr.iata)").font(.system(size: 17, weight: .bold, design: .rounded))
                            Text("\(f.code) · \(Fmt.relativeDay(f.depSched, f.dep.timeZone, now: entry.date)) \(Fmt.time(f.depTime, f.dep.timeZone))")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 0) {
                            Text(h.countdown).font(.system(size: 17, weight: .bold, design: .rounded)).foregroundStyle(tint).monospacedDigit()
                            Text(h.label).font(.caption2).foregroundStyle(.secondary)
                        }
                    }
                    if f.phase(at: entry.date).isAirborne {
                        FlightProgressBar(progress: f.progress(at: entry.date), tint: tint, showPlane: false).frame(height: 4)
                    }
                }
                .padding(10)
                .background(.background.opacity(0.6), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            Spacer(minLength: 0)
        }
    }
}

extension String {
    var nilIfEmptyWidget: String? { isEmpty ? nil : self }
}
