import Foundation
import DeviceActivity
import FamilyControls
import ManagedSettings

extension ManagedSettingsStore.Name {
    static let salah = Self("salah")
}

/// يقفل التطبيقات المختارة عند وقت كل صلاة حتى تسجّل أنك صلّيت.
///
/// الفكرة: نسجّل عند Screen Time نافذة (DeviceActivitySchedule) لكل صلاة خلال الـ 24 ساعة القادمة.
/// عند بدء النافذة تقوم إضافة ActivityMonitor بتفعيل الدرع، ثم تعيد جدولة النوافذ التالية،
/// فتستمر السلسلة حتى لو لم تفتح التطبيق لأيام.
struct LockWindow: Identifiable {
    let salah: Salah
    let day: String
    let start: Date
    let end: Date
    var id: String { "\(day)|\(salah.rawValue)" }
}

enum LockScheduler {
    static let store = ManagedSettingsStore(named: .salah)
    private static let prefix = "salah"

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

    /// النوافذ القادمة خلال 24 ساعة
    static func upcomingWindows(now: Date = Date()) -> [LockWindow] {
        let st = SharedStore.shared
        let settings = st.settings
        let mosque = st.mosque
        var result: [LockWindow] = []
        for offset in 0...1 {
            guard let d = Calendar.current.date(byAdding: .day, value: offset, to: now),
                  let day = PrayerTimesService.times(on: d, settings: settings) else { continue }
            for s in Salah.allCases where settings.lockedPrayers.contains(s) {
                let w = lockWindow(for: s, day: day, settings: settings, mosque: mosque)
                if w.start > now, w.start < now.addingTimeInterval(24 * 3600) {
                    result.append(LockWindow(salah: s, day: DayKey.of(day.date), start: w.start, end: w.end))
                }
            }
        }
        return result.sorted { $0.start < $1.start }
    }

    // MARK: Scheduling

    static func reschedule(now: Date = Date()) {
        let center = DeviceActivityCenter()
        let st = SharedStore.shared
        let settings = st.settings

        var keep = Set<String>()
        if let lock = st.activeLock { keep.insert(activityName(lock.salah, day: lock.day).rawValue) }
        let stale = center.activities.filter { !keep.contains($0.rawValue) }
        if !stale.isEmpty { center.stopMonitoring(stale) }

        guard settings.lockEnabled, st.hasSelection,
              AuthorizationCenter.shared.authorizationStatus == .approved else { return }

        let cal = Calendar.current
        let fields: Set<Calendar.Component> = [.year, .month, .day, .hour, .minute, .second]
        for w in upcomingWindows(now: now.addingTimeInterval(30)) {
            let name = activityName(w.salah, day: w.day)
            if keep.contains(name.rawValue) { continue }
            let schedule = DeviceActivitySchedule(
                intervalStart: cal.dateComponents(fields, from: w.start),
                intervalEnd: cal.dateComponents(fields, from: w.end),
                repeats: false
            )
            try? center.startMonitoring(name, during: schedule)
        }
    }

    /// إن كنا داخل نافذة صلاة لم تُسجَّل (مثلاً فاتت الإضافة)، نقفل الآن.
    static func syncNow(now: Date = Date()) {
        let st = SharedStore.shared
        let settings = st.settings
        guard settings.lockEnabled, st.activeLock == nil,
              let day = PrayerTimesService.times(on: now, settings: settings) else { return }
        for s in Salah.allCases.reversed() where settings.lockedPrayers.contains(s) {
            let w = lockWindow(for: s, day: day, settings: settings, mosque: st.mosque)
            if w.start <= now {
                if now < w.end { beginLock(s, day: DayKey.of(now)) }
                return
            }
        }
    }

    // MARK: Shield

    static func beginLock(_ s: Salah, day: String) {
        let st = SharedStore.shared
        guard st.settings.lockEnabled, st.hasSelection else { return }
        if st.log.prayed(s, day: day) != nil { return }
        if st.emergencyUnlocks.contains(emergencyKey(s, day: day)) { return }
        st.activeLock = ActiveLock(salah: s, day: day, since: Date())
        applyShield()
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
    }
}
