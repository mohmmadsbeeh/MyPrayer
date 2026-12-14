import ManagedSettings
import UserNotifications

/// أزرار شاشة القفل: تفك القفل مباشرة من هنا دون فتح التطبيق
class ShieldActionExtension: ShieldActionDelegate {
    override func handle(action: ShieldAction, for application: ApplicationToken,
                         completionHandler: @escaping (ShieldActionResponse) -> Void) {
        respond(action, completionHandler)
    }

    override func handle(action: ShieldAction, for webDomain: WebDomainToken,
                         completionHandler: @escaping (ShieldActionResponse) -> Void) {
        respond(action, completionHandler)
    }

    override func handle(action: ShieldAction, for category: ActivityCategoryToken,
                         completionHandler: @escaping (ShieldActionResponse) -> Void) {
        respond(action, completionHandler)
    }

    private func respond(_ action: ShieldAction, _ done: @escaping (ShieldActionResponse) -> Void) {
        let st = SharedStore.shared
        let lock = st.activeLock

        switch action {
        case .primaryButtonPressed:
            // «صلّيت»: تسجيل الصلاة (أو إنهاء التجربة) ثم فك القفل
            if let lock, !lock.isTest {
                LockScheduler.markPrayed(lock.salah, day: lock.day, at: .home)
                NotificationScheduler.reschedule()
            } else {
                LockScheduler.clearLock()
            }
            // .none يُبقي المستخدم داخل التطبيق الذي أراد فتحه بعد إزالة القفل
            done(.none)

        case .secondaryButtonPressed:
            if LockScheduler.emergencyUnlock() {
                done(.none)
            } else {
                // انتهى الحد اليومي: تبقى الشاشة
                done(.defer)
            }

        @unknown default:
            done(.close)
        }
    }
}
