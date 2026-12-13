import CoreLocation
import Foundation
import MapKit

struct MosqueResult: Identifiable {
    let id = UUID()
    let name: String
    let coordinate: CLLocationCoordinate2D
    let phone: String?
    let distance: CLLocationDistance
    let mapItem: MKMapItem
}

/// يبحث عن أقرب المساجد عبر خرائط Apple (بدون أي خادم)
@MainActor
@Observable
final class MosqueFinder {
    var results: [MosqueResult] = []
    var isLoading = false
    var errorMessage: String?

    func search(near location: CLLocation) async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        var found: [MosqueResult] = []
        for query in ["مسجد", "mosque", "cami"] {
            let req = MKLocalSearch.Request()
            req.naturalLanguageQuery = query
            req.resultTypes = .pointOfInterest
            req.region = MKCoordinateRegion(center: location.coordinate, latitudinalMeters: 6000, longitudinalMeters: 6000)
            guard let resp = try? await MKLocalSearch(request: req).start() else { continue }
            for item in resp.mapItems {
                let c = item.placemark.coordinate
                let loc = CLLocation(latitude: c.latitude, longitude: c.longitude)
                // تجاهل المكرر (نفس المكان تقريباً)
                if found.contains(where: { CLLocation(latitude: $0.coordinate.latitude, longitude: $0.coordinate.longitude).distance(from: loc) < 40 }) {
                    continue
                }
                found.append(MosqueResult(name: item.name ?? "مسجد",
                                          coordinate: c,
                                          phone: item.phoneNumber,
                                          distance: location.distance(from: loc),
                                          mapItem: item))
            }
        }
        results = Array(found.sorted { $0.distance < $1.distance }.prefix(30))
        if results.isEmpty { errorMessage = "لم نجد مساجد قريبة. تأكد من الاتصال بالإنترنت." }
    }
}

enum Format {
    static let arabic = Locale(identifier: "ar")

    static func time(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = arabic
        f.dateFormat = "h:mm a"
        return f.string(from: d)
    }

    static func distance(_ meters: CLLocationDistance) -> String {
        meters < 1000 ? "\(Int(meters.rounded())) م" : String(format: "%.1f كم", meters / 1000)
    }

    static func hijri(_ d: Date) -> String {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .islamicUmmAlQura)
        f.locale = arabic
        f.dateFormat = "d MMMM yyyy هـ"
        return f.string(from: d)
    }

    static func gregorian(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = arabic
        f.dateFormat = "EEEE، d MMMM"
        return f.string(from: d)
    }
}
