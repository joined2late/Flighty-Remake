import SwiftUI

// Live Activity views shared by the widget extension (real Lock Screen / Dynamic Island)
// and the app's preview screen. Countdowns use timer text and the progress bar a timer
// interval, so they keep moving between app updates without push notifications.

func liveTint(_ f: Flight) -> Color {
    let t = f.headline().tone
    return t == .neutral ? .blue : t.color
}

func liveDetailLine(_ f: Flight) -> String {
    let p = f.phase()
    if p.isAirborne || p == .landed {
        return [f.arrTerminal.map(Fmt.terminalShort), f.arrGate.map { "Gate \($0)" }, f.baggage.map { "Belt \($0)" }].compactMap { $0 }.joined(separator: " · ")
    }
    return [f.depTerminal.map(Fmt.terminalShort), f.depGate.map { "Gate \($0)" }, f.seat.map { "Seat \($0)" }].compactMap { $0 }.joined(separator: " · ")
}

/// Counts down to departure or landing by itself.
struct LiveCountdown: View {
    let f: Flight
    var body: some View {
        let target = f.phase().isAirborne || f.phase() == .landed ? f.arrTime : f.depTime
        if target.timeIntervalSinceNow > 3600 {
            // More than an hour away: hours and minutes ("10 hr, 6 min"), still updating by itself.
            Text(target, style: .relative).monospacedDigit().multilineTextAlignment(.trailing)
        } else if target > .now {
            // Final hour: a ticking timer.
            Text(timerInterval: Date.now...target, countsDown: true).monospacedDigit().multilineTextAlignment(.trailing)
        } else {
            Text(f.phase().label)
        }
    }
}

struct LiveStatusText: View {
    let f: Flight
    var body: some View {
        let p = f.phase()
        HStack(spacing: 4) {
            switch p {
            case .scheduled, .boarding:
                Text(p == .boarding ? "Boarding · departs in" : "Departs in")
                LiveCountdown(f: f)
            case .departed, .enroute:
                Text("Lands in")
                LiveCountdown(f: f)
            default:
                Text(f.headline().title)
            }
        }
        .foregroundStyle(liveTint(f))
    }
}

/// Progress bar that animates on its own from take-off to landing.
struct LiveProgress: View {
    let f: Flight
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "airplane.departure").font(.caption2).foregroundStyle(.secondary)
            if f.phase().isAirborne, f.arrTime > f.depTime {
                ProgressView(timerInterval: f.depTime...f.arrTime, countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
                    .tint(liveTint(f))
            } else {
                ProgressView(value: f.phase() == .landed ? 1 : 0).tint(liveTint(f))
            }
            Image(systemName: "airplane.arrival").font(.caption2).foregroundStyle(.secondary)
        }
    }
}

/// Lock Screen banner.
struct LiveLockScreenView: View {
    let f: Flight
    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                AirlineBadge(code: f.airline, size: 30)
                VStack(alignment: .leading, spacing: 0) {
                    Text(f.code).font(.subheadline.weight(.semibold))
                    LiveStatusText(f: f).font(.footnote.weight(.semibold))
                }
                Spacer()
                Text(liveDetailLine(f)).font(.footnote.weight(.medium)).foregroundStyle(.secondary).lineLimit(1)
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

// MARK: Dynamic Island regions

struct IslandLeading: View {
    let f: Flight
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(f.dep.iata).font(.system(size: 24, weight: .bold, design: .rounded))
            Text(Fmt.time(f.depTime, f.dep.timeZone)).font(.caption.weight(.semibold))
                .foregroundStyle(Tone.forDelay(f.depDelay).color)
        }
        .padding(.leading, 4)
    }
}

struct IslandTrailing: View {
    let f: Flight
    var body: some View {
        VStack(alignment: .trailing, spacing: 2) {
            Text(f.arr.iata).font(.system(size: 24, weight: .bold, design: .rounded))
            Text(Fmt.time(f.arrTime, f.arr.timeZone)).font(.caption.weight(.semibold))
                .foregroundStyle(Tone.forDelay(f.arrDelay).color)
        }
        .padding(.trailing, 4)
    }
}

struct IslandCenter: View {
    let f: Flight
    var body: some View {
        HStack(spacing: 6) {
            AirlineBadge(code: f.airline, size: 20)
            Text(f.code).font(.caption.weight(.semibold))
        }
    }
}

struct IslandBottom: View {
    let f: Flight
    var body: some View {
        VStack(spacing: 6) {
            LiveProgress(f: f)
            HStack {
                LiveStatusText(f: f).font(.footnote.weight(.semibold))
                Spacer()
                Text(liveDetailLine(f)).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .padding(.horizontal, 4)
    }
}

struct IslandCompactLeading: View {
    let f: Flight
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "airplane").foregroundStyle(liveTint(f))
            Text(f.arr.iata).font(.caption.weight(.bold))
        }
    }
}

struct IslandCompactTrailing: View {
    let f: Flight
    var body: some View {
        LiveCountdown(f: f)
            .font(.caption.weight(.semibold))
            .foregroundStyle(liveTint(f))
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(maxWidth: 84)
    }
}

struct IslandMinimal: View {
    let f: Flight
    var body: some View {
        Image(systemName: "airplane").foregroundStyle(liveTint(f))
    }
}
