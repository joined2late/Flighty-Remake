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
        // After take-off, gate and belt matter most; only fall back to the terminal if neither is known.
        let parts = [f.arrGate.map { "Gate \($0)" }, f.baggage.map { "Belt \($0)" }].compactMap { $0 }
        return parts.isEmpty ? (f.arrTerminal.map(Fmt.terminalShort) ?? "") : parts.joined(separator: " · ")
    }
    let parts = [f.depGate.map { "Gate \($0)" }, f.seat.map { "Seat \($0)" }].compactMap { $0 }
    return parts.isEmpty ? (f.depTerminal.map(Fmt.terminalShort) ?? "") : parts.joined(separator: " · ")
}

/// Self-updating countdown. Timer text stops at zero (relative-date text would start counting up
/// again after the target, and a Live Activity isn't re-rendered without an app update).
func liveCountdownText(_ f: Flight) -> Text {
    let target = f.phase().isAirborne || f.phase() == .landed ? f.arrTime : f.depTime
    if target > .now {
        return Text(timerInterval: Date.now...target, countsDown: true)
    }
    return Text(f.phase().label)
}

/// Counts down to departure or landing by itself.
struct LiveCountdown: View {
    let f: Flight
    var body: some View {
        liveCountdownText(f).monospacedDigit().multilineTextAlignment(.trailing)
    }
}

/// "Lands in 10 hr, 6 min" as one line of text, so it never wraps mid-phrase.
struct LiveStatusText: View {
    let f: Flight
    var body: some View {
        let p = f.phase()
        let text: Text = switch p {
        case .scheduled: Text("Departs in ") + liveCountdownText(f)
        case .boarding: Text("Boarding · departs in ") + liveCountdownText(f)
        case .departed, .enroute: Text("Lands in ") + liveCountdownText(f)
        default: Text(f.headline().title)
        }
        text
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .foregroundStyle(liveTint(f))
    }
}

/// Progress bar that animates on its own from take-off to landing.
struct LiveProgress: View {
    let f: Flight
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "airplane.departure").font(.caption2).foregroundStyle(.secondary)
            // Timer-driven from departure to arrival: shows 0% before take-off and fills by itself,
            // even if the activity was last updated while boarding.
            if f.phase() != .landed, f.phase() != .cancelled, f.arrTime > f.depTime {
                ProgressView(timerInterval: f.depTime...f.arrTime, countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
                    .tint(liveTint(f))
            } else {
                ProgressView(value: f.phase() == .landed ? 1 : 0).tint(liveTint(f))
            }
            Image(systemName: "airplane.arrival").font(.caption2).foregroundStyle(.secondary)
        }
    }
}

/// Small yellow gate / belt badge with black text.
struct LiveGatePill: View {
    let icon: String
    let text: String
    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: icon).font(.system(size: 10, weight: .heavy))
            Text(text).font(.system(size: 13, weight: .bold, design: .rounded))
        }
        .foregroundStyle(.black)
        .padding(.horizontal, 6).padding(.vertical, 2)
        .background(Color(red: 1, green: 0.84, blue: 0.04), in: .rect(cornerRadius: 6, style: .continuous))
    }
}

/// "On Time", "12m Late", "5m Early".
func liveDelayWord(_ minutes: Int) -> String {
    if minutes <= -2 { return "\(Fmt.duration(Double(-minutes) * 60)) Early" }
    if minutes < 2 { return "On Time" }
    return "\(Fmt.duration(Double(minutes) * 60)) Late"
}

/// Lock Screen banner.
struct LiveLockScreenView: View {
    let f: Flight
    var body: some View {
        let p = f.phase()
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                AirlineBadge(code: f.airline, size: 24)
                Text(f.compactCode).font(.subheadline.weight(.semibold))
                Spacer()
                if let b = f.booking, !b.isEmpty {
                    Text("#\(b)").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                }
            }
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(f.dep.iata).font(.system(size: 24, weight: .bold, design: .rounded))
                Text(Fmt.time(f.depTime, f.dep.timeZone)).font(.subheadline.weight(.semibold))
                    .foregroundStyle(Tone.forDelay(f.depDelay).color)
                Spacer(minLength: 4)
                Image(systemName: "airplane").font(.caption).foregroundStyle(.secondary)
                Spacer(minLength: 4)
                Text(Fmt.time(f.arrTime, f.arr.timeZone)).font(.subheadline.weight(.semibold))
                    .foregroundStyle(Tone.forDelay(f.arrDelay).color)
                Text(f.arr.iata).font(.system(size: 24, weight: .bold, design: .rounded))
            }
            .monospacedDigit()
            HStack {
                Text([f.depTerminal.map(Fmt.terminalShort), liveDelayWord(f.depDelay)].compactMap { $0 }.joined(separator: " • "))
                Spacer()
                Text([liveDelayWord(f.arrDelay), f.arrTerminal.map(Fmt.terminalShort)].compactMap { $0 }.joined(separator: " • "))
            }
            .font(.caption.weight(.medium)).foregroundStyle(.secondary).lineLimit(1)

            if p.isAirborne {
                LiveProgress(f: f)
                HStack(alignment: .firstTextBaseline) {
                    liveCountdownText(f).font(.title3.weight(.bold)).monospacedDigit().foregroundStyle(liveTint(f))
                    Text("UNTIL GATE ARRIVAL").font(.caption2.weight(.semibold)).kerning(0.5).foregroundStyle(.secondary)
                    Spacer()
                    if let g = f.arrGate { LiveGatePill(icon: "arrow.down.right", text: g) }
                    if let b = f.baggage { LiveGatePill(icon: "suitcase.fill", text: b) }
                }
            } else if p == .scheduled || p == .boarding {
                HStack {
                    (Text(p == .boarding ? "Boarding • Departs in " : "Departs Gate in ") + liveCountdownText(f))
                        .font(.subheadline.weight(.semibold)).monospacedDigit()
                        .foregroundStyle(liveTint(f)).lineLimit(1).minimumScaleFactor(0.75)
                    Spacer()
                    if let g = f.depGate { LiveGatePill(icon: "figure.walk", text: g) }
                }
            } else {
                HStack {
                    LiveStatusText(f: f).font(.subheadline.weight(.semibold))
                    Spacer()
                    if let b = f.baggage { LiveGatePill(icon: "suitcase.fill", text: b) }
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
            Image(systemName: f.phase().isAirborne ? "arrow.down.right.circle.fill" : "arrow.up.right.circle.fill")
                .foregroundStyle(liveTint(f))
            LiveCountdown(f: f)
                .font(.caption.weight(.semibold))
                .foregroundStyle(liveTint(f))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: 64)
        }
    }
}

struct IslandCompactTrailing: View {
    let f: Flight
    var body: some View {
        let airborne = f.phase().isAirborne || f.phase() == .landed
        if let g = airborne ? f.arrGate : f.depGate {
            LiveGatePill(icon: airborne ? "arrow.down.right" : "figure.walk", text: g)
        } else {
            Text(airborne ? f.arr.iata : f.dep.iata).font(.caption.weight(.bold))
        }
    }
}

struct IslandMinimal: View {
    let f: Flight
    var body: some View {
        Image(systemName: "airplane").foregroundStyle(liveTint(f))
    }
}
