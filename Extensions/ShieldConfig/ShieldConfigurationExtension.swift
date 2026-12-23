import ManagedSettings
import ManagedSettingsUI
import UIKit

/// الشاشة التي تظهر عند فتح تطبيق مقفل: خلفية بلون سماء الصلاة، صورة سمائها، العنوان،
/// ثم زرّا «صلّيت» (ورقي) و«إلغاء».
class ShieldConfigurationExtension: ShieldConfigurationDataSource {
    override func configuration(shielding application: Application) -> ShieldConfiguration { make() }

    override func configuration(shielding application: Application, in category: ActivityCategory) -> ShieldConfiguration { make() }

    override func configuration(shielding webDomain: WebDomain) -> ShieldConfiguration { make() }

    override func configuration(shielding webDomain: WebDomain, in category: ActivityCategory) -> ShieldConfiguration { make() }

    private func make() -> ShieldConfiguration {
        let lock = SharedStore.shared.activeLock

        let subtitle: String
        if let lock, !lock.isTest {
            let name = SharedStore.shared.settings.checkInName(lock.salah, day: lock.day)
            subtitle = String(localized: "حان وقت صلاة \(name). صلِّ ثم سجّل صلاتك لتُفتح التطبيقات.")
        } else if lock?.isTest == true {
            subtitle = String(localized: "تجربة القفل. اضغط «صلّيت» لإنهائها من داخل صلاتي.")
        } else {
            subtitle = String(localized: "حان وقت الصلاة. صلِّ ثم سجّل صلاتك لتُفتح التطبيقات.")
        }

        // خلفية بلون سماء الصلاة، ومكان الأيقونة صورة سمائها
        let sky = lock.flatMap { SkyImage.render(.preset(for: $0.salah)) }
        return ShieldConfiguration(
            backgroundBlurStyle: nil,
            backgroundColor: lock.map { Theme.uiShield($0.salah) } ?? Theme.uiShield,
            icon: sky ?? UIImage(named: "ShieldIcon"),
            title: .init(text: String(localized: "مقفل بواسطة صلاتي"), color: .white),
            subtitle: .init(text: subtitle, color: UIColor.white.withAlphaComponent(0.92)),
            primaryButtonLabel: .init(text: String(localized: "صلّيت"), color: Theme.uiCharcoal),
            primaryButtonBackgroundColor: Theme.uiPaper,
            secondaryButtonLabel: .init(text: String(localized: "إلغاء"), color: .white)
        )
    }
}
