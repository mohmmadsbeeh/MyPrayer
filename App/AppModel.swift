import Combine
import Foundation
import SwiftUI
import FamilyControls
import CoreLocation
import UserNotifications
import WidgetKit

@MainActor
@Observable
final class AppModel {
    private let store = SharedStore.shared

    private(set) var settings: AppSettings
    private(set) var log: PrayerLog
    /// السلسلة محسوبة مرة واحدة عند تغيّر السجل
    private(set) var streakRun: Streaks.Run
    private(set) var mosque: Mosque?
    private(set) var sunnah: [String: Set<String>]
    private(set) var quran: QuranState
    private(set) var adhkar: AdhkarState
    /// أذكار مفتوحة ذكراً ذكراً (شاشة كاملة فوق كل التبويبات)
    var adhkarSession: AdhkarTarget?
    /// صفحة المصحف المطلوب فتحها (شاشة القراءة فوق كل التبويبات)
    var reader: ReaderTarget?
    private(set) var selection: FamilyActivitySelection
    private(set) var activeLock: ActiveLock?
    private(set) var screenTimeStatus: AuthorizationStatus
    private(set) var notificationStatus: UNAuthorizationStatus = .notDetermined
    /// كان القفل مفعّلاً ثم سُحب إذن مدة استخدام الجهاز من الإعدادات
    private(set) var screenTimeRevoked = false

    @ObservationIgnored private var statusWatch: AnyCancellable?

