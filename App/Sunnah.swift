import Foundation

/// السنن التي نتابعها. اختيارية: لا تؤثر على السلسلة ولا تقفل شيئاً.
enum Sunnah: String, CaseIterable, Identifiable {
    case beforeFajr, duha, beforeDhuhr, afterDhuhr, afterMaghrib, afterIsha, qiyam, witr

    var id: String { rawValue }

    /// الرواتب الاثنتا عشرة ركعة (مسلم ٧٢٨)
    var isRatibah: Bool { ![.duha, .qiyam, .witr].contains(self) }

    /// سنن يوم معيّن: الجمعة بلا راتبة قبلية
    static func all(on date: Date) -> [Sunnah] {
        allCases.filter { !($0 == .beforeDhuhr && isFriday(date)) }
    }

    static func isFriday(_ date: Date) -> Bool { DayKey.calendar.component(.weekday, from: date) == 6 }

    func name(on date: Date) -> String {
        switch self {
        case .beforeFajr: return String(localized: "قبل الفجر")
        case .duha: return String(localized: "الضحى")
        case .beforeDhuhr: return String(localized: "قبل الظهر")
        case .afterDhuhr: return Self.isFriday(date) ? String(localized: "بعد الجمعة") : String(localized: "بعد الظهر")
        case .afterMaghrib: return String(localized: "بعد المغرب")
        case .afterIsha: return String(localized: "بعد العشاء")
        case .qiyam: return String(localized: "قيام الليل")
        case .witr: return String(localized: "الوتر")
        }
    }

    func rakaat(on date: Date) -> String {
        switch self {
        case .beforeFajr, .afterMaghrib, .afterIsha: return String(localized: "ركعتان")
        case .beforeDhuhr: return String(localized: "أربع ركعات")
        case .afterDhuhr: return Self.isFriday(date) ? String(localized: "ركعتان أو أربع") : String(localized: "ركعتان")
        case .duha: return String(localized: "من ركعتين إلى ثمان")
        case .qiyam: return String(localized: "ركعتين ركعتين")
        case .witr: return String(localized: "ركعة أو أكثر، وتراً")
        }
    }

    /// وقتها: من ... إلى. سنن الليل تمتد حتى فجر اليوم التالي.
    func window(day: DayTimes, nextFajr: Date) -> DateInterval {
        func span(_ a: Date, _ b: Date) -> DateInterval { DateInterval(start: a, end: max(a, b)) }
        switch self {
        case .beforeFajr: return span(day.time(.fajr), day.sunrise)
        // بعد ارتفاع الشمس بنحو ربع ساعة، حتى قبيل الزوال
        case .duha: return span(day.sunrise.addingTimeInterval(15 * 60), day.time(.dhuhr).addingTimeInterval(-10 * 60))
        case .beforeDhuhr, .afterDhuhr: return span(day.time(.dhuhr), day.time(.asr))
        case .afterMaghrib: return span(day.time(.maghrib), day.time(.isha))
        case .afterIsha, .qiyam, .witr: return span(day.time(.isha), nextFajr)
        }
    }

    /// بداية الثلث الأخير من الليل (المغرب إلى الفجر)
    static func lastThird(day: DayTimes, nextFajr: Date) -> Date {
        nextFajr.addingTimeInterval(-max(0, nextFajr.timeIntervalSince(day.time(.maghrib))) / 3)
    }

    /// اليوم الذي نسجّل له الآن: بعد منتصف الليل وقبل الفجر ما زلنا في ليلة أمس
    static func activeDate(now: Date, settings: AppSettings) -> Date {
        guard let today = PrayerTimesService.times(on: now, settings: settings), now < today.time(.fajr) else { return now }
        return DayKey.calendar.date(byAdding: .day, value: -1, to: now) ?? now
    }
}
