import DeviceActivity
import Foundation

/// يستدعيه النظام عند بداية ونهاية نافذة كل صلاة، ونهاية مهلة «ذكّرني لاحقاً»، والنبضة اليومية،
/// حتى لو كان التطبيق مغلقاً.
class ActivityMonitorExtension: DeviceActivityMonitor {
    override func intervalDidStart(for activity: DeviceActivityName) {
        super.intervalDidStart(for: activity)
        if let p = LockScheduler.parse(activity) {
            LockScheduler.windowStarted(p.salah, day: p.day)
        } else if let p = LockScheduler.parseSnooze(activity) {
            LockScheduler.resumeAfterSnooze(p.salah, day: p.day)
        }
        LockScheduler.reschedule(caller: activity)
        NotificationScheduler.reschedule()
    }

    override func intervalDidEnd(for activity: DeviceActivityName) {
        super.intervalDidEnd(for: activity)
        if let p = LockScheduler.parse(activity) {
            LockScheduler.windowEnded(p.salah, day: p.day)
        }
        LockScheduler.reschedule(caller: activity)
        NotificationScheduler.reschedule()
    }
}
