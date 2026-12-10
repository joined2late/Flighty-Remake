import SwiftUI
import MapKit

/// Apple Maps as a globe you can spin, pinch and tilt, with great-circle routes, airports, moving planes and the rain radar.
struct FlightMap: UIViewRepresentable {
    enum Mode { case live, history }

    let flights: [Flight]
    var mode: Mode = .live
    /// Height at the bottom covered by the sheet, so routes are framed above it.
    var bottomInset: CGFloat = 0
    /// Change it to frame the routes again.
    var refit = 0
    var satellite = false
    var radar = false
    /// Draws country outlines, because Apple Maps may have nothing to show.
    var offline = false
    var onSelect: (String) -> Void = { _ in }

    static let routeBlue = Color(red: 0.25, green: 0.62, blue: 1.0)
    /// Dark enough to stand out on the bright blue sea of the light map.
    static func routeColor(dark: Bool) -> UIColor {
        dark ? UIColor(red: 0.25, green: 0.62, blue: 1, alpha: 1) : UIColor(red: 0.04, green: 0.22, blue: 0.78, alpha: 1)
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView()
        map.delegate = context.coordinator
        map.isRotateEnabled = true
        map.isPitchEnabled = true
        map.showsCompass = false
        return map
    }

    func updateUIView(_ map: MKMapView, context: Context) {
        let c = context.coordinator
        c.onSelect = onSelect
        let look = "\(satellite)\(radar)"
        if c.look != look {
            c.look = look
            c.satellite = satellite
            // Radar tiles only draw on the flat map.
            let elevation: MKMapConfiguration.ElevationStyle = radar ? .flat : .realistic
            if satellite {
                let cfg = MKHybridMapConfiguration(elevationStyle: elevation)
                cfg.pointOfInterestFilter = .excludingAll
                map.preferredConfiguration = cfg
            } else {
                let cfg = MKStandardMapConfiguration(elevationStyle: elevation)
                cfg.pointOfInterestFilter = .excludingAll
                map.preferredConfiguration = cfg
            }
            c.setRadar(radar, on: map)
        }
        c.setOutline(offline, on: map)
        c.draw(flights, mode: mode, on: map)
        let key = flights.map(\.id).joined(separator: ",") + "|\(mode)|\(Int(bottomInset))|\(refit)"
        if c.fitKey != key {
            let first = c.fitKey.isEmpty
            c.fitKey = key
            DispatchQueue.main.async { c.fit(flights, bottomInset: bottomInset, on: map, animated: !first) }
        }
    }

    final class Airport: MKPointAnnotation { var labelled = false; var labelOnLeft = false }
    final class Plane: MKPointAnnotation { var flightId = ""; var heading = 0.0 }
    final class Route: MKGeodesicPolyline { var dashed = false; var thin = false }

    final class Coordinator: NSObject, MKMapViewDelegate {
        var onSelect: (String) -> Void = { _ in }
        var look = "", fitKey = ""
        var satellite = false
        private var drawn = ""
        private var tiles: MKTileOverlay?
        private var radarOn = false

        func draw(_ flights: [Flight], mode: Mode, on map: MKMapView) {
            let now = Date.now
            // Redraw when the flights change, and every half minute so planes move.
            let key = flights.map { $0.id + ($0.live.map { "\($0.lat)" } ?? "") }.joined() + "\(mode)\(Int(now.timeIntervalSince1970 / 30))\(satellite)\(map.traitCollection.userInterfaceStyle.rawValue)"
            guard key != drawn else { return }
            drawn = key
            map.removeOverlays(map.overlays.filter { $0 is Route })
            map.removeAnnotations(map.annotations)
            var seen = Set<String>()
            for f in flights {
                let dep = CLLocationCoordinate2D(latitude: f.dep.lat, longitude: f.dep.lon)
                let arr = CLLocationCoordinate2D(latitude: f.arr.lat, longitude: f.arr.lon)
                for (p, at) in [(f.dep, dep), (f.arr, arr)] where seen.insert(p.iata).inserted {
                    let a = Airport(); a.coordinate = at; a.title = p.iata; a.subtitle = p.city
                    a.labelled = mode == .live && flights.count == 1
                    let east = (f.arr.lon - f.dep.lon + 540).truncatingRemainder(dividingBy: 360) - 180
                    a.labelOnLeft = (p.iata == f.arr.iata) == (east > 0)
                    map.addAnnotation(a)
                }
                if mode == .live, f.phase(at: now).isAirborne {
                    let plane = f.planePosition(at: now)
                    add([dep, plane.coordinate], map)
                    add([plane.coordinate, arr], map, dashed: true)
                    let a = Plane(); a.coordinate = plane.coordinate; a.flightId = f.id; a.heading = plane.heading
                    map.addAnnotation(a)
                } else {
                    add([dep, arr], map, thin: true)
                }
            }
        }

