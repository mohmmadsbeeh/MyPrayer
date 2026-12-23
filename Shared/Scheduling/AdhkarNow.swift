import Foundation

/// أي أذكار وقتها الآن
struct AdhkarNow: Equatable {
    enum Session: String { case morning, evening, sleep, wake, after }

    let session: Session
    /// اليوم الذي تُحسب له: أذكار النوم بعد منتصف الليل لليلة السابقة
    let day: String
    /// أذكار بعد الصلاة تُحسب لكل صلاة وحدها
    let key: String

    init(_ session: Session, day: String, salah: Salah? = nil) {
        self.session = session
        self.day = day
        key = session == .after ? "after.\(salah?.rawValue ?? "")" : session.rawValue
    }

    /// ليلة النوم: حتى الخامسة صباحاً هي ليلة الأمس
    static func night(_ date: Date) -> String { DayKey.of(date.addingTimeInterval(-5 * 3600)) }

    /// مدة بقاء «أذكار بعد الصلاة» في البطاقة بعد الأذان
    static let afterWindow: TimeInterval = 75 * 60

    static func at(_ now: Date, settings: AppSettings, log: PrayerLog, state: AdhkarState) -> AdhkarNow {
        let day = DayKey.of(now)
        guard let t = PrayerTimesService.times(on: now, settings: settings) else {
            // بلا موقع: بالساعة
            switch DayKey.minute(of: now) / 60 {
            case 4..<12: return .init(.morning, day: day)
            case 15..<20: return .init(.evening, day: day)
            case 12..<15: return .init(.after, day: day, salah: .dhuhr)
            default: return .init(.sleep, day: night(now))
            }
        }
        if let s = Salah.allCases.last(where: { t.time($0) <= now }), log.prayed(s, day: day) != nil,
           now.timeIntervalSince(t.time(s)) < afterWindow {
            let after = AdhkarNow(.after, day: day, salah: s)
            if !state.isDone(after.key, day: day) { return after }
        }
        if now < t.time(.fajr) { return .init(.sleep, day: night(now)) }
        if now < t.time(.dhuhr) { return .init(.morning, day: day) }
        if now < t.time(.asr) { return .init(.after, day: day, salah: .dhuhr) }
        if now < t.time(.isha) { return .init(.evening, day: day) }
        return .init(.sleep, day: night(now))
    }

    /// جلسة فُتحت باليد من المربعات
    static func opened(_ session: Session, at now: Date, settings: AppSettings) -> AdhkarNow {
        switch session {
        case .sleep: return .init(.sleep, day: night(now))
        case .after: return .init(.after, day: DayKey.of(now), salah: PrayerTimesService.current(at: now, settings: settings))
        default: return .init(session, day: DayKey.of(now))
        }
    }
}
