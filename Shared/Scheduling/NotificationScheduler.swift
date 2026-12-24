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
    /// في userInfo لإشعار الأذان: معرّف الصوت لتشغيل الأذان كاملاً داخل التطبيق
    static let adhanVoiceKey = "adhanVoice"
    /// في userInfo لتذكير الورد: الضغط يفتح المصحف
    static let wirdKey = "wird"
    /// في userInfo لتذكير الأذكار: أي أذكار تُفتح
    static let adhkarKey = "adhkar"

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

    enum Sound: Equatable {
        /// نغمة iOS الافتراضية
        case tone
        /// إشعار بلا صوت
        case silent
        /// مقطع أذان من Library/Sounds
        case clip(String)
    }

    struct Planned: Equatable {
        let id: String
        let title: String
        let body: String
        let date: Date
        let sound: Sound
        let salah: Salah?
        let day: String?
        let actionable: Bool
        /// صوت الأذان الكامل الذي يُشغَّل داخل التطبيق عند فتح الإشعار
        var adhanVoice: String? = nil
        /// يفتح ورد القرآن عند الضغط
        var opensWird = false
        /// يفتح أذكار الصباح أو المساء أو النوم
        var opensAdhkar: AdhkarNow.Session? = nil
    }

    /// صوت إشعار الأذان حسب تنبيه الصلاة؛ صوت خاص محذوف يرجع للصوت الافتراضي
    static func sound(for alert: SalahAlert, salah: Salah, clipExists: (String) -> Bool) -> (Sound, String?) {
        switch alert.kind {
        case .tone: return (.tone, nil)
        case .silent: return (.silent, nil)
        case .adhan:
            let builtin = AdhanVoice.builtins.contains { $0.id == alert.voice }
            let id = builtin || clipExists(alert.voice) ? alert.voice : AdhanVoice.defaultID(for: salah)
            return (.clip("\(id).caf"), id)
        }
    }

    /// يبني قائمة الإشعارات (دالة نقية قابلة للاختبار). الحد الأقصى في iOS هو 64 إشعاراً معلّقاً.
    static func plan(now: Date, settings: AppSettings, mosque: Mosque?, log: PrayerLog, sunnah: [String: Set<String>] = [:], quran: QuranState = QuranState(), adhkar: AdhkarState = AdhkarState(), days: Int = 6, limit: Int = 60,
                     clipExists: (String) -> Bool = AdhanLibrary.clipExists) -> [Planned] {
        guard settings.notificationsEnabled, settings.hasLocation else { return [] }
        let cal = DayKey.calendar
        var out: [Planned] = []

        for offset in 0..<days {
            guard let d = cal.date(byAdding: .day, value: offset, to: now),
                  let day = PrayerTimesService.times(on: d, settings: settings) else { continue }
            let dayKey = DayKey.of(day.date)
            // يومان فقط: عدد الإشعارات المعلّقة محدود، والأذان أولى
            if offset < 2 {
                for r in Sunnah.reminders(day: day, settings: settings, done: sunnah) where r.date > now {
                    out.append(Planned(id: "\(prefix)sunnah.\(r.id)", title: r.title, body: r.body, date: r.date,
                                       sound: .tone, salah: nil, day: nil, actionable: false))
                }
                if let m = quran.reminder, !quran.isDone(dayKey), let at = DayKey.date(day.date, minute: m), at > now {
                    out.append(Planned(id: "\(prefix)wird.\(dayKey)", title: String(localized: "وردك من القرآن"),
                                       body: String(localized: "بقي لك \(quran.goal - quran.readCount(dayKey)) من صفحات اليوم."),
                                       date: at, sound: .tone, salah: nil, day: nil, actionable: false, opensWird: true))
                }
                for r in adhkarReminders(adhkar, day: day) where r.at > now {
                    out.append(Planned(id: "\(prefix)adhkar.\(r.session.rawValue).\(dayKey)", title: r.title, body: r.body,
                                       date: r.at, sound: .tone, salah: nil, day: nil, actionable: false, opensAdhkar: r.session))
                }
            }
            for s in Salah.allCases {
                let adhan = day.time(s)
                let name = s.name(on: adhan)
                let alert = settings.alert(for: s)
                let (sound, voice) = Self.sound(for: alert, salah: s, clipExists: clipExists)
                // تذكير ما قبل الأذان بنغمة، إلا إن كانت الصلاة صامتة
                let reminder: Sound = alert.kind == .silent ? .silent : .tone

                if settings.preAdhanMinutes > 0 {
                    let at = adhan.addingTimeInterval(TimeInterval(-settings.preAdhanMinutes * 60))
                    if at > now {
                        out.append(Planned(id: "\(prefix)pre.\(dayKey).\(s.rawValue)",
                                           title: String(localized: "صلاة \(name) بعد \(settings.preAdhanMinutes) دقيقة"),
                                           body: String(localized: "استعد للصلاة"),
                                           date: at, sound: reminder, salah: nil, day: nil, actionable: false))
                    }
                }

                // سُجّلت قبل أذانها: جُمعت مع التي قبلها
                if adhan > now, log.prayed(s, day: dayKey) == nil {
                    let locked = settings.lockEnabled && settings.lockedPrayers.contains(s)
                        && !settings.isJoinedElsewhere(s, day: dayKey)
                    out.append(Planned(id: "\(prefix)adhan.\(dayKey).\(s.rawValue)",
                                       title: String(localized: "حان وقت صلاة \(name)"),
                                       body: locked ? String(localized: "حيّ على الصلاة. ستُقفل التطبيقات المشتتة حتى تصلي.")
                                                    : String(localized: "حيّ على الصلاة، حيّ على الفلاح"),
                                       date: adhan, sound: sound, salah: s, day: dayKey, actionable: true,
                                       adhanVoice: voice))
                }

                // منبّه الفجر المتكرر حتى تسجّل الصلاة
                if s == .fajr, settings.fajrAlarm, !settings.fajrAlarmSystem, log.prayed(.fajr, day: dayKey) == nil, !log.isMissed(.fajr, day: dayKey) {
                    for k in 1...max(1, settings.fajrAlarmRepeats) {
                        let at = adhan.addingTimeInterval(TimeInterval(k * 5 * 60))
                        if at > now, at < day.sunrise {
                            out.append(Planned(id: "\(prefix)fajrrep.\(dayKey).\(k)",
                                               title: String(localized: "الصلاة خير من النوم"),
                                               body: String(localized: "قم لصلاة الفجر، ثم اضغط «صلّيت» لإيقاف التنبيه."),
                                               date: at, sound: sound == .silent ? .tone : sound,
                                               salah: .fajr, day: dayKey, actionable: true))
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
                                           date: at, sound: .tone, salah: nil, day: nil, actionable: false))
                    }
                }
            }
        }
        return Array(out.sorted { $0.date < $1.date }.prefix(limit))
    }

    private static func adhkarReminders(_ a: AdhkarState, day: DayTimes) -> [(session: AdhkarNow.Session, at: Date, title: String, body: String)] {
        let key = DayKey.of(day.date)
        var out: [(session: AdhkarNow.Session, at: Date, title: String, body: String)] = []
        if let m = a.morning, !a.isDone("morning", day: key) {
            out.append((.morning, day.time(.fajr).addingTimeInterval(TimeInterval(m * 60)),
                        String(localized: "أذكار الصباح"), String(localized: "ابدأ يومك بذكر الله.")))
        }
        if let m = a.evening, !a.isDone("evening", day: key) {
            out.append((.evening, day.time(.asr).addingTimeInterval(TimeInterval(m * 60)),
                        String(localized: "أذكار المساء"), String(localized: "دقائق قليلة قبل أن يمضي المساء.")))
        }
        if let m = a.sleep, let at = DayKey.date(day.date, minute: m), !a.isDone("sleep", day: AdhkarNow.night(at)) {
            out.append((.sleep, at, String(localized: "أذكار النوم"), String(localized: "اقرأها قبل أن تنام.")))
        }
        return out
    }

    static func reschedule(now: Date = Date(), completion: (() -> Void)? = nil) {
        let center = UNUserNotificationCenter.current()
        let st = SharedStore.shared
        let planned = plan(now: now, settings: st.settings, mosque: st.mosque, log: st.log, sunnah: st.sunnah, quran: st.quran, adhkar: st.adhkar)
        center.getPendingNotificationRequests { pending in
            let ours = pending.map(\.identifier).filter { $0.hasPrefix(prefix) }
            center.removePendingNotificationRequests(withIdentifiers: ours)
            let cal = DayKey.calendar
            for p in planned {
                let c = UNMutableNotificationContent()
                c.title = p.title
                c.body = p.body
                switch p.sound {
                case .tone: c.sound = .default
                case .silent: c.sound = nil
                case .clip(let file): c.sound = UNNotificationSound(named: UNNotificationSoundName(file))
                }
                c.interruptionLevel = .timeSensitive
                if p.opensWird { c.userInfo = [wirdKey: true] }
                if let s = p.opensAdhkar { c.userInfo = [adhkarKey: s.rawValue] }
                if p.actionable, let s = p.salah, let day = p.day {
                    c.categoryIdentifier = prayedCategory
                    var info: [String: Any] = ["salah": s.rawValue, "day": day]
                    if let v = p.adhanVoice { info[adhanVoiceKey] = v }
                    c.userInfo = info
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
