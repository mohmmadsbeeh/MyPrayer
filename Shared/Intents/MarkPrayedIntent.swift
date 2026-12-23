import AppIntents
import Foundation
import WidgetKit

/// تسجيل صلاة من الأداة التفاعلية أو من الاختصارات، ويفك القفل
struct MarkPrayedIntent: AppIntent {
    static var title: LocalizedStringResource = "سجّل صلاتي"
    static var description = IntentDescription("سجّل أنك صلّيت الصلاة الحالية وافتح التطبيقات المقفلة.")

    @Parameter(title: "الصلاة")
    var salahRaw: String

    @Parameter(title: "اليوم")
    var day: String

    init() {}

    init(salah: Salah, day: String) {
        self.salahRaw = salah.rawValue
        self.day = day
    }

    func perform() async throws -> some IntentResult {
        guard let s = Salah(rawValue: salahRaw) else { return .result() }
        LockScheduler.markPrayed(s, day: day, at: LockScheduler.quickPlace(s, day: day))
        NotificationScheduler.reschedule()
        return .result()
    }
}

/// اختصار Siri: «سجّل صلاتي» يسجّل الصلاة الحالية
struct MarkCurrentPrayerIntent: AppIntent {
    static var title: LocalizedStringResource = "سجّل الصلاة الحالية"

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let settings = SharedStore.shared.settings
        let now = Date()
        guard let s = PrayerTimesService.current(at: now, settings: settings)
            .flatMap({ settings.checkInTarget($0, day: DayKey.of(now), log: SharedStore.shared.log) }) else {
            return .result(dialog: "لم يدخل وقت أي صلاة بعد.")
        }
        LockScheduler.markPrayed(s, day: DayKey.of(now), at: LockScheduler.quickPlace(s, day: DayKey.of(now)))
        NotificationScheduler.reschedule()
        return .result(dialog: "تم تسجيل صلاة \(s.name). تقبّل الله.")
    }
}