        private func add(_ points: [CLLocationCoordinate2D], _ map: MKMapView, dashed: Bool = false, thin: Bool = false) {
            let r = Route(coordinates: points, count: points.count)
            r.dashed = dashed; r.thin = thin
            map.addOverlay(r, level: .aboveLabels)
        }

        func fit(_ flights: [Flight], bottomInset: CGFloat, on map: MKMapView, animated: Bool) {
            guard map.bounds.height > 0 else {
                // Not laid out yet: try again in a moment.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self, weak map] in if let map { self?.fit(flights, bottomInset: bottomInset, on: map, animated: false) } }
                return
            }
            // Room on the right for the city label and the map buttons.
            let pad = UIEdgeInsets(top: 80, left: 30, bottom: bottomInset + 25, right: 80)
            let rects = flights.map { f -> MKMapRect in
                let a = CLLocationCoordinate2D(latitude: f.dep.lat, longitude: f.dep.lon), b = CLLocationCoordinate2D(latitude: f.arr.lat, longitude: f.arr.lon)
                return MKGeodesicPolyline(coordinates: [a, b], count: 2).boundingMapRect
            }
            if let first = rects.first {
                // Routes over the Pacific reach past the edge of the map. Move each one a whole world left or right
                // so they all sit together, otherwise the frame covers the empty side of the Earth.
                let world = MKMapSize.world.width
                var all = first
                for rect in rects.dropFirst() {
                    let options = [-world, 0, world].map { all.union(rect.offsetBy(dx: $0, dy: 0)) }
                    all = options.min { $0.width < $1.width } ?? all
                }
                map.setVisibleMapRect(all, edgePadding: pad, animated: animated)
            } else {
                // No flights: the user's own part of the world, from their time zone.
                let home = Airports.all.first { $0.tz == TimeZone.current.identifier } ?? Airports.find("SYD")!
                let p = MKMapPoint(CLLocationCoordinate2D(latitude: home.lat, longitude: home.lon)), w = MKMapSize.world.width / 5
                map.setVisibleMapRect(MKMapRect(x: p.x - w / 2, y: p.y - w / 2, width: w, height: w), edgePadding: pad, animated: animated)
            }
        }

        private var outline = false
        func setOutline(_ on: Bool, on map: MKMapView) {
            guard on != outline, let world = WorldOutline.shape else { return }
            outline = on
            if on { map.insertOverlay(world, at: 0, level: .aboveRoads) } else { map.removeOverlay(world) }
        }

        /// Latest RainViewer frame (free, no key).
        func setRadar(_ on: Bool, on map: MKMapView) {
            if let tiles { map.removeOverlay(tiles); self.tiles = nil }
            radarOn = on
            guard on else { return }
            Task { @MainActor in
                struct Maps: Decodable { struct R: Decodable { let past: [F] }; struct F: Decodable { let path: String }; let host: String; let radar: R }
                guard let (data, _) = try? await URLSession.shared.data(from: URL(string: "https://api.rainviewer.com/public/weather-maps.json")!),
                      let m = try? JSONDecoder().decode(Maps.self, from: data), let frame = m.radar.past.last, self.radarOn, self.tiles == nil else { return }
                let t = MKTileOverlay(urlTemplate: "\(m.host)\(frame.path)/256/{z}/{x}/{y}/2/1_1.png")
                t.maximumZ = 7
                t.canReplaceMapContent = false
                self.tiles = t
                map.insertOverlay(t, at: 0, level: .aboveRoads)
            }
        }

        // MARK: Drawing

