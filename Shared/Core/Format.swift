import CoreLocation
import Foundation

/// تنسيقات مخزّنة مؤقتاً (إنشاء DateFormatter مكلف) وتتبع لغة التطبيق
enum Format {
    /// لغة واجهة التطبيق الحالية
    static var locale: Locale {
        Locale(identifier: Bundle.main.preferredLocalizations.first ?? "ar")
    }

    static var isRTL: Bool { Locale.Language(identifier: locale.identifier).characterDirection == .rightToLeft }

    private static var cache: [String: DateFormatter] = [:]
    private static let cacheLock = NSLock()

    private static func formatter(_ pattern: String, calendar: Calendar.Identifier = .gregorian, template: Bool = false) -> DateFormatter {
        let key = "\(locale.identifier)|\(calendar)|\(template)|\(pattern)"
        cacheLock.lock(); defer { cacheLock.unlock() }
        if let f = cache[key] { return f }
        let f = DateFormatter()
        f.locale = locale
        f.calendar = Calendar(identifier: calendar)
        if template { f.setLocalizedDateFormatFromTemplate(pattern) } else { f.dateFormat = pattern }
        cache[key] = f
        return f
    }

    static func time(_ d: Date) -> String { formatter("jmm", template: true).string(from: d) }

    /// وقت مختصر بدون ص/م (للأدوات)
    static func shortTime(_ d: Date) -> String { formatter("h:mm").string(from: d) }

    /// دقائق منذ منتصف الليل بنفس أرقام الواجهة
    static func clock(minutes: Int) -> String {
        let cal = DayKey.calendar
        let base = cal.startOfDay(for: Date())
        let d = cal.date(bySettingHour: (minutes / 60) % 24, minute: minutes % 60, second: 0, of: base) ?? base
        return time(d)
    }

    /// «2 س 15 د» بلغة الواجهة
    static func remaining(_ seconds: TimeInterval) -> String {
        let minutes = max(1, Int((seconds / 60).rounded(.up)))
        return Duration.seconds(minutes * 60)
            .formatted(.units(allowed: [.hours, .minutes], width: .abbreviated).locale(locale))
    }

    static func number(_ n: Int) -> String {
        let f = NumberFormatter()
        f.locale = locale
        return f.string(from: NSNumber(value: n)) ?? "\(n)"
    }

    static func distance(_ meters: CLLocationDistance) -> String {
        let m = Measurement(value: meters, unit: UnitLength.meters)
        let f = MeasurementFormatter()
        f.locale = locale
        f.unitOptions = .naturalScale
        f.numberFormatter.maximumFractionDigits = meters < 1000 ? 0 : 1
        return f.string(from: m)
    }

    static func hijri(_ d: Date, adjust: Int = 0) -> String {
        let shifted = Calendar(identifier: .gregorian).date(byAdding: .day, value: adjust, to: d) ?? d
        return formatter("d MMMM y G", calendar: .islamicUmmAlQura, template: true).string(from: shifted)
    }

    static func gregorian(_ d: Date) -> String { formatter("EEEE d MMMM", template: true).string(from: d) }

    /// «الخميس، 24 ديسمبر» مختصراً
    static func shortDate(_ d: Date) -> String { formatter("EEE d MMM", template: true).string(from: d) }

    static func monthYear(_ d: Date) -> String { formatter("MMMM y", template: true).string(from: d) }

    static func weekdayShort(_ d: Date) -> String { formatter("EEE", template: true).string(from: d) }
}
