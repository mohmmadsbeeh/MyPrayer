import Foundation
import DeviceActivity
import FamilyControls
import ManagedSettings
import WidgetKit

extension ManagedSettingsStore.Name {
    static let salah = Self("salah")
}

/// نافذة قفل لصلاة واحدة
struct LockWindow: Identifiable, Equatable {
    let salah: Salah
    let day: String
    let start: Date
    let end: Date
    var id: String { "\(day)|\(salah.rawValue)" }
}

/// يقفل التطبيقات المختارة عند وقت كل صلاة حتى تسجّل أنك صلّيت.
///
/// الفكرة: نسجّل عند Screen Time نافذة (DeviceActivitySchedule) لكل صلاة خلال الـ 24 ساعة القادمة.
/// عند بدء النافذة تقوم إضافة ActivityMonitor بتفعيل الدرع، ثم تعيد جدولة النوافذ التالية،
/// فتستمر السلسلة حتى لو لم تفتح التطبيق لأيام.
enum LockScheduler {
    static let store = ManagedSettingsStore(named: .salah)
    private static let prefix = "salah"
    /// نافذة يومية تعمل حتى مع إيقاف القفل: تجدّد التنبيهات والجدولة
    static let heartbeat = DeviceActivityName("heartbeat")

    // MARK: Names

    static func activityName(_ s: Salah, day: String) -> DeviceActivityName {
        DeviceActivityName("\(prefix)|\(s.rawValue)|\(day)")
    }

    static func parse(_ name: DeviceActivityName) -> (salah: Salah, day: String)? {
        let parts = name.rawValue.split(separator: "|").map(String.init)
        guard parts.count == 3, parts[0] == prefix, let s = Salah(rawValue: parts[1]) else { return nil }
        return (s, parts[2])
    }

    static func emergencyKey(_ s: Salah, day: String) -> String { "\(day)|\(s.rawValue)" }

    // MARK: Windows

    static func lockWindow(for s: Salah, day: DayTimes, settings: AppSettings, mosque: Mosque?) -> (start: Date, end: Date) {
        let adhan = day.time(s)
        var start = adhan
        if settings.lockTrigger == .iqama, let iq = PrayerTimesService.iqama(s, adhan: adhan, mosque: mosque) {
            start = iq
        }
        start = start.addingTimeInterval(TimeInterval(settings.lockDelayMinutes * 60))
        // Screen Time يشترط أن تكون النافذة 15 دقيقة على الأقل
        let minutes = settings.autoUnlockMinutes == 0 ? 6 * 60 : max(15, settings.autoUnlockMinutes)
        return (start, start.addingTimeInterval(TimeInterval(minutes * 60)))
    }

    /// كل النوافذ التي تبدأ في يوم معيّن
    static func windows(on date: Date, settings: AppSettings, mosque: Mosque?) -> [LockWindow] {
        guard let day = PrayerTimesService.times(on: date, settings: settings) else { return [] }
        return Salah.allCases.filter { settings.lockedPrayers.contains($0) }.map { s in
            let w = lockWindow(for: s, day: day, settings: settings, mosque: mosque)
            return LockWindow(salah: s, day: DayKey.of(day.date), start: w.start, end: w.end)
        }
    }

    /// النوافذ القادمة خلال 24 ساعة
    static func upcomingWindows(now: Date = Date(), settings: AppSettings? = nil, mosque: Mosque?? = nil) -> [LockWindow] {
        let st = SharedStore.shared
        let settings = settings ?? st.settings
        let mosque = mosque ?? st.mosque
        let cal = DayKey.calendar
        let horizon = now.addingTimeInterval(24 * 3600)
        return (0...1)
            .compactMap { cal.date(byAdding: .day, value: $0, to: now) }
            .flatMap { windows(on: $0, settings: settings, mosque: mosque) }
            .filter { $0.start > now && $0.start < horizon }
            .sorted { $0.start < $1.start }
    }

    /// النافذة الجارية الآن (تشمل عشاء الأمس بعد منتصف الليل)
    static func currentWindow(now: Date = Date(), settings: AppSettings, mosque: Mosque?) -> LockWindow? {
        let cal = DayKey.calendar
        return [-1, 0]
            .compactMap { cal.date(byAdding: .day, value: $0, to: now) }
            .flatMap { windows(on: $0, settings: settings, mosque: mosque) }
            .filter { $0.start <= now && now < $0.end }
            .max { $0.start < $1.start }
    }

    // MARK: Scheduling

    private static func components(_ d: Date) -> DateComponents {
        DayKey.calendar.dateComponents([.calendar, .timeZone, .year, .month, .day, .hour, .minute, .second], from: d)
    }

