import SwiftUI

/// Airport card: code and local time, conditions from Open-Meteo, how your tracked flights there are running,
/// and links to Apple Maps. Only shows what the free data sources actually provide.
struct AirportSheet: View {
    @EnvironmentObject private var store: FlightStore
    @Environment(\.dismiss) private var dismiss
    let place: Place
    @State private var weather: Weather?
    @State private var loaded = false

    var body: some View {
        NavigationStack {
            TimelineView(.periodic(from: .now, by: 30)) { ctx in
                let now = ctx.date
                let here = (store.flights + store.friends.flatMap(\.flights))
                    .filter { ($0.dep.iata == place.iata || $0.arr.iata == place.iata) && $0.isActive(at: now) }
                    .sorted { $0.depTime < $1.depTime }
                let delays = here.map { $0.dep.iata == place.iata ? $0.depDelay : $0.arrDelay }
                let worst = delays.max() ?? 0
                let tone: Tone = here.isEmpty ? .neutral : Tone.forDelay(worst)

                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack(spacing: 8) {
                            chip(place.iata)
                            chip(Fmt.time(now, place.timeZone) + " " + (place.timeZone.abbreviation(for: now) ?? ""))
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(place.name).font(.title2.weight(.bold)).lineLimit(2)
                            Text(place.city.uppercased()).font(.caption.weight(.semibold)).kerning(0.5).foregroundStyle(.secondary)
                        }

                        AirportDelayCard(iata: place.iata)

                        // How your flights here are running.
                        HStack(spacing: 8) {
                            Circle().fill(tone == .neutral ? Color.secondary : tone.color).frame(width: 9, height: 9)
                            Text(statusTitle(here.isEmpty, worst)).font(.headline)
                        }
                        .glassCard()

                        HStack(spacing: 14) {
                            Image(systemName: weather?.symbol ?? "cloud").symbolRenderingMode(.multicolor)
                                .font(.system(size: 30)).frame(width: 40)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Weather now").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                                Text(weather.map { "\($0.temperature(SharedStore.unit)) · \($0.summary)\($0.age)" } ?? (loaded ? "Weather unavailable" : "Loading…"))
                                    .font(.subheadline.weight(.semibold))
                            }
                            Spacer()
                        }
                        .glassCard()

                        if !here.isEmpty {
                            AirHeader("Your flights here")
                            VStack(spacing: 0) {
                                ForEach(Array(here.enumerated()), id: \.element.id) { i, f in
                                    FlightCard(flight: f, now: now, divider: i < here.count - 1)
                                }
                            }
                            .glassCard(padding: 12)
                        }

                        AirHeader("Apple Maps")
                        VStack(spacing: 12) {
                            link("Open \(place.iata) in Apple Maps", "map", AppleMaps.airport(place))
                            Divider().opacity(0.5)
                            link("Directions to \(place.iata)", "car", AppleMaps.directions(place))
                        }
                        .glassCard()

                        Text("Your status comes from your own flights. Airport delays come from AeroDataBox.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    .padding(18)
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    let on = store.isFavourite(place.iata)
                    Button { store.toggleFavourite(place) } label: { Image(systemName: on ? "star.fill" : "star").foregroundStyle(on ? Color.yellow : Color.primary) }
                        .accessibilityLabel(on ? "Remove from favourites" : "Add to favourites")
                        .sensoryFeedback(.selection, trigger: on)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                }
            }
            .task { weather = await WeatherService.current(at: place); loaded = true }
        }
        .presentationDetents([.medium, .large])
    }

    private func statusTitle(_ none: Bool, _ worst: Int) -> String {
        if none { return "No tracked flights here right now" }
        if worst >= 45 { return "Major delays on your flights" }
        if worst >= 15 { return "Some delays on your flights" }
        return "Your flights here are on time"
    }

    private func chip(_ text: String) -> some View {
        Text(text).font(.footnote.weight(.semibold)).monospacedDigit()
            .padding(.horizontal, 9).padding(.vertical, 4)
            .glassEffect(.regular, in: .capsule)
    }

    private func link(_ title: String, _ symbol: String, _ url: URL) -> some View {
        Link(destination: url) {
            HStack(spacing: 12) {
                Image(systemName: symbol).foregroundStyle(.blue).frame(width: 22)
                Text(title).foregroundStyle(.primary)
                Spacer()
                Image(systemName: "arrow.up.right").font(.caption).foregroundStyle(.tertiary)
            }
        }
    }
}
