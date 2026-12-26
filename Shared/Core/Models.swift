import Foundation

// MARK: - App Group

/// المساحة المشتركة بين التطبيق والإضافات.
/// أدوات التوقيع (مثل ESign) قد توقّع التطبيق بمجموعة أخرى موجودة في ملف التعريف، أو بلا مجموعة؛
/// لذلك نأخذ أول مجموعة تعمل فعلاً، وإن لم توجد ينوب عنها `KeychainMirror`.
enum AppGroup {
    static let configuredID: String =
        (Bundle.main.object(forInfoDictionaryKey: "AppGroupID") as? String) ?? "group.com.myprayer.shared"

    /// المجموعة التي تعمل على هذا التوقيع (أو المكتوبة في المشروع إن لم تعمل أي مجموعة)
    static let id: String = ([configuredID] + SigningProfile.appGroups).first { folder($0) != nil } ?? configuredID
    static let container: URL? = folder(id)
    /// هل المساحة مشتركة فعلاً؟
    static var isShared: Bool { container != nil }
    static let defaults: UserDefaults = UserDefaults(suiteName: id) ?? .standard

    /// التطبيق نفسه (لا إضافة)
    static let isApp = Bundle.main.bundleURL.pathExtension != "appex"

    private static func folder(_ id: String) -> URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: id)
    }

    /// مجلد الأصوات: iOS يبحث عن أصوات الإشعارات في المجموعة وفي مجلد التطبيق نفسه
    static var soundsFolder: URL? { directory("Library/Sounds") }

    /// مجلد في المجموعة، أو في مساحة التطبيق إن لم تعمل المجموعة
    static func directory(_ path: String) -> URL? {
        let base = container ?? URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true)
        let url = base.appendingPathComponent(path, isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
            return url
        } catch {
            return nil
        }
    }
}

/// مجموعات التطبيقات المسموحة في ملف التعريف الذي وُقّع به التطبيق
enum SigningProfile {
    static let appGroups: [String] = {
        let bundle = Bundle.main.bundleURL
        var places = [bundle]
        if bundle.pathExtension == "appex" {
            places.append(bundle.deletingLastPathComponent().deletingLastPathComponent())
        }
        var found: [String] = []
        for place in places {
            guard let data = try? Data(contentsOf: place.appendingPathComponent("embedded.mobileprovision")) else { continue }
            for g in groups(in: data) where !found.contains(g) { found.append(g) }
        }
        return found.sorted()
    }()

    /// الملف موقّع (CMS) وبداخله plist كنص عادي
    static func groups(in data: Data) -> [String] {
        entitlements(in: data)?["com.apple.security.application-groups"] as? [String] ?? []
    }

    /// الصلاحيات المسموحة في ملف تعريف
    static func entitlements(in data: Data) -> [String: Any]? {
        guard let start = data.range(of: Data("<?xml".utf8)),
              let end = data.range(of: Data("</plist>".utf8), in: start.lowerBound..<data.endIndex),
              let plist = try? PropertyListSerialization.propertyList(
                from: data.subdata(in: start.lowerBound..<end.upperBound), format: nil) as? [String: Any],
              let ents = plist["Entitlements"] as? [String: Any] else { return nil }
        return ents
    }
}

// MARK: - Salah

enum Salah: String, CaseIterable, Codable, Identifiable, Hashable {
    case fajr, dhuhr, asr, maghrib, isha

    var id: String { rawValue }

    var name: String {
        switch self {
        case .fajr: return String(localized: "الفجر")
        case .dhuhr: return String(localized: "الظهر")
        case .asr: return String(localized: "العصر")
        case .maghrib: return String(localized: "المغرب")
        case .isha: return String(localized: "العشاء")
        }
    }

    /// يعرض "الجمعة" بدل "الظهر" يوم الجمعة
    func name(on date: Date) -> String {
        if self == .dhuhr, Calendar(identifier: .gregorian).component(.weekday, from: date) == 6 {
            return String(localized: "الجمعة")
        }
        return name
    }

