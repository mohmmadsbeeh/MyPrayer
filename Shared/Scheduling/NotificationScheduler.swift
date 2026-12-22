import Foundation
import UserNotifications

enum NotificationScheduler {
    private static let prefix = "prayer."
    static let prayedCategory = "PRAYER_ADHAN"
    /// «صلّيت» على الإشعار يفتح نافذة التسجيل داخل التطبيق
    static let actionPrayed = "PRAYED_OPEN"
    /// إشعارات لا تُمسح عند إعادة جدولة الأذان
    static let lockReturnID = "salati.lockreturn"
    static let shieldCheckInID = "salati.shieldcheckin"
    private static let timeEndedPrefix = "salati.timeended."

    static func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    static func authorizationStatus() async -> UNAuthorizationStatus {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    /// زر «صلّيت» على الإشعار: يفتح التطبيق على نافذة التسجيل
    static func registerCategories() {
        let prayed = UNNotificationAction(identifier: actionPrayed, title: String(localized: "صلّيت"), options: [.foreground])
        let cat = UNNotificationCategory(identifier: prayedCategory, actions: [prayed], intentIdentifiers: [])
        UNUserNotificationCenter.current().setNotificationCategories([cat])
    }

    private static func checkInContent(_ s: Salah, day: String, title: String, body: String) -> UNMutableNotificationContent {
        let c = UNMutableNotificationContent()
        c.title = title
        c.body = body
        c.sound = .default
        c.interruptionLevel = .timeSensitive
        c.categoryIdentifier = prayedCategory
        c.userInfo = ["salah": s.rawValue, "day": day]
        return c
    }

    private static func prayerName(_ s: Salah, day: String) -> String { s.name(on: DayKey.date(day) ?? Date()) }

    /// عودة القفل بعد «ذكّرني لاحقاً»
    static func scheduleLockReturn(_ s: Salah, day: String, at date: Date) {
        let c = checkInContent(s, day: day,
                               title: String(localized: "رجع القفل · حان وقت صلاة \(prayerName(s, day: day))"),
                               body: String(localized: "صلِّ ثم اضغط «صلّيت» لتُفتح التطبيقات."))
        let comps = DayKey.calendar.dateComponents([.calendar, .timeZone, .year, .month, .day, .hour, .minute, .second], from: date)
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [lockReturnID])
        center.add(UNNotificationRequest(identifier: lockReturnID, content: c,
                                         trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)))
    }

    static func cancelLockReturn() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [lockReturnID])
    }

    /// خرج وقت الصلاة ولم تُسجَّل
    static func notifyTimeEnded(_ s: Salah, day: String) {
        let c = checkInContent(s, day: day,
                               title: String(localized: "خرج وقت \(prayerName(s, day: day)) ولم تسجّلها"),
                               body: String(localized: "اضغط لتسجيلها: في وقتها، قضاءً، أو «فاتتني»."))
        UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: timeEndedPrefix + "\(day).\(s.rawValue)", content: c, trigger: nil))
    }

    /// احتياط لزر «صلّيت» على شاشة الحجب: إشعار يفتح التطبيق على التسجيل
    static func notifyShieldCheckIn(_ s: Salah, day: String) {
        let c = checkInContent(s, day: day,
                               title: String(localized: "سجّل صلاة \(prayerName(s, day: day))"),
                               body: String(localized: "اضغط هنا لفتح صلاتي وتسجيل صلاتك."))
        c.sound = nil
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: shieldCheckInID, content: c, trigger: nil))
    }

    /// يمسح إشعارات التسجيل المعروضة لصلاة سُجّلت
    static func clearDelivered(_ s: Salah, day: String) {
        let ids = [shieldCheckInID, lockReturnID, timeEndedPrefix + "\(day).\(s.rawValue)", "\(prefix)adhan.\(day).\(s.rawValue)"]
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: ids)
    }

    struct Planned: Equatable {
        let id: String
        let title: String
        let body: String
        let date: Date
        let sound: String?
        let salah: Salah?
        let day: String?
        let actionable: Bool
    }

    /// يبني قائمة الإشعارات (دالة نقية قابلة للاختبار). الحد الأقصى في iOS هو 64 إشعاراً معلّقاً.
    static func plan(now: Date, settings: AppSettings, mosque: Mosque?, log: PrayerLog, days: Int = 6, limit: Int = 60) -> [Planned] {
        guard settings.notificationsEnabled, settings.hasLocation else { return [] }
        let cal = DayKey.calendar
        var out: [Planned] = []

        for offset in 0..<days {
            guard let d = cal.date(byAdding: .day, value: offset, to: now),
                  let day = PrayerTimesService.times(on: d, settings: settings) else { continue }
            let dayKey = DayKey.of(day.date)
            for s in Salah.allCases {
                let adhan = day.time(s)
                let name = s.name(on: adhan)
                let sound = settings.adhanSound[s.rawValue].flatMap { $0.isEmpty ? nil : $0 }

                if settings.preAdhanMinutes > 0 {
                    let at = adhan.addingTimeInterval(TimeInterval(-settings.preAdhanMinutes * 60))
                    if at > now, settings.adhanNotify.contains(s) {
                        out.append(Planned(id: "\(prefix)pre.\(dayKey).\(s.rawValue)",
                                           title: String(localized: "صلاة \(name) بعد \(settings.preAdhanMinutes) دقيقة"),
                                           body: String(localized: "استعد للصلاة"),
                                           date: at, sound: nil, salah: nil, day: nil, actionable: false))
                    }
                }

                if adhan > now, settings.adhanNotify.contains(s) {
                    let locked = settings.lockEnabled && settings.lockedPrayers.contains(s)
                    out.append(Planned(id: "\(prefix)adhan.\(dayKey).\(s.rawValue)",
                                       title: String(localized: "حان وقت صلاة \(name)"),
                                       body: locked ? String(localized: "حيّ على الصلاة. ستُقفل التطبيقات المشتتة حتى تصلي.")
                                                    : String(localized: "حيّ على الصلاة، حيّ على الفلاح"),
                                       date: adhan, sound: sound, salah: s, day: dayKey, actionable: true))
                }

                // منبّه الفجر المتكرر حتى تسجّل الصلاة
                if s == .fajr, settings.fajrAlarm, log.prayed(.fajr, day: dayKey) == nil, !log.isMissed(.fajr, day: dayKey) {
                    for k in 1...max(1, settings.fajrAlarmRepeats) {
                        let at = adhan.addingTimeInterval(TimeInterval(k * 5 * 60))
                        if at > now, at < day.sunrise {
                            out.append(Planned(id: "\(prefix)fajrrep.\(dayKey).\(k)",
                                               title: String(localized: "الصلاة خير من النوم"),
                                               body: String(localized: "قم لصلاة الفجر، ثم اضغط «صلّيت» لإيقاف التنبيه."),
                                               date: at, sound: sound, salah: .fajr, day: dayKey, actionable: true))
                        }
                    }
                }

                if let mosque, settings.iqamaNotify, settings.iqamaReminderMinutes > 0,
                   let iq = PrayerTimesService.iqama(s, adhan: adhan, mosque: mosque) {
                    let at = iq.addingTimeInterval(TimeInterval(-settings.iqamaReminderMinutes * 60))
                    if at > now, at > adhan {
                        out.append(Planned(id: "\(prefix)iqama.\(dayKey).\(s.rawValue)",
                                           title: String(localized: "الإقامة بعد \(settings.iqamaReminderMinutes) دقيقة"),
                                           body: String(localized: "صلاة \(name) في \(mosque.name)"),
                                           date: at, sound: nil, salah: nil, day: nil, actionable: false))
                    }
                }
            }
        }
        return Array(out.sorted { $0.date < $1.date }.prefix(limit))
    }

    static func reschedule(now: Date = Date(), completion: (() -> Void)? = nil) {
        let center = UNUserNotificationCenter.current()
        let st = SharedStore.shared
        let planned = plan(now: now, settings: st.settings, mosque: st.mosque, log: st.log)
        center.getPendingNotificationRequests { pending in
            let ours = pending.map(\.identifier).filter { $0.hasPrefix(prefix) }
            center.removePendingNotificationRequests(withIdentifiers: ours)
            let cal = DayKey.calendar
            for p in planned {
                let c = UNMutableNotificationContent()
                c.title = p.title
                c.body = p.body
                c.sound = p.sound.map { UNNotificationSound(named: UNNotificationSoundName($0)) } ?? .default
                c.interruptionLevel = .timeSensitive
                if p.actionable, let s = p.salah, let day = p.day {
                    c.categoryIdentifier = prayedCategory
                    c.userInfo = ["salah": s.rawValue, "day": day]
                }
                let comps = cal.dateComponents([.calendar, .timeZone, .year, .month, .day, .hour, .minute], from: p.date)
                center.add(UNNotificationRequest(identifier: p.id, content: c,
                                                 trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)))
            }
            completion?()
        }
    }

    static func cancelFajrRepeats(day: String) {
        let ids = (1...10).map { "\(prefix)fajrrep.\(day).\($0)" }
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ids)
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: ids)
    }
}
