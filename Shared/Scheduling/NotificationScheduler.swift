import Foundation
import UserNotifications

enum NotificationScheduler {
    private static let prefix = "prayer."

    static func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    /// يجدول إشعارات الأذان وتذكير الإقامة لستة أيام (حد iOS هو 64 إشعاراً معلّقاً)
    static func reschedule(now: Date = Date()) {
        let center = UNUserNotificationCenter.current()
        center.getPendingNotificationRequests { pending in
            let ours = pending.map(\.identifier).filter { $0.hasPrefix(prefix) }
            center.removePendingNotificationRequests(withIdentifiers: ours)

            let st = SharedStore.shared
            let settings = st.settings
            let mosque = st.mosque
            guard settings.notificationsEnabled else { return }

            let cal = Calendar.current
            let fields: Set<Calendar.Component> = [.year, .month, .day, .hour, .minute]
            var count = 0

            for offset in 0..<6 {
                guard let d = cal.date(byAdding: .day, value: offset, to: now),
                      let day = PrayerTimesService.times(on: d, settings: settings) else { continue }
                for s in Salah.allCases {
                    let adhan = day.time(s)
                    let name = s.name(on: adhan)

                    if adhan > now, count < 62 {
                        let c = UNMutableNotificationContent()
                        c.title = "حان وقت صلاة \(name)"
                        let locked = settings.lockEnabled && settings.lockedPrayers.contains(s)
                        c.body = locked ? "حيّ على الصلاة. ستُقفل التطبيقات المشتتة حتى تصلي." : "حيّ على الصلاة، حيّ على الفلاح"
                        c.sound = .default
                        c.interruptionLevel = .timeSensitive
                        add(center, id: "\(prefix)adhan.\(DayKey.of(adhan)).\(s.rawValue)", content: c,
                            comps: cal.dateComponents(fields, from: adhan))
                        count += 1
                    }

                    if let mosque, settings.iqamaReminderMinutes > 0,
                       let iq = PrayerTimesService.iqama(s, adhan: adhan, mosque: mosque) {
                        let at = iq.addingTimeInterval(TimeInterval(-settings.iqamaReminderMinutes * 60))
                        if at > now, at > adhan, count < 62 {
                            let c = UNMutableNotificationContent()
                            c.title = "الإقامة بعد \(settings.iqamaReminderMinutes) دقائق"
                            c.body = "صلاة \(name) في \(mosque.name)"
                            c.sound = .default
                            c.interruptionLevel = .timeSensitive
                            add(center, id: "\(prefix)iqama.\(DayKey.of(adhan)).\(s.rawValue)", content: c,
                                comps: cal.dateComponents(fields, from: at))
                            count += 1
                        }
                    }
                }
            }
        }
    }

    private static func add(_ center: UNUserNotificationCenter, id: String, content: UNMutableNotificationContent, comps: DateComponents) {
        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
        center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }
}
