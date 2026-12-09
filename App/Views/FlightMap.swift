import SwiftUI
import MapKit

/// Apple Maps with great-circle routes, airports and moving planes.
struct FlightMap: View {
    enum Mode { case live, history }

    let flights: [Flight]
    var mode: Mode = .live
    /// How much of the screen the sheet covers, so routes are framed above it.
    var sheetFraction: Double = 0.45
    var showControls = true
    var onSelect: (String) -> Void = { _ in }

    @State private var position: MapCameraPosition = .automatic
    /// Satellite or standard map, shared by every map and kept between launches.
    @AppStorage("mapSatelliteV3") private var satellite = false

    private var fitKey: String { flights.map(\.id).joined(separator: ",") + "\(mode)\(sheetFraction)" }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            Map(position: $position) {
                ForEach(flights) { f in
                    route(f, now: context.date)
                }
            }
            .mapStyle(satellite
                      ? .hybrid(elevation: .realistic, pointsOfInterest: .excludingAll)
                      : .standard(elevation: .realistic, emphasis: .automatic, pointsOfInterest: .excludingAll))
            .mapControls {
                MapCompass()
                MapScaleView()
            }
        }
        .overlay(alignment: .topTrailing) {
            if showControls {
            GlassEffectContainer(spacing: 10) {
            VStack(spacing: 10) {
                mapButton(satellite ? "map" : "globe.americas.fill") { satellite.toggle() }
                mapButton("location.north.line.fill") { fit(animated: true) }
            }
            }
            .padding(.trailing, 14)
            .padding(.top, 60)
            }
        }
        .onAppear { fit(animated: false) }
        .onChange(of: fitKey) { _, _ in fit(animated: true) }
    }

    @MapContentBuilder
    private func route(_ f: Flight, now: Date) -> some MapContent {
        let dep = CLLocationCoordinate2D(latitude: f.dep.lat, longitude: f.dep.lon)
        let arr = CLLocationCoordinate2D(latitude: f.arr.lat, longitude: f.arr.lon)
        let phase = f.phase(at: now)

        if mode == .history {
            MapPolyline(coordinates: [dep, arr], contourStyle: .geodesic)
                .stroke(Self.routeBlue.opacity(0.85), lineWidth: 2)
        } else if phase.isAirborne {
            let plane = f.planePosition(at: now)
            MapPolyline(coordinates: [dep, plane.coordinate], contourStyle: .geodesic)
                .stroke(Self.routeBlue, style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
            MapPolyline(coordinates: [plane.coordinate, arr], contourStyle: .geodesic)
                .stroke(.white.opacity(0.8), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, dash: [5, 5]))
            Annotation(f.code, coordinate: plane.coordinate, anchor: .center) {
                Button { onSelect(f.id) } label: {
                    Image(systemName: "airplane")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.55), radius: 3, y: 1)
                        .rotationEffect(.degrees(plane.heading - 90))
                        .frame(width: 36, height: 36)
                        .contentShape(.rect)
                }
            }
            .annotationTitles(.hidden)
        } else {
            MapPolyline(coordinates: [dep, arr], contourStyle: .geodesic)
                .stroke(phase == .landed ? Self.routeBlue : Color.white.opacity(0.85),
                        style: StrokeStyle(lineWidth: phase == .landed ? 3.5 : 2.5, lineCap: .round, dash: phase == .landed ? [] : [5, 5]))
        }
        Annotation(f.dep.iata, coordinate: dep) { airportDot }
        Annotation(f.arr.iata, coordinate: arr) { airportDot }
    }

    static let routeBlue = Color(red: 0.25, green: 0.62, blue: 1.0)

    /// Blue airport dot with a white ring.
    private var airportDot: some View {
        Circle().fill(Self.routeBlue).frame(width: 9, height: 9)
            .padding(2.5)
            .background(.white, in: Circle())
            .shadow(color: .black.opacity(0.35), radius: 2)
    }

    private func mapButton(_ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .medium))
                .frame(width: 30, height: 30)
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
    }

    /// Frame every route above the sheet. Longitudes are unwrapped so Pacific routes don't span the globe.
    private func fit(animated: Bool) {
        guard !flights.isEmpty else {
            // No flights: show the user's own part of the world (from their time zone), else Australia.
            let home = Airports.all.first { $0.tz == TimeZone.current.identifier } ?? Airports.find("SYD")!
            let span = 40.0
            let center = CLLocationCoordinate2D(latitude: max(-80, min(80, home.lat - span * sheetFraction * 0.9)), longitude: home.lon)
            let region = MKCoordinateRegion(center: center, span: MKCoordinateSpan(latitudeDelta: span / max(0.2, 1 - sheetFraction), longitudeDelta: span))
            if animated { withAnimation(.easeInOut(duration: 0.8)) { position = .region(region) } } else { position = .region(region) }
            return
        }
        var lats: [Double] = [], lons: [Double] = []
        var ref: Double?
        for f in flights {
            for i in 0...16 {
                let p = Geo.interpolate(f.dep, f.arr, Double(i) / 16)
                var lon = p.longitude
                if let r = ref {
                    while lon - r > 180 { lon -= 360 }
                    while lon - r < -180 { lon += 360 }
                } else { ref = lon }
                lats.append(p.latitude); lons.append(lon)
            }
        }
        guard let minLat = lats.min(), let maxLat = lats.max(), let minLon = lons.min(), let maxLon = lons.max() else { return }
        let latSpan = max(1.5, (maxLat - minLat) * 1.5)
        let lonSpan = min(360, max(1.5, (maxLon - minLon) * 1.4))
        // Push the centre down so the routes sit in the visible part above the sheet.
        let totalLat = min(170, latSpan / max(0.15, 1 - sheetFraction))
        var centerLat = (minLat + maxLat) / 2 - (totalLat - latSpan) / 2
        centerLat = max(-80, min(80, centerLat))
        var centerLon = (minLon + maxLon) / 2
        while centerLon > 180 { centerLon -= 360 }
        while centerLon < -180 { centerLon += 360 }
        let region = MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: centerLat, longitude: centerLon),
                                        span: MKCoordinateSpan(latitudeDelta: totalLat, longitudeDelta: lonSpan))
        if animated {
            withAnimation(.easeInOut(duration: 0.8)) { position = .region(region) }
        } else {
            position = .region(region)
        }
    }
}


