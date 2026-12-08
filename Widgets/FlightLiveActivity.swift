import ActivityKit
import WidgetKit
import SwiftUI

/// Lock Screen banner and Dynamic Island for a flight.
/// Countdowns use timer text and the progress bar uses a timer interval, so they keep moving
/// between app updates without any push notifications.
struct FlightLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: FlightActivityAttributes.self) { context in
            LockScreenView(f: context.state.flight)
                .padding(16)
                .activityBackgroundTint(Color(.systemBackground).opacity(0.85))
                .activitySystemActionForegroundColor(.primary)
        } dynamicIsland: { context in
            let f = context.state.flight
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(f.dep.iata).font(.system(size: 24, weight: .bold, design: .rounded))
                        Text(Fmt.time(f.depTime, f.dep.timeZone)).font(.caption.weight(.semibold))
                            .foregroundStyle(Tone.forDelay(f.depDelay).color)
                    }
                    .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(f.arr.iata).font(.system(size: 24, weight: .bold, design: .rounded))
                        Text(Fmt.time(f.arrTime, f.arr.timeZone)).font(.caption.weight(.semibold))
                            .foregroundStyle(Tone.forDelay(f.arrDelay).color)
                    }
                    .padding(.trailing, 4)
                }
                DynamicIslandExpandedRegion(.center) {
                    HStack(spacing: 6) {
                        AirlineBadge(code: f.airline, size: 20)
                        Text(f.code).font(.caption.weight(.semibold))
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 6) {
                        LiveProgress(f: f)
                        HStack {
                            StatusText(f: f).font(.footnote.weight(.semibold))
                            Spacer()
                            Text(detailLine(f)).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                    .padding(.horizontal, 4)
                }
            } compactLeading: {
                HStack(spacing: 4) {
                    Image(systemName: "airplane").foregroundStyle(toneTint(f))
                    Text(f.arr.iata).font(.caption.weight(.bold))
                }
            } compactTrailing: {
                CountdownText(f: f).font(.caption.weight(.semibold)).foregroundStyle(toneTint(f)).frame(maxWidth: 56)
            } minimal: {
                Image(systemName: "airplane").foregroundStyle(toneTint(f))
            }
            .keylineTint(toneTint(f))
        }
    }
}

private func toneTint(_ f: Flight) -> Color {
    let t = f.headline().tone
    return t == .neutral ? .blue : t.color
}

private func detailLine(_ f: Flight) -> String {
    let p = f.phase()
    if p.isAirborne || p == .landed {
        return [f.arrTerminal.map { "T\($0)" }, f.arrGate.map { "Gate \($0)" }, f.baggage.map { "Belt \($0)" }].compactMap { $0 }.joined(separator: " · ")
    }
    return [f.depTerminal.map { "T\($0)" }, f.depGate.map { "Gate \($0)" }, f.seat.map { "Seat \($0)" }].compactMap { $0 }.joined(separator: " · ")
}

/// Counts down to departure or landing by itself.
private struct CountdownText: View {
    let f: Flight
    var body: some View {
        let target = f.phase().isAirborne || f.phase() == .landed ? f.arrTime : f.depTime
        if target > .now {
            Text(timerInterval: Date.now...target, countsDown: true).monospacedDigit().multilineTextAlignment(.trailing)
        } else {
            Text(f.phase().label)
        }
    }
}

private struct StatusText: View {
    let f: Flight
    var body: some View {
        let p = f.phase()
        HStack(spacing: 4) {
            switch p {
            case .scheduled, .boarding:
                Text(p == .boarding ? "Boarding · departs in" : "Departs in")
                CountdownText(f: f)
            case .departed, .enroute:
                Text("Lands in")
                CountdownText(f: f)
            default:
                Text(f.headline().title)
            }
        }
        .foregroundStyle(toneTint(f))
    }
}

/// Progress bar that animates on its own from take-off to landing.
private struct LiveProgress: View {
    let f: Flight
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "airplane.departure").font(.caption2).foregroundStyle(.secondary)
            if f.phase().isAirborne, f.arrTime > f.depTime {
                ProgressView(timerInterval: f.depTime...f.arrTime, countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
                    .tint(toneTint(f))
            } else {
                ProgressView(value: f.phase() == .landed ? 1 : 0).tint(toneTint(f))
            }
            Image(systemName: "airplane.arrival").font(.caption2).foregroundStyle(.secondary)
        }
    }
}

private struct LockScreenView: View {
    let f: Flight
    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                AirlineBadge(code: f.airline, size: 30)
                VStack(alignment: .leading, spacing: 0) {
                    Text(f.code).font(.subheadline.weight(.semibold))
                    StatusText(f: f).font(.footnote.weight(.semibold))
                }
                Spacer()
                Text(detailLine(f)).font(.footnote.weight(.medium)).foregroundStyle(.secondary).lineLimit(1)
            }
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(f.dep.iata).font(.system(size: 26, weight: .bold, design: .rounded))
                    Text(Fmt.time(f.depTime, f.dep.timeZone)).font(.caption.weight(.semibold)).foregroundStyle(Tone.forDelay(f.depDelay).color)
                }
                LiveProgress(f: f)
                VStack(alignment: .trailing, spacing: 0) {
                    Text(f.arr.iata).font(.system(size: 26, weight: .bold, design: .rounded))
                    Text(Fmt.time(f.arrTime, f.arr.timeZone)).font(.caption.weight(.semibold)).foregroundStyle(Tone.forDelay(f.arrDelay).color)
                }
            }
        }
    }
}
