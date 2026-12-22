import DeviceActivity
import Foundation

/// يستدعيه النظام عند بداية ونهاية نافذة كل صلاة، ونهاية مهلة «ذكّرني لاحقاً»، والنبضة اليومية،
/// حتى لو كان التطبيق مغلقاً.
class ActivityMonitorExtension: DeviceActivityMonitor {
    override func intervalDidStart(for activity: DeviceActivityName) {
        super.intervalDidStart(for: activity)
        if let p = LockScheduler.parse(activity) {
            LockScheduler.beginLock(p.salah, day: p.day)
        } else if let p = LockScheduler.parseSnooze(activity) {
            LockScheduler.resumeAfterSnooze(p.salah, day: p.day)
        }
        LockScheduler.reschedule()
        NotificationScheduler.reschedule()
    }

    override func intervalDidEnd(for activity: DeviceActivityName) {
        super.intervalDidEnd(for: activity)
        if let p = LockScheduler.parse(activity) {
            LockScheduler.endLock(p.salah, day: p.day)
        }
        LockScheduler.reschedule()
        NotificationScheduler.reschedule()
    }
}
