import DeviceActivity
import Foundation

/// يستدعيه النظام عند بداية ونهاية نافذة كل صلاة، حتى لو كان التطبيق مغلقاً.
class ActivityMonitorExtension: DeviceActivityMonitor {
    override func intervalDidStart(for activity: DeviceActivityName) {
        super.intervalDidStart(for: activity)
        if let p = LockScheduler.parse(activity) {
            LockScheduler.beginLock(p.salah, day: p.day)
        }
        LockScheduler.reschedule()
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
