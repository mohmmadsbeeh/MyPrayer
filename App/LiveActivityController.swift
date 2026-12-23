import ActivityKit
import Foundation

enum LiveActivityController {
    /// يبدأ أو يحدّث أو ينهي النشاط الحي حسب الإعدادات
    static func update(settings: AppSettings, lock: ActiveLock?) {
        let activities = Activity<PrayerActivityAttributes>.activities
        guard settings.liveActivity, ActivityAuthorizationInfo().areActivitiesEnabled,
              let state = state(now: Date(), settings: settings, lock: lock, log: SharedStore.shared.log) else {
            Task { for a in activities { await a.end(nil, dismissalPolicy: .immediate) } }
            return
        }
        let content = ActivityContent(state: state, staleDate: state.target)
        let current = PrayerActivityAttributes().version
        Task {
            // نشاط من نسخة سابقة بشكل حالة مختلف: يُنهى
            for old in activities where old.attributes.version != current {
                await old.end(nil, dismissalPolicy: .immediate)
            }
            let live = activities.filter { $0.attributes.version == current }
            if let first = live.first {
                await first.update(content)
                for extra in live.dropFirst() { await extra.end(nil, dismissalPolicy: .immediate) }
            } else {
                do {
                    _ = try Activity.request(attributes: PrayerActivityAttributes(), content: content)
                } catch {
                    SharedStore.shared.recordError("Live Activity: \(error)")
                }
            }
        }
    }

    /// ما يعرضه النشاط الآن (دالة نقية قابلة للاختبار)
    static func state(now: Date, settings: AppSettings, lock: ActiveLock?, log: PrayerLog) -> PrayerActivityAttributes.ContentState? {
        typealias S = PrayerActivityAttributes.ContentState
        guard let next = PrayerTimesService.next(after: now, settings: settings) else { return nil }
        let nextName = next.salah.name(on: next.time)

        if let lock, !lock.isTest {
            if let until = lock.snoozedUntil, until > now {
                return S(salahRaw: lock.salah.rawValue, day: lock.day, headline: String(localized: "القفل يرجع بعد"),
                         target: until, targetLabel: String(localized: "ذكّرني لاحقاً"), canCheckIn: true, locked: false)
            }
            let end = LockScheduler.prayerEnd(lock.salah, day: lock.day, settings: settings) ?? next.time
            return S(salahRaw: lock.salah.rawValue, day: lock.day, headline: String(localized: "مقفل حتى تصلّي"),
                     target: max(end, now), targetLabel: String(localized: "حتى خروج الوقت"), canCheckIn: true, locked: true)
        }

        // الصلاة الحالية لم تُسجَّل بعد: «حان وقتها» حتى الصلاة التالية
        if let cur = PrayerTimesService.current(at: now, settings: settings),
           let day = PrayerTimesService.times(on: now, settings: settings) {
            let key = DayKey.of(now)
            let end = PrayerTimesService.endTime(cur, day: day, settings: settings)
            if now < end, log.prayed(cur, day: key) == nil, !log.isMissed(cur, day: key) {
                return S(salahRaw: cur.rawValue, day: key, headline: String(localized: "حان وقتها"),
                         target: next.time, targetLabel: String(localized: "حتى \(nextName)"), canCheckIn: true, locked: false)
            }
        }

        return S(salahRaw: next.salah.rawValue, day: DayKey.of(next.time), headline: String(localized: "القادمة"),
                 target: next.time, targetLabel: String(localized: "حتى الأذان"), canCheckIn: false, locked: false)
    }
}
