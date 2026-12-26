import Foundation
import DeviceActivity
import FamilyControls
import ManagedSettings
import WidgetKit

extension ManagedSettingsStore.Name {
    static let salah = Self("salah")
}

/// نافذة قفل لصلاة واحدة
struct LockWindow: Identifiable, Equatable {
    let salah: Salah
    let day: String
    let start: Date
    let end: Date
    var id: String { "\(day)|\(salah.rawValue)" }
}

/// يقفل التطبيقات المختارة عند وقت كل صلاة حتى تسجّل أنك صلّيت أو يخرج وقتها.
///
/// الفكرة: نسجّل عند Screen Time نافذة يومية متكررة (DeviceActivitySchedule) لكل صلاة، بالساعة
/// والدقيقة فقط: النوافذ المربوطة بتاريخ لم توقظ الإضافة على الجهاز.
/// عند كل نافذة تفعّل إضافة ActivityMonitor الدرع ثم تعدّل أوقات بقية الصلوات (تتغيّر دقيقة أو دقيقتين
/// كل يوم). وإن فات التعديل يبقى القفل يعمل بوقت الأمس.
///
/// نهاية نافذة هي بداية التي بعدها (العصر ينتهي عند المغرب)، وiOS قد يبلّغ بالنهاية أولاً،
/// و`stopMonitoring` يستدعي `intervalDidEnd`. لذلك لا توقف الإضافة نافذة جارية أبداً.
enum LockScheduler {
    static let store = ManagedSettingsStore(named: .salah)
    private static let prefix = "salah"
    private static let snoozePrefix = "snooze"
    /// نافذة يومية تعمل حتى مع إيقاف القفل: تجدّد التنبيهات والجدولة
    static let heartbeat = DeviceActivityName("heartbeat")
    /// Screen Time يشترط ألا تقل النافذة عن 15 دقيقة
    static let minimumWindow: TimeInterval = 15 * 60
    /// فرق مقبول بين وقت النافذة ولحظة تبليغ iOS عنها (قد تكون مسجّلة بوقت يوم سابق)
    static let tolerance: TimeInterval = 10 * 60

    // MARK: Names

    static func activityName(_ s: Salah) -> DeviceActivityName {
        DeviceActivityName("\(prefix)|\(s.rawValue)")
    }

    static func snoozeName(_ s: Salah, day: String) -> DeviceActivityName {
        DeviceActivityName("\(snoozePrefix)|\(s.rawValue)|\(day)")
    }

    /// يقبل أيضاً أسماء النسخ السابقة التي فيها تاريخ
    static func parse(_ name: DeviceActivityName) -> Salah? {
        let parts = name.rawValue.split(separator: "|").map(String.init)
        guard parts.count >= 2, parts[0] == prefix else { return nil }
        return Salah(rawValue: parts[1])
    }

    static func parseSnooze(_ name: DeviceActivityName) -> (salah: Salah, day: String)? {
        let parts = name.rawValue.split(separator: "|").map(String.init)
        guard parts.count == 3, parts[0] == snoozePrefix, let s = Salah(rawValue: parts[1]) else { return nil }
        return (s, parts[2])
    }

    static func emergencyKey(_ s: Salah, day: String) -> String { "\(day)|\(s.rawValue)" }

    // MARK: Windows

    /// من الأذان (أو الإقامة) مع التأخير، حتى خروج وقت الصلاة.
    /// لا نافذة إن بقي من الوقت أقل من 15 دقيقة بعد البداية.
    static func lockWindow(for s: Salah, day: DayTimes, settings: AppSettings, mosque: Mosque?) -> (start: Date, end: Date)? {
        let adhan = day.time(s)
        var start = adhan
        if settings.lockTrigger == .iqama, let iq = PrayerTimesService.iqama(s, adhan: adhan, mosque: mosque) {
            start = iq
        }
        start = start.addingTimeInterval(TimeInterval(settings.lockDelayMinutes * 60))
        let end = PrayerTimesService.endTime(s, day: day, settings: settings)
        guard end.timeIntervalSince(start) >= minimumWindow else { return nil }
        return (start, end)
    }