    var symbol: String {
        switch self {
        case .fajr: return "sun.haze.fill"
        case .dhuhr: return "sun.max.fill"
        case .asr: return "sun.min.fill"
        case .maghrib: return "sunset.fill"
        case .isha: return "moon.stars.fill"
        }
    }

    var defaultIqamaOffset: Int {
        switch self {
        case .fajr: return 20
        case .dhuhr: return 15
        case .asr: return 15
        case .maghrib: return 7
        case .isha: return 15
        }
    }
}

// MARK: - Settings enums

enum CalcMethod: String, Codable, CaseIterable, Identifiable {
    case turkey, ummAlQura, muslimWorldLeague, egyptian, karachi, dubai,
         kuwait, qatar, singapore, northAmerica, moonsightingCommittee, tehran

    var id: String { rawValue }

    var name: String {
        switch self {
        case .turkey: return String(localized: "رئاسة الشؤون الدينية التركية")
        case .ummAlQura: return String(localized: "أم القرى (مكة)")
        case .muslimWorldLeague: return String(localized: "رابطة العالم الإسلامي")
        case .egyptian: return String(localized: "الهيئة المصرية العامة للمساحة")
        case .karachi: return String(localized: "جامعة العلوم الإسلامية، كراتشي")
        case .dubai: return String(localized: "دبي")
        case .kuwait: return String(localized: "الكويت")
        case .qatar: return String(localized: "قطر")
        case .singapore: return String(localized: "سنغافورة")
        case .northAmerica: return String(localized: "أمريكا الشمالية (ISNA)")
        case .moonsightingCommittee: return String(localized: "لجنة رؤية الهلال")
        case .tehran: return String(localized: "طهران")
        }
    }
}

enum LockTrigger: String, Codable, CaseIterable, Identifiable {
    case adhan, iqama
    var id: String { rawValue }
    var name: String { self == .adhan ? String(localized: "عند الأذان") : String(localized: "عند إقامة مسجدي") }
}

/// قاعدة خطوط العرض العليا (حين لا يغيب الشفق صيفاً)
enum HighLatRule: String, Codable, CaseIterable, Identifiable {
    case automatic, middleOfTheNight, seventhOfTheNight, twilightAngle
    var id: String { rawValue }
    var name: String {
        switch self {
        case .automatic: return String(localized: "تلقائي (حسب الموقع)")
        case .middleOfTheNight: return String(localized: "منتصف الليل")
        case .seventhOfTheNight: return String(localized: "سُبع الليل")
        case .twilightAngle: return String(localized: "زاوية الشفق")
        }
    }
}

// MARK: - Settings

struct AppSettings: Codable, Equatable {
    // الموقع
    var latitude: Double?
    var longitude: Double?
    var placeName: String = ""
    var manualLocation: Bool = false

    // الحساب
    var method: CalcMethod = .turkey
    var hanafiAsr: Bool = false
    var highLatRule: HighLatRule = .automatic
    /// تعديل يدوي لكل أذان بالدقائق (لمطابقة جدول المسجد)
    var adhanAdjust: [String: Int] = [:]
    /// تعديل التاريخ الهجري بالأيام (رؤية الهلال المحلية)
    var hijriAdjust: Int = 0

    // التنبيهات
    var notificationsEnabled: Bool = true
    /// قديم (قبل v1.1): الصلوات التي لها إشعار. يُقرأ للترحيل فقط
    var adhanNotify: Set<Salah> = Set(Salah.allCases)
    var iqamaNotify: Bool = true
    var iqamaReminderMinutes: Int = 10
    var preAdhanMinutes: Int = 0
    /// قديم (قبل v1.1): اسم ملف الصوت لكل صلاة. يُقرأ للترحيل فقط
    var adhanSound: [String: String] = [:]
    /// تنبيه كل صلاة: أذان (بصوت) / نغمة / صامت
    var alerts: [String: SalahAlert] = [:]
    var fajrAlarm: Bool = false
    var fajrAlarmRepeats: Int = 3
    /// كم دقيقة قبل الفجر يرنّ المنبّه
    var fajrAlarmBefore: Int = 10
    /// معرّف صوت الأذان للمنبّه (فارغ = نغمة iOS)
    var fajrAlarmSound: String = ""
    /// إيقاف المنبّه بتصوير السجادة
    var fajrAlarmScan: Bool = false
    /// منبّه iOS الحقيقي مسموح (AlarmKit)، فلا حاجة للإشعارات المتكررة
    var fajrAlarmSystem: Bool = false

