import Foundation

// MARK: - App Group

enum AppGroup {
    static let id: String =
        (Bundle.main.object(forInfoDictionaryKey: "AppGroupID") as? String) ?? "group.com.myprayer.shared"
    static let defaults: UserDefaults = UserDefaults(suiteName: id) ?? .standard
}

// MARK: - Salah

enum Salah: String, CaseIterable, Codable, Identifiable, Hashable {
    case fajr, dhuhr, asr, maghrib, isha

    var id: String { rawValue }

    var name: String {
        switch self {
        case .fajr: return "الفجر"
        case .dhuhr: return "الظهر"
        case .asr: return "العصر"
        case .maghrib: return "المغرب"
        case .isha: return "العشاء"
        }
    }

    /// يعرض "الجمعة" بدل "الظهر" يوم الجمعة
    func name(on date: Date) -> String {
        if self == .dhuhr, Calendar.current.component(.weekday, from: date) == 6 { return "الجمعة" }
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

// MARK: - Settings

enum CalcMethod: String, Codable, CaseIterable, Identifiable {
    case turkey, ummAlQura, muslimWorldLeague, egyptian, karachi, dubai,
         kuwait, qatar, singapore, northAmerica, moonsightingCommittee, tehran

    var id: String { rawValue }

    var name: String {
        switch self {
        case .turkey: return "رئاسة الشؤون الدينية التركية"
        case .ummAlQura: return "أم القرى (مكة)"
        case .muslimWorldLeague: return "رابطة العالم الإسلامي"
        case .egyptian: return "الهيئة المصرية العامة للمساحة"
        case .karachi: return "جامعة العلوم الإسلامية، كراتشي"
        case .dubai: return "دبي"
        case .kuwait: return "الكويت"
        case .qatar: return "قطر"
        case .singapore: return "سنغافورة"
        case .northAmerica: return "أمريكا الشمالية (ISNA)"
        case .moonsightingCommittee: return "لجنة رؤية الهلال"
        case .tehran: return "طهران"
        }
    }
}

enum LockTrigger: String, Codable, CaseIterable, Identifiable {
    case adhan, iqama
    var id: String { rawValue }
    var name: String { self == .adhan ? "عند الأذان" : "عند إقامة مسجدي" }
}

struct AppSettings: Codable, Equatable {
    var latitude: Double?
    var longitude: Double?
    var placeName: String = ""
    var method: CalcMethod = .turkey
    var hanafiAsr: Bool = false

    var notificationsEnabled: Bool = true
    var iqamaReminderMinutes: Int = 10

    var lockEnabled: Bool = false
    var lockTrigger: LockTrigger = .adhan
    var lockDelayMinutes: Int = 0
    /// 0 = يبقى القفل حتى تسجّل الصلاة
    var autoUnlockMinutes: Int = 60
    var lockedPrayers: Set<Salah> = Set(Salah.allCases)

    var onboarded: Bool = false

    /// تعديل يدوي لكل أذان بالدقائق (لمطابقة جدول المسجد)
    var adhanAdjust: [String: Int] = [:]

    init() {}

    // فك ترميز متسامح: الحقول الجديدة لا تمسح الإعدادات القديمة
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = AppSettings()
        latitude = try c.decodeIfPresent(Double.self, forKey: .latitude)
        longitude = try c.decodeIfPresent(Double.self, forKey: .longitude)
        placeName = (try? c.decode(String.self, forKey: .placeName)) ?? d.placeName
        method = (try? c.decode(CalcMethod.self, forKey: .method)) ?? d.method
        hanafiAsr = (try? c.decode(Bool.self, forKey: .hanafiAsr)) ?? d.hanafiAsr
        notificationsEnabled = (try? c.decode(Bool.self, forKey: .notificationsEnabled)) ?? d.notificationsEnabled
        iqamaReminderMinutes = (try? c.decode(Int.self, forKey: .iqamaReminderMinutes)) ?? d.iqamaReminderMinutes
        lockEnabled = (try? c.decode(Bool.self, forKey: .lockEnabled)) ?? d.lockEnabled
        lockTrigger = (try? c.decode(LockTrigger.self, forKey: .lockTrigger)) ?? d.lockTrigger
        lockDelayMinutes = (try? c.decode(Int.self, forKey: .lockDelayMinutes)) ?? d.lockDelayMinutes
        autoUnlockMinutes = (try? c.decode(Int.self, forKey: .autoUnlockMinutes)) ?? d.autoUnlockMinutes
        lockedPrayers = (try? c.decode(Set<Salah>.self, forKey: .lockedPrayers)) ?? d.lockedPrayers
        onboarded = (try? c.decode(Bool.self, forKey: .onboarded)) ?? d.onboarded
        adhanAdjust = (try? c.decode([String: Int].self, forKey: .adhanAdjust)) ?? d.adhanAdjust
    }

    var hasLocation: Bool { latitude != nil && longitude != nil }

    func adjustment(for s: Salah) -> Int { adhanAdjust[s.rawValue] ?? 0 }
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
}

// MARK: - Log

enum PrayedWhere: String, Codable, CaseIterable {
    case mosque, home
    /// قضاء: صُلّيت بعد خروج وقتها
    case late

    var name: String {
        switch self {
        case .mosque: return "في المسجد"
        case .home: return "في البيت / العمل"
        case .late: return "قضاء (بعد خروج الوقت)"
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

struct PrayerLog: Codable, Equatable {
    /// dayKey -> (salah.rawValue -> where)
    var days: [String: [String: PrayedWhere]] = [:]

    func prayed(_ s: Salah, day: String) -> PrayedWhere? { days[day]?[s.rawValue] }
    func count(day: String) -> Int { days[day]?.count ?? 0 }
    func onTimeCount(day: String) -> Int { days[day]?.values.filter(\.onTime).count ?? 0 }

    mutating func mark(_ s: Salah, day: String, at place: PrayedWhere) {
        days[day, default: [:]][s.rawValue] = place
    }

    mutating func unmark(_ s: Salah, day: String) {
        days[day]?[s.rawValue] = nil
    }
}

struct ActiveLock: Codable, Equatable {
    var salah: Salah
    var day: String
    var since: Date
    var isTest: Bool = false
}

enum DayKey {
    static func of(_ date: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    static func date(_ key: String) -> Date? {
        let p = key.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3 else { return nil }
        return Calendar.current.date(from: DateComponents(year: p[0], month: p[1], day: p[2]))
    }
}
