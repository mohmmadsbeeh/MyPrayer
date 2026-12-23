import Foundation

/// ما يخصّ المستخدم في صفحتي «الأذكار» و«تعلّم الصلاة». لا يؤثر على السلسلة.
struct AdhkarState: Codable, Equatable {
    /// ذكر أضافه المستخدم
    struct Custom: Codable, Equatable, Identifiable {
        var id = UUID().uuidString
        var text: String
        var note = ""
        var count = 1
    }

    static let fontSizes = 20.0...36.0
    /// دقائق بعد الفجر أو العصر
    static let offsets = [15, 30, 45, 60, 90]

    /// أرقام الأذكار المحفوظة، الأحدث أولاً
    var favorites: [String] = []
    var custom: [Custom] = []
    /// الأذكار المكتملة: dayKey -> المفاتيح (`AdhkarNow.key`)
    var done: [String: Set<String>] = [:]
    var fontSize = 24.0
    /// تذكير الصباح: دقائق بعد الفجر، والمساء: دقائق بعد العصر، والنوم: دقائق من منتصف الليل
    var morning: Int?
    var evening: Int?
    var sleep: Int?
    /// أين وصل في كل درس: معرّف الدرس -> الخطوة التالية
    var lessons: [String: Int] = [:]

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = AdhkarState()
        func v<T: Decodable>(_ k: CodingKeys, _ def: T) -> T { (try? c.decode(T.self, forKey: k)) ?? def }
        favorites = v(.favorites, d.favorites)
        custom = v(.custom, d.custom)
        done = v(.done, d.done)
        fontSize = v(.fontSize, d.fontSize)
        morning = try? c.decode(Int.self, forKey: .morning)
        evening = try? c.decode(Int.self, forKey: .evening)
        sleep = try? c.decode(Int.self, forKey: .sleep)
        lessons = v(.lessons, d.lessons)
    }

    var hasReminder: Bool { morning != nil || evening != nil || sleep != nil }

    func isDone(_ key: String, day: String) -> Bool { done[day]?.contains(key) == true }

    /// يحفظ آخر شهر فقط
    mutating func finish(_ key: String, day: String) {
        done[day, default: []].insert(key)
        if done.count > 31 { for old in done.keys.sorted().dropLast(31) { done[old] = nil } }
    }

    mutating func toggleFavorite(_ id: String) {
        if let at = favorites.firstIndex(of: id) { favorites.remove(at: at) } else { favorites.insert(id, at: 0) }
    }
}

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
