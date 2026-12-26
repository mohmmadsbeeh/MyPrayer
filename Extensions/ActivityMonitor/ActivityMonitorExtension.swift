import DeviceActivity
import Foundation

/// يستدعيه النظام عند بداية ونهاية نافذة كل صلاة، ونهاية مهلة «ذكّرني لاحقاً»، والنبضة اليومية،
/// حتى لو كان التطبيق مغلقاً. ذاكرته 6 ميغابايت فقط: القفل أولاً، والباقي بعده.
class ActivityMonitorExtension: DeviceActivityMonitor {
    override func intervalDidStart(for activity: DeviceActivityName) {
        super.intervalDidStart(for: activity)
        if let s = LockScheduler.parse(activity) {
            LockScheduler.windowStarted(s)
        } else if let p = LockScheduler.parseSnooze(activity) {
            LockScheduler.resumeAfterSnooze(p.salah, day: p.day)
        }
        finish(activity)
    }

    override func intervalDidEnd(for activity: DeviceActivityName) {
        super.intervalDidEnd(for: activity)
        if let s = LockScheduler.parse(activity) { LockScheduler.windowEnded(s) }
        finish(activity)
    }

    private func finish(_ activity: DeviceActivityName) {
        LockScheduler.reschedule(caller: activity)
        NotificationScheduler.reschedule()
    }
}
