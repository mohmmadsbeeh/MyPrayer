import ManagedSettings
import UserNotifications

/// أزرار شاشة القفل: «تسجيل الصلاة» يفك القفل من هنا، و«إغلاق» يغلق التطبيق المقفل
/// (الفك الطارئ متاح من داخل تطبيق صلاتي)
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
        // علامة تشخيص مؤقتة: تثبت في «سجل الأخطاء» أن أزرار الـ Shield تصل هنا
        let which: String
        if case .primaryButtonPressed = action { which = "primary" } else { which = "secondary" }
        SharedStore.shared.recordError("Shield button: \(which)")
        switch action {
        case .primaryButtonPressed:
            // «تسجيل الصلاة»: تسجيل (أو إنهاء التجربة) ثم فك القفل
            if let lock = SharedStore.shared.activeLock, !lock.isTest {
                LockScheduler.markPrayed(lock.salah, day: lock.day,
                                         at: LockScheduler.quickPlace(lock.salah, day: lock.day))
                NotificationScheduler.reschedule()
            } else {
                LockScheduler.clearLock()
            }
            // .none يُبقي المستخدم داخل التطبيق الذي أراد فتحه بعد إزالة القفل
            done(.none)

        case .secondaryButtonPressed:
            // «إغلاق»: يغلق التطبيق المقفل
            done(.close)

        @unknown default:
            done(.close)
        }
    }
}
