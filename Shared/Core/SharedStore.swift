import Foundation
import FamilyControls

/// تخزين مشترك بين التطبيق والإضافات عبر App Group
///
/// الحماية من فقدان البيانات: إن فشل فك ترميز بيانات محفوظة (مثلاً بعد تحديث)
/// لا نعيد قيمة فارغة بصمت ثم نكتب فوقها؛ بل نحفظ نسخة من البيانات الخام أولاً.
final class SharedStore {
    static let shared = SharedStore()

    private let defaults = AppGroup.defaults
    private let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.outputFormatting = [.sortedKeys]
        return e
    }()
    private let decoder = JSONDecoder()
    private let lock = NSLock()

    enum Key {
        static let settings = "settings.v1"
        static let log = "log.v1"
        static let mosque = "mosque.v1"
        static let selection = "selection.v1"
        static let activeLock = "activeLock.v1"
        static let emergency = "emergency.v1"
        static let decodeFailures = "decodeFailures.v1"
    }

    /// آخر قيمة مفكوكة لكل مفتاح مع بياناتها الخام: لا نفك JSON من جديد إن لم تتغيّر البيانات
    /// (الإضافات تكتب في نفس المكان، فالمقارنة بالبيانات الخام تكشف أي تغيير منها)
    private var cache: [String: (data: Data, value: Any)] = [:]
    private let cacheLock = NSLock()

    private func load<T: Decodable>(_ key: String) -> T? {
        guard let data = defaults.data(forKey: key) else { return nil }
        cacheLock.lock()
        if let hit = cache[key], hit.data == data, let value = hit.value as? T {
            cacheLock.unlock()
            return value
        }
        cacheLock.unlock()
        do {
            let value = try decoder.decode(T.self, from: data)
            cacheLock.lock()
            cache[key] = (data, value)
            cacheLock.unlock()
            return value
        } catch {
            // احفظ البيانات الخام مرة واحدة حتى لا تضيع
            let backupKey = "\(key).corrupt"
            if defaults.data(forKey: backupKey) == nil { defaults.set(data, forKey: backupKey) }
            var failures = defaults.stringArray(forKey: Key.decodeFailures) ?? []
            failures.append("\(Date()) \(key): \(error)")
            defaults.set(Array(failures.suffix(20)), forKey: Key.decodeFailures)
            return nil
        }
    }

    private func save<T: Encodable>(_ value: T?, _ key: String) {
        if let value, let data = try? encoder.encode(value) {
            defaults.set(data, forKey: key)
        } else {
            defaults.removeObject(forKey: key)
        }
    }

    /// قراءة ثم تعديل ثم كتابة في خطوة واحدة (داخل العملية الواحدة)
    private func mutate<T: Codable>(_ key: String, default def: T, _ change: (inout T) -> Void) -> T {
        lock.lock(); defer { lock.unlock() }
        var value: T = load(key) ?? def
        change(&value)
        save(value, key)
        return value
    }

    var settings: AppSettings {
        get { load(Key.settings) ?? AppSettings() }
        set { save(newValue, Key.settings) }
    }

    var log: PrayerLog {
        get { load(Key.log) ?? PrayerLog() }
        set { save(newValue, Key.log) }
    }

    @discardableResult
    func updateLog(_ change: (inout PrayerLog) -> Void) -> PrayerLog {
        mutate(Key.log, default: PrayerLog(), change)
    }

    var mosque: Mosque? {
        get { load(Key.mosque) }
        set { save(newValue, Key.mosque) }
    }

    var selection: FamilyActivitySelection {
        get { load(Key.selection) ?? FamilyActivitySelection() }
        set { save(newValue, Key.selection) }
    }

    var activeLock: ActiveLock? {
        get { load(Key.activeLock) }
        set { save(newValue, Key.activeLock) }
    }

    /// مفاتيح "day|salah" لصلوات فُكّ قفلها طارئاً (حتى لا يُعاد القفل)
    var emergencyUnlocks: [String] {
        get { load(Key.emergency) ?? [] }
        set { save(Array(newValue.suffix(400)), Key.emergency) }
    }

    func emergencyCount(on day: String) -> Int {
        emergencyUnlocks.filter { $0.hasPrefix(day + "|") }.count
    }

    var hasSelection: Bool {
        let s = selection
        return !s.applicationTokens.isEmpty || !s.categoryTokens.isEmpty || !s.webDomainTokens.isEmpty
    }

    var decodeFailures: [String] { defaults.stringArray(forKey: Key.decodeFailures) ?? [] }

    /// سجل أخطاء مختصر يظهر في الإعدادات (للتشخيص على الجهاز)
    func recordError(_ message: String) {
        var list = defaults.stringArray(forKey: Key.decodeFailures) ?? []
        list.append("\(Date()) \(message)")
        defaults.set(Array(list.suffix(20)), forKey: Key.decodeFailures)
    }

    // MARK: Backup

    /// نسخة احتياطية قابلة للنقل (بدون اختيار التطبيقات لأن رموزها خاصة بالجهاز)
    struct Backup: Codable {
        var version = 1
        var exportedAt = Date()
        var settings: AppSettings
        var log: PrayerLog
        var mosque: Mosque?
    }

    func makeBackup() -> Backup { Backup(settings: settings, log: log, mosque: mosque) }

    func restore(_ b: Backup) {
        var s = b.settings
        // الموقع والإذن من الجهاز الحالي يبقيان كما هما
        let current = settings
        s.onboarded = true
        if current.hasLocation && !s.hasLocation {
            s.latitude = current.latitude; s.longitude = current.longitude; s.placeName = current.placeName
        }
        settings = s
        updateLog { $0 = b.log.merged(with: $0) }
        mosque = b.mosque
    }

    /// حذف كل البيانات والعودة لشاشة البداية
    func eraseAll() {
        for key in [Key.settings, Key.log, Key.mosque, Key.selection, Key.activeLock, Key.emergency, Key.decodeFailures] {
            defaults.removeObject(forKey: key)
        }
        for folder in [AppGroup.soundsFolder, AdhanLibrary.fullFolder].compactMap({ $0 }) {
            try? FileManager.default.removeItem(at: folder)
        }
    }
}
