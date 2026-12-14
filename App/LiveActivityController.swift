import ActivityKit
import Foundation

enum LiveActivityController {
    /// يبدأ أو يحدّث أو ينهي النشاط الحي حسب الإعدادات
    static func update(settings: AppSettings, lock: ActiveLock?) {
        let activities = Activity<PrayerActivityAttributes>.activities
        guard settings.liveActivity, ActivityAuthorizationInfo().areActivitiesEnabled,
              let next = PrayerTimesService.next(after: Date(), settings: settings) else {
            Task { for a in activities { await a.end(nil, dismissalPolicy: .immediate) } }
            return
        }
        let state: PrayerActivityAttributes.ContentState
        if let lock, !lock.isTest {
            state = .init(salahRaw: lock.salah.rawValue,
                          title: String(localized: "التطبيقات مقفلة لصلاة \(lock.salah.name)"),
                          time: lock.since, locked: true)
        } else {
            state = .init(salahRaw: next.salah.rawValue,
                          title: next.salah.name(on: next.time),
                          time: next.time, locked: false)
        }
        let content = ActivityContent(state: state, staleDate: state.locked ? nil : next.time.addingTimeInterval(60))
        Task {
            if let current = activities.first {
                await current.update(content)
                for extra in activities.dropFirst() { await extra.end(nil, dismissalPolicy: .immediate) }
            } else {
                do {
                    _ = try Activity.request(attributes: PrayerActivityAttributes(), content: content)
                } catch {
                    SharedStore.shared.recordError("Live Activity: \(error)")
                }
            }
        }
    }
}