    /// كل النوافذ التي تبدأ في يوم معيّن
    static func windows(on date: Date, settings: AppSettings, mosque: Mosque?) -> [LockWindow] {
        guard let day = PrayerTimesService.times(on: date, settings: settings) else { return [] }
        let key = DayKey.of(day.date)
        return Salah.allCases.compactMap { s in
            // الجمع في السفر: قفل واحد للصلاتين
            if settings.isJoinedElsewhere(s, day: key) { return nil }
            let other = settings.jamPartner(of: s, day: key)
            guard settings.lockedPrayers.contains(s) || other.map(settings.lockedPrayers.contains) == true,
                  let w = lockWindow(for: s, day: day, settings: settings, mosque: mosque) else { return nil }
            return LockWindow(salah: s, day: key, start: w.start, end: w.end)
        }
    }

    /// النوافذ القادمة (خلال 24 ساعة إن لم يُحدَّد)
    static func upcomingWindows(now: Date = Date(), settings: AppSettings? = nil, mosque: Mosque?? = nil,
                                hours: Double = 24) -> [LockWindow] {
        let st = SharedStore.shared
        let settings = settings ?? st.settings
        let mosque = mosque ?? st.mosque
        let cal = DayKey.calendar
        let horizon = now.addingTimeInterval(hours * 3600)
        return (0...Int((hours / 24).rounded(.up)))
            .compactMap { cal.date(byAdding: .day, value: $0, to: now) }
            .flatMap { windows(on: $0, settings: settings, mosque: mosque) }
            .filter { $0.start > now && $0.start < horizon }
            .sorted { $0.start < $1.start }
    }

    /// النافذة الجارية الآن (تشمل عشاء الأمس بعد منتصف الليل)
    static func currentWindow(now: Date = Date(), settings: AppSettings, mosque: Mosque?) -> LockWindow? {
        let cal = DayKey.calendar
        return [-1, 0]
            .compactMap { cal.date(byAdding: .day, value: $0, to: now) }
            .flatMap { windows(on: $0, settings: settings, mosque: mosque) }
            .filter { $0.start <= now && now < $0.end }
            .max { $0.start < $1.start }
    }

    /// خروج وقت الصلاة لقفل معيّن
    static func prayerEnd(_ s: Salah, day: String, settings: AppSettings) -> Date? {
        guard let date = DayKey.date(day), let times = PrayerTimesService.times(on: date, settings: settings) else { return nil }
        return PrayerTimesService.endTime(s, day: times, settings: settings)
    }

    /// متى يعود القفل بعد «ذكّرني لاحقاً»، ومتى تنتهي نافذة المهلة في Screen Time.
    /// nil = يخرج وقت الصلاة قبل انتهاء المهلة، فلا يعود القفل.
    static func snoozePlan(now: Date, minutes: Int, prayerEnd: Date?) -> (resume: Date, activityEnd: Date)? {
        let resume = now.addingTimeInterval(TimeInterval(max(1, minutes) * 60))
        if let prayerEnd, resume >= prayerEnd { return nil }
        let end = max(prayerEnd ?? resume, resume.addingTimeInterval(minimumWindow))
        return (resume, end)
    }

    // MARK: Scheduling

    /// الساعة والدقيقة فقط عن قصد: لا يوم ولا شهر ولا سنة
    static func components(_ d: Date) -> DateComponents {
        DayKey.calendar.dateComponents([.hour, .minute, .second], from: d)
    }

    static func schedule(from start: Date, to end: Date, repeats: Bool = true) -> DeviceActivitySchedule {
        DeviceActivitySchedule(intervalStart: components(start), intervalEnd: components(end), repeats: repeats)
    }

    /// هل المسجَّل عند iOS هو نفس النافذة؟
    static func matches(_ sch: DeviceActivitySchedule?, _ w: LockWindow) -> Bool {
        func key(_ c: DateComponents) -> [Int?] { [c.year, c.month, c.day, c.hour, c.minute, c.second ?? 0] }
        guard let sch else { return false }
        return sch.repeats && key(sch.intervalStart) == key(components(w.start)) && key(sch.intervalEnd) == key(components(w.end))
    }

    /// نافذة واحدة لكل صلاة: الجارية الآن إن وُجدت، وإلا القادمة
    static func wantedWindows(now: Date, settings: AppSettings, mosque: Mosque?) -> [LockWindow] {
        let current = currentWindow(now: now, settings: settings, mosque: mosque)
        var seen: Set<Salah> = []
        // 48 ساعة: الصلاة قد تتقدّم دقيقة كل يوم فتقع خارج 24
        return ([current].compactMap { $0 } + upcomingWindows(now: now, settings: settings, mosque: .some(mosque), hours: 48))
            .filter { seen.insert($0.salah).inserted }
    }

