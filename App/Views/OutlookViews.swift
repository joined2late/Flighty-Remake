import SwiftUI

/// Delay Outlook on the flight page: each real signal, with where it came from, and the likelihood they add up to.
struct DelayOutlookCard: View {
    let f: Flight
    let now: Date
    @State private var depW: HourWeather?
    @State private var arrW: HourWeather?

    var body: some View {
        let o = DelayOutlook.make(f, depWeather: depW, arrWeather: arrW, now: now)
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text("Delay Outlook").font(.title2.weight(.bold))
                Spacer()
                Text(o.word).font(.body.weight(.heavy)).foregroundStyle(o.tone?.color ?? .secondary)
            }
            Text("Likelihood of a delay, from the signals below").font(.subheadline).foregroundStyle(.secondary)
            if o.factors.isEmpty {
                Text("Nothing to go on yet. The inbound plane, airport delays and weather are checked closer to departure.")
                    .font(.subheadline).foregroundStyle(.secondary).padding(.top, 10)
            }
            ForEach(o.factors) { x in
                HStack(alignment: .top, spacing: 12) {
                    Circle().fill(x.tone.color).frame(width: 10, height: 10).padding(.top, 6)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(x.title).font(.callout.weight(.bold))
                        Text(x.detail).font(.subheadline)
                        Text(x.source).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.top, 10)
            }
            Text("Window Seat doesn't guess minutes. The airline's own times always come first.")
                .font(.caption).foregroundStyle(.tertiary).padding(.top, 10)
        }
        .detailCard()
        .task(id: f.id) {
            // Real forecasts, also in the screenshot job (Open-Meteo is free and needs no key).
            depW = await ForecastWeather.at(f.dep, f.depTime)
            arrW = await ForecastWeather.at(f.arr, f.arrTime)
        }
    }
}

/// "Registration VH-XZB · 7.2 years old", looking the plane up once when plenty is left.
struct AircraftAgeLine: View {
    let reg: String?
    var color: Color = .secondary
    @State private var info: AircraftInfo?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(reg.map { r in "Registration \(r)" + ((info?.ageText).map { " · \($0)" } ?? "") } ?? "Registration not known yet")
            if let b = info?.builtText { Text(b).font(.caption) }
        }
        .font(.subheadline).foregroundStyle(color)
        .task(id: reg) {
            info = AircraftAges.known(reg)
            guard !ScreenshotMode.isOn, info == nil || AircraftAges.needsLookup(reg) else { return }
            info = await AircraftAges.automatic(reg)
        }
    }
}

/// Aircraft Stats: "Aircraft Age", from one lookup per plane kept on the phone: median, planes by decade built, newest and oldest.
struct AircraftAgesSection: View {
    let regs: [String]
    @State private var tick = 0
    @State private var busy = false
    @State private var note: String?

    var body: some View {
        let _ = tick
        let aged = AircraftAges.ages(regs).sorted { $0.years < $1.years }
        let missing = regs.filter { AircraftAges.needsLookup($0) }
        VStack(alignment: .leading, spacing: 4) {
            Text("Aircraft Age").font(.system(size: 24, weight: .bold))
            if aged.isEmpty {
                Text("No ages yet").foregroundStyle(.secondary).padding(.top, 8)
            } else {
                let mid = aged[aged.count / 2].years
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(String(format: "%.1f", mid)).font(.system(size: 44, weight: .regular))
                    Text("years, median age").font(.system(size: 17)).foregroundStyle(.secondary)
                }
                .padding(.top, 6)
                let decades = Dictionary(grouping: aged) { a -> Int in
                    let y = Calendar(identifier: .gregorian).component(.year, from: a.built ?? Date.now.addingTimeInterval(-a.years * 365.25 * 86400))
                    return y / 10 * 10
                }
                let most = decades.values.map(\.count).max() ?? 1
                ForEach(decades.keys.sorted(by: >), id: \.self) { d in
                    HStack(spacing: 10) {
                        Text("\(String(d))s").font(.system(size: 15)).foregroundStyle(.secondary).frame(width: 56, alignment: .leading)
                        GeometryReader { g in
                            Capsule().fill(Color.blue).frame(width: max(8, g.size.width * Double(decades[d]!.count) / Double(most)))
                        }
                        .frame(height: 10)
                        Text("\(decades[d]!.count)").monospacedDigit().foregroundStyle(.secondary).frame(minWidth: 20, alignment: .trailing)
                    }
                    .padding(.top, 8)
                }
                HStack {
                    KV("Newest", "\(aged.first!.reg) · " + String(format: "%.1f yrs", aged.first!.years))
                    KV("Oldest", "\(aged.last!.reg) · " + String(format: "%.1f yrs", aged.last!.years))
                }
                .padding(.top, 12)
                Text("\(aged.count) of \(regs.count) planes known").font(.footnote).foregroundStyle(.secondary).padding(.top, 4)
            }
            if !missing.isEmpty {
                Button {
                    Task { await lookUp(missing) }
                } label: {
                    Text(busy ? "Looking up…" : "Look Up \(missing.count) Plane\(missing.count == 1 ? "" : "s")")
                        .font(.callout.weight(.bold)).foregroundStyle(.white).frame(maxWidth: .infinity).frame(height: 46)
                        .background(Color.blue, in: .capsule)
                }
                .buttonStyle(.plain).disabled(busy).padding(.top, 10)
            }
            if let note { Text(note).font(.footnote).foregroundStyle(.secondary).padding(.top, 4) }
            Text("Each plane is looked up once, from its first flight date (AeroDataBox).").font(.caption).foregroundStyle(.tertiary).padding(.top, 6)
        }
        .padding(.horizontal, 20).padding(.top, 34)
    }

    private func lookUp(_ list: [String]) async {
        busy = true
        defer { busy = false; tick += 1 }
        for r in list {
            guard Quota.canSpend(.aerodatabox, manual: true, cost: AircraftAges.cost) else { note = "Stopped to keep lookups for your flights."; return }
            do { _ = try await AircraftAges.lookup(r) } catch { note = (error as? LocalizedError)?.errorDescription ?? "Couldn't look up every plane."; return }
            tick += 1
        }
    }
}
