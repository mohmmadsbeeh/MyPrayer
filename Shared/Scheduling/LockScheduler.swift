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

/// يقفل التطبيقات المختارة عند وقت كل صلاة حتى تسجّل أنك صلّيت أو يخرج وقتها.
///
/// الفكرة: نسجّل عند Screen Time نافذة (DeviceActivitySchedule) لكل صلاة خلال الـ 24 ساعة القادمة.
/// عند بدء النافذة تقوم إضافة ActivityMonitor بتفعيل الدرع، ثم تعيد جدولة النوافذ التالية،
/// فتستمر السلسلة حتى لو لم تفتح التطبيق لأيام. النافذة تنتهي بخروج وقت الصلاة.
enum LockScheduler {
    static let store = ManagedSettingsStore(named: .salah)
    private static let prefix = "salah"
    private static let snoozePrefix = "snooze"
    /// نافذة يومية تعمل حتى مع إيقاف القفل: تجدّد التنبيهات والجدولة
    static let heartbeat = DeviceActivityName("heartbeat")
    /// Screen Time يشترط ألا تقل النافذة عن 15 دقيقة
    static let minimumWindow: TimeInterval = 15 * 60

    // MARK: Names

    static func activityName(_ s: Salah, day: String) -> DeviceActivityName {
        DeviceActivityName("\(prefix)|\(s.rawValue)|\(day)")
    }

    static func snoozeName(_ s: Salah, day: String) -> DeviceActivityName {
        DeviceActivityName("\(snoozePrefix)|\(s.rawValue)|\(day)")
    }

    private static func parse(_ name: DeviceActivityName, prefix: String) -> (salah: Salah, day: String)? {
        let parts = name.rawValue.split(separator: "|").map(String.init)
        guard parts.count == 3, parts[0] == prefix, let s = Salah(rawValue: parts[1]) else { return nil }
        return (s, parts[2])
    }

    static func parse(_ name: DeviceActivityName) -> (salah: Salah, day: String)? { parse(name, prefix: prefix) }
    static func parseSnooze(_ name: DeviceActivityName) -> (salah: Salah, day: String)? { parse(name, prefix: snoozePrefix) }

    static func emergencyKey(_ s: Salah, day: String) -> String { "\(day)|\(s.rawValue)" }

    // MARK: Windows

    /// من الأذان (أو الإقامة) مع التأخير، حتى خروج وقت الصلاة.
    /// لا نافذة إن بقي من الوقت أقل من 15 دقيقة بعد البداية.
    static func lockWindow(for s: Salah, day: DayTimes, settings: AppSettings, mosque: Mosque?) -> (start: Date, end: Date)? {
        let adhan = day.time(s)
        var start = adhan
        if settings.lockTrigger == .iqama, let iq = PrayerTimesService.iqama(s, adhan: adhan, mosque: mosque) {
            start = iq
        }
        start = start.addingTimeInterval(TimeInterval(settings.lockDelayMinutes * 60))
        let end = PrayerTimesService.endTime(s, day: day, settings: settings)
        guard end.timeIntervalSince(start) >= minimumWindow else { return nil }
        return (start, end)
    }