    struct Changes: Equatable {
        var stop: [String] = []
        var start: [LockWindow] = []
    }

    /// ما يلزم تغييره عند iOS (دالة نقية قابلة للاختبار).
    /// - registered: الاسم، وهل وقته هو المطلوب.
    /// - running: الصلاة الجارية. التطبيق يحدّثها، والإضافة لا تمسّها لأن الإيقاف يوقظها من جديد.
    /// - caller: النافذة التي أيقظت الإضافة، لا تُمَس.
    static func changes(registered: [String: Bool], wanted: [LockWindow], keep: Set<String>,
                        fromApp: Bool, running: Salah? = nil, caller: String? = nil) -> Changes {
        var out = Changes()
        let names = Set(wanted.map { activityName($0.salah).rawValue })
        out.stop = registered.keys.filter { !names.contains($0) && !keep.contains($0) && $0 != caller }
        for w in wanted {
            let name = activityName(w.salah).rawValue
            if name == caller { continue }
            switch registered[name] {
            case nil: out.start.append(w)
            case false? where fromApp || w.salah != running:
                out.stop.append(name)
                out.start.append(w)
            default: break
            }
        }
        out.stop.sort()
        return out
    }

    /// يطابق المسجَّل عند iOS مع النوافذ المطلوبة
    static func reschedule(now: Date = Date(), caller: DeviceActivityName? = nil) {
        let center = DeviceActivityCenter()
        let st = SharedStore.shared
        let settings = st.settings
        let fromApp = AppGroup.isApp

        // داخل الإضافة قد يقرأ iOS الإذن «غير محدد» مع أنه ممنوح: نجرّب التسجيل ولا نبني على القراءة
        if AuthorizationCenter.shared.authorizationStatus != .denied, !center.activities.contains(heartbeat) {
            // نبضة يومية (من 3:00 إلى 3:15) تُبقي التنبيهات مجدولة حتى لو لم يُفتح التطبيق
            let hb = DeviceActivitySchedule(intervalStart: DateComponents(hour: 3, minute: 0),
                                            intervalEnd: DateComponents(hour: 3, minute: 15),
                                            repeats: true)
            try? center.startMonitoring(heartbeat, during: hb)
        }

        let current = currentWindow(now: now, settings: settings, mosque: st.mosque)
        var wanted = wantedWindows(now: now, settings: settings, mosque: st.mosque)
        if !settings.lockEnabled || !st.hasSelection { wanted = [] }
        // الإضافة لا تلغي شيئاً إن لم تستطع قراءة الإعدادات
        if wanted.isEmpty, !fromApp { return }

        var keep: Set<String> = [heartbeat.rawValue]
        if let lock = st.activeLock {
            keep.insert(activityName(lock.salah).rawValue)
            if lock.isSnoozed { keep.insert(snoozeName(lock.salah, day: lock.day).rawValue) }
        }
        let byName = Dictionary(wanted.map { (activityName($0.salah).rawValue, $0) }, uniquingKeysWith: { a, _ in a })
        var registered: [String: Bool] = [:]
        for a in center.activities { registered[a.rawValue] = byName[a.rawValue].map { matches(center.schedule(for: a), $0) } ?? true }

        let c = changes(registered: registered, wanted: wanted, keep: keep, fromApp: fromApp,
                        running: current?.salah, caller: caller?.rawValue)
        if !c.stop.isEmpty { center.stopMonitoring(c.stop.map { DeviceActivityName($0) }) }
        var failure: String?
        for w in c.start {
            if let e = monitor(activityName(w.salah), from: w.start, to: w.end) { failure = failure ?? e }
        }
        if let failure { st.trace("لم يقبل iOS جدولة القفل: \(failure)") }
    }

    /// يعيد نص الخطأ إن رفض iOS
    @discardableResult
    private static func monitor(_ name: DeviceActivityName, from start: Date, to end: Date, repeats: Bool = true) -> String? {
        do {
            try DeviceActivityCenter().startMonitoring(name, during: schedule(from: start, to: end, repeats: repeats))
            return nil
        } catch {
            return "\(error)"
        }
    }

    /// الأقفال المسجّلة فعلاً عند iOS (للفحص)
    static var registeredCount: Int { DeviceActivityCenter().activities.filter { parse($0) != nil }.count }