        func mapView(_ map: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            if let t = overlay as? MKTileOverlay {
                let r = MKTileOverlayRenderer(tileOverlay: t); r.alpha = 0.7
                return r
            }
            if let world = overlay as? MKMultiPolygon {
                let r = MKMultiPolygonRenderer(multiPolygon: world)
                let dark = satellite || map.traitCollection.userInterfaceStyle == .dark
                r.fillColor = (dark ? UIColor(red: 0.14, green: 0.25, blue: 0.17, alpha: 1) : UIColor(red: 0.75, green: 0.88, blue: 0.54, alpha: 1)).withAlphaComponent(0.55)
                r.strokeColor = UIColor(white: dark ? 0.6 : 0.4, alpha: 0.7)
                r.lineWidth = 0.6
                return r
            }
            let r = MKPolylineRenderer(overlay: overlay)
            let route = overlay as? Route
            r.strokeColor = FlightMap.routeColor(dark: satellite || map.traitCollection.userInterfaceStyle == .dark)
            r.lineWidth = route?.thin == true ? 2.5 : 3.5
            if route?.dashed == true { r.lineDashPattern = [2, 7] }
            r.lineCap = .round
            return r
        }

        func mapView(_ map: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
            if let p = annotation as? Plane {
                let v = map.dequeueReusableAnnotationView(withIdentifier: "plane") ?? MKAnnotationView(annotation: p, reuseIdentifier: "plane")
                v.annotation = p
                v.image = Self.planeImage
                v.layer.shadowOpacity = 0.55; v.layer.shadowRadius = 3; v.layer.shadowOffset = CGSize(width: 0, height: 1)
                v.transform = CGAffineTransform(rotationAngle: (p.heading - 90 - map.camera.heading) * .pi / 180)
                v.displayPriority = .required
                v.zPriority = .max
                return v
            }
            guard let a = annotation as? Airport else { return nil }
            let v = map.dequeueReusableAnnotationView(withIdentifier: "airport") ?? MKAnnotationView(annotation: a, reuseIdentifier: "airport")
            v.annotation = a
            if a.labelled {
                let image = Self.capsule(a.subtitle ?? "", a.title ?? "", left: a.labelOnLeft)
                v.image = image
                v.centerOffset = CGPoint(x: (image.size.width / 2 - 9) * (a.labelOnLeft ? -1 : 1), y: 0)
            } else {
                v.image = Self.dot(a.title ?? "")
                v.centerOffset = CGPoint(x: 0, y: 9)
            }
            v.displayPriority = .required
            return v
        }

        /// White plane as a bitmap: map annotations ignore a symbol's own colour.
        private static let planeImage: UIImage = {
            let symbol = UIImage(systemName: "airplane", withConfiguration: UIImage.SymbolConfiguration(pointSize: 24, weight: .bold))!
                .withTintColor(.white, renderingMode: .alwaysOriginal)
            return UIGraphicsImageRenderer(size: symbol.size).image { _ in symbol.draw(at: .zero) }.withRenderingMode(.alwaysOriginal)
        }()

        /// Blue airport dot with a white ring and its code underneath.
        private static func dot(_ code: String) -> UIImage {
            UIGraphicsImageRenderer(size: CGSize(width: 44, height: 34)).image { ctx in
                let g = ctx.cgContext
                g.setShadow(offset: CGSize(width: 0, height: 0.5), blur: 2, color: UIColor.black.withAlphaComponent(0.5).cgColor)
                UIColor.white.setFill(); g.fillEllipse(in: CGRect(x: 15, y: 1, width: 14, height: 14))
                g.setShadow(offset: .zero, blur: 0)
                UIColor(FlightMap.routeBlue).setFill(); g.fillEllipse(in: CGRect(x: 17.5, y: 3.5, width: 9, height: 9))
                let style: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 11, weight: .bold), .foregroundColor: UIColor.white, .strokeColor: UIColor.black.withAlphaComponent(0.65), .strokeWidth: -3]
                let s = code as NSString, w = s.size(withAttributes: style).width
                s.draw(at: CGPoint(x: 22 - w / 2, y: 17), withAttributes: style)
            }
        }

        /// White airport dot with a blue ring, then a blue "Sydney | SYD" label.
        private static func capsule(_ city: String, _ code: String, left: Bool) -> UIImage {
            let big: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 13, weight: .medium), .foregroundColor: UIColor.white]
            let small: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 11, weight: .semibold), .foregroundColor: UIColor.white]
            let c = city as NSString, k = code as NSString
            let cw = ceil(c.size(withAttributes: big).width) + 14, kw = ceil(k.size(withAttributes: small).width) + 12
            let x0: CGFloat = left ? 0 : 22, dot: CGFloat = left ? cw + kw + 5 : 1
            return UIGraphicsImageRenderer(size: CGSize(width: 22 + cw + kw, height: 24)).image { ctx in
                let g = ctx.cgContext
                UIColor(FlightMap.routeBlue).setFill(); g.fillEllipse(in: CGRect(x: dot, y: 4, width: 16, height: 16))
                UIColor.white.setFill(); g.fillEllipse(in: CGRect(x: dot + 3, y: 7, width: 10, height: 10))
                UIBezierPath(roundedRect: CGRect(x: x0, y: 1, width: cw + kw, height: 22), cornerRadius: 6).addClip()
                UIColor(red: 0.23, green: 0.55, blue: 1, alpha: 1).setFill(); g.fill(CGRect(x: x0, y: 0, width: cw, height: 24))
                UIColor(red: 0.14, green: 0.39, blue: 0.79, alpha: 1).setFill(); g.fill(CGRect(x: x0 + cw, y: 0, width: kw, height: 24))
                c.draw(at: CGPoint(x: x0 + 7, y: 4), withAttributes: big)
                k.draw(at: CGPoint(x: x0 + 6 + cw, y: 5.5), withAttributes: small)
            }
        }

        func mapView(_ map: MKMapView, regionDidChangeAnimated animated: Bool) {
            for case let p as Plane in map.annotations {
                map.view(for: p)?.transform = CGAffineTransform(rotationAngle: (p.heading - 90 - map.camera.heading) * .pi / 180)
            }
        }

        func mapView(_ map: MKMapView, didSelect annotation: MKAnnotation) {
            map.deselectAnnotation(annotation, animated: false)
            if let p = annotation as? Plane { onSelect(p.flightId) }
        }
    }
}

