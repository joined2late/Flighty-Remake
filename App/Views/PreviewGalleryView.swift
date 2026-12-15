import SwiftUI
import WidgetKit

/// Shows exactly how the widgets, Live Activity and Dynamic Island look, for any flight stage.
/// Uses the same views the real widget extension uses.
struct PreviewGalleryView: View {
    enum Page: String, CaseIterable, Identifiable {
        case widgets = "Widgets", large = "Large", activity = "Live Activity"
        var id: String { rawValue }
    }

    enum Stage: String, CaseIterable, Identifiable {
        case scheduled = "Later", boarding = "Boarding", inAir = "In the air", landed = "Landed"
        var id: String { rawValue }
    }

    @Environment(\.dismiss) private var dismiss
    @State private var page: Page
    @State private var stage: Stage

    init() {
        let d = UserDefaults.standard
        _page = State(initialValue: Page.allCases.first { $0.rawValue.lowercased().hasPrefix(d.string(forKey: "previewPage") ?? "~") } ?? .widgets)
        _stage = State(initialValue: Stage.allCases.first { $0.rawValue.lowercased().replacingOccurrences(of: " ", with: "").hasPrefix(d.string(forKey: "previewStage") ?? "~") } ?? .inAir)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                wallpaper.ignoresSafeArea()
                ScrollView {
                    VStack(spacing: 16) {
                        Picker("Page", selection: $page) {
                            ForEach(Page.allCases) { Text($0.rawValue).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        Picker("Stage", selection: $stage) {
                            ForEach(Stage.allCases) { Text($0.rawValue).tag($0) }
                        }
                        .pickerStyle(.segmented)

                        let f = sample(stage)
                        let entry = FlightEntry(date: .now, flight: f, upcoming: upcoming(first: f))
                        switch page {
                        case .widgets: widgets(entry)
                        case .large: large(entry)
                        case .activity: activity(f)
                        }
                    }
                    .padding(16)
                    .padding(.bottom, 40)
                }
            }
            .navigationTitle("Widgets & Live Activity")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done", systemImage: "checkmark") { dismiss() } }
            }
        }
    }

    // MARK: Pages

    @ViewBuilder
    private func widgets(_ entry: FlightEntry) -> some View {
        caption("Home Screen")
        HStack(spacing: 22) {
            widgetBox(entry.flight, width: 170, height: 170) { NextFlightView(entry: entry, familyOverride: .systemSmall) }
            widgetBox(width: 170, height: 170) { NextFlightView(entry: FlightEntry(date: .now, flight: nil, upcoming: []), familyOverride: .systemSmall) }
        }
        widgetBox(entry.flight, width: 362, height: 170) { NextFlightView(entry: entry, familyOverride: .systemMedium) }
        caption("Lock Screen")
        HStack(spacing: 14) {
            NextFlightView(entry: entry, familyOverride: .accessoryCircular)
                .frame(width: 72, height: 72)
                .environment(\.colorScheme, .dark)
            NextFlightView(entry: entry, familyOverride: .accessoryRectangular)
                .frame(width: 170, height: 72, alignment: .leading)
                .environment(\.colorScheme, .dark)
        }
        .foregroundStyle(.white)
        .padding(12)
        .background(.black.opacity(0.25), in: .rect(cornerRadius: 20))
        NextFlightView(entry: entry, familyOverride: .accessoryInline)
            .font(.subheadline.weight(.bold))
            .foregroundStyle(.white)
            .lineLimit(1)
        Text("The right-hand small widget shows what you see with no upcoming flights.")
            .font(.footnote).foregroundStyle(.white.opacity(0.8)).multilineTextAlignment(.center)
    }

    @ViewBuilder
    private func large(_ entry: FlightEntry) -> some View {
        caption("Home Screen · large")
        widgetBox(entry.upcoming.first, width: 362, height: 382) { UpcomingView(entry: entry) }
        caption("Empty")
        widgetBox(width: 362, height: 160) { UpcomingView(entry: FlightEntry(date: .now, flight: nil, upcoming: [])) }
    }

    @ViewBuilder
    private func activity(_ f: Flight) -> some View {
        caption("Dynamic Island · compact")
        HStack {
            IslandCompactLeading(f: f)
            Spacer(minLength: 110)
            IslandCompactTrailing(f: f)
        }
        .padding(.horizontal, 16)
        .frame(width: 280, height: 37)
        .background(.black, in: .capsule)
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)

        caption("Dynamic Island · expanded (press and hold)")
        VStack(spacing: 10) {
            HStack(alignment: .top) {
                IslandLeading(f: f)
                Spacer()
                IslandCenter(f: f).padding(.top, 4)
                Spacer()
                IslandTrailing(f: f)
            }
            IslandBottom(f: f)
        }
        .padding(18)
        .frame(width: 362)
        .background(.black, in: .rect(cornerRadius: 44, style: .continuous))
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)

        caption("Dynamic Island · minimal (with another activity)")
        HStack(spacing: 10) {
            Capsule().fill(.black).frame(width: 200, height: 37)
            IslandMinimal(f: f).frame(width: 37, height: 37).background(.black, in: .circle)
        }
        .environment(\.colorScheme, .dark)

        caption("Lock Screen")
        LiveLockScreenView(f: f)
            .padding(16)
            .frame(width: 362)
            .background { SkyBackground(f) }
            .clipShape(.rect(cornerRadius: 24, style: .continuous))
    }

    // MARK: Helpers

    private var wallpaper: some View {
        LinearGradient(colors: [Color(hex: "#3A4E8C"), Color(hex: "#7C5CBF"), Color(hex: "#E08A6B")],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    private func caption(_ text: String) -> some View {
        Text(text.uppercased())
            .font(.caption.weight(.bold)).kerning(0.8)
            .foregroundStyle(.white.opacity(0.85))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 6)
    }

    private func widgetBox<V: View>(_ f: Flight? = nil, width: CGFloat, height: CGFloat, @ViewBuilder _ content: () -> V) -> some View {
        content()
            .padding(16)
            .frame(width: width, height: height, alignment: .topLeading)
            .background { SkyBackground(f) }
            .clipShape(.rect(cornerRadius: 24, style: .continuous))
    }

    /// A QF 11 at the chosen stage, with gate and baggage details filled in.
    private func sample(_ stage: Stage) -> Flight {
        let syd = Airports.find("SYD")!, lax = Airports.find("LAX")!
        let now = Date.now
        let block = Demo.blockTime(syd, lax)
        let dep: Date = switch stage {
        case .scheduled: now.addingTimeInterval(5 * 3600)
        case .boarding: now.addingTimeInterval(25 * 60)
        case .inAir: now.addingTimeInterval(-5 * 3600)
        case .landed: now.addingTimeInterval(-block - 12 * 60)
        }
        var f = Demo.build("QF", "11", syd, lax, dep: dep)
        f.depEst = dep; f.arrEst = f.arrSched
        f.depTerminal = "1"; f.depGate = "35"; f.seat = "54A"
        f.arrTerminal = "B"; f.arrGate = "154"; f.baggage = "6"
        if stage == .inAir || stage == .landed { f.depActual = dep }
        if stage == .landed { f.arrActual = f.arrSched }
        return f
    }

    private func upcoming(first: Flight) -> [Flight] {
        let mel = Airports.find("MEL")!, syd = Airports.find("SYD")!, akl = Airports.find("AKL")!
        return [first,
                Demo.build("VA", "815", syd, mel, dep: .now.addingTimeInterval(52 * 3600)),
                Demo.build("NZ", "124", mel, akl, dep: .now.addingTimeInterval(8 * 86400))]
    }
}