    /// يصلح الحالة إن فاتت الإضافة حدثاً: يقفل داخل نافذة لم تُسجَّل صلاتها،
    /// يعيد القفل بعد انتهاء المهلة، ويرفعه بعد خروج الوقت.
    static func syncNow(now: Date = Date()) {
        let st = SharedStore.shared
        let settings = st.settings
        if let lock = st.activeLock {
            if !lock.isTest, let end = prayerEnd(lock.salah, day: lock.day, settings: settings), now >= end {
                // خرج وقتها: قد تكون نافذة الصلاة التالية بدأت الآن، فنكمل
                clearLock()
            } else {
                if let until = lock.snoozedUntil {
                    if now >= until { resumeAfterSnooze(lock.salah, day: lock.day) }
                } else {
                    // القفل محفوظ عندنا؛ نتأكد أن الدرع قائم فعلاً
                    applyShield()
                }
                return
            }
        }
        guard settings.lockEnabled, let w = currentWindow(now: now, settings: settings, mosque: st.mosque) else { return }
        if beginLock(w.salah, day: w.day) == .locked {
            st.trace("قفل \(w.salah.name): \(LockOutcome.locked.text) (استدراك)")
        }
    }

    // MARK: Events (من إضافة المراقبة)

    /// بلّغ iOS ببداية نافذة
    static func windowStarted(_ s: Salah, now: Date = Date()) {
        let st = SharedStore.shared
        let outcome: LockOutcome
        if let w = startedWindow(s, now: now, settings: st.settings, mosque: st.mosque) {
            outcome = beginLock(s, day: w.day)
        } else {
            outcome = !st.settings.lockEnabled || !st.settings.hasLocation ? .disabled : .outsideWindow
        }
        st.trace("بداية \(s.name): \(outcome.text)")
    }

    /// بلّغ iOS بنهاية نافذة. يبلّغ أيضاً حين نوقفها نحن، فلا نفك القفل إلا إن خرج الوقت فعلاً.
    static func windowEnded(_ s: Salah, now: Date = Date()) {
        let st = SharedStore.shared
        guard let w = endedWindow(s, now: now, settings: st.settings, mosque: st.mosque) else { return }
        endLock(s, day: w.day)
        // إيقاف نافذة لم تبدأ بعد يصل أيضاً كنهاية: لا يُكتب في السجل
        if now.timeIntervalSince(w.end) < 3600 { st.trace("نهاية \(s.name)") }
        // الصلاة التالية تبدأ في اللحظة نفسها: نقفل لها هنا إن سبقت النهايةُ البداية
        syncNow(now: max(now, w.end))
    }

    private static func windowsAround(_ s: Salah, _ now: Date, settings: AppSettings, mosque: Mosque?) -> [LockWindow] {
        [-1, 0, 1]
            .compactMap { DayKey.calendar.date(byAdding: .day, value: $0, to: now) }
            .flatMap { windows(on: $0, settings: settings, mosque: mosque) }
            .filter { $0.salah == s }
    }

    /// أي يوم تخصّه البداية التي بلّغ عنها iOS
    static func startedWindow(_ s: Salah, now: Date, settings: AppSettings, mosque: Mosque?) -> LockWindow? {
        windowsAround(s, now, settings: settings, mosque: mosque).last { contains($0, now) }
    }

    /// أي نافذة انتهت الآن. nil = النهاية مبكرة (نحن أوقفناها)
    static func endedWindow(_ s: Salah, now: Date, settings: AppSettings, mosque: Mosque?) -> LockWindow? {
        let all = windowsAround(s, now, settings: settings, mosque: mosque)
        if all.contains(where: { $0.start <= now && !hasEnded($0.end, now: now) }) { return nil }
        return all.last { hasEnded($0.end, now: now) }
    }

    static func contains(_ w: LockWindow, _ now: Date) -> Bool {
        now >= w.start.addingTimeInterval(-tolerance) && now < w.end
    }

    static func hasEnded(_ end: Date, now: Date) -> Bool { now >= end.addingTimeInterval(-tolerance) }

    // MARK: تجربة الإضافة

    /// طريقتان لتسجيل نافذة بدأت قبل دقيقة: أيهما توقظ الإضافة على هذا الجهاز؟
    enum Probe: String, CaseIterable {
        case clock, dated