    // السنن
    var sunnahReminders: Bool = false
    /// وقت التذكير بالدقائق من منتصف الليل: قيام الليل والضحى والوتر
    var sunnahTimes: [String: Int] = [:]
    /// تذكيرات مطفأة
    var sunnahOff: Set<String> = ["rawatib"]

    var travel = Travel()

    // القفل
    var lockEnabled: Bool = false
    var lockTrigger: LockTrigger = .adhan
    var lockDelayMinutes: Int = 0
    /// مدة «ذكّرني لاحقاً» بالدقائق (5 أو 10 أو 15)
    var snoozeMinutes: Int = 10
    var lockedPrayers: Set<Salah> = Set(Salah.allCases)
    /// أقصى عدد للفك الطارئ في اليوم (0 = بلا حد)
    var emergencyDailyLimit: Int = 3

    // عام
    var onboarded: Bool = false
    var iCloudSync: Bool = true
    var liveActivity: Bool = false
    /// مربعات «المزيد» المثبّتة في شاشة اليوم
    var pinned: [String] = ["qibla", "adhkar", "calendar"]

    init() {}

    // فك ترميز متسامح: أي حقل جديد أو ناقص يأخذ قيمته الافتراضية
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = AppSettings()
        func v<T: Decodable>(_ k: CodingKeys, _ def: T) -> T { (try? c.decode(T.self, forKey: k)) ?? def }
        latitude = try? c.decode(Double.self, forKey: .latitude)
        longitude = try? c.decode(Double.self, forKey: .longitude)
        placeName = v(.placeName, d.placeName)
        manualLocation = v(.manualLocation, d.manualLocation)
        method = v(.method, d.method)
        hanafiAsr = v(.hanafiAsr, d.hanafiAsr)
        highLatRule = v(.highLatRule, d.highLatRule)
        adhanAdjust = v(.adhanAdjust, d.adhanAdjust)
        hijriAdjust = v(.hijriAdjust, d.hijriAdjust)
        notificationsEnabled = v(.notificationsEnabled, d.notificationsEnabled)
        adhanNotify = v(.adhanNotify, d.adhanNotify)
        iqamaNotify = v(.iqamaNotify, d.iqamaNotify)
        iqamaReminderMinutes = v(.iqamaReminderMinutes, d.iqamaReminderMinutes)
        preAdhanMinutes = v(.preAdhanMinutes, d.preAdhanMinutes)
        adhanSound = v(.adhanSound, d.adhanSound)
        alerts = (try? c.decode([String: SalahAlert].self, forKey: .alerts))
            ?? Self.migratedAlerts(notify: adhanNotify, sound: adhanSound)
        fajrAlarm = v(.fajrAlarm, d.fajrAlarm)
        fajrAlarmRepeats = v(.fajrAlarmRepeats, d.fajrAlarmRepeats)
        fajrAlarmBefore = v(.fajrAlarmBefore, d.fajrAlarmBefore)
        fajrAlarmSound = v(.fajrAlarmSound, d.fajrAlarmSound)
        fajrAlarmScan = v(.fajrAlarmScan, d.fajrAlarmScan)
        fajrAlarmSystem = v(.fajrAlarmSystem, d.fajrAlarmSystem)
        sunnahReminders = v(.sunnahReminders, d.sunnahReminders)
        sunnahTimes = v(.sunnahTimes, d.sunnahTimes)
        sunnahOff = v(.sunnahOff, d.sunnahOff)
        travel = v(.travel, d.travel)
        lockEnabled = v(.lockEnabled, d.lockEnabled)
        lockTrigger = v(.lockTrigger, d.lockTrigger)
        lockDelayMinutes = v(.lockDelayMinutes, d.lockDelayMinutes)
        snoozeMinutes = v(.snoozeMinutes, d.snoozeMinutes)
        lockedPrayers = v(.lockedPrayers, d.lockedPrayers)
        emergencyDailyLimit = v(.emergencyDailyLimit, d.emergencyDailyLimit)
        onboarded = v(.onboarded, d.onboarded)
        iCloudSync = v(.iCloudSync, d.iCloudSync)
        liveActivity = v(.liveActivity, d.liveActivity)
        pinned = v(.pinned, d.pinned)
    }

    var hasLocation: Bool { latitude != nil && longitude != nil }

    func adjustment(for s: Salah) -> Int { adhanAdjust[s.rawValue] ?? 0 }

    func alert(for s: Salah) -> SalahAlert {
        alerts[s.rawValue] ?? SalahAlert(kind: .adhan, voice: AdhanVoice.defaultID(for: s))
    }

    mutating func setAlert(_ a: SalahAlert, for s: Salah) { alerts[s.rawValue] = a }

    /// ترحيل الإعدادات القديمة: صوت خاص ← أذان به؛ إشعار بلا صوت خاص ← أذان افتراضي؛ إشعار مطفأ ← صامت
    static func migratedAlerts(notify: Set<Salah>, sound: [String: String]) -> [String: SalahAlert] {
        var out: [String: SalahAlert] = [:]
        for s in Salah.allCases {
            let custom = sound[s.rawValue].flatMap { $0.isEmpty ? nil : ($0 as NSString).deletingPathExtension }
            let voice = custom ?? AdhanVoice.defaultID(for: s)
            out[s.rawValue] = SalahAlert(kind: notify.contains(s) ? .adhan : .silent, voice: voice)
        }
        return out
    }
}

