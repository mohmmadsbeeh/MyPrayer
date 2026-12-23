import ActivityKit
import AlarmKit
import AppIntents
import SwiftUI

/// منبّه الفجر الحقيقي (AlarmKit): يرنّ حتى والجوال صامت، ويعود للرنين حتى تُسجَّل الصلاة
/// أو تُصوَّر السجادة أو تشرق الشمس. قبل iOS 26.1 تبقى الإشعارات المتكررة.
enum FajrAlarm {
    // MARK: الخطة (دوال نقية)

    struct Ring: Equatable {
        let date: Date
        let day: String
    }

    static let maxChain = 12

    /// أول رنّة في يوم معيّن
    static func firstRing(day: DayTimes, settings: AppSettings) -> Date {
        day.time(.fajr).addingTimeInterval(TimeInterval(-settings.fajrAlarmBefore * 60))
    }

    /// الرنّات القادمة: سلسلة كاملة لأقرب يومين، ورنّة واحدة لما بعدهما (إن لم يُفتح التطبيق)
    static func rings(now: Date, settings: AppSettings, log: PrayerLog, done: String?, scan: Bool, soon: Date? = nil,
                      days: Int = 5) -> [Ring] {
        guard settings.fajrAlarm, settings.hasLocation else { return [] }
        // مع السجادة نعود أسرع: لا يوقفه إلا التصوير
        let step = TimeInterval((scan ? 5 : 10) * 60)
        var out: [Ring] = []
        for offset in 0..<days {
            guard let d = DayKey.calendar.date(byAdding: .day, value: offset, to: now),
                  let day = PrayerTimesService.times(on: d, settings: settings) else { continue }
            let key = DayKey.of(day.date)
            if key == done || log.prayed(.fajr, day: key) != nil || log.isMissed(.fajr, day: key) { continue }
            let first = firstRing(day: day, settings: settings)
            if offset == 0, let soon, soon > now, soon < day.sunrise { out.append(Ring(date: soon, day: key)) }
            for k in 0..<(offset < 2 ? maxChain : 1) {
                let at = first.addingTimeInterval(TimeInterval(k) * step)
                if at > now, at < day.sunrise { out.append(Ring(date: at, day: key)) }
            }
        }
        return out.sorted { $0.date < $1.date }
    }

    /// يوم رنّ منبّهه ولم يُوقَف بعد بتصوير السجادة
    static func pendingScan(now: Date, settings: AppSettings, log: PrayerLog, armed: [String: Date], done: String?) -> String? {
        guard settings.fajrAlarm, settings.fajrAlarmSystem, settings.fajrAlarmScan,
              let day = PrayerTimesService.times(on: now, settings: settings) else { return nil }
        let key = DayKey.of(day.date)
        guard let first = armed[key], first <= now, now < day.sunrise, key != done,
              log.prayed(.fajr, day: key) == nil, !log.isMissed(.fajr, day: key) else { return nil }
        return key
    }

    // MARK: الحالة المحفوظة (في التطبيق فقط)

    private static let store = UserDefaults.standard

    /// يوم أُوقف منبّهه بالتصوير
    private(set) static var done: String? {
        get { store.string(forKey: "wake.done") }
        set { store.set(newValue, forKey: "wake.done") }
    }

    /// رنّة قريبة بعد ترك التصوير
    private static var soon: Date? {
        get { store.object(forKey: "wake.soon") as? Date }
        set { store.set(newValue, forKey: "wake.soon") }
    }

    /// أيام جُدول منبّهها فعلاً، مع وقت أول رنّة
    private static var armed: [String: Date] {
        get { store.dictionary(forKey: "wake.armed") as? [String: Date] ?? [:] }
        set { store.set(newValue, forKey: "wake.armed") }
    }

    static var scanEnabled: Bool { SharedStore.shared.settings.fajrAlarmScan && Rug.isRegistered }

