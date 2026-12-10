import Foundation
import MapKit
import Network
import Observation

/// Whether the iPhone has a connection. Screens say so and show what was saved last.
@MainActor @Observable
final class OfflineStatus {
    static let shared = OfflineStatus()
    private(set) var isOffline = UserDefaults.standard.bool(forKey: "offline")   // `-offline YES` for screenshots
    @ObservationIgnored private let monitor = NWPathMonitor()

    private init() {
        guard !isOffline else { return }
        monitor.pathUpdateHandler = { path in
            let off = path.status == .unsatisfied
            Task { @MainActor in OfflineStatus.shared.isOffline = off }
        }
        monitor.start(queue: .global(qos: .utility))
    }
}

/// Country outlines that come with the app (Natural Earth, public domain). Apple Maps can't be downloaded by an app,
/// so these are drawn over it while there's no connection.
enum WorldOutline {
    static let shape: MKMultiPolygon? = {
        struct File: Decodable { let coordinates: [[[[Double]]]] }
        guard let url = Bundle.main.url(forResource: "world", withExtension: "json"),
              let data = try? Data(contentsOf: url), let file = try? JSONDecoder().decode(File.self, from: data) else { return nil }
        func points(_ ring: [[Double]]) -> [CLLocationCoordinate2D] { ring.map { CLLocationCoordinate2D(latitude: $0[1], longitude: $0[0]) } }
        return MKMultiPolygon(file.coordinates.compactMap { rings in
            guard let outer = rings.first.map(points) else { return nil }
            let holes = rings.dropFirst().map { ring -> MKPolygon in let p = points(ring); return MKPolygon(coordinates: p, count: p.count) }
            return MKPolygon(coordinates: outer, count: outer.count, interiorPolygons: holes)
        })
    }()
}
