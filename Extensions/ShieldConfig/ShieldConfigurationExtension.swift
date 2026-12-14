import ManagedSettings
import ManagedSettingsUI
import UIKit

/// الشاشة التي تظهر عند فتح تطبيق مقفل
/// الزر الأساسي: «صلّيت — افتح التطبيقات» يسجّل الصلاة ويفك القفل مباشرة.
/// الزر الثانوي: فك طارئ (ضمن الحد اليومي).
class ShieldConfigurationExtension: ShieldConfigurationDataSource {
    override func configuration(shielding application: Application) -> ShieldConfiguration {
        make(appName: application.localizedDisplayName)
    }

    override func configuration(shielding application: Application, in category: ActivityCategory) -> ShieldConfiguration {
        make(appName: application.localizedDisplayName)
    }

    override func configuration(shielding webDomain: WebDomain) -> ShieldConfiguration { make(appName: webDomain.domain) }

    override func configuration(shielding webDomain: WebDomain, in category: ActivityCategory) -> ShieldConfiguration {
        make(appName: webDomain.domain)
    }

    private func make(appName: String?) -> ShieldConfiguration {
        let st = SharedStore.shared
        let lock = st.activeLock

        let title: String
        if let lock, !lock.isTest {
            let date = DayKey.date(lock.day) ?? Date()
            title = String(localized: "حان وقت صلاة \(lock.salah.name(on: date))")
        } else if lock?.isTest == true {
            title = String(localized: "تجربة القفل")
        } else {
            title = String(localized: "حان وقت الصلاة")
        }

        var subtitle = "﴿إِنَّ الصَّلَاةَ كَانَتْ عَلَى الْمُؤْمِنِينَ كِتَابًا مَّوْقُوتًا﴾\n\n"
        if let appName, !appName.isEmpty {
            subtitle += String(localized: "«\(appName)» مقفل حتى تصلي.") + "\n"
        }
        subtitle += String(localized: "بعد الصلاة اضغط «صلّيت» لفتح التطبيقات.")

        // الفك الطارئ: يختفي الزر إذا انتهى الحد اليومي
        var secondary: ShieldConfiguration.Label?
        if lock?.isTest == true {
            secondary = .init(text: String(localized: "إنهاء التجربة"), color: Theme.uiBrand)
        } else {
            let limit = st.settings.emergencyDailyLimit
            let left = limit > 0 ? max(0, limit - st.emergencyCount(on: DayKey.of(Date()))) : nil
            if left == nil {
                secondary = .init(text: String(localized: "فك طارئ"), color: UIColor.white.withAlphaComponent(0.6))
            } else if let left, left > 0 {
                secondary = .init(text: String(localized: "فك طارئ (متبقٍ \(left))"), color: UIColor.white.withAlphaComponent(0.6))
            }
        }

        return ShieldConfiguration(
            backgroundBlurStyle: .systemUltraThinMaterialDark,
            backgroundColor: Theme.uiBackground,
            icon: UIImage(systemName: "moon.stars.fill")?
                .withConfiguration(UIImage.SymbolConfiguration(pointSize: 56, weight: .semibold))
                .withTintColor(Theme.uiBrand, renderingMode: .alwaysOriginal),
            title: .init(text: title, color: .white),
            subtitle: .init(text: subtitle, color: UIColor.white.withAlphaComponent(0.75)),
            primaryButtonLabel: .init(text: String(localized: "صلّيت — افتح التطبيقات"), color: .white),
            primaryButtonBackgroundColor: Theme.uiBrand,
            secondaryButtonLabel: secondary
        )
    }
}