    static func reschedule(now: Date = Date()) {
        let center = DeviceActivityCenter()
        let st = SharedStore.shared
        let settings = st.settings

        var keep: Set<String> = [heartbeat.rawValue]
        if let lock = st.activeLock { keep.insert(activityName(lock.salah, day: lock.day).rawValue) }
        let stale = center.activities.filter { !keep.contains($0.rawValue) }
        if !stale.isEmpty { center.stopMonitoring(stale) }

        guard AuthorizationCenter.shared.authorizationStatus == .approved else { return }

        // نبضة يومية (من 3:00 إلى 3:15) تُبقي التنبيهات مجدولة حتى لو لم يُفتح التطبيق
        if !center.activities.contains(heartbeat) {
            let hb = DeviceActivitySchedule(intervalStart: DateComponents(hour: 3, minute: 0),
                                            intervalEnd: DateComponents(hour: 3, minute: 15),
                                            repeats: true)
            try? center.startMonitoring(heartbeat, during: hb)
        }

        guard settings.lockEnabled, st.hasSelection else { return }

        for w in upcomingWindows(now: now.addingTimeInterval(30), settings: settings, mosque: st.mosque) {
            let name = activityName(w.salah, day: w.day)
            if keep.contains(name.rawValue) { continue }
            let schedule = DeviceActivitySchedule(intervalStart: components(w.start),
                                                  intervalEnd: components(w.end),
                                                  repeats: false)
            do {
                try center.startMonitoring(name, during: schedule)
            } catch {
                st.recordError("DeviceActivity \(name.rawValue): \(error)")
            }
        }
    }

    /// إن كنا داخل نافذة صلاة لم تُسجَّل (مثلاً فاتت الإضافة)، نقفل الآن.
    static func syncNow(now: Date = Date()) {
        let st = SharedStore.shared
        let settings = st.settings
        guard settings.lockEnabled, st.activeLock == nil,
              let w = currentWindow(now: now, settings: settings, mosque: st.mosque) else { return }
        beginLock(w.salah, day: w.day)
    }

    // MARK: Shield

    static func beginLock(_ s: Salah, day: String) {
        let st = SharedStore.shared
        guard st.settings.lockEnabled, st.hasSelection else { return }
        if st.log.prayed(s, day: day) != nil || st.log.isMissed(s, day: day) { return }
        if st.emergencyUnlocks.contains(emergencyKey(s, day: day)) { return }
        st.activeLock = ActiveLock(salah: s, day: day, since: Date())
        applyShield()
        WidgetCenter.shared.reloadAllTimelines()
    }

    static func endLock(_ s: Salah, day: String) {
        let st = SharedStore.shared
        guard let lock = st.activeLock, lock.salah == s, lock.day == day else { return }
        // "حتى أصلي": لا نفك القفل تلقائياً
        if st.settings.autoUnlockMinutes == 0 && !lock.isTest { return }
        clearLock()
    }

    static func applyShield() {
        let sel = SharedStore.shared.selection
        store.shield.applications = sel.applicationTokens.isEmpty ? nil : sel.applicationTokens
        store.shield.applicationCategories = sel.categoryTokens.isEmpty ? nil : .specific(sel.categoryTokens)
        store.shield.webDomains = sel.webDomainTokens.isEmpty ? nil : sel.webDomainTokens
        store.shield.webDomainCategories = sel.categoryTokens.isEmpty ? nil : .specific(sel.categoryTokens)
    }

    static func clearLock() {
        SharedStore.shared.activeLock = nil
        store.clearAllSettings()
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// تسجيل صلاة من أي مكان (التطبيق، الأداة، الإشعار) مع فك القفل
    static func markPrayed(_ s: Salah, day: String, at place: PrayedWhere) {
        let st = SharedStore.shared
        st.updateLog { $0.mark(s, day: day, at: place) }
        if let lock = st.activeLock, (lock.salah == s && lock.day == day) || lock.isTest {
            clearLock()
        }
        if s == .fajr { NotificationScheduler.cancelFajrRepeats(day: day) }
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// للتسجيل بضغطة واحدة (شاشة القفل، الإشعار، الأداة، Siri):
    /// بعد خروج وقت الصلاة تُحتسب قضاءً لا في وقتها
    static func quickPlace(_ s: Salah, day: String, preferred: PrayedWhere = .home, now: Date = Date()) -> PrayedWhere {
        let settings = SharedStore.shared.settings
        guard let date = DayKey.date(day),
              let times = PrayerTimesService.times(on: date, settings: settings),
              now >= PrayerTimesService.endTime(s, day: times, settings: settings) else { return preferred }
        return .late
    }

    // MARK: Emergency (من التطبيق أو من شاشة القفل)

    /// المتبقي من الفك الطارئ اليوم (nil = بلا حد)
    static func emergencyRemaining(now: Date = Date()) -> Int? {
        let st = SharedStore.shared
        let limit = st.settings.emergencyDailyLimit
        guard limit > 0 else { return nil }
        return max(0, limit - st.emergencyCount(on: DayKey.of(now)))
    }

    /// فك طارئ للقفل الحالي؛ يعيد false إن انتهى الحد اليومي
    @discardableResult
    static func emergencyUnlock(now: Date = Date()) -> Bool {
        let st = SharedStore.shared
        guard let lock = st.activeLock else { clearLock(); return true }
        if !lock.isTest {
            if let left = emergencyRemaining(now: now), left == 0 { return false }
            st.emergencyUnlocks.append(emergencyKey(lock.salah, day: lock.day))
        }
        clearLock()
        return true
    }
}