        var name: DeviceActivityName { DeviceActivityName("probe|\(rawValue)") }
        var label: String { self == .clock ? "بالساعة" : "بالتاريخ" }
        init?(_ activity: DeviceActivityName) {
            guard let p = Probe.allCases.first(where: { $0.name == activity }) else { return nil }
            self = p
        }
    }

    /// يسجّل التجربتين. يعيد خطأ iOS إن رفض
    static func startProbes(now: Date = Date()) -> String? {
        stopProbes()
        let start = now.addingTimeInterval(-60), end = now.addingTimeInterval(20 * 60)
        func dated(_ d: Date) -> DateComponents {
            DayKey.calendar.dateComponents([.calendar, .timeZone, .month, .day, .hour, .minute, .second], from: d)
        }
        do {
            let center = DeviceActivityCenter()
            try center.startMonitoring(Probe.clock.name, during: schedule(from: start, to: end))
            try center.startMonitoring(Probe.dated.name, during: DeviceActivitySchedule(
                intervalStart: dated(start), intervalEnd: dated(end), repeats: false))
            return nil
        } catch {
            return "\(error)"
        }
    }

    static func stopProbes() { DeviceActivityCenter().stopMonitoring(Probe.allCases.map(\.name)) }

    // MARK: Shield

    enum LockOutcome: Equatable {
        case locked, already, disabled, noSelection, logged, emergency, outsideWindow

        var text: String {
            switch self {
            case .locked: return "انقفلت التطبيقات"
            case .already: return "مقفلة من قبل"
            case .disabled: return "لم تُقفل، القفل مطفأ أو الإعدادات غير مقروءة"
            case .noSelection: return "لم تُقفل، لا تطبيقات مختارة"
            case .logged: return "لم تُقفل، الصلاة مسجّلة"
            case .emergency: return "لم تُقفل، فُتحت طارئاً"
            case .outsideWindow: return "لم تُقفل، خارج وقتها"
            }
        }
    }

    @discardableResult
    static func beginLock(_ s: Salah, day: String) -> LockOutcome {
        let st = SharedStore.shared
        guard st.settings.lockEnabled else { return .disabled }
        guard st.hasSelection else { return .noSelection }
        if st.log.prayed(s, day: day) != nil || st.log.isMissed(s, day: day) { return .logged }
        if st.emergencyUnlocks.contains(emergencyKey(s, day: day)) { return .emergency }
        if let lock = st.activeLock, lock.salah == s, lock.day == day {
            if !lock.isSnoozed { applyShield() }
            return .already
        }
        // الدرع أولاً: لو أوقف iOS الإضافة هنا لا يبقى قفل محفوظ بلا درع
        applyShield()
        st.activeLock = ActiveLock(salah: s, day: day, since: Date())
        WidgetCenter.shared.reloadAllTimelines()
        return .locked
    }

    /// خرج وقت الصلاة: يُرفع القفل، وإن لم تُسجَّل يصل إشعار واحد
    static func endLock(_ s: Salah, day: String) {
        let st = SharedStore.shared
        guard let lock = st.activeLock, lock.salah == s, lock.day == day else { return }
        clearLock()
        if !lock.isTest, st.log.prayed(s, day: day) == nil, !st.log.isMissed(s, day: day) {
            NotificationScheduler.notifyTimeEnded(s, day: day)
        }
    }

    static func applyShield() {
        let sel = SharedStore.shared.selection
        store.shield.applications = sel.applicationTokens.isEmpty ? nil : sel.applicationTokens
        store.shield.applicationCategories = sel.categoryTokens.isEmpty ? nil : .specific(sel.categoryTokens)
        store.shield.webDomains = sel.webDomainTokens.isEmpty ? nil : sel.webDomainTokens
        store.shield.webDomainCategories = sel.categoryTokens.isEmpty ? nil : .specific(sel.categoryTokens)
    }

