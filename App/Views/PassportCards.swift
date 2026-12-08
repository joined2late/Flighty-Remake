import SwiftUI

/// Summary cards for past flights: a passport-style data page, time lost to delays, and the most flown aircraft.
struct PassportCards: View {
    let past: [Flight]
    let periodLabel: String
    var onAllStats: (() -> Void)?

    var body: some View {
        VStack(spacing: 12) {
            passportPage
            delayCard
            aircraftCard
        }
    }

    // MARK: Passport page

    private var km: Double { past.reduce(0) { $0 + $1.routeKm } }
    private var seconds: Double { past.reduce(0) { $0 + max(0, $1.duration) } }
    private var airports: Int { Set(past.flatMap { [$0.dep.iata, $0.arr.iata] }).count }
    private var airlines: Int { Set(past.map(\.airline)).count }
    private var longHaul: Int { past.filter { $0.routeKm > 3940 }.count }

    private var passportPage: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(periodLabel.uppercased()) WINDOW SEAT PASSPORT")
                        .font(.system(size: 15, weight: .heavy)).kerning(0.4)
                    Text("PASSPORT • PASS • PASAPORTE").font(.system(size: 9, weight: .semibold)).kerning(0.8).opacity(0.7)
                }
                Spacer()
                ShareLink(item: shareText) {
                    Image(systemName: "square.and.arrow.up").font(.system(size: 15, weight: .semibold))
                }
            }

            Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 12) {
                GridRow {
                    field("FLIGHTS", "\(past.count)", "\(longHaul) Long Haul")
                    field("DISTANCE", Fmt.distance(km, SharedStore.unit), String(format: "%.1fx around the world", km / 40075))
                }
                GridRow {
                    field("FLIGHT TIME", hoursMinutes(seconds), nil)
                    HStack(spacing: 18) {
                        field("AIRPORTS", "\(airports)", nil)
                        field("AIRLINES", "\(airlines)", nil)
                    }
                }
            }

            Text(mrz).font(.system(size: 10, weight: .medium, design: .monospaced)).opacity(0.55)
                .lineLimit(1).minimumScaleFactor(0.5)

            if let onAllStats {
                Divider().overlay(.white.opacity(0.25))
                Button(action: onAllStats) {
                    HStack { Text("All Flight Stats"); Spacer(); Image(systemName: "chevron.right") }
                        .font(.subheadline.weight(.semibold))
                }
                .buttonStyle(.plain)
            }
        }
        .foregroundStyle(.white)
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(LinearGradient(colors: [Color(red: 0.24, green: 0.13, blue: 0.52), Color(red: 0.13, green: 0.07, blue: 0.33)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: .rect(cornerRadius: 26, style: .continuous))
        .glassEffect(.clear, in: .rect(cornerRadius: 26, style: .continuous))
    }

    private func field(_ label: String, _ value: String, _ detail: String?) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label).font(.system(size: 10, weight: .semibold)).kerning(0.6).opacity(0.65)
            Text(value).font(.system(size: 26, weight: .bold, design: .rounded)).lineLimit(1).minimumScaleFactor(0.6)
            if let detail { Text(detail).font(.caption2).opacity(0.65) }
        }
    }

    /// Machine-readable-zone style line made from the stats.
    private var mrz: String {
        let code = "P<WSEAT<<\(past.count)FLT<<\(Int(km))KM<<\(Int(seconds / 3600))H<<\(airports)APT<<\(airlines)AL"
        return (code + String(repeating: "<", count: 44)).prefix(44).description
    }

    private var shareText: String {
        "\(periodLabel): \(past.count) flights, \(Fmt.distance(km, SharedStore.unit)), \(hoursMinutes(seconds)) in the air, \(airports) airports, \(airlines) airlines."
    }

    // MARK: Delays

    private var delayCard: some View {
        let late = past.filter { $0.arrDelay >= 15 }
        let lost = past.reduce(0) { $0 + max(0, $1.arrDelay) }
        let avg = late.isEmpty ? 0 : late.reduce(0) { $0 + $1.arrDelay } / late.count
        return VStack(alignment: .leading, spacing: 4) {
            Text(lost >= 120 ? "\(lost / 60)h \(lost % 60)m" : "\(lost)")
                .font(.system(size: 40, weight: .bold, design: .rounded))
            Text(lost >= 120 ? "lost to delays" : "minutes lost to delays").font(.headline)
            Text(late.isEmpty ? "No flight arrived 15m or more late." : "\(late.count) delayed flight\(late.count == 1 ? "" : "s") averaged \(Fmt.duration(Double(avg) * 60)) late.")
                .font(.subheadline).opacity(0.8)
        }
        .foregroundStyle(.white)
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(LinearGradient(colors: [Color(red: 0.55, green: 0.10, blue: 0.14), Color(red: 0.33, green: 0.05, blue: 0.09)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: .rect(cornerRadius: 26, style: .continuous))
        .glassEffect(.clear, in: .rect(cornerRadius: 26, style: .continuous))
    }

    // MARK: Aircraft

    private var aircraftCard: some View {
        let byType = Dictionary(grouping: past.filter { ($0.aircraftModel ?? "").isEmpty == false }) { $0.aircraftModel! }
        let top = byType.max { $0.value.count < $1.value.count }
        return VStack(alignment: .leading, spacing: 4) {
            Text("Most flown aircraft").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
            if let top {
                Text(top.key).font(.title2.weight(.bold)).lineLimit(1).minimumScaleFactor(0.7)
                let hours = top.value.reduce(0) { $0 + max(0, $1.duration) } / 3600
                Text("\(top.value.count) flight\(top.value.count == 1 ? "" : "s") • \(Int(hours.rounded())) hours")
                    .font(.footnote).foregroundStyle(.secondary)
                AircraftArt(model: top.key, tail: Color(hex: Airlines.find(top.value[0].airline).color))
                    .frame(maxWidth: 280)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 8)
            } else {
                Text("No aircraft yet").font(.title2.weight(.bold))
                Text("Aircraft types appear once flights report them.").font(.footnote).foregroundStyle(.secondary)
            }
        }
        .glassCard(tint: .purple)
    }

    private func hoursMinutes(_ s: Double) -> String {
        "\(Int(s / 3600))h \(String(format: "%02d", Int(s.truncatingRemainder(dividingBy: 3600) / 60)))m"
    }
}

/// Opened from the profile button on My Flights: passport summary, plus Friends and Settings.
struct ProfileSheet: View {
    @EnvironmentObject private var store: FlightStore
    @Environment(\.dismiss) private var dismiss
    var openPassport: () -> Void
    var openFriends: () -> Void
    @State private var showSettings = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 12) {
                        Image(systemName: "person.crop.circle.fill").font(.system(size: 44)).foregroundStyle(.secondary)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("My Flight Log").font(.title2.weight(.bold))
                            Text("\(PassportRange.allTime.filter(store.flights).count) past flights").font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                    GlassEffectContainer(spacing: 8) {
                        HStack(spacing: 8) {
                            Button { dismiss(); openFriends() } label: { Label("Friends", systemImage: "person.2.fill") }
                            Button { showSettings = true } label: { Label("Settings", systemImage: "gearshape.fill") }
                        }
                        .font(.footnote.weight(.semibold))
                        .buttonStyle(.glass)
                    }
                    PassportCards(past: PassportRange.allTime.filter(store.flights), periodLabel: "All-time") {
                        dismiss(); openPassport()
                    }
                }
                .padding(18)
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                }
            }
            .sheet(isPresented: $showSettings) { SettingsView().environmentObject(store) }
        }
        .presentationDetents([.medium, .large])
    }
}