    init() {
        store.prepareSharing()
        settings = store.settings
        log = store.log
        streakRun = Streaks.run(log: store.log)
        mosque = store.mosque
        sunnah = store.sunnah
        quran = store.quran
        adhkar = store.adhkar
        selection = store.selection
        activeLock = store.activeLock
        screenTimeStatus = AuthorizationCenter.shared.authorizationStatus
        // iOS قد يعطي الإذن «غير محدد» لحظة الفتح ثم يصحّحه
        statusWatch = AuthorizationCenter.shared.$authorizationStatus
            .removeDuplicates()
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in MainActor.assumeIsolated { self?.refresh() } }
    }

    // MARK: Lifecycle

    /// يعيد القراءة (الإضافات قد تغيّر الحالة) ثم يعيد الجدولة
    func refresh() {
        screenTimeStatus = AuthorizationCenter.shared.authorizationStatus
        screenTimeRevoked = settings.lockEnabled && screenTimeStatus != .approved
        let stored = store.log
        if stored != log { setLog(stored) }
        // إذن المنبّه الحقيقي قد يتغيّر من إعدادات الجهاز
        if settings.fajrAlarm, settings.fajrAlarmSystem != FajrAlarm.isAuthorized {
            settings.fajrAlarmSystem = FajrAlarm.isAuthorized
            store.settings = settings
        }
        FajrAlarm.sync(settings: settings, log: log)
        LockScheduler.syncNow()
        LockScheduler.reschedule()
        NotificationScheduler.reschedule()
        activeLock = store.activeLock
        LiveActivityController.update(settings: settings, lock: activeLock)
        WidgetCenter.shared.reloadAllTimelines()
        Task { notificationStatus = await NotificationScheduler.authorizationStatus() }
    }

    /// استقبال تغييرات iCloud
    func reloadFromStore() {
        settings = store.settings
        setLog(store.log)
        mosque = store.mosque
        sunnah = store.sunnah
        quran = store.quran
        adhkar = store.adhkar
        refresh()
    }

    // MARK: Settings

    func update(_ change: (inout AppSettings) -> Void) {
        var s = settings
        change(&s)
        guard s != settings else { return }
        settings = s
        store.settings = s
        if !s.lockEnabled, activeLock != nil { LockScheduler.clearLock() }
        refresh()
        SyncService.push()
    }

    func binding<T>(_ keyPath: WritableKeyPath<AppSettings, T>) -> Binding<T> {
        Binding(get: { self.settings[keyPath: keyPath] },
                set: { value in self.update { $0[keyPath: keyPath] = value } })
    }

    /// موقع GPS: لا نحدّث إلا إذا تحرّك المستخدم أكثر من 3 كم (ولا نتجاوز الموقع اليدوي)
    func setLocation(_ location: CLLocation) async {
        if settings.manualLocation { return }
        if let lat = settings.latitude, let lon = settings.longitude,
           CLLocation(latitude: lat, longitude: lon).distance(from: location) < 3000,
           !settings.placeName.isEmpty {
            return
        }
        var name = settings.placeName
        if let mark = try? await CLGeocoder().reverseGeocodeLocation(location).first {
            name = [mark.locality, mark.country].compactMap { $0 }.joined(separator: "، ")
        }
        update {
            $0.latitude = location.coordinate.latitude
            $0.longitude = location.coordinate.longitude
            $0.placeName = name
        }
    }

    /// موقع مختار يدوياً (مدينة)
    func setManualLocation(name: String, coordinate: CLLocationCoordinate2D) {
        update {
            $0.manualLocation = true
            $0.latitude = coordinate.latitude
            $0.longitude = coordinate.longitude
            $0.placeName = name
        }
    }

    func useGPS() { update { $0.manualLocation = false; $0.placeName = "" } }

    // MARK: Prayer times

    func times(on date: Date) -> DayTimes? { PrayerTimesService.times(on: date, settings: settings) }

    func iqama(_ s: Salah, on date: Date) -> Date? {
        guard let t = times(on: date) else { return nil }
        return PrayerTimesService.iqama(s, adhan: t.time(s), mosque: mosque)
    }

    // MARK: Log

    func prayed(_ s: Salah, day: String) -> PrayedWhere? { log.prayed(s, day: day) }

    /// هل خرج وقت الصلاة؟ (لاقتراح القضاء)
    func markTarget(_ s: Salah, day: String, now: Date = Date()) -> MarkTarget {
        var late = false
        if let d = DayKey.date(day), let t = times(on: d) {
            late = now >= PrayerTimesService.endTime(s, day: t, settings: settings)
        }
        return MarkTarget(salah: s, day: day, isLate: late)
    }

    private func setLog(_ new: PrayerLog) {
        log = new
        streakRun = Streaks.run(log: new)
    }

    /// Check-in: الشاشة تتحدّث فوراً، والباقي (فك القفل، الإشعارات، الأدوات) بعدها مجمَّعاً.
    /// نهائي بعد مهلة التراجع (5 ثوانٍ).
    func markPrayed(_ s: Salah, day: String, at place: PrayedWhere) {
        let before = streakRun.current
        let lock = activeLock.flatMap { ($0.salah == s && $0.day == day) || $0.isTest ? $0 : nil }
        var joined: Salah?
        setLog(store.updateLog { joined = $0.mark(s, day: day, at: place, settings: settings) })
        if lock != nil { activeLock = nil }
        undo = UndoEntry(salah: s, day: day, lock: lock, joined: joined)
        let after = streakRun.current
        if after > before, let m = Milestone.reached(after) { milestone = m }
        deferSync {
            LockScheduler.afterCheckIn(s, day: day)
            NotificationScheduler.clearDelivered(s, day: day)
        }
    }

    /// رقم السلسلة من تطبيق سابق
    func setStreak(_ count: Int) {
        setLog(store.updateLog { Streaks.setCurrent(max(0, count), in: &$0, now: Date()) })
        SyncService.push()
    }

    // MARK: Background sync

    private var pendingJobs: [() -> Void] = []
    private var syncTask: Task<Void, Never>?

    /// يؤجّل العمل الثقيل لما بعد رسم الشاشة، ويجمع عدة تسجيلات متتالية في إعادة جدولة واحدة
    private func deferSync(_ job: @escaping () -> Void) {
        pendingJobs.append(job)
        syncTask?.cancel()
        syncTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(30))
            guard !Task.isCancelled else { return }
            self?.flushSync()
        }
    }

    private func flushSync() {
        syncTask?.cancel()
        syncTask = nil
        let jobs = pendingJobs
        pendingJobs = []
        guard !jobs.isEmpty else { return }
        jobs.forEach { $0() }
        refresh()
        SyncService.push()
    }

    func isMissed(_ s: Salah, day: String) -> Bool { log.isMissed(s, day: day) }

    /// «فاتتني»: يقطع السلسلة، ونهائي بعد مهلة التراجع
    func markMissed(_ s: Salah, day: String) {
        setLog(store.updateLog { $0.markMissed(s, day: day) })
        undo = UndoEntry(salah: s, day: day, lock: nil)
        deferSync {
            if s == .fajr { NotificationScheduler.cancelFajrRepeats(day: day) }
            NotificationScheduler.clearDelivered(s, day: day)
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    // MARK: Sunnah

    func didSunnah(_ s: Sunnah, day: String) -> Bool { sunnah[day]?.contains(s.rawValue) == true }

    func toggleSunnah(_ s: Sunnah, day: String) {
        var set = sunnah[day] ?? []
        if set.remove(s.rawValue) == nil { set.insert(s.rawValue) }
        sunnah[day] = set.isEmpty ? nil : set
        store.sunnah = sunnah
        if settings.sunnahReminders { NotificationScheduler.reschedule() }
    }

    // MARK: Quran

    func updateQuran(_ change: (inout QuranState) -> Void) {
        let old = quran
        change(&quran)
        guard quran != old else { return }
        store.quran = quran
        let today = DayKey.of(Date())
        // التذكير يُلغى لليوم الذي اكتمل ورده
        if quran.reminder != old.reminder || (quran.reminder != nil && quran.isDone(today) != old.isDone(today)) {
            NotificationScheduler.reschedule()
        }
    }

    func openQuran(page: Int, ayah: Int? = nil) { reader = ReaderTarget(page: page, ayah: ayah) }

    /// من حيث توقّف الورد
    func openWird() { openQuran(page: quran.wirdPage ?? quran.page ?? 1) }

    // MARK: Adhkar

    func updateAdhkar(_ change: (inout AdhkarState) -> Void) {
        let old = adhkar
        change(&adhkar)
        guard adhkar != old else { return }
        store.adhkar = adhkar
        func plan(_ a: AdhkarState) -> [Int?] { [a.morning, a.evening, a.sleep] }
        // التذكير يُلغى لليوم الذي قُرئت أذكاره
        if plan(adhkar) != plan(old) || (adhkar.hasReminder && adhkar.done != old.done) { NotificationScheduler.reschedule() }
    }

    /// يفتح أذكار وقت معيّن من أولها
    func openAdhkar(_ session: AdhkarNow.Session, now: Date = Date()) {
        openAdhkar(.opened(session, at: now, settings: settings))
    }

    func openAdhkar(_ now: AdhkarNow) { adhkarSession = AdhkarTarget(id: now.session.rawValue, now: now) }

    // MARK: Pinned tiles

    var pinned: [HubItem] { settings.pinned.compactMap(HubItem.init(rawValue:)) }

    func isPinned(_ i: HubItem) -> Bool { settings.pinned.contains(i.rawValue) }

    func togglePin(_ i: HubItem) {
        update { s in
            if let at = s.pinned.firstIndex(of: i.rawValue) { s.pinned.remove(at: at) } else { s.pinned.append(i.rawValue) }
        }
    }

    // MARK: Undo

    /// آخر تسجيل يمكن التراجع عنه (يظهر شريط «تم التسجيل · تراجع»)
    var undo: UndoEntry?

    /// «تراجع»: يعيد الصلاة مفتوحة، ويعيد القفل إن كان قائماً ولم يخرج الوقت
    func undoLast() {
        guard let u = undo else { return }
        undo = nil
        flushSync()
        setLog(store.updateLog {
            $0.unmark(u.salah, day: u.day)
            if let other = u.joined { $0.unmark(other, day: u.day) }
        })
        if let lock = u.lock { LockScheduler.restoreLock(lock) }
        activeLock = store.activeLock
        refresh()
        SyncService.push()
    }

    /// نافذة التسجيل المطلوبة من إشعار أو أداة (بلا قفل قائم لهذه الصلاة)
    var checkInRequest: MarkTarget?

    func requestCheckIn(_ s: Salah, day: String) {
        reloadFromStore()
        if let lock = activeLock, lock.salah == s, lock.day == day { return }
        if log.prayed(s, day: day) != nil || log.isMissed(s, day: day) { return }
        checkInRequest = markTarget(s, day: day)
    }

    /// «ذكّرني لاحقاً»: يفتح التطبيقات لمدة الإعداد ثم يعود القفل
    func snooze() {
        LockScheduler.snooze()
        activeLock = store.activeLock
        LiveActivityController.update(settings: settings, lock: activeLock)
    }

    /// إنجاز وصل إليه المستخدم الآن (يعرض احتفالاً)
    var milestone: Milestone?

    struct UndoEntry: Identifiable, Equatable {
        let id = UUID()
        let salah: Salah
        let day: String
        /// القفل الذي رفعه هذا التسجيل
        let lock: ActiveLock?
        /// صلاة سُجّلت معها بالجمع في السفر
        var joined: Salah?
    }

    // MARK: Lock

    func requestScreenTime() async {
        do {
            try await AuthorizationCenter.shared.requestAuthorization(for: .individual)
        } catch {
            store.recordError("Screen Time authorization: \(error)")
        }
        refresh()
    }

    func setSelection(_ sel: FamilyActivitySelection) {
        guard sel != selection else { return }
        selection = sel
        store.selection = sel
        if activeLock != nil { LockScheduler.applyShield() }
        refresh()
    }

    var hasSelection: Bool { store.hasSelection }

    var selectionSummary: String {
        let a = selection.applicationTokens.count
        let c = selection.categoryTokens.count
        let w = selection.webDomainTokens.count
        if a + c + w == 0 { return String(localized: "لم تختر أي تطبيق بعد") }
        var parts: [String] = []
        if a > 0 { parts.append(String(localized: "\(a) تطبيق")) }
        if c > 0 { parts.append(String(localized: "\(c) فئة")) }
        if w > 0 { parts.append(String(localized: "\(w) موقع")) }
        return parts.joined(separator: " · ")
    }

    func testLock() {
        guard hasSelection else { return }
        let now = Date()
        store.activeLock = ActiveLock(salah: PrayerTimesService.current(at: now, settings: settings) ?? .fajr,
                                      day: DayKey.of(now), since: now, isTest: true)
        LockScheduler.applyShield()
        activeLock = store.activeLock
        WidgetCenter.shared.reloadAllTimelines()
    }

    var emergencyUsedToday: Int { store.emergencyCount(on: DayKey.of(Date())) }

    var emergencyRemainingToday: Int? { LockScheduler.emergencyRemaining() }

    /// يعيد false إن تجاوزت الحد اليومي
    @discardableResult
    func emergencyUnlock() -> Bool {
        guard LockScheduler.emergencyUnlock() else { return false }
        activeLock = nil
        LiveActivityController.update(settings: settings, lock: nil)
        return true
    }

    func emergencyCount(days n: Int) -> Int {
        let keys = Set(lastDays(n).map(DayKey.of))
        return store.emergencyUnlocks.filter { keys.contains(String($0.prefix(10))) }.count
    }

    /// ما حدث عند أوقات الصلاة السابقة
    var lockTrace: [SharedStore.LockTrace] { store.lockTrace }

    /// آخر مرة أيقظ iOS إضافة المراقبة (بلا تجارب الفحص)
    var lastMonitorWake: Date? { store.wakes.filter { !$0.key.hasPrefix("probe") && $0.key != CheckLockIntent.wakeKey }.values.max() }

    /// آخر مرة شغّل الاختصار التلقائي الفحص
    var lastShortcutRun: Date? { store.wakes[CheckLockIntent.wakeKey] }

    var upcomingLocks: [LockWindow] {
        guard settings.lockEnabled else { return [] }
        return LockScheduler.upcomingWindows(settings: settings, mosque: mosque)
    }

    // MARK: Notifications

    func requestNotifications() async {
        _ = await NotificationScheduler.requestPermission()
        refresh()
    }

    // MARK: Mosque

    func setMosque(_ m: Mosque?) {
        mosque = m
        store.mosque = m
        if m == nil, settings.lockTrigger == .iqama { update { $0.lockTrigger = .adhan } }
        refresh()
        SyncService.push()
    }

    /// اختيار مسجد من القائمة: إن كان هو نفسه نحتفظ بإعدادات الإقامة
    func chooseMosque(name: String, latitude: Double, longitude: Double, phone: String?) {
        if var current = mosque, current.isSamePlace(latitude: latitude, longitude: longitude) {
            current.name = name
            current.phone = phone ?? current.phone
            setMosque(current)
        } else {
            setMosque(Mosque(name: name, latitude: latitude, longitude: longitude, phone: phone))
        }
    }

    func setIqamaOffset(_ s: Salah, minutes: Int) {
        guard var m = mosque else { return }
        m.iqamaOffsets[s.rawValue] = minutes
        setMosque(m)
    }

    func setIqamaFixed(_ s: Salah, minutes: Int?) {
        guard var m = mosque else { return }
        var fixed = m.iqamaFixed ?? [:]
        fixed[s.rawValue] = minutes
        m.iqamaFixed = fixed.isEmpty ? nil : fixed
        setMosque(m)
    }

    var mosqueLocation: CLLocation? {
        mosque.map { CLLocation(latitude: $0.latitude, longitude: $0.longitude) }
    }

    var userLocation: CLLocation? {
        guard let lat = settings.latitude, let lon = settings.longitude else { return nil }
        return CLLocation(latitude: lat, longitude: lon)
    }

    // MARK: Stats

    func count(on date: Date) -> Int { log.count(day: DayKey.of(date)) }
    func onTimeCount(on date: Date) -> Int { log.onTimeCount(day: DayKey.of(date)) }

    var currentStreak: Int { streakRun.current }
    var bestStreak: Int { Streaks.best(log: log) }

    func lastDays(_ n: Int) -> [Date] {
        let cal = DayKey.calendar
        let today = cal.startOfDay(for: Date())
        return (0..<n).reversed().compactMap { cal.date(byAdding: .day, value: -$0, to: today) }
    }

    /// نسبة الصلاة في وقتها
    func rate(of s: Salah, days n: Int) -> Double {
        let days = lastDays(n)
        let done = days.filter { log.prayed(s, day: DayKey.of($0))?.onTime == true }.count
        return Double(done) / Double(max(1, days.count))
    }

    func count(_ place: PrayedWhere, days n: Int) -> Int {
        lastDays(n).reduce(0) { sum, d in
            sum + (log.days[DayKey.of(d)]?.values.filter { $0 == place }.count ?? 0)
        }
    }

    // MARK: Backup & privacy

    func exportBackup() throws -> URL {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        enc.dateEncodingStrategy = .iso8601
        let data = try enc.encode(store.makeBackup())
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("salati-backup-\(DayKey.of(Date())).json")
        try data.write(to: url, options: .atomic)
        return url
    }

    func importBackup(from url: URL) throws {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        let backup = try dec.decode(SharedStore.Backup.self, from: Data(contentsOf: url))
        store.restore(backup)
        reloadFromStore()
        SyncService.push()
    }

    func eraseEverything() {
        LockScheduler.clearLock()
        FajrAlarm.eraseAll()
        DeviceActivityCenterHelper.stopAll()
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
        store.eraseAll()
        SyncService.eraseCloud()
        settings = AppSettings()
        setLog(PrayerLog())
        mosque = nil
        sunnah = [:]
        QuranPlayer.shared.stop()
        QuranAudio.shared.deleteAll()
        reader = nil
        quran = QuranState()
        adhkarSession = nil
        adhkar = AdhkarState()
        selection = FamilyActivitySelection()
        activeLock = nil
        WidgetCenter.shared.reloadAllTimelines()
    }

    var diagnostics: [String] { store.decodeFailures }
}

/// السلسلة = عدد الصلوات المتتالية التي صُلّيت في وقتها.
/// - صلاة في وقتها: تزيد السلسلة.
/// - قضاء: لا تزيد ولا تقطع.
/// - «لم أصلِّ»: تقطع السلسلة.
/// - صلاة لم تُسجّل بعد: لا تؤثر.
enum Streaks {
    /// الصلوات من الأحدث إلى الأقدم. مع رقم أدخله المستخدم: ما بعد صلاته فقط، والباقي داخل في الرقم.
    private static func timeline(_ log: PrayerLog, newestFirst: Bool, all: Bool = false) -> [(day: String, salah: Salah)] {
        let keys = Set(log.days.keys).union(log.missed.keys).sorted()
        var slots = keys.flatMap { day in Salah.allCases.map { (day: day, salah: $0) } }
        if !all, let base = log.streakBase {
            slots.removeAll { $0.day < base.day || ($0.day == base.day && order($0.salah) <= order(base.salah)) }
        }
        return newestFirst ? slots.reversed() : slots
    }

    private static func order(_ s: Salah) -> Int { Salah.allCases.firstIndex(of: s) ?? 0 }

    struct Run: Equatable {
        /// السلسلة الحالية
        var current = 0
        /// الصلاة التي قطعتها (آخر «لم أصلِّ»)
        var brokenBy: MarkTarget.Key?
        /// طول السلسلة التي قبلها (تعود إن قُضيت الصلاة)
        var previous = 0
    }

    static func run(log: PrayerLog) -> Run {
        var r = Run()
        for (day, s) in timeline(log, newestFirst: true) {
            if log.isMissed(s, day: day) {
                if r.brokenBy == nil { r.brokenBy = .init(salah: s, day: day); continue }
                return r
            }
            if log.prayed(s, day: day)?.onTime == true {
                if r.brokenBy == nil { r.current += 1 } else { r.previous += 1 }
            }
        }
        let base = log.streakBase?.count ?? 0
        if r.brokenBy == nil { r.current = max(0, r.current + base) } else { r.previous = max(0, r.previous + base) }
        return r
    }

    static func current(log: PrayerLog) -> Int { run(log: log).current }

    static func best(log: PrayerLog) -> Int {
        func best(_ slots: [(day: String, salah: Salah)], from start: Int) -> Int {
            var best = start, n = start
            for (day, s) in slots {
                if log.isMissed(s, day: day) { n = 0 }
                else if log.prayed(s, day: day)?.onTime == true { n += 1; best = max(best, n) }
            }
            return best
        }
        let own = best(timeline(log, newestFirst: false, all: true), from: 0)
        guard let base = log.streakBase else { return own }
        return max(own, best(timeline(log, newestFirst: false), from: base.count))
    }

    /// يجعل السلسلة هذا الرقم الآن. صلوات أمس واليوم تبقى خارج الرقم حتى يُحسب ما يُسجَّل منها متأخراً،
    /// إلا إن كانت فيها «فاتتني»: فالرقم الجديد يشملها.
    static func setCurrent(_ count: Int, in log: inout PrayerLog, now: Date) {
        let cal = DayKey.calendar
        let before = cal.date(byAdding: .day, value: -2, to: now) ?? now
        var base = StreakBase(count: 0, day: DayKey.of(before), salah: .isha)
        log.streakBase = base
        if let last = timeline(log, newestFirst: true).first(where: { log.isMissed($0.salah, day: $0.day) }) {
            base.day = last.day
            base.salah = last.salah
            log.streakBase = base
        }
        base.count = count - run(log: log).current
        log.streakBase = base
    }
}

enum Milestone: Int, Identifiable {
    case fifty = 50, hundred = 100, forty = 200, fiveHundred = 500, thousand = 1000, year = 1825
    var id: Int { rawValue }

    static func reached(_ streak: Int) -> Milestone? { Milestone(rawValue: streak) }

    var title: String {
        String(localized: "\(rawValue) صلاة متتالية!")
    }

    var message: String {
        switch self {
        case .forty: return String(localized: "أربعون يوماً من المحافظة على الصلاة في وقتها. ثبّتك الله.")
        default: return String(localized: "حافظت على صلاتك في وقتها. استمر، فأحب الأعمال إلى الله أدومها وإن قلّ.")
        }
    }

    static let all: [Milestone] = [.fifty, .hundred, .forty, .fiveHundred, .thousand, .year]
}
