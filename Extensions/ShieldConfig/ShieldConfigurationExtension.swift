import ManagedSettings
import ManagedSettingsUI
import UIKit

/// شكل الشاشة التي تظهر عند فتح تطبيق مقفل
class ShieldConfigurationExtension: ShieldConfigurationDataSource {
    override func configuration(shielding application: Application) -> ShieldConfiguration { make() }

    override func configuration(shielding application: Application, in category: ActivityCategory) -> ShieldConfiguration { make() }

    override func configuration(shielding webDomain: WebDomain) -> ShieldConfiguration { make() }

    override func configuration(shielding webDomain: WebDomain, in category: ActivityCategory) -> ShieldConfiguration { make() }

    private func make() -> ShieldConfiguration {
        let gold = Theme.uiGold
        let lock = SharedStore.shared.activeLock
        let title: String
        if let lock {
            let date = DayKey.date(lock.day) ?? Date()
            title = String(localized: "حان وقت صلاة \(lock.salah.name(on: date))")
        } else {
            title = String(localized: "حان وقت الصلاة")
        }

        return ShieldConfiguration(
            backgroundBlurStyle: .systemThickMaterialDark,
            backgroundColor: Theme.uiDeep,
            icon: UIImage(systemName: "moon.stars.fill")?.withTintColor(gold, renderingMode: .alwaysOriginal),
            title: ShieldConfiguration.Label(text: title, color: .white),
            subtitle: ShieldConfiguration.Label(
                text: "﴿إِنَّ الصَّلَاةَ كَانَتْ عَلَى الْمُؤْمِنِينَ كِتَابًا مَّوْقُوتًا﴾\n" + String(localized: "صلِّ أولاً، ثم افتح «صلاتي» واضغط «صلّيت» لفتح التطبيقات."),
                color: UIColor.white.withAlphaComponent(0.8)
            ),
            primaryButtonLabel: ShieldConfiguration.Label(text: String(localized: "حسناً، سأصلي الآن"), color: .black),
            primaryButtonBackgroundColor: gold,
            secondaryButtonLabel: ShieldConfiguration.Label(text: String(localized: "ذكّرني بفتح صلاتي"), color: gold)
        )
    }
}
