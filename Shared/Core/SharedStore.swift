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
        static let sunnah = "sunnah.v1"
        static let quran = "quran.v1"
        static let adhkar = "adhkar.v1"
        static let decodeFailures = "decodeFailures.v1"
        static let widgetPing = "widgetPing.v1"
        /// سجل القفل: ما كتبه التطبيق، وما كتبته الإضافات
        static let traceApp = "lockTrace.app.v1"
        static let traceExtension = "lockTrace.ext.v1"
        /// آخر مرة أيقظ iOS إضافة المراقبة، لكل نافذة
        static let wakes = "monitorWakes.v1"
        static let adopted = "adopted.v1"
        static let mirrorSeeded = "mirrorSeeded.v1"

        /// ما يجب أن تراه كل الإضافات
        static let shared = [settings, log, mosque, selection, activeLock, emergency, sunnah, quran, adhkar]
    }

    // MARK: التخزين الخام

    /// مع مجموعة تعمل: المجموعة وحدها. بلا مجموعة: سلسلة المفاتيح، ثم النسخة المحلية.
    private func raw(_ key: String) -> Data? {
        if usesMirror, let d = KeychainMirror.read(key) { return d.isEmpty ? nil : d }
        return defaults.data(forKey: key)
    }

    private func setRaw(_ data: Data?, _ key: String) {
        if let data { defaults.set(data, forKey: key) } else { defaults.removeObject(forKey: key) }
        // التطبيق يكتب النسخة دائماً: قد تعمل المجموعة عنده ولا تعمل عند إضافة
        if AppGroup.isApp || usesMirror { KeychainMirror.write(data, key) }
    }

    /// إضافة ترى مجموعة بلا إعدادات: مجموعتها غير مجموعة التطبيق
    private var usesMirror: Bool {
        !AppGroup.isShared || (!AppGroup.isApp && defaults.data(forKey: Key.settings) == nil)
    }

    /// عند فتح التطبيق: ينقل بيانات محفوظة تحت توقيع سابق، ويجهّز النسخة للإضافات
    func prepareSharing() {
        guard AppGroup.isApp else { return }
        if AppGroup.isShared {
            let id = AppGroup.configuredID
            let old = id == AppGroup.id ? nil : UserDefaults(suiteName: id)
            let file = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Preferences/\(id).plist")
            let plist = NSDictionary(contentsOf: file)
            // مرة واحدة فقط: غياب القيمة لاحقاً يعني أنها حُذفت
            let adopt = !defaults.bool(forKey: Key.adopted)
            for key in Key.shared {
                if adopt, key != Key.activeLock, defaults.data(forKey: key) == nil {
                    let mirror = KeychainMirror.read(key).flatMap { $0.isEmpty ? nil : $0 }
                    if let d = old?.data(forKey: key) ?? (plist?[key] as? Data) ?? mirror { defaults.set(d, forKey: key) }
                }
                let now = defaults.data(forKey: key)
                if KeychainMirror.read(key) ?? Data() != now ?? Data() { KeychainMirror.write(now, key) }
            }
            defaults.set(true, forKey: Key.adopted)
        } else if !defaults.bool(forKey: Key.mirrorSeeded) {
            // أول مرة: بيانات التطبيق هي الصحيحة، وما كتبته الإضافات قبلها بلا أصل
            for key in Key.shared {
                if let d = defaults.data(forKey: key) { KeychainMirror.write(d, key) }
            }
            defaults.set(true, forKey: Key.mirrorSeeded)
        }
    }

    // MARK: فحص الأداة

    /// آخر مرة قرأت الأداة البيانات، وهل رأت الموقع (يظهر في الإعدادات)
    struct WidgetPing: Codable {
        var date: Date
        var hasLocation: Bool
    }

    func recordWidgetPing(hasLocation: Bool) {
        guard let d = try? encoder.encode(WidgetPing(date: Date(), hasLocation: hasLocation)) else { return }
        defaults.set(d, forKey: Key.widgetPing)
        KeychainMirror.write(d, Key.widgetPing)
    }

    var widgetPing: WidgetPing? {
        [defaults.data(forKey: Key.widgetPing), KeychainMirror.read(Key.widgetPing)]
            .compactMap { $0 }
            .compactMap { try? decoder.decode(WidgetPing.self, from: $0) }
            .max { $0.date < $1.date }
    }

    // MARK: سجل القفل

    /// ما حدث عند وقت كل صلاة (يظهر في صفحة القفل)
    struct LockTrace: Codable, Equatable {
        var date: Date
        var text: String
        var fromExtension: Bool
    }

    /// كل جهة تكتب في مفتاحها، والإضافة تكتب نسختين حتى يراها التطبيق مع أي توقيع
    func trace(_ text: String, now: Date = Date()) {
        let ext = !AppGroup.isApp
        let key = ext ? Key.traceExtension : Key.traceApp
        let old = traces(key)
        // نفس الخطأ عند كل فتح للتطبيق لا يملأ السجل
        if let last = old.last, last.text == text, now.timeIntervalSince(last.date) < 3600 { return }
        let list = old + [LockTrace(date: now, text: text, fromExtension: ext)]
        guard let d = try? encoder.encode(Array(list.suffix(20))) else { return }
        defaults.set(d, forKey: key)
        if ext { KeychainMirror.write(d, key) }
    }

    private func traces(_ key: String) -> [LockTrace] {
        [defaults.data(forKey: key), KeychainMirror.read(key)]
            .compactMap { $0 }
            .compactMap { try? decoder.decode([LockTrace].self, from: $0) }
            .max { ($0.last?.date ?? .distantPast) < ($1.last?.date ?? .distantPast) } ?? []
    }

    /// من الأحدث إلى الأقدم
    var lockTrace: [LockTrace] {
        (traces(Key.traceApp) + traces(Key.traceExtension)).sorted { $0.date > $1.date }
    }

    /// أول ما تفعله الإضافة حين يوقظها iOS، قبل أي عمل قد يفشل
    func recordWake(_ activity: String, now: Date = Date()) {
        var all = wakes.filter { now.timeIntervalSince($0.value) < 7 * 86400 }
        all[activity] = now
        guard let d = try? encoder.encode(all) else { return }
        defaults.set(d, forKey: Key.wakes)
        KeychainMirror.write(d, Key.wakes)
    }

    var wakes: [String: Date] {
        [defaults.data(forKey: Key.wakes), KeychainMirror.read(Key.wakes)]
            .compactMap { $0 }
            .compactMap { try? decoder.decode([String: Date].self, from: $0) }
            .max { ($0.values.max() ?? .distantPast) < ($1.values.max() ?? .distantPast) } ?? [:]
    }

    /// آخر قيمة مفكوكة لكل مفتاح مع بياناتها الخام: لا نفك JSON من جديد إن لم تتغيّر البيانات
    /// (الإضافات تكتب في نفس المكان، فالمقارنة بالبيانات الخام تكشف أي تغيير منها)
    private var cache: [String: (data: Data, value: Any)] = [:]
    private let cacheLock = NSLock()

    private func load<T: Decodable>(_ key: String) -> T? {
        guard let data = raw(key) else { return nil }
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
            setRaw(data, key)
        } else {
            setRaw(nil, key)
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

    /// السنن المسجّلة: dayKey -> أسماء السنن
    var sunnah: [String: Set<String>] {
        get { load(Key.sunnah) ?? [:] }
        set { save(newValue, Key.sunnah) }
    }

    var quran: QuranState {
        get { load(Key.quran) ?? QuranState() }
        set { save(newValue, Key.quran) }
    }

    var adhkar: AdhkarState {
        get { load(Key.adhkar) ?? AdhkarState() }
        set { save(newValue, Key.adhkar) }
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
        /// غير موجودة في النسخ القديمة
        var sunnah: [String: Set<String>]?
        var quran: QuranState?
        var adhkar: AdhkarState?
    }

    func makeBackup() -> Backup { Backup(settings: settings, log: log, mosque: mosque, sunnah: sunnah, quran: quran, adhkar: adhkar) }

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
        if let q = b.quran { quran = q }
        if let a = b.adhkar { adhkar = a }
        if let other = b.sunnah { sunnah = sunnah.merging(other) { $0.union($1) } }
    }

    /// حذف كل البيانات والعودة لشاشة البداية
    func eraseAll() {
        for key in Key.shared { setRaw(nil, key) }
        defaults.removeObject(forKey: Key.decodeFailures)
        for key in [Key.traceApp, Key.traceExtension, Key.wakes] {
            defaults.removeObject(forKey: key)
            KeychainMirror.remove(key)
        }
        for folder in [AppGroup.soundsFolder, AdhanLibrary.fullFolder].compactMap({ $0 }) {
            try? FileManager.default.removeItem(at: folder)
        }
    }
}
