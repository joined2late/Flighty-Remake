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
    @AppStorage("mapSatellite") private var satellite = true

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
                      : .standard(elevation: .realistic, emphasis: .muted, pointsOfInterest: .excludingAll))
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


/// Map across the top of the screen with a frosted glass panel that holds the screen's content.
/// The panel scrolls up over the map; the expand button opens the map full screen.
struct MapScaffold<Content: View>: View {
    let flights: [Flight]
    var mode: FlightMap.Mode = .live
    var mapHeight: CGFloat = 330
    var onSelect: (String) -> Void = { _ in }
    @ViewBuilder var content: () -> Content
    @State private var fullMap = false
    @AppStorage("mapSatellite") private var satellite = true

    private let panelShape = UnevenRoundedRectangle(topLeadingRadius: 36, topTrailingRadius: 36, style: .continuous)

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .top) {
                FlightMap(flights: flights, mode: mode, sheetFraction: Double(1 - mapHeight / max(1, geo.size.height)),
                          showControls: false, onSelect: onSelect)
                    .frame(height: mapHeight + 80)
                    .ignoresSafeArea(edges: .top)

                ScrollView {
                    VStack(spacing: 0) {
                        Color.clear
                            .frame(height: mapHeight - geo.safeAreaInsets.top)
                            .contentShape(.rect)
                            .onTapGesture { fullMap = true }
                            .overlay(alignment: .topTrailing) {
                                // Map controls: one glass capsule with map style and full-screen map.
                                VStack(spacing: 14) {
                                    Button { satellite.toggle() } label: {
                                        Image(systemName: satellite ? "map.fill" : "globe.americas.fill")
                                    }
                                    .accessibilityLabel(satellite ? "Standard map" : "Satellite map")
                                    Button { fullMap = true } label: {
                                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                                    }
                                    .accessibilityLabel("Full-screen map")
                                }
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(.primary)
                                .buttonStyle(.plain)
                                .padding(.vertical, 12)
                                .frame(width: 44)
                                .glassEffect(.regular.interactive(), in: .capsule)
                                .padding(.trailing, 14)
                                .padding(.top, 10)
                                .sensoryFeedback(.selection, trigger: satellite)
                            }

                        VStack(alignment: .leading, spacing: 12) {
                            Capsule().fill(.secondary.opacity(0.35)).frame(width: 38, height: 5)
                                .frame(maxWidth: .infinity)
                                .padding(.top, 8)
                                .padding(.bottom, 4)
                            content()
                        }
                        .padding(.horizontal, 18)
                        // Room for the "now flying" bar and the tab bar.
                        .padding(.bottom, 150)
                        .frame(maxWidth: .infinity, minHeight: geo.size.height - mapHeight + geo.safeAreaInsets.top + geo.safeAreaInsets.bottom + 40,
                               alignment: .top)
                        // Frosted, neutral panel: a solid wash under the glass stops the map's colours tinting it.
                        .background(Color(.systemBackground).opacity(0.82), in: panelShape)
                        .glassEffect(.regular, in: panelShape)
                    }
                }
                .scrollIndicators(.hidden)
                .ignoresSafeArea(edges: .bottom)
            }
        }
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
}