/// Map behind the screen with one white sheet over it that holds the screen's content.
/// Top-right: a blue glass capsule with map style, then Airports (or fit route on a flight page).
struct MapScaffold<Content: View>: View {
    let flights: [Flight]
    var mode: FlightMap.Mode = .live
    var mapHeight: CGFloat = 372
    var fitButton = false
    var onSelect: (String) -> Void = { _ in }
    @ViewBuilder var content: () -> Content
    @State private var fullMap = false
    @State private var showAirports = false
    @State private var refit = 0
    @AppStorage("mapSatelliteV3") private var satellite = false
    @EnvironmentObject private var store: FlightStore

    private let panelShape = RoundedRectangle(cornerRadius: 38, style: .continuous)

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .top) {
                FlightMap(flights: flights, mode: mode, sheetFraction: Double(1 - mapHeight / max(1, geo.size.height)),
                          showControls: false, onSelect: onSelect)
                    .id(refit)
                    .frame(height: mapHeight + 120)
                    .ignoresSafeArea(edges: .top)

                ScrollView {
                    VStack(spacing: 0) {
                        Color.clear
                            .frame(height: mapHeight - geo.safeAreaInsets.top)
                            .contentShape(.rect)
                            .onTapGesture { fullMap = true }
                            .overlay(alignment: .topTrailing) { controls }

                        VStack(alignment: .leading, spacing: 12) {
                            content()
                        }
                        .padding(.horizontal, 20)
                        .padding(.top, 20)
                        // Room for the tab bar.
                        .padding(.bottom, 130)
                        .frame(maxWidth: .infinity, minHeight: geo.size.height - mapHeight + geo.safeAreaInsets.top + geo.safeAreaInsets.bottom + 40,
                               alignment: .top)
                        .background(Color(.systemBackground), in: panelShape)
                        .shadow(color: .black.opacity(0.12), radius: 14, y: -2)
                        .padding(.horizontal, 8)
                    }
                }
                .scrollIndicators(.hidden)
                .ignoresSafeArea(edges: .bottom)
            }
        }
        .sheet(isPresented: $showAirports) { AirportsListSheet().environmentObject(store).presentationDetents([.medium, .large]) }
        .fullScreenCover(isPresented: $fullMap) {
            FlightMap(flights: flights, mode: mode, sheetFraction: 0.05, onSelect: { id in fullMap = false; onSelect(id) })
                .ignoresSafeArea()
                .overlay(alignment: .topLeading) {
                    Button { fullMap = false } label: {
                        Image(systemName: "xmark").font(.system(size: 15, weight: .semibold)).frame(width: 30, height: 30)
                    }
                    .buttonStyle(.glass)
                    .buttonBorderShape(.circle)
                    .padding(.leading, 16)
                    .padding(.top, 60)
                }
        }
    }

    private var controls: some View {
        VStack(spacing: 10) {
            VStack(spacing: 4) {
                Button { satellite.toggle() } label: { Image(systemName: satellite ? "map" : "globe.americas").frame(width: 44, height: 44) }
                    .accessibilityLabel(satellite ? "Standard map" : "Satellite map")
                Button { fullMap = true } label: { Image(systemName: "arrow.up.left.and.arrow.down.right").frame(width: 44, height: 44) }
                    .accessibilityLabel("Full-screen map")
                if fitButton {
                    Button { refit += 1 } label: { Image(systemName: "location.north.line").frame(width: 44, height: 44) }
                        .accessibilityLabel("Fit route")
                }
            }
            .padding(.vertical, 2)
            .glassEffect(.regular.tint(.blue.opacity(0.45)).interactive(), in: .capsule)
            if !fitButton {
                Button { showAirports = true } label: { Image(systemName: "building.columns").frame(width: 44, height: 44) }
                    .glassEffect(.regular.tint(.blue.opacity(0.45)).interactive(), in: .circle)
                    .accessibilityLabel("Airports")
            }
        }
        .font(.system(size: 18, weight: .medium))
        .foregroundStyle(.primary)
        .buttonStyle(.plain)
        .padding(.trailing, 14)
        .padding(.top, 10)
        .sensoryFeedback(.selection, trigger: satellite)
    }
}

