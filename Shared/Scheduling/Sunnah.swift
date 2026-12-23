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

    // MARK: التذكير

    /// سنن لها وقت تذكير يختاره المستخدم
    static let timed: [Sunnah] = [.qiyam, .duha, .witr]
    static let rawatibKey = "rawatib"

    private var defaultMinute: Int {
        switch self {
        case .qiyam: return 3 * 60 + 30
        case .duha: return 8 * 60 + 30
        default: return 21 * 60 + 30
        }
    }

    /// الدقائق المسموحة للتذكير في يوم معيّن (قيام الليل قبل فجر اليوم نفسه)
    func reminderRange(day: DayTimes) -> ClosedRange<Int> {
        func range(_ a: Int, _ b: Int) -> ClosedRange<Int> { a <= b ? a...b : b...b }
        switch self {
        case .qiyam: return range(0, DayKey.minute(of: day.time(.fajr)) - 10)
        case .duha: return range(DayKey.minute(of: day.sunrise) + 15, DayKey.minute(of: day.time(.dhuhr)) - 10)
        default: return range(DayKey.minute(of: day.time(.isha)), 24 * 60 - 1)
        }
    }

    /// وقت التذكير المختار، مضبوطاً داخل وقت السنّة في هذا اليوم
    func reminderMinute(settings: AppSettings, day: DayTimes) -> Int {
        let r = reminderRange(day: day)
        return min(max(settings.sunnahTimes[rawValue] ?? defaultMinute, r.lowerBound), r.upperBound)
    }

    struct Reminder: Equatable {
        let id: String
        let title: String
        let body: String
        let date: Date
    }

    /// تذكيرات يوم واحد. ما سُجّل من السنن لا يُذكَّر به.
    static func reminders(day: DayTimes, settings: AppSettings, done: [String: Set<String>]) -> [Reminder] {
        guard settings.sunnahReminders else { return [] }
        let key = DayKey.of(day.date)
        let before = DayKey.calendar.date(byAdding: .day, value: -1, to: day.date).map(DayKey.of) ?? key
        var out: [Reminder] = []
        for s in timed where !settings.sunnahOff.contains(s.rawValue) {
            // قيام الليل قبل الفجر يُسجَّل لليلة أمس
            if done[s == .qiyam ? before : key]?.contains(s.rawValue) == true { continue }
            guard let at = DayKey.date(day.date, minute: s.reminderMinute(settings: settings, day: day)) else { continue }
            out.append(Reminder(id: "\(key).\(s.rawValue)", title: s.name(on: day.date), body: s.rakaat(on: day.date), date: at))
        }
        if !settings.sunnahOff.contains(rawatibKey) {
            let friday = isFriday(day.date)
            let rows: [(Sunnah, Date)] = [
                (.beforeFajr, day.time(.fajr).addingTimeInterval(5 * 60)),
                (friday ? .afterDhuhr : .beforeDhuhr, day.time(.dhuhr).addingTimeInterval((friday ? 60 : 10) * 60)),
                (.afterMaghrib, day.time(.maghrib).addingTimeInterval(20 * 60)),
                (.afterIsha, day.time(.isha).addingTimeInterval(25 * 60)),
            ]
            for (s, at) in rows where done[key]?.contains(s.rawValue) != true {
                let body = s == .beforeDhuhr ? String(localized: "أربع ركعات قبل الظهر، وركعتان بعده") : s.rakaat(on: day.date)
                out.append(Reminder(id: "\(key).\(s.rawValue)", title: String(localized: "الراتبة: \(s.name(on: day.date))"), body: body, date: at))
            }
        }
        return out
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