    /// كل النوافذ التي تبدأ في يوم معيّن
    static func windows(on date: Date, settings: AppSettings, mosque: Mosque?) -> [LockWindow] {
        guard let day = PrayerTimesService.times(on: date, settings: settings) else { return [] }
        let key = DayKey.of(day.date)
        return Salah.allCases.compactMap { s in
            // الجمع في السفر: قفل واحد للصلاتين
            if settings.isJoinedElsewhere(s, day: key) { return nil }
            let other = settings.jamPartner(of: s, day: key)
            guard settings.lockedPrayers.contains(s) || other.map(settings.lockedPrayers.contains) == true,
                  let w = lockWindow(for: s, day: day, settings: settings, mosque: mosque) else { return nil }
            return LockWindow(salah: s, day: key, start: w.start, end: w.end)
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

    /// خروج وقت الصلاة لقفل معيّن
    static func prayerEnd(_ s: Salah, day: String, settings: AppSettings) -> Date? {
        guard let date = DayKey.date(day), let times = PrayerTimesService.times(on: date, settings: settings) else { return nil }
        return PrayerTimesService.endTime(s, day: times, settings: settings)
    }

    /// متى يعود القفل بعد «ذكّرني لاحقاً»، ومتى تنتهي نافذة المهلة في Screen Time.
    /// nil = يخرج وقت الصلاة قبل انتهاء المهلة، فلا يعود القفل.
    static func snoozePlan(now: Date, minutes: Int, prayerEnd: Date?) -> (resume: Date, activityEnd: Date)? {
        let resume = now.addingTimeInterval(TimeInterval(max(1, minutes) * 60))
        if let prayerEnd, resume >= prayerEnd { return nil }
        let end = max(prayerEnd ?? resume, resume.addingTimeInterval(minimumWindow))
        return (resume, end)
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
        if let lock = st.activeLock {
            keep.insert(activityName(lock.salah, day: lock.day).rawValue)
            if lock.isSnoozed { keep.insert(snoozeName(lock.salah, day: lock.day).rawValue) }
        }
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
            monitor(name, from: w.start, to: w.end)
        }
    }

    private static func monitor(_ name: DeviceActivityName, from start: Date, to end: Date) {
        let schedule = DeviceActivitySchedule(intervalStart: components(start),
                                              intervalEnd: components(end),
                                              repeats: false)
        do {
            try DeviceActivityCenter().startMonitoring(name, during: schedule)
        } catch {
            SharedStore.shared.recordError("DeviceActivity \(name.rawValue): \(error)")
        }
    }

    /// يصلح الحالة إن فاتت الإضافة حدثاً: يقفل داخل نافذة لم تُسجَّل صلاتها،
    /// يعيد القفل بعد انتهاء المهلة، ويرفعه بعد خروج الوقت.
    static func syncNow(now: Date = Date()) {
        let st = SharedStore.shared
        let settings = st.settings
        if let lock = st.activeLock {
            if !lock.isTest, let end = prayerEnd(lock.salah, day: lock.day, settings: settings), now >= end {
                clearLock()
            } else if let until = lock.snoozedUntil, now >= until {
                resumeAfterSnooze(lock.salah, day: lock.day)
            }
            return
        }
        guard settings.lockEnabled, let w = currentWindow(now: now, settings: settings, mosque: st.mosque) else { return }
        beginLock(w.salah, day: w.day)
    }

    // MARK: Shield

    static func beginLock(_ s: Salah, day: String) {
        let st = SharedStore.shared
        guard st.settings.lockEnabled, st.hasSelection else { return }
        if st.log.prayed(s, day: day) != nil || st.log.isMissed(s, day: day) { return }
        if st.emergencyUnlocks.contains(emergencyKey(s, day: day)) { return }
        if let lock = st.activeLock, lock.salah == s, lock.day == day { return }
        st.activeLock = ActiveLock(salah: s, day: day, since: Date())
        applyShield()
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// خرج وقت الصلاة: يُرفع القفل، وإن لم تُسجَّل يصل إشعار واحد
    static func endLock(_ s: Salah, day: String) {
        let st = SharedStore.shared
        guard let lock = st.activeLock, lock.salah == s, lock.day == day else { return }
        clearLock()
        if !lock.isTest, st.log.prayed(s, day: day) == nil, !st.log.isMissed(s, day: day) {
            NotificationScheduler.notifyTimeEnded(s, day: day)
        }
    }

    static func applyShield() {
        let sel = SharedStore.shared.selection
        store.shield.applications = sel.applicationTokens.isEmpty ? nil : sel.applicationTokens
        store.shield.applicationCategories = sel.categoryTokens.isEmpty ? nil : .specific(sel.categoryTokens)
        store.shield.webDomains = sel.webDomainTokens.isEmpty ? nil : sel.webDomainTokens
        store.shield.webDomainCategories = sel.categoryTokens.isEmpty ? nil : .specific(sel.categoryTokens)
    }

    static func clearLock() {
        let st = SharedStore.shared
        if let lock = st.activeLock {
            DeviceActivityCenter().stopMonitoring([snoozeName(lock.salah, day: lock.day)])
            NotificationScheduler.cancelLockReturn()
        }
        st.activeLock = nil
        store.clearAllSettings()
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// تسجيل صلاة من أي مكان مع فك القفل
    static func markPrayed(_ s: Salah, day: String, at place: PrayedWhere) {
        let settings = SharedStore.shared.settings
        SharedStore.shared.updateLog { $0.mark(s, day: day, at: place, settings: settings) }
        afterCheckIn(s, day: day)
    }

    /// ما يلي التسجيل (بعد حفظه): فك القفل، إيقاف منبّه الفجر، تحديث الأدوات
    static func afterCheckIn(_ s: Salah, day: String) {
        let st = SharedStore.shared
        if let lock = st.activeLock, (lock.salah == s && lock.day == day) || lock.isTest {
            clearLock()
        }
        if s == .fajr { NotificationScheduler.cancelFajrRepeats(day: day) }
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// «تراجع» خلال ثوانٍ من التسجيل: يعيد القفل كما كان إن لم يخرج الوقت
    static func restoreLock(_ lock: ActiveLock, now: Date = Date()) {
        let st = SharedStore.shared
        var restored = lock
        restored.snoozedUntil = nil
        if !lock.isTest {
            guard st.settings.lockEnabled, st.hasSelection,
                  let end = prayerEnd(lock.salah, day: lock.day, settings: st.settings), now < end else { return }
            // النافذة الأصلية قد تكون أُوقفت عند التسجيل: نعيد مراقبتها حتى خروج الوقت
            let start = min(lock.since, end.addingTimeInterval(-minimumWindow))
            monitor(activityName(lock.salah, day: lock.day), from: start, to: end)
        }
        st.activeLock = restored
        applyShield()
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// للتسجيل بضغطة واحدة (Siri): بعد خروج وقت الصلاة تُحتسب قضاءً لا في وقتها
    static func quickPlace(_ s: Salah, day: String, preferred: PrayedWhere = .home, now: Date = Date()) -> PrayedWhere {
        let settings = SharedStore.shared.settings
        guard let end = prayerEnd(s, day: day, settings: settings), now >= end else { return preferred }
        return .late
    }

    // MARK: Snooze («ذكّرني لاحقاً»)

    /// يفتح التطبيقات لمدة الإعداد ثم يعيد القفل. يعيد وقت العودة، أو nil إن خرج الوقت قبلها.
    @discardableResult
    static func snooze(now: Date = Date()) -> Date? {
        let st = SharedStore.shared
        guard var lock = st.activeLock else { return nil }
        let end = lock.isTest ? nil : prayerEnd(lock.salah, day: lock.day, settings: st.settings)
        store.clearAllSettings()
        guard let plan = snoozePlan(now: now, minutes: st.settings.snoozeMinutes, prayerEnd: end) else {
            // يخرج الوقت قبل انتهاء المهلة: لا يعود القفل لهذه الصلاة
            lock.snoozedUntil = end
            st.activeLock = lock
            WidgetCenter.shared.reloadAllTimelines()
            return nil
        }
        lock.snoozedUntil = plan.resume
        st.activeLock = lock
        let name = snoozeName(lock.salah, day: lock.day)
        DeviceActivityCenter().stopMonitoring([name])
        monitor(name, from: plan.resume, to: plan.activityEnd)
        NotificationScheduler.scheduleLockReturn(lock.salah, day: lock.day, at: plan.resume)
        WidgetCenter.shared.reloadAllTimelines()
        return plan.resume
    }

    /// انتهت المهلة: يعود القفل إن كانت الصلاة لا تزال بلا تسجيل
    static func resumeAfterSnooze(_ s: Salah, day: String) {
        let st = SharedStore.shared
        guard var lock = st.activeLock, lock.salah == s, lock.day == day, lock.isSnoozed else { return }
        if !lock.isTest, let end = prayerEnd(s, day: day, settings: st.settings), Date() >= end {
            clearLock()
            return
        }
        lock.snoozedUntil = nil
        st.activeLock = lock
        applyShield()
        WidgetCenter.shared.reloadAllTimelines()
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