    static func clearLock() {
        let st = SharedStore.shared
        if let lock = st.activeLock {
            DeviceActivityCenter().stopMonitoring([snoozeName(lock.salah, day: lock.day)])
            NotificationScheduler.cancelLockReturn()
        }
        st.activeLock = nil
        store.clearAllSettings()
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// تسجيل صلاة من أي مكان مع فك القفل
    static func markPrayed(_ s: Salah, day: String, at place: PrayedWhere) {
        let settings = SharedStore.shared.settings
        SharedStore.shared.updateLog { $0.mark(s, day: day, at: place, settings: settings) }
        afterCheckIn(s, day: day)
    }

    /// ما يلي التسجيل (بعد حفظه): فك القفل، إيقاف منبّه الفجر، تحديث الأدوات
    static func afterCheckIn(_ s: Salah, day: String) {
        let st = SharedStore.shared
        if let lock = st.activeLock, (lock.salah == s && lock.day == day) || lock.isTest {
            clearLock()
        }
        if s == .fajr { NotificationScheduler.cancelFajrRepeats(day: day) }
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// «تراجع» خلال ثوانٍ من التسجيل: يعيد القفل كما كان إن لم يخرج الوقت
    static func restoreLock(_ lock: ActiveLock, now: Date = Date()) {
        let st = SharedStore.shared
        var restored = lock
        restored.snoozedUntil = nil
        if !lock.isTest {
            guard st.settings.lockEnabled, st.hasSelection,
                  let end = prayerEnd(lock.salah, day: lock.day, settings: st.settings), now < end else { return }
        }
        st.activeLock = restored
        applyShield()
        reschedule(now: now)
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// للتسجيل بضغطة واحدة (Siri): بعد خروج وقت الصلاة تُحتسب قضاءً لا في وقتها
    static func quickPlace(_ s: Salah, day: String, preferred: PrayedWhere = .home, now: Date = Date()) -> PrayedWhere {
        let settings = SharedStore.shared.settings
        guard let end = prayerEnd(s, day: day, settings: settings), now >= end else { return preferred }
        return .late
    }

    // MARK: Snooze («ذكّرني لاحقاً»)

    /// يفتح التطبيقات لمدة الإعداد ثم يعيد القفل. يعيد وقت العودة، أو nil إن خرج الوقت قبلها.
    @discardableResult
    static func snooze(now: Date = Date()) -> Date? {
        let st = SharedStore.shared
        guard var lock = st.activeLock else { return nil }
        let end = lock.isTest ? nil : prayerEnd(lock.salah, day: lock.day, settings: st.settings)
        store.clearAllSettings()
        guard let plan = snoozePlan(now: now, minutes: st.settings.snoozeMinutes, prayerEnd: end) else {
            // يخرج الوقت قبل انتهاء المهلة: لا يعود القفل لهذه الصلاة
            lock.snoozedUntil = end
            st.activeLock = lock
            WidgetCenter.shared.reloadAllTimelines()
            return nil
        }
        lock.snoozedUntil = plan.resume
        st.activeLock = lock
        let name = snoozeName(lock.salah, day: lock.day)
        DeviceActivityCenter().stopMonitoring([name])
        monitor(name, from: plan.resume, to: plan.activityEnd, repeats: false)
        NotificationScheduler.scheduleLockReturn(lock.salah, day: lock.day, at: plan.resume)
        WidgetCenter.shared.reloadAllTimelines()
        return plan.resume
    }

    /// انتهت المهلة: يعود القفل إن كانت الصلاة لا تزال بلا تسجيل
    static func resumeAfterSnooze(_ s: Salah, day: String) {
        let st = SharedStore.shared
        guard var lock = st.activeLock, lock.salah == s, lock.day == day, lock.isSnoozed else { return }
        if !lock.isTest, let end = prayerEnd(s, day: day, settings: st.settings), Date() >= end {
            clearLock()
            return
        }
        lock.snoozedUntil = nil
        st.activeLock = lock
        applyShield()
        WidgetCenter.shared.reloadAllTimelines()
    }

    // MARK: Emergency (من التطبيق أو من شاشة القفل)

    /// المتبقي من الفك الطارئ اليوم (nil = بلا حد)
    static func emergencyRemaining(now: Date = Date()) -> Int? {
        let st = SharedStore.shared
        let limit = st.settings.emergencyDailyLimit
        guard limit > 0 else { return nil }
        return max(0, limit - st.emergencyCount(on: DayKey.of(now)))
    }

    /// فك طارئ للقفل الحالي؛ يعيد false إن انتهى الحد اليومي
    @discardableResult
    static func emergencyUnlock(now: Date = Date()) -> Bool {
        let st = SharedStore.shared
        guard let lock = st.activeLock else { clearLock(); return true }
        if !lock.isTest {
            if let left = emergencyRemaining(now: now), left == 0 { return false }
            st.emergencyUnlocks.append(emergencyKey(lock.salah, day: lock.day))
        }
        clearLock()
        return true
    }
}
