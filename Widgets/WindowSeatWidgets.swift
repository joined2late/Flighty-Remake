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

struct FlightProvider: TimelineProvider {
    func placeholder(in context: Context) -> FlightEntry {
        FlightEntry(date: .now, flight: nil, upcoming: [])
    }

    func getSnapshot(in context: Context, completion: @escaping (FlightEntry) -> Void) {
        completion(entry(at: .now))
    }

    /// Entries every minute for the first 20 minutes, then every 5 minutes up to 2 hours, starting on a whole minute
    /// so minute countdowns stay in step with the clock. Everything is computed locally, no API calls.
    func getTimeline(in context: Context, completion: @escaping (Timeline<FlightEntry>) -> Void) {
        let now = Date.now
        let start = Date(timeIntervalSinceReferenceDate: (now.timeIntervalSinceReferenceDate / 60).rounded(.down) * 60)
        let offsets = (0..<20).map { Double($0) * 60 } + (4..<24).map { Double($0) * 300 }
        let entries = offsets.map { entry(at: $0 == 0 ? now : start.addingTimeInterval($0)) }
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
                .containerBackground(for: .widget) { SkyBackground(entry.flight ?? entry.upcoming.first, at: entry.date) }
        }
        .configurationDisplayName("Next Flight")
        .description("Your aircraft, countdown, gate and progress.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryCircular, .accessoryInline])
    }
}

// MARK: - Upcoming list (Home Screen large)

struct UpcomingFlightsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "UpcomingFlights", provider: FlightProvider()) { entry in
            UpcomingView(entry: entry)
                .containerBackground(for: .widget) { SkyBackground(entry.flight ?? entry.upcoming.first, at: entry.date) }
        }
        .configurationDisplayName("Upcoming Flights")
        .description("Your next three flights at a glance.")
        .supportedFamilies([.systemLarge])
    }
}
