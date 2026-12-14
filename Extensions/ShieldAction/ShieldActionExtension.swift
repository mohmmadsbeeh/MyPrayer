import ManagedSettings
import UserNotifications

/// يتعامل مع أزرار شاشة القفل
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
        case .secondaryButtonPressed:
            // لا يمكن لشاشة القفل فتح التطبيق مباشرة، فنرسل إشعاراً يفتحه عند الضغط عليه
            let c = UNMutableNotificationContent()
            c.title = String(localized: "صلاتي")
            c.body = String(localized: "بعد أن تصلي، اضغط هنا وسجّل صلاتك لفتح التطبيقات.")
            c.sound = .default
            let req = UNNotificationRequest(identifier: "shield.open",
                                            content: c,
                                            trigger: UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false))
            UNUserNotificationCenter.current().add(req) { _ in done(.close) }
        default:
            done(.close)
        }
    }
}
