import ManagedSettings
import ManagedSettingsUI
import UIKit

/// الشاشة التي تظهر عند فتح تطبيق مقفل: أيقونة صلاتي، العنوان، ثم زرّا
/// «تسجيل الصلاة» و«إغلاق».
class ShieldConfigurationExtension: ShieldConfigurationDataSource {
    override func configuration(shielding application: Application) -> ShieldConfiguration { make() }

    override func configuration(shielding application: Application, in category: ActivityCategory) -> ShieldConfiguration { make() }

    override func configuration(shielding webDomain: WebDomain) -> ShieldConfiguration { make() }

    override func configuration(shielding webDomain: WebDomain, in category: ActivityCategory) -> ShieldConfiguration { make() }

    private func make() -> ShieldConfiguration {
        let lock = SharedStore.shared.activeLock

        let reason: String
        if let lock, !lock.isTest {
            let date = DayKey.date(lock.day) ?? Date()
            reason = String(localized: "حان وقت صلاة \(lock.salah.name(on: date))")
        } else if lock?.isTest == true {
            reason = String(localized: "تجربة القفل")
        } else {
            reason = String(localized: "حان وقت الصلاة")
        }
        let hint = String(localized: "سجّل صلاتك من هنا أو من تطبيق صلاتي لفتح التطبيق")

        // علامة تشخيص مؤقتة: تثبت في «سجل الأخطاء» أن iOS شغّل الإضافة
        SharedStore.shared.recordError("Shield shown: \(lock.map { "\($0.salah.rawValue)\($0.isTest ? " (test)" : "")" } ?? "no active lock")")

        return ShieldConfiguration(
            backgroundBlurStyle: nil,
            backgroundColor: Theme.uiShield,
            icon: UIImage(named: "ShieldIcon"),
            title: .init(text: String(localized: "التطبيق مقفل بواسطة صلاتي"), color: .white),
            subtitle: .init(text: "\n\(reason)\n\n\(hint)", color: Theme.uiShieldText),
            primaryButtonLabel: .init(text: String(localized: "تسجيل الصلاة"), color: .white),
            primaryButtonBackgroundColor: Theme.uiShieldButton,
            secondaryButtonLabel: .init(text: String(localized: "إغلاق"), color: .white)
        )
    }
}
