import Foundation
import CoreLocation

enum Geo {
    static let earthRadiusKm = 6371.0

    static func distanceKm(_ a: (lat: Double, lon: Double), _ b: (lat: Double, lon: Double)) -> Double {
        let dLat = (b.lat - a.lat) * .pi / 180
        let dLon = (b.lon - a.lon) * .pi / 180
        let h = pow(sin(dLat / 2), 2) + cos(a.lat * .pi / 180) * cos(b.lat * .pi / 180) * pow(sin(dLon / 2), 2)
        return 2 * earthRadiusKm * asin(min(1, sqrt(h)))
    }

    static func distanceKm(_ a: Place, _ b: Place) -> Double {
        distanceKm((a.lat, a.lon), (b.lat, b.lon))
    }

    /// Point a fraction `t` along the great circle from a to b.
    static func interpolate(_ a: Place, _ b: Place, _ t: Double) -> CLLocationCoordinate2D {
        let φ1 = a.lat * .pi / 180, λ1 = a.lon * .pi / 180
        let φ2 = b.lat * .pi / 180, λ2 = b.lon * .pi / 180
        let d = distanceKm(a, b) / earthRadiusKm
        guard d > 0 else { return CLLocationCoordinate2D(latitude: a.lat, longitude: a.lon) }
        let A = sin((1 - t) * d) / sin(d)
        let B = sin(t * d) / sin(d)
        let x = A * cos(φ1) * cos(λ1) + B * cos(φ2) * cos(λ2)
        let y = A * cos(φ1) * sin(λ1) + B * cos(φ2) * sin(λ2)
        let z = A * sin(φ1) + B * sin(φ2)
        return CLLocationCoordinate2D(latitude: atan2(z, sqrt(x * x + y * y)) * 180 / .pi,
                                      longitude: atan2(y, x) * 180 / .pi)
    }

    static func bearing(_ a: CLLocationCoordinate2D, _ b: CLLocationCoordinate2D) -> Double {
        let φ1 = a.latitude * .pi / 180, φ2 = b.latitude * .pi / 180
        let Δλ = (b.longitude - a.longitude) * .pi / 180
        let y = sin(Δλ) * cos(φ2)
        let x = cos(φ1) * sin(φ2) - sin(φ1) * cos(φ2) * cos(Δλ)
        return (atan2(y, x) * 180 / .pi + 360).truncatingRemainder(dividingBy: 360)
    }
}
