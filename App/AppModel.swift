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
    private(set) var mosque: Mosque?
    private(set) var selection: FamilyActivitySelection
    private(set) var activeLock: ActiveLock?
    private(set) var screenTimeStatus: AuthorizationStatus
    private(set) var notificationStatus: UNAuthorizationStatus = .notDetermined
    /// كان القفل مفعّلاً ثم سُحب إذن مدة استخدام الجهاز من الإعدادات
    private(set) var screenTimeRevoked = false

    init() {
        settings = store.settings
        log = store.log
        mosque = store.mosque
        selection = store.selection
        activeLock = store.activeLock
        screenTimeStatus = AuthorizationCenter.shared.authorizationStatus
    }

    // MARK: Lifecycle

    /// يعيد القراءة (الإضافات قد تغيّر الحالة) ثم يعيد الجدولة
    func refresh() {
        screenTimeStatus = AuthorizationCenter.shared.authorizationStatus
        screenTimeRevoked = settings.lockEnabled && screenTimeStatus != .approved
        log = store.log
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
        log = store.log
        mosque = store.mosque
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

    func markPrayed(_ s: Salah, day: String, at place: PrayedWhere) {
        let before = currentStreak
        LockScheduler.markPrayed(s, day: day, at: place)
        log = store.log
        refresh()
        SyncService.push()
        let after = currentStreak
        if after > before, let m = Milestone.reached(after) { milestone = m }
    }

    func unmark(_ s: Salah, day: String) {
        log = store.updateLog { $0.unmark(s, day: day) }
        WidgetCenter.shared.reloadAllTimelines()
        SyncService.push()
    }

    /// إنجاز وصل إليه المستخدم الآن (يعرض احتفالاً)
    var milestone: Milestone?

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

    var currentStreak: Int { Streaks.current(log: log) }
    var bestStreak: Int { Streaks.best(log: log) }
    /// سلسلة الشاشة الرئيسية: صلوات متتالية في وقتها
    var prayerStreak: Int { prayerStreak(now: Date()) }
    func prayerStreak(now: Date) -> Int { Streaks.prayers(log: log, settings: settings, now: now) }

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
        DeviceActivityCenterHelper.stopAll()
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
        store.eraseAll()
        SyncService.eraseCloud()
        settings = AppSettings()
        log = PrayerLog()
        mosque = nil
        selection = FamilyActivitySelection()
        activeLock = nil
        WidgetCenter.shared.reloadAllTimelines()
    }

    var diagnostics: [String] { store.decodeFailures }
}

/// حساب السلاسل: اليوم يُحتسب فقط إذا صُلّيت الخمس في وقتها (القضاء يقطع السلسلة)
enum Streaks {
    static func complete(_ log: PrayerLog, _ day: String) -> Bool { log.onTimeCount(day: day) == 5 }

    static func current(log: PrayerLog, today: Date = Date()) -> Int {
        let cal = DayKey.calendar
        var d = today
        if !complete(log, DayKey.of(d)) { d = cal.date(byAdding: .day, value: -1, to: d) ?? d }
        var n = 0
        while complete(log, DayKey.of(d)) {
            n += 1
            guard let prev = cal.date(byAdding: .day, value: -1, to: d) else { break }
            d = prev
        }
        return n
    }

    /// عدد الصلوات المتتالية في وقتها حتى الآن: تزيد مع كل صلاة تُسجَّل،
    /// وتنقطع بصلاة فاتت أو قُضيت. الصلاة التي لم يخرج وقتها لا تقطعها.
    static func prayers(log: PrayerLog, settings: AppSettings, now: Date = Date()) -> Int {
        guard let first = log.days.keys.min() else { return 0 }
        let cal = DayKey.calendar
        let today = DayKey.of(now)
        var date = now
        var n = 0
        while DayKey.of(date) >= first {
            let key = DayKey.of(date)
            let times = PrayerTimesService.times(on: date, settings: settings)
            for s in Salah.allCases.reversed() {
                if let done = log.prayed(s, day: key) {
                    guard done.onTime else { return n }
                    n += 1
                } else if let times {
                    if now >= PrayerTimesService.endTime(s, day: times, settings: settings) { return n }
                } else if key < today {
                    return n
                }
            }
            guard let previous = cal.date(byAdding: .day, value: -1, to: date) else { break }
            date = previous
        }
        return n
    }

    static func best(log: PrayerLog) -> Int {
        let cal = DayKey.calendar
        let days = log.days.keys.filter { complete(log, $0) }.compactMap(DayKey.date).sorted()
        var best = 0, run = 0
        var prev: Date?
        for d in days {
            if let p = prev, cal.dateComponents([.day], from: p, to: d).day == 1 { run += 1 } else { run = 1 }
            best = max(best, run)
            prev = d
        }
        return best
    }
}

enum Milestone: Int, Identifiable {
    case week = 7, twoWeeks = 14, month = 30, forty = 40, hundred = 100, year = 365
    var id: Int { rawValue }

    static func reached(_ streak: Int) -> Milestone? { Milestone(rawValue: streak) }

    var title: String {
        String(localized: "\(rawValue) يوماً متتالية!")
    }

    var message: String {
        switch self {
        case .forty: return String(localized: "أربعون يوماً من المحافظة على الصلاة في وقتها. ثبّتك الله.")
        default: return String(localized: "حافظت على الصلوات الخمس في وقتها. استمر، فأحب الأعمال إلى الله أدومها وإن قلّ.")
        }
    }

    static let all: [Milestone] = [.week, .twoWeeks, .month, .forty, .hundred, .year]
}
