import ActivityKit
import WidgetKit
import SwiftUI

/// Lock Screen banner and Dynamic Island for a flight. The views live in Shared/LiveActivityViews.swift.
struct FlightLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: FlightActivityAttributes.self) { context in
            LiveLockScreenView(f: context.state.flight)
                .padding(16)
                .background { SkyBackground(context.state.flight) }
                .activityBackgroundTint(Color(hex: "#152A5E"))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            let f = context.state.flight
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { IslandLeading(f: f) }
                DynamicIslandExpandedRegion(.trailing) { IslandTrailing(f: f) }
                DynamicIslandExpandedRegion(.center) { IslandCenter(f: f) }
                DynamicIslandExpandedRegion(.bottom) { IslandBottom(f: f) }
            } compactLeading: {
                IslandCompactLeading(f: f)
            } compactTrailing: {
                IslandCompactTrailing(f: f)
            } minimal: {
                IslandMinimal(f: f)
            }
            .keylineTint(liveTint(f))
        }
    }
}