/// The map fills the screen; one white card over it holds the screen's content. Drag the card up for the whole list,
/// down for a big map. Everything above the card is the live map: drag to spin the globe, pinch to zoom.
/// Top-right: map style, rain radar and big map, then Airports (or fit route on a flight page).
struct MapScaffold<Content: View>: View {
    let flights: [Flight]
    var mode: FlightMap.Mode = .live
    var mapHeight: CGFloat = 372
    var fitButton = false
    var onSelect: (String) -> Void = { _ in }
    @ViewBuilder var content: () -> Content

    private enum Stop { case peek, half, full }
    @State private var stop: Stop = .half
    @State private var drag: CGFloat = 0
    @State private var atTop = true
    @State private var showAirports = false
    @State private var refit = 0
    @AppStorage("mapSatelliteV4") private var satellite = false
    @AppStorage("mapRadar") private var radar = false
    @EnvironmentObject private var store: FlightStore
    @Environment(\.colorScheme) private var scheme
    private let connection = OfflineStatus.shared

    var body: some View {
        GeometryReader { geo in
            let height = geo.size.height + geo.safeAreaInsets.top + geo.safeAreaInsets.bottom
            let peek = height - 240, full = geo.safeAreaInsets.top + 4
            let rest = stop == .peek ? peek : stop == .half ? mapHeight : full
            let top = min(peek + 30, max(full, rest + drag))
            ZStack(alignment: .top) {
                TimelineView(.periodic(from: .now, by: 30)) { _ in
                    FlightMap(flights: flights, mode: mode, bottomInset: 50,
                              refit: refit, satellite: satellite, radar: radar, offline: connection.isOffline, onSelect: onSelect)
                }
                // Only as tall as the part you can see, so a whole long-haul route fits above the card.
                .frame(height: (stop == .peek ? peek : mapHeight) + 50)
                controls
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.top, geo.safeAreaInsets.top + 10)
                    .opacity(stop == .full ? 0 : 1)
                if connection.isOffline, stop != .full {
                    Label("Offline. Showing saved flights.", systemImage: "wifi.slash")
                        .font(.footnote.weight(.semibold))
                        .padding(.horizontal, 13).padding(.vertical, 8)
                        .glassEffect(.regular, in: .capsule)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.leading, 14).padding(.top, geo.safeAreaInsets.top + 14)
                }
                if radar, !connection.isOffline, stop != .full {
                    legend.padding(.top, top - 44)
                }
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) { content() }
                        .padding(.horizontal, 20)
                        .padding(.top, 20)
                        .padding(.bottom, 130)   // room for the tab bar
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                }
                .scrollIndicators(.hidden)
                .scrollDisabled(stop != .full)
                .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top <= 1 } action: { _, v in atTop = v }
                .frame(height: max(0, height - top))
                .background(Color(.systemBackground))
                .clipShape(.rect(topLeadingRadius: 38, topTrailingRadius: 38, style: .continuous))
                .shadow(color: .black.opacity(0.12), radius: 14, y: -2)
                .padding(.horizontal, stop == .full ? 0 : 8)
                .gesture(SheetPan(
                    canBegin: { v in stop == .full ? (atTop && v > 0) : true },
                    changed: { drag = $0 },
                    ended: { move, velocity in
                        let goal = rest + move + velocity * 0.18
                        let next: Stop = goal < (full + mapHeight) / 2 ? .full : goal > (mapHeight + peek) / 2 ? .peek : .half
                        withAnimation(.snappy(duration: 0.32)) { stop = next; drag = 0 }
                    }))
                .offset(y: top)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(scheme == .dark ? Color(red: 0.02, green: 0.07, blue: 0.2) : Color(red: 0.03, green: 0.6, blue: 0.96))
            .ignoresSafeArea()
        }
        .sheet(isPresented: $showAirports) { AirportsListSheet().environmentObject(store).presentationDetents([.medium, .large]) }
    }

    private var controls: some View {
        VStack(spacing: 10) {
            VStack(spacing: 4) {
                button(satellite ? "map" : "globe.americas", satellite ? "Standard map" : "Satellite map") { satellite.toggle() }
                button(radar ? "cloud.rain.fill" : "cloud", radar ? "Hide rain radar" : "Show rain radar") { radar.toggle() }
                button(stop == .peek ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right", stop == .peek ? "Show the list" : "Bigger map") {
                    withAnimation(.snappy) { stop = stop == .peek ? .half : .peek }
                }
                if fitButton { button("location.north.line", "Fit route") { refit += 1 } }
            }
            .padding(.vertical, 2)
            .glassEffect(.regular.tint(.blue.opacity(0.45)).interactive(), in: .capsule)
            if !fitButton {
                button("building.columns", "Airports") { showAirports = true }
                    .glassEffect(.regular.tint(.blue.opacity(0.45)).interactive(), in: .circle)
            }
        }
        .font(.system(size: 18, weight: .medium))
        .foregroundStyle(.primary)
        .buttonStyle(.plain)
        .padding(.trailing, 14)
        .sensoryFeedback(.selection, trigger: satellite)
    }

    private func button(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol).frame(width: 44, height: 44).contentShape(.rect) }.accessibilityLabel(label)
    }

    private var legend: some View {
        HStack(spacing: 5) {
            Text("Rain")
            ForEach(["#7ed957", "#f5d000", "#ff9500", "#ff3b30"], id: \.self) { Circle().fill(Color(hex: $0)).frame(width: 9, height: 9) }
            Text("RainViewer").foregroundStyle(.secondary)
        }
        .font(.caption2.weight(.semibold))
        .padding(.horizontal, 12).padding(.vertical, 7)
        .glassEffect(.regular, in: .capsule)
    }
}