    static func pendingScanNow() -> String? {
        guard Rug.isRegistered else { return nil }
        let st = SharedStore.shared
        return pendingScan(now: Date(), settings: st.settings, log: st.log, armed: armed, done: done)
    }

    // MARK: الإذن

    static var isSupported: Bool { if #available(iOS 26.1, *) { return true } else { return false } }

    static var isAuthorized: Bool {
        if #available(iOS 26.1, *) { return AlarmManager.shared.authorizationState == .authorized }
        return false
    }

    static var isDenied: Bool {
        if #available(iOS 26.1, *) { return AlarmManager.shared.authorizationState == .denied }
        return false
    }

    static func requestAuthorization() async -> Bool {
        guard #available(iOS 26.1, *) else { return false }
        do {
            return try await AlarmManager.shared.requestAuthorization() == .authorized
        } catch {
            SharedStore.shared.recordError("AlarmKit auth: \(error)")
            return false
        }
    }

    // MARK: الجدولة

    /// آخر جدولة تنتظر التي قبلها، حتى لا تتكرر المنبّهات
    @MainActor private static var task: Task<Void, Never>?

    @MainActor
    static func sync(settings: AppSettings, log: PrayerLog) {
        guard #available(iOS 26.1, *), isAuthorized else { return }
        let now = Date()
        let list = rings(now: now, settings: settings, log: log, done: done, scan: scanEnabled, soon: soon)
        // نحتفظ باليوم الجاري حتى الشروق، ونضيف القادم
        var plan = armed.filter { $0.value <= now && now.timeIntervalSince($0.value) < 12 * 3600 }
        if settings.fajrAlarm {
            for r in list where plan[r.day] == nil {
                guard let d = DayKey.date(r.day), let day = PrayerTimesService.times(on: d, settings: settings) else { continue }
                let first = firstRing(day: day, settings: settings)
                if first > now { plan[r.day] = first }
            }
        } else {
            plan = [:]
        }
        armed = plan
        let sound = settings.fajrAlarmSound
        let scan = scanEnabled
        let before = task
        task = Task {
            await before?.value
            await apply(list, sound: sound, scan: scan)
        }
    }

    @available(iOS 26.1, *)
    @MainActor
    private static func apply(_ rings: [Ring], sound: String, scan: Bool) async {
        let manager = AlarmManager.shared
        let current = (try? manager.alarms) ?? []
        let signature = rings.map { String(Int($0.date.timeIntervalSince1970)) }.joined(separator: ",") + "|\(sound)|\(scan)"
        let waiting = current.filter { $0.state != .alerting }
        if signature == store.string(forKey: "wake.signature"), waiting.count == rings.count { return }
        // الذي يرنّ الآن يبقى حتى يوقفه المستخدم
        for a in waiting { try? manager.cancel(id: a.id) }
        let tone = alertSound(sound)
        for r in rings {
            do {
                let id = UUID()
                _ = try await manager.schedule(id: id, configuration: configuration(r, id: id, sound: tone, scan: scan))
            } catch {
                // الحد الأقصى للمنبّهات: الأقرب مجدول، والباقي عند الفتح القادم
                SharedStore.shared.recordError("AlarmKit: \(error)")
                break
            }
        }
        store.set(signature, forKey: "wake.signature")
    }

    /// ملف الصوت يجب أن يكون في Library/Sounds الخاص بالتطبيق نفسه
    private static func alertSound(_ id: String) -> AlertConfiguration.AlertSound {
        guard !id.isEmpty, let voice = AdhanLibrary.voice(id), let src = AdhanLibrary.clipURL(voice) else { return .default }
        let folder = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Sounds", isDirectory: true)
        let dst = folder.appendingPathComponent(voice.clipFile)
        let fm = FileManager.default
        if !fm.fileExists(atPath: dst.path) {
            try? fm.createDirectory(at: folder, withIntermediateDirectories: true)
            try? fm.copyItem(at: src, to: dst)
        }
        return fm.fileExists(atPath: dst.path) ? .named(voice.clipFile) : .default
    }

    @available(iOS 26.1, *)
    private static func configuration(_ r: Ring, id: UUID, sound: AlertConfiguration.AlertSound,
                                      scan: Bool) -> AlarmManager.AlarmConfiguration<WakeMetadata> {
        let open = AlarmButton(text: scan ? "صوّر السجادة" : "افتح صلاتي", textColor: .white,
                               systemImageName: scan ? "camera.fill" : "moon.stars.fill")
        let alert = AlarmPresentation.Alert(title: "الصلاة خير من النوم", secondaryButton: open, secondaryButtonBehavior: .custom)
        let attributes = AlarmAttributes<WakeMetadata>(presentation: AlarmPresentation(alert: alert),
                                                       metadata: WakeMetadata(day: r.day), tintColor: Theme.brand)
        return .alarm(schedule: .fixed(r.date), attributes: attributes,
                      stopIntent: StopWakeIntent(id: id), secondaryIntent: OpenWakeIntent(id: id), sound: sound)
    }

    // MARK: أحداث

    /// فُتحت شاشة التصوير: يسكت الرنين الحالي
    @MainActor
    static func silence() {
        soon = nil
        guard #available(iOS 26.1, *) else { return }
        for a in (try? AlarmManager.shared.alarms) ?? [] where a.state == .alerting { try? AlarmManager.shared.stop(id: a.id) }
        resync()
    }

    /// أُوقف الرنين أو تُرك التطبيق بلا تصوير: يرنّ من جديد بعد قليل
    @MainActor
    static func ringAgain(after seconds: TimeInterval) {
        guard scanEnabled, pendingScanNow() != nil else { return }
        soon = Date().addingTimeInterval(seconds)
        resync()
    }

    /// صُوّرت السجادة: انتهى منبّه هذا اليوم
    @MainActor
    static func finish(_ day: String) {
        done = day
        soon = nil
        resync()
    }

    @MainActor
    static func resync() { sync(settings: SharedStore.shared.settings, log: SharedStore.shared.log) }

    @MainActor
    static func waitForSync() async { await task?.value }

    @MainActor
    static func eraseAll() {
        for key in ["wake.done", "wake.soon", "wake.armed", "wake.signature"] { store.removeObject(forKey: key) }
        Rug.erase()
        guard #available(iOS 26.1, *) else { return }
        for a in (try? AlarmManager.shared.alarms) ?? [] { try? AlarmManager.shared.cancel(id: a.id) }
    }
}

@available(iOS 26.1, *)
nonisolated struct WakeMetadata: AlarmMetadata {
    let day: String
}

/// زر الإيقاف: مع السجادة يعود بعد دقيقة إن لم تُصوَّر
@available(iOS 26.1, *)
struct StopWakeIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "إيقاف منبّه الفجر"
    static var isDiscoverable: Bool = false

    @Parameter(title: "المنبّه")
    var alarmID: String

    init() {}
    init(id: UUID) { alarmID = id.uuidString }

    func perform() async throws -> some IntentResult {
        if let id = UUID(uuidString: alarmID) { try? AlarmManager.shared.stop(id: id) }
        await FajrAlarm.ringAgain(after: 60)
        await FajrAlarm.waitForSync()
        return .result()
    }
}

/// زر «صوّر السجادة» أو «افتح صلاتي»
@available(iOS 26.1, *)
struct OpenWakeIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "افتح منبّه الفجر"
    static var isDiscoverable: Bool = false
    static var openAppWhenRun: Bool = true

    @Parameter(title: "المنبّه")
    var alarmID: String

    init() {}
    init(id: UUID) { alarmID = id.uuidString }

    func perform() async throws -> some IntentResult {
        if let id = UUID(uuidString: alarmID) { try? AlarmManager.shared.stop(id: id) }
        return .result()
    }
}
