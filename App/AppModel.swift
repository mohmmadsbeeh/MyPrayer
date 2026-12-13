import Foundation
import SwiftUI
import FamilyControls
import CoreLocation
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

    init() {
        settings = store.settings
        log = store.log
        mosque = store.mosque
        selection = store.selection
        activeLock = store.activeLock
        screenTimeStatus = AuthorizationCenter.shared.authorizationStatus
    }

    // MARK: Lifecycle

    /// يُستدعى عند فتح التطبيق وبعد كل تغيير: يعيد القراءة (الإضافات قد تغيّر الحالة) ثم يعيد الجدولة
    func refresh() {
        screenTimeStatus = AuthorizationCenter.shared.authorizationStatus
        log = store.log
        LockScheduler.syncNow()
        LockScheduler.reschedule()
        NotificationScheduler.reschedule()
        activeLock = store.activeLock
        WidgetCenter.shared.reloadAllTimelines()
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
    }

    func binding<T>(_ keyPath: WritableKeyPath<AppSettings, T>) -> Binding<T> {
        Binding(get: { self.settings[keyPath: keyPath] },
                set: { value in self.update { $0[keyPath: keyPath] = value } })
    }

    func setLocation(_ location: CLLocation) async {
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
        var l = store.log
        l.mark(s, day: day, at: place)
        store.log = l
        log = l
        if let lock = store.activeLock, (lock.salah == s && lock.day == day) || lock.isTest {
            LockScheduler.clearLock()
        }
        refresh()
    }

    func unmark(_ s: Salah, day: String) {
        var l = store.log
        l.unmark(s, day: day)
        store.log = l
        log = l
        WidgetCenter.shared.reloadAllTimelines()
    }

    // MARK: Lock

    func requestScreenTime() async {
        do {
            try await AuthorizationCenter.shared.requestAuthorization(for: .individual)
        } catch {
            print("Screen Time authorization failed: \(error)")
        }
        screenTimeStatus = AuthorizationCenter.shared.authorizationStatus
        refresh()
    }

    func setSelection(_ sel: FamilyActivitySelection) {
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
        if a + c + w == 0 { return "لم تختر أي تطبيق بعد" }
        var parts: [String] = []
        if a > 0 { parts.append("\(a) تطبيق") }
        if c > 0 { parts.append("\(c) فئة") }
        if w > 0 { parts.append("\(w) موقع") }
        return parts.joined(separator: " · ")
    }

    func testLock() {
        guard hasSelection else { return }
        let now = Date()
        store.activeLock = ActiveLock(salah: PrayerTimesService.current(at: now, settings: settings) ?? .fajr,
                                      day: DayKey.of(now), since: now, isTest: true)
        LockScheduler.applyShield()
        activeLock = store.activeLock
    }

    func emergencyUnlock() {
        guard let lock = store.activeLock else { return }
        if !lock.isTest {
            store.emergencyUnlocks.append(LockScheduler.emergencyKey(lock.salah, day: lock.day))
        }
        LockScheduler.clearLock()
        activeLock = nil
    }

    var emergencyUnlockCount: Int { store.emergencyUnlocks.count }

    var upcomingLocks: [LockWindow] {
        guard settings.lockEnabled else { return [] }
        return LockScheduler.upcomingWindows()
    }

    // MARK: Mosque

    func setMosque(_ m: Mosque?) {
        mosque = m
        store.mosque = m
        if m == nil, settings.lockTrigger == .iqama { update { $0.lockTrigger = .adhan } }
        refresh()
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

    var currentStreak: Int {
        let cal = Calendar.current
        var d = Date()
        if count(on: d) < 5 { d = cal.date(byAdding: .day, value: -1, to: d)! }
        var n = 0
        while count(on: d) == 5 {
            n += 1
            d = cal.date(byAdding: .day, value: -1, to: d)!
        }
        return n
    }

    var bestStreak: Int {
        let keys = log.days.filter { $0.value.count == 5 }.keys.compactMap(DayKey.date).sorted()
        var best = 0, run = 0
        var prev: Date?
        for d in keys {
            if let p = prev, Calendar.current.dateComponents([.day], from: p, to: d).day == 1 { run += 1 } else { run = 1 }
            best = max(best, run)
            prev = d
        }
        return best
    }

    func lastDays(_ n: Int) -> [Date] {
        let today = Calendar.current.startOfDay(for: Date())
        return (0..<n).reversed().compactMap { Calendar.current.date(byAdding: .day, value: -$0, to: today) }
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
}
