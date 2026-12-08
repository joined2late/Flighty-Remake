import SwiftUI
import MapKit

/// Apple Maps with great-circle routes, airports and moving planes.
struct FlightMap: View {
    enum Mode { case live, history }

    let flights: [Flight]
    var mode: Mode = .live
    /// How much of the screen the sheet covers, so routes are framed above it.
    var sheetFraction: Double = 0.45
    var onSelect: (String) -> Void = { _ in }

    @State private var position: MapCameraPosition = .automatic
    @State private var satellite = false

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
                      : .standard(elevation: .realistic, pointsOfInterest: .excludingAll))
            .mapControls {
                MapCompass()
                MapScaleView()
            }
        }
        .overlay(alignment: .topTrailing) {
            VStack(spacing: 10) {
                mapButton(satellite ? "map" : "globe.americas.fill") { satellite.toggle() }
                mapButton("location.north.line.fill") { fit(animated: true) }
            }
            .padding(.trailing, 14)
            .padding(.top, 60)
        }
        .onAppear { fit(animated: false) }
        .onChange(of: fitKey) { _, _ in fit(animated: true) }
    }

    @MapContentBuilder
    private func route(_ f: Flight, now: Date) -> some MapContent {
        let dep = CLLocationCoordinate2D(latitude: f.dep.lat, longitude: f.dep.lon)
        let arr = CLLocationCoordinate2D(latitude: f.arr.lat, longitude: f.arr.lon)
        let tone = f.headline(at: now).tone
        let color: Color = tone == .neutral ? .blue : tone.color
        let phase = f.phase(at: now)

        if mode == .history {
            MapPolyline(coordinates: [dep, arr], contourStyle: .geodesic)
                .stroke(.blue.opacity(0.7), lineWidth: 2)
        } else if phase.isAirborne {
            let plane = f.planePosition(at: now)
            MapPolyline(coordinates: [dep, plane.coordinate], contourStyle: .geodesic)
                .stroke(color, style: StrokeStyle(lineWidth: 4, lineCap: .round))
            MapPolyline(coordinates: [plane.coordinate, arr], contourStyle: .geodesic)
                .stroke(.white.opacity(0.8), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, dash: [5, 5]))
            Annotation(f.code, coordinate: plane.coordinate, anchor: .center) {
                Button { onSelect(f.id) } label: {
                    ZStack {
                        Circle().fill(color).frame(width: 30, height: 30)
                            .overlay(Circle().stroke(.white, lineWidth: 2))
                            .shadow(radius: 3)
                        Image(systemName: "airplane")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(.white)
                            .rotationEffect(.degrees(plane.heading - 90))
                    }
                }
            }
            .annotationTitles(.hidden)
        } else {
            MapPolyline(coordinates: [dep, arr], contourStyle: .geodesic)
                .stroke(phase == .landed ? color : Color.white.opacity(0.8),
                        style: StrokeStyle(lineWidth: phase == .landed ? 3.5 : 2.5, lineCap: .round, dash: phase == .landed ? [] : [5, 5]))
        }
        Annotation(f.dep.iata, coordinate: dep) { airportDot }
        Annotation(f.arr.iata, coordinate: arr) { airportDot }
    }

    private var airportDot: some View {
        Circle().fill(.white).frame(width: 10, height: 10)
            .overlay(Circle().stroke(Color.black.opacity(0.5), lineWidth: 2))
    }

    private func mapButton(_ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .medium))
                .frame(width: 44, height: 44)
                .background(.regularMaterial, in: Circle())
        }
        .buttonStyle(.plain)
    }

    /// Frame every route above the sheet. Longitudes are unwrapped so Pacific routes don't span the globe.
    private func fit(animated: Bool) {
        guard !flights.isEmpty else { return }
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