/// Vertical drags that move the card. Scrolling inside the card waits until this says no.
private struct SheetPan: UIGestureRecognizerRepresentable {
    let canBegin: (CGFloat) -> Bool
    let changed: (CGFloat) -> Void
    let ended: (CGFloat, CGFloat) -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let g = UIPanGestureRecognizer()
        g.delegate = context.coordinator
        context.coordinator.canBegin = canBegin
        return g
    }

    func updateUIGestureRecognizer(_ g: UIPanGestureRecognizer, context: Context) { context.coordinator.canBegin = canBegin }

    func handleUIGestureRecognizerAction(_ g: UIPanGestureRecognizer, context: Context) {
        // Measured in the window, because the card itself moves under the finger.
        let y = g.translation(in: nil).y
        switch g.state {
        case .changed: changed(y)
        case .ended, .cancelled, .failed: ended(y, g.velocity(in: nil).y)
        default: break
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var canBegin: (CGFloat) -> Bool = { _ in true }
        func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
            guard let pan = g as? UIPanGestureRecognizer else { return false }
            let v = pan.velocity(in: nil)
            return abs(v.y) > abs(v.x) && canBegin(v.y)
        }
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
            other is UIPanGestureRecognizer && other.view is UIScrollView
        }
    }
}

/// What the profile menu can open (handled by RootView).
enum ProfileAction { case friends, log, settings, refresh }
struct OpenProfileKey: EnvironmentKey { static let defaultValue: (ProfileAction) -> Void = { _ in } }
extension EnvironmentValues {
    var openProfile: (ProfileAction) -> Void {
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
    @AppStorage("userName") private var userName = ""

    var body: some View {
        HStack(spacing: 8) {
            Text(title).font(.largeTitle.weight(.bold)).lineLimit(1).minimumScaleFactor(0.7)
            Spacer(minLength: 8)
            extra()
            ShareLink(item: shareText) {
                Image(systemName: "square.and.arrow.up").font(.system(size: 17, weight: .medium)).frame(width: 30, height: 30)
            }
            .buttonStyle(.glass).buttonBorderShape(.circle)
            Menu {
                Section(userName.isEmpty ? "Window Seat" : userName) {
                    Button { openProfile(.friends) } label: { Label("Manage Friends", systemImage: "person.2") }
                    Button { openProfile(.log) } label: { Label("My Flight Log", systemImage: "book.closed") }
                    Button { openProfile(.refresh) } label: { Label("Refresh Flights", systemImage: "arrow.clockwise") }
                    Button { openProfile(.settings) } label: { Label("Settings", systemImage: "gearshape") }
                }
            } label: {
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
    @State private var region = "All"
    @State private var query = ""
    @State private var found: [Place] = []

    private func airportRow(_ p: Place) -> some View {
        Button { open = p } label: {
            HStack(spacing: 14) {
                Text(p.iata).font(.headline).frame(width: 48, alignment: .leading)
                VStack(alignment: .leading, spacing: 1) {
                    Text(p.name)
                    Text("\(p.city) • \(Fmt.time(.now, p.timeZone))").font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
                if store.isFavourite(p.iata) { Image(systemName: "star.fill").foregroundStyle(.yellow).font(.footnote) }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    /// Region from the country, or from the time zone for airports whose country isn't known.
    private func regionOf(_ p: Place) -> String {
        if let r = Countries.region(Countries.code(p)) { return r }
        switch p.tz.split(separator: "/").first {
        case "Europe", "Atlantic": return "Europe"
        case "Africa": return "Africa"
        case "America": return p.lat > 24.5 ? "N. America" : p.lat > 7 ? "C. America" : "S. America"
        case "Australia", "Pacific": return "Oceania"
        default: return "Asia"
        }
    }

    var body: some View {
        let active = store.flights.filter { $0.isActive() }
        var rows: [(Place, Int, Int)] = []
        for f in active {
            for (p, d) in [(f.dep, f.depDelay), (f.arr, f.arrDelay)] {
                if let i = rows.firstIndex(where: { $0.0.iata == p.iata }) { rows[i].1 += 1; rows[i].2 = max(rows[i].2, d) }
                else { rows.append((p, 1, d)) }
            }
        }
        let regions = ["All"] + Countries.regions
        let shown = rows.filter { region == "All" || regionOf($0.0) == region }
        return NavigationStack {
            List {
                if !query.isEmpty {
                    Section("Results") {
                        ForEach(found, id: \.iata) { airportRow($0) }
                        if found.isEmpty { Text("No airports match.").foregroundStyle(.secondary) }
                    }
                } else {
                Section {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(regions, id: \.self) { r in
                                Button { region = r } label: {
                                    Text(r).font(.subheadline).padding(.horizontal, 14).frame(height: 36)
                                        .foregroundStyle(region == r ? Color.primary : Color.secondary)
                                        .overlay(Capsule().stroke(Color.primary.opacity(region == r ? 0.3 : 0.08)))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 20).padding(.vertical, 2)
                    }
                    .listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
                }
                let stars = store.favourites.filter { region == "All" || regionOf($0) == region }
                Section {
                    ForEach(stars, id: \.iata) { airportRow($0) }
                        .onDelete { store.removeFavourites(Set($0.map { stars[$0].iata })) }
                    if stars.isEmpty { Text("Search for an airport, then tap its star to keep it here.").font(.subheadline).foregroundStyle(.secondary) }
                } header: { Text("Favourites") }
                if shown.isEmpty {
                    Text(rows.isEmpty ? "Airports from your upcoming flights appear here." : "None of your airports are in this region.").foregroundStyle(.secondary)
                }
                Section {
                    ForEach(shown, id: \.0.iata) { row in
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
                    Text("Tap an airport for its delays over the last two hours, from AeroDataBox.")
                }
                }
            }
            .searchable(text: $query, prompt: "City, airport or code")
            .task(id: query) {
                try? await Task.sleep(for: .milliseconds(200))
                if !Task.isCancelled { found = await AirportDirectory.search(query, max: 12) }
            }
            .navigationTitle("Airports")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close", systemImage: "xmark") { dismiss() } } }
            .sheet(item: $open) { AirportSheet(place: $0).environmentObject(store) }
        }
    }
}
