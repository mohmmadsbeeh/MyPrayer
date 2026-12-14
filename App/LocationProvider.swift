import CoreLocation
import Foundation

@Observable
final class LocationProvider: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    var status: CLAuthorizationStatus
    var lastLocation: CLLocation?
    var isLocating = false
    var failed = false
    var onUpdate: ((CLLocation) -> Void)?

    override init() {
        status = manager.authorizationStatus
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    }

    var isDenied: Bool { status == .denied || status == .restricted }

    func request() {
        if status == .notDetermined {
            manager.requestWhenInUseAuthorization()
        } else if !isDenied {
            isLocating = true
            failed = false
            manager.requestLocation()
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        status = manager.authorizationStatus
        if status == .authorizedWhenInUse || status == .authorizedAlways {
            isLocating = true
            manager.requestLocation()
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        isLocating = false
        guard let loc = locations.last else { return }
        lastLocation = loc
        onUpdate?(loc)
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        isLocating = false
        failed = true
    }
}