// MARK: - Mosque

struct Mosque: Codable, Equatable {
    var name: String
    var latitude: Double
    var longitude: Double
    var phone: String?
    /// دقائق بين الأذان والإقامة لكل صلاة
    var iqamaOffsets: [String: Int] = Dictionary(uniqueKeysWithValues: Salah.allCases.map { ($0.rawValue, $0.defaultIqamaOffset) })
    /// وقت إقامة ثابت (دقائق منذ منتصف الليل) — يتقدّم على الإزاحة إن وُجد
    var iqamaFixed: [String: Int]?

    func offset(for s: Salah) -> Int { iqamaOffsets[s.rawValue] ?? s.defaultIqamaOffset }
    func fixedMinutes(for s: Salah) -> Int? { iqamaFixed?[s.rawValue] }

    /// نفس المسجد تقريباً (أقل من 50 متراً)
    func isSamePlace(latitude lat: Double, longitude lon: Double) -> Bool {
        abs(latitude - lat) < 0.0005 && abs(longitude - lon) < 0.0005
    }
}

// MARK: - Log

enum PrayedWhere: String, Codable, CaseIterable {
    case mosque, home
    /// قضاء: صُلّيت بعد خروج وقتها
    case late

    var name: String {
        switch self {
        case .mosque: return String(localized: "في المسجد")
        case .home: return String(localized: "في البيت / العمل")
        case .late: return String(localized: "قضاء (بعد خروج الوقت)")
        }
    }

    var symbol: String {
        switch self {
        case .mosque: return "building.columns.circle.fill"
        case .home: return "checkmark.circle.fill"
        case .late: return "clock.badge.checkmark.fill"
        }
    }

    var onTime: Bool { self != .late }
}

/// رقم سلسلة أدخله المستخدم. يُضاف إلى ما سُجّل بعد هذه الصلاة، وينتهي بأول «فاتتني» بعدها.
struct StreakBase: Codable, Equatable {
    var count: Int
    var day: String
    /// آخر صلاة داخلة في الرقم
    var salah: Salah
}

struct PrayerLog: Codable, Equatable {
    /// dayKey -> (salah.rawValue -> where)
    var days: [String: [String: PrayedWhere]] = [:]
    /// dayKey -> صلوات سجّل المستخدم أنه لم يصلّها (تقطع السلسلة)
    var missed: [String: Set<String>] = [:]
    /// سلسلة من تطبيق سابق
    var streakBase: StreakBase?

    init() {}

    private enum CodingKeys: String, CodingKey { case days, missed, streakBase }

