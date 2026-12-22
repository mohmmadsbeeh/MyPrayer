import ManagedSettings
import ManagedSettingsUI
import UIKit

/// الشاشة التي تظهر عند فتح تطبيق مقفل: أيقونة صلاتي، العنوان، ثم زرّا
/// «صلّيت» و«إلغاء».
class ShieldConfigurationExtension: ShieldConfigurationDataSource {
    override func configuration(shielding application: Application) -> ShieldConfiguration { make() }

    override func configuration(shielding application: Application, in category: ActivityCategory) -> ShieldConfiguration { make() }

    override func configuration(shielding webDomain: WebDomain) -> ShieldConfiguration { make() }

    override func configuration(shielding webDomain: WebDomain, in category: ActivityCategory) -> ShieldConfiguration { make() }

    private func make() -> ShieldConfiguration {
        let lock = SharedStore.shared.activeLock

        let subtitle: String
        if let lock, !lock.isTest {
            let name = lock.salah.name(on: DayKey.date(lock.day) ?? Date())
            subtitle = String(localized: "حان وقت صلاة \(name). صلِّ ثم سجّل صلاتك لتُفتح التطبيقات.")
        } else if lock?.isTest == true {
            subtitle = String(localized: "تجربة القفل. اضغط «صلّيت» لإنهائها من داخل صلاتي.")
        } else {
            subtitle = String(localized: "حان وقت الصلاة. صلِّ ثم سجّل صلاتك لتُفتح التطبيقات.")
        }

        return ShieldConfiguration(
            backgroundBlurStyle: nil,
            backgroundColor: Theme.uiShield,
            icon: UIImage(named: "ShieldIcon"),
            title: .init(text: String(localized: "مقفل بواسطة صلاتي"), color: .white),
            subtitle: .init(text: subtitle, color: Theme.uiShieldText),
            primaryButtonLabel: .init(text: String(localized: "صلّيت"), color: .white),
            primaryButtonBackgroundColor: Theme.uiShieldButton,
            secondaryButtonLabel: .init(text: String(localized: "إلغاء"), color: .white)
        )
    }
}