/// Round button that opens the profile menu (set by RootView).
struct OpenProfileKey: EnvironmentKey { static let defaultValue: () -> Void = {} }
extension EnvironmentValues {
    var openProfile: () -> Void {
        get { self[OpenProfileKey.self] }
        set { self[OpenProfileKey.self] = newValue }
    }
}

/// Big title with share and avatar buttons on the right, as on every tab.
struct SheetHeader<Extra: View>: View {
    let title: String
    var shareText: String = "Window Seat"
    @ViewBuilder var extra: () -> Extra
    @Environment(\.openProfile) private var openProfile

    var body: some View {
        HStack(spacing: 8) {
            Text(title).font(.largeTitle.weight(.bold)).lineLimit(1).minimumScaleFactor(0.7)
            Spacer(minLength: 8)
            extra()
            ShareLink(item: shareText) {
                Image(systemName: "square.and.arrow.up").font(.system(size: 17, weight: .medium)).frame(width: 30, height: 30)
            }
            .buttonStyle(.glass).buttonBorderShape(.circle)
            Button(action: openProfile) {
                Image(systemName: "person.fill").font(.system(size: 18, weight: .semibold)).foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(LinearGradient(colors: [Color(red: 1, green: 0.42, blue: 0.42), Color(red: 0.76, green: 0.09, blue: 0.36)],
                                               startPoint: .topLeading, endPoint: .bottomTrailing), in: .circle)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Profile")
        }
    }
}

extension SheetHeader where Extra == EmptyView {
    init(title: String, shareText: String = "Window Seat") {
        self.init(title: title, shareText: shareText, extra: { EmptyView() })
    }
}

/// Airports from your active flights, with how your flights there are doing.
struct AirportsListSheet: View {
    @EnvironmentObject private var store: FlightStore
    @Environment(\.dismiss) private var dismiss
    @State private var open: Place?

    var body: some View {
        let active = store.flights.filter { $0.isActive() }
        var rows: [(Place, Int, Int)] = []
        for f in active {
            for (p, d) in [(f.dep, f.depDelay), (f.arr, f.arrDelay)] {
                if let i = rows.firstIndex(where: { $0.0.iata == p.iata }) { rows[i].1 += 1; rows[i].2 = max(rows[i].2, d) }
                else { rows.append((p, 1, d)) }
            }
        }
        return NavigationStack {
            List {
                if rows.isEmpty {
                    Text("Airports from your upcoming flights appear here.").foregroundStyle(.secondary)
                }
                Section {
                    ForEach(rows, id: \.0.iata) { row in
                        let (p, n, worst) = row
                        let tone = Tone.forDelay(worst)
                        Button { open = p } label: {
                            HStack(spacing: 16) {
                                VStack(spacing: 6) {
                                    Circle().fill(tone.color).frame(width: 16, height: 16)
                                        .background(Circle().fill(tone.color.opacity(0.22)).frame(width: 40, height: 40))
                                        .frame(width: 40, height: 40)
                                    Text(p.iata).font(.footnote).foregroundStyle(.secondary)
                                }
                                VStack(alignment: .leading, spacing: 6) {
                                    Text(p.name).font(.headline)
                                    if worst >= 15 { Text("Delay on your flight").font(.subheadline).foregroundStyle(tone.color) }
                                    HStack {
                                        KV("YOUR FLIGHTS", "\(n)")
                                        KV("WORST DELAY", worst >= 2 ? "\(worst)m" : "0m")
                                        KV("LOCAL TIME", Fmt.time(.now, p.timeZone))
                                    }
                                }
                            }
                        }
                        .buttonStyle(.plain)
                    }
                } header: {
                    Text("For You")
                } footer: {
                    Text("Airport-wide delay numbers need a paid data feed, so this shows your own flights at each airport.")
                }
            }
            .navigationTitle("Airports")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close", systemImage: "xmark") { dismiss() } } }
            .sheet(item: $open) { AirportSheet(place: $0).environmentObject(store) }
        }
    }
}
