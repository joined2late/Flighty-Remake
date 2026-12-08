import Foundation
#if canImport(ActivityKit)
import ActivityKit

/// Live Activity for one flight: Lock Screen banner and Dynamic Island.
struct FlightActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var flight: Flight
    }

    var flightId: String
}
#endif
