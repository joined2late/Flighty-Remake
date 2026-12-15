import SwiftUI

/// Summary cards for past flights: the passport data page, time lost to delays, and the most flown aircraft.
/// Each card's button opens the full-screen stats.
struct PassportCards: View {
    let past: [Flight]
    let periodLabel: String
    var openStats: ((FullStats) -> Void)?
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let s = PassportNumbers(past)
        VStack(spacing: 10) {
            passportPage(s)
            delayCard(s)
            aircraftCard(s)
        }
    }

    private func statsButton(_ title: String, _ which: FullStats, fill: Color = .white.opacity(0.12), stroke: Color = .white.opacity(0.14)) -> some View {
        Button { openStats?(which) } label: {
            HStack {
                Text(title)
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold))
            }
            .font(.system(size: 17, weight: .semibold))
            .padding(.horizontal, 14)
            .frame(height: 48)
            .background(fill, in: .rect(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(stroke))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .padding(.top, 14)
    }

    // MARK: Passport page

    private func passportPage(_ s: PassportNumbers) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(periodLabel.uppercased()) PASSPORT").font(.system(size: 21, weight: .semibold)).kerning(0.6)
                    Text("▭ PASSPORT • PASS • PASAPORTE").font(.system(size: 12)).kerning(0.8).opacity(0.75)
                }
                Spacer()
                Button { openStats?(.flights) } label: {
                    Image(systemName: "square.and.arrow.up").font(.system(size: 18, weight: .semibold)).opacity(0.85)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Share")
            }
            Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 12) {
                GridRow {
                    field("FLIGHTS", "\(past.count)", "\(s.longHaul) Long Haul")
                    field("DISTANCE", Fmt.distance(s.km, SharedStore.unit), String(format: "%.1fx around the world", s.km / 40075))
                }
                GridRow {
                    field("FLIGHT TIME", PassportNumbers.dayHours(s.seconds), nil)
                    HStack(spacing: 22) {
                        field("AIRPORTS", "\(s.airports.count)", nil)
                        field("AIRLINES", "\(s.airlines.count)", nil)
                    }
                }
            }
            .padding(.top, 14)
            statsButton("All Flight Stats", .flights)
        }
        .foregroundStyle(.white)
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(LinearGradient(colors: [Color(hex: "#1d1f6b"), Color(hex: "#2a1d7a"), Color(hex: "#3b1a8c")],
                                   startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: .rect(cornerRadius: 24, style: .continuous))
    }

    private func field(_ label: String, _ value: String, _ detail: String?) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label).font(.system(size: 13)).opacity(0.75)
            Text(value).font(.system(size: 34, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.5)
            if let detail { Text(detail).font(.system(size: 14)).opacity(0.75).lineLimit(1).minimumScaleFactor(0.7) }
        }
    }

    // MARK: Delays

    private func delayCard(_ s: PassportNumbers) -> some View {
        let hours = s.lostMin >= 120
        return VStack(alignment: .leading, spacing: 0) {
            Text(hours ? "\(Int((Double(s.lostMin) / 60).rounded()))" : "\(s.lostMin)").font(.system(size: 64, weight: .bold))
            Text(hours ? "hours lost from delays" : "minutes lost from delays").font(.system(size: 20, weight: .semibold)).padding(.top, 6)
            Text(s.late.isEmpty ? "No flight arrived 15m or more late" : "Delayed flights averaged \(Fmt.duration(Double(s.avgLate) * 60)) late")
                .font(.system(size: 17)).opacity(0.75)
            statsButton("All Delay Stats", .delays)
        }
        .foregroundStyle(.white)
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(LinearGradient(colors: [Color(hex: "#9b1622"), Color(hex: "#6d0d16")], startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: .rect(cornerRadius: 24, style: .continuous))
    }

    // MARK: Aircraft

    private func aircraftCard(_ s: PassportNumbers) -> some View {
        let dark = scheme == .dark
        let ink = dark ? Color(hex: "#e6e8ff") : Color(hex: "#26305a")
        let top = s.types.first
        return VStack(alignment: .leading, spacing: 0) {
            Text("Most flown aircraft").font(.system(size: 20, weight: .semibold))
            Text(top.map { PassportNumbers.shortType($0.0) } ?? "None yet").font(.system(size: 38, weight: .regular))
                .lineLimit(1).minimumScaleFactor(0.6).padding(.top, 2)
            Text(top.map { "\($0.1) flight\($0.1 == 1 ? "" : "s")" } ?? "No flights with a known aircraft yet.").font(.system(size: 17)).opacity(0.7)
            if let top {
                AircraftArt(model: top.0, tail: .white)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 8)
            }
            statsButton("All Aircraft Stats", .aircraft, fill: Color(red: 0.31, green: 0.43, blue: 0.78).opacity(0.18), stroke: .clear)
        }
        .foregroundStyle(ink)
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(LinearGradient(colors: dark ? [Color(hex: "#3c3670"), Color(hex: "#2b3f70")]
                                               : [Color(hex: "#d6cff7"), Color(hex: "#c0d2f6"), Color(hex: "#a9c9ef")],
                                   startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: .rect(cornerRadius: 24, style: .continuous))
    }
}