    // السجلات القديمة لا تحوي "missed"
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        days = try c.decode([String: [String: PrayedWhere]].self, forKey: .days)
        missed = (try? c.decode([String: Set<String>].self, forKey: .missed)) ?? [:]
        streakBase = try? c.decode(StreakBase.self, forKey: .streakBase)
    }

    func prayed(_ s: Salah, day: String) -> PrayedWhere? { days[day]?[s.rawValue] }
    func isMissed(_ s: Salah, day: String) -> Bool { missed[day]?.contains(s.rawValue) == true }
    func count(day: String) -> Int { days[day]?.count ?? 0 }
    func onTimeCount(day: String) -> Int { days[day]?.values.filter(\.onTime).count ?? 0 }

    mutating func mark(_ s: Salah, day: String, at place: PrayedWhere) {
        days[day, default: [:]][s.rawValue] = place
        removeMissed(s, day: day)
    }

    mutating func markMissed(_ s: Salah, day: String) {
        days[day]?[s.rawValue] = nil
        if days[day]?.isEmpty == true { days[day] = nil }
        missed[day, default: []].insert(s.rawValue)
    }

    mutating func unmark(_ s: Salah, day: String) {
        days[day]?[s.rawValue] = nil
        if days[day]?.isEmpty == true { days[day] = nil }
        removeMissed(s, day: day)
    }

    private mutating func removeMissed(_ s: Salah, day: String) {
        missed[day]?.remove(s.rawValue)
        if missed[day]?.isEmpty == true { missed[day] = nil }
    }

    /// دمج سجلّين (للمزامنة): ما سُجّل في أي منهما يبقى، والتعارض يُحسم لصالح "self"
    func merged(with other: PrayerLog) -> PrayerLog {
        var out = other
        out.streakBase = streakBase ?? other.streakBase
        for (day, set) in missed {
            for k in set {
                out.days[day]?[k] = nil
                if out.days[day]?.isEmpty == true { out.days[day] = nil }
                out.missed[day, default: []].insert(k)
            }
        }
        for (day, entries) in days {
            for (k, v) in entries {
                out.days[day, default: [:]][k] = v
                out.missed[day]?.remove(k)
                if out.missed[day]?.isEmpty == true { out.missed[day] = nil }
            }
        }
        return out
    }
}

struct ActiveLock: Codable, Equatable {
    var salah: Salah
    var day: String
    var since: Date
    var isTest: Bool = false
    /// «ذكّرني لاحقاً»: التطبيقات مفتوحة حتى هذا الوقت ثم يعود القفل
    var snoozedUntil: Date?

    init(salah: Salah, day: String, since: Date, isTest: Bool = false, snoozedUntil: Date? = nil) {
        self.salah = salah
        self.day = day
        self.since = since
        self.isTest = isTest
        self.snoozedUntil = snoozedUntil
    }

    private enum CodingKeys: String, CodingKey { case salah, day, since, isTest, snoozedUntil }

    // القفل المحفوظ من إصدار سابق لا يحوي الحقول الجديدة
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        salah = try c.decode(Salah.self, forKey: .salah)
        day = try c.decode(String.self, forKey: .day)
        since = try c.decode(Date.self, forKey: .since)
        isTest = (try? c.decode(Bool.self, forKey: .isTest)) ?? false
        snoozedUntil = try? c.decode(Date.self, forKey: .snoozedUntil)
    }

    var isSnoozed: Bool { snoozedUntil != nil }
}

/// مفتاح اليوم بالتقويم الميلادي دائماً (حتى لو كان تقويم الجهاز هجرياً)
enum DayKey {
    static var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = .current
        return c
    }

    static func of(_ date: Date) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    static func date(_ key: String) -> Date? {
        let p = key.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: p[0], month: p[1], day: p[2]))
    }

    /// دقائق منذ منتصف الليل
    static func minute(of date: Date) -> Int {
        let c = calendar.dateComponents([.hour, .minute], from: date)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }

    static func date(_ day: Date, minute: Int) -> Date? {
        calendar.date(bySettingHour: (minute / 60) % 24, minute: minute % 60, second: 0, of: day)
    }

    static func todayPrefix(_ date: Date = Date()) -> String { of(date) }
}
