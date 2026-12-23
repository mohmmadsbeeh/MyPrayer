import Foundation

/// الجمع بين صلاتين في السفر
enum Jam: String, Codable, CaseIterable, Identifiable {
    case none
    /// جمع تقديم: في وقت الأولى
    case early
    /// جمع تأخير: في وقت الثانية
    case late

    var id: String { rawValue }

    var title: String {
        switch self {
        case .none: return String(localized: "بلا جمع")
        case .early: return String(localized: "تقديم")
        case .late: return String(localized: "تأخير")
        }
    }
}

/// وضع السفر: من يوم تشغيله حتى يوم يختاره المستخدم (أو بلا نهاية)
struct Travel: Codable, Equatable {
    var on = false
    /// dayKey لأول يوم وآخر يوم (nil = بلا نهاية)
    var start = ""
    var until: String?
    var dhuhrAsr: Jam = .none
    var maghribIsha: Jam = .none

    /// مفاتيح الأيام yyyy-MM-dd تُقارن كنصوص
    func covers(_ day: String) -> Bool { on && day >= start && (until.map { day <= $0 } ?? true) }
}

extension AppSettings {
    func isTraveling(_ day: String) -> Bool { travel.covers(day) }

    /// الظهر والعصر والعشاء ركعتان في السفر
    func isShortened(_ s: Salah, day: String) -> Bool { isTraveling(day) && [.dhuhr, .asr, .isha].contains(s) }

    /// الصلاتان المجموعتان مع هذه الصلاة، إن وُجد جمع في هذا اليوم
    func jam(_ s: Salah, day: String) -> (first: Salah, second: Salah, mode: Jam)? {
        guard isTraveling(day) else { return nil }
        switch s {
        case .dhuhr, .asr: return travel.dhuhrAsr == .none ? nil : (.dhuhr, .asr, travel.dhuhrAsr)
        case .maghrib, .isha: return travel.maghribIsha == .none ? nil : (.maghrib, .isha, travel.maghribIsha)
        case .fajr: return nil
        }
    }

    /// الصلاة التي تُصلّى في وقتها الصلاتان: عندها القفل، وتسجيلها يسجّل الأخرى
    func jamPartner(of s: Salah, day: String) -> Salah? {
        guard let j = jam(s, day: day) else { return nil }
        let anchor = j.mode == .early ? j.first : j.second
        return s == anchor ? (s == j.first ? j.second : j.first) : nil
    }

    /// مجموعة إلى غيرها: بلا قفل خاص بها
    func isJoinedElsewhere(_ s: Salah, day: String) -> Bool { jam(s, day: day) != nil && jamPartner(of: s, day: day) == nil }

    /// ما يُسجَّل الآن مع الجمع: في التقديم الأولى ما دامت بلا تسجيل، وفي التأخير لا شيء حتى يدخل وقت الثانية
    func checkInTarget(_ current: Salah, day: String, log: PrayerLog) -> Salah? {
        guard let j = jam(current, day: day) else { return current }
        if j.mode == .early, current == j.second, log.prayed(j.first, day: day) == nil, !log.isMissed(j.first, day: day) { return j.first }
        if j.mode == .late, current == j.first { return nil }
        return current
    }

    /// «الظهر والعصر» عند الجمع، وإلا اسم الصلاة
    func checkInName(_ s: Salah, day: String) -> String {
        let date = DayKey.date(day) ?? Date()
        guard jamPartner(of: s, day: day) != nil, let j = jam(s, day: day) else { return s.name(on: date) }
        return String(localized: "\(j.first.name(on: date)) و\(j.second.name(on: date))")
    }
}

extension PrayerLog {
    /// يسجّل الصلاة، ومعها المجموعة إليها إن صُلّيت في وقتها. يعيد الصلاة الأخرى إن سُجّلت.
    @discardableResult
    mutating func mark(_ s: Salah, day: String, at place: PrayedWhere, settings: AppSettings) -> Salah? {
        mark(s, day: day, at: place)
        guard place.onTime, let other = settings.jamPartner(of: s, day: day),
              prayed(other, day: day) == nil, !isMissed(other, day: day) else { return nil }
        mark(other, day: day, at: place)
        return other
    }
}
