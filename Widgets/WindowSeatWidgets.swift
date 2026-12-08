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
