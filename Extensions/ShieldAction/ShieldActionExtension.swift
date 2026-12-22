import ManagedSettings
import UserNotifications

/// أزرار شاشة الحجب: «صلّيت» يفتح صلاتي على نافذة التسجيل (لا يرفع القفل بنفسه)،
/// و«إلغاء» يعيدك إلى الشاشة الرئيسية.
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
        switch action {
        case .primaryButtonPressed:
            // احتياط: إشعار يفتح التطبيق إن لم يفتحه iOS مباشرة (يُمسح عند فتح التطبيق)
            if let lock = SharedStore.shared.activeLock {
                NotificationScheduler.notifyShieldCheckIn(lock.salah, day: lock.day)
            }
            if #available(iOS 26.5, *) {
                done(.openParentalControlsApp)
            } else {
                done(.close)
            }

        case .secondaryButtonPressed:
            done(.close)

        @unknown default:
            done(.close)
        }
    }
}
