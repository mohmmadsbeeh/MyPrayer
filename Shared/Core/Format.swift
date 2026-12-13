import CoreLocation
import Foundation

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
