import AVFoundation
import CoreGraphics
import CryptoKit
import UIKit
import XCTest
@testable import MyPrayer

final class PrayerTimesTests: XCTestCase {
    /// القاهرة: أوقات بعيدة عن منتصف الليل بتوقيت UTC (منطقة جهاز CI)
    static func settings() -> AppSettings {
        var s = AppSettings()
        s.latitude = 30.0444
        s.longitude = 31.2357
        s.method = .egyptian
        return s
    }

    static func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 12, _ min: Int = 0) -> Date {
        DayKey.calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
    }

    func testTimesAreOrdered() throws {
        let day = try XCTUnwrap(PrayerTimesService.times(on: Self.date(2026, 6, 15), settings: Self.settings()))
        XCTAssertLessThan(day.fajrTime, day.sunrise)
        XCTAssertLessThan(day.sunrise, day.time(.dhuhr))
        XCTAssertLessThan(day.time(.dhuhr), day.time(.asr))
        XCTAssertLessThan(day.time(.asr), day.time(.maghrib))
        XCTAssertLessThan(day.time(.maghrib), day.time(.isha))
        XCTAssertEqual(day.date, DayKey.calendar.startOfDay(for: Self.date(2026, 6, 15)))
    }

    func testNoLocationGivesNil() {
        XCTAssertNil(PrayerTimesService.times(on: Date(), settings: AppSettings()))
    }

    func testAdjustmentShiftsAdhan() throws {
        var s = Self.settings()
        let base = try XCTUnwrap(PrayerTimesService.times(on: Self.date(2026, 3, 1), settings: s))
        s.adhanAdjust["isha"] = 7
        let adj = try XCTUnwrap(PrayerTimesService.times(on: Self.date(2026, 3, 1), settings: s))
        XCTAssertEqual(adj.time(.isha).timeIntervalSince(base.time(.isha)), 7 * 60, accuracy: 0.5)
        XCTAssertEqual(adj.time(.fajr), base.time(.fajr))
    }

    func testHanafiAsrIsLater() throws {
        var s = Self.settings()
        let shafi = try XCTUnwrap(PrayerTimesService.times(on: Self.date(2026, 5, 1), settings: s))
        s.hanafiAsr = true
        let hanafi = try XCTUnwrap(PrayerTimesService.times(on: Self.date(2026, 5, 1), settings: s))
        XCTAssertGreaterThan(hanafi.time(.asr), shafi.time(.asr))
    }

    func testQiblaFromCairoPointsSouthEast() {
        let q = PrayerTimesService.qiblaDirection(latitude: 30.0444, longitude: 31.2357)
        XCTAssertEqual(q, 136, accuracy: 3)
    }

    func testIqamaOffsetAndFixed() {
        let adhan = Self.date(2026, 1, 10, 13, 0)
        var m = Mosque(name: "Test", latitude: 0, longitude: 0)
        m.iqamaOffsets["dhuhr"] = 12
        XCTAssertEqual(PrayerTimesService.iqama(.dhuhr, adhan: adhan, mosque: m), Self.date(2026, 1, 10, 13, 12))
        m.iqamaFixed = ["dhuhr": 13 * 60 + 30]
        XCTAssertEqual(PrayerTimesService.iqama(.dhuhr, adhan: adhan, mosque: m), Self.date(2026, 1, 10, 13, 30))
        XCTAssertNil(PrayerTimesService.iqama(.dhuhr, adhan: adhan, mosque: nil))
    }
}

private extension DayTimes {
    var fajrTime: Date { time(.fajr) }
}

final class LockSchedulerTests: XCTestCase {
    func testWindowsRespectSelectionAndMinimumLength() {
        var s = PrayerTimesTests.settings()
        s.lockedPrayers = [.fajr, .isha]
        let w = LockScheduler.windows(on: PrayerTimesTests.date(2026, 4, 2), settings: s, mosque: nil)
        XCTAssertEqual(w.map(\.salah), [.fajr, .isha])
        for x in w { XCTAssertGreaterThanOrEqual(x.end.timeIntervalSince(x.start), 15 * 60) }
    }

    /// القفل يبقى حتى خروج وقت الصلاة: الفجر حتى الشروق، والعشاء حتى فجر الغد
    func testWindowEndsWhenPrayerTimeEnds() throws {
        let s = PrayerTimesTests.settings()
        let d = PrayerTimesTests.date(2026, 4, 2)
        let day = try XCTUnwrap(PrayerTimesService.times(on: d, settings: s))
        let next = try XCTUnwrap(PrayerTimesService.times(on: PrayerTimesTests.date(2026, 4, 3), settings: s))
        let w = Dictionary(uniqueKeysWithValues: LockScheduler.windows(on: d, settings: s, mosque: nil).map { ($0.salah, $0) })
        XCTAssertEqual(w[.fajr]?.end, day.sunrise)
        XCTAssertEqual(w[.dhuhr]?.end, day.time(.asr))
        XCTAssertEqual(w[.asr]?.end, day.time(.maghrib))
        XCTAssertEqual(w[.maghrib]?.end, day.time(.isha))
        XCTAssertEqual(w[.isha]?.end, next.time(.fajr))
    }

    func testNoWindowWhenStartIsTooCloseToEnd() {
        var s = PrayerTimesTests.settings()
        s.lockedPrayers = [.maghrib]
        // تأخير أطول من وقت المغرب كله تقريباً
        s.lockDelayMinutes = 600
        XCTAssertTrue(LockScheduler.windows(on: PrayerTimesTests.date(2026, 4, 2), settings: s, mosque: nil).isEmpty)
    }

    func testSnoozePlan() {
        let now = PrayerTimesTests.date(2026, 4, 2, 16, 0)
        // ينتهي الوقت بعد ساعة: يعود القفل بعد 10 دقائق، ونافذة المهلة حتى خروج الوقت
        let end = now.addingTimeInterval(3600)
        let p = LockScheduler.snoozePlan(now: now, minutes: 10, prayerEnd: end)
        XCTAssertEqual(p?.resume, now.addingTimeInterval(600))
        XCTAssertEqual(p?.activityEnd, end)
        // يبقى من الوقت 5 دقائق بعد العودة: النافذة تمتد 15 دقيقة (شرط Screen Time)
        let close = now.addingTimeInterval(15 * 60)
        let q = LockScheduler.snoozePlan(now: now, minutes: 10, prayerEnd: close)
        XCTAssertEqual(q?.activityEnd, now.addingTimeInterval(25 * 60))
        // يخرج الوقت قبل انتهاء المهلة: لا يعود القفل
        XCTAssertNil(LockScheduler.snoozePlan(now: now, minutes: 15, prayerEnd: now.addingTimeInterval(10 * 60)))
    }

    func testDelayAndIqamaTrigger() throws {
        var s = PrayerTimesTests.settings()
        s.lockedPrayers = [.dhuhr]
        s.lockDelayMinutes = 5
        let d = PrayerTimesTests.date(2026, 4, 2)
        let day = try XCTUnwrap(PrayerTimesService.times(on: d, settings: s))
        var w = try XCTUnwrap(LockScheduler.windows(on: d, settings: s, mosque: nil).first)
        XCTAssertEqual(w.start, day.time(.dhuhr).addingTimeInterval(5 * 60))

        s.lockTrigger = .iqama
        var m = Mosque(name: "M", latitude: 30, longitude: 31)
        m.iqamaOffsets["dhuhr"] = 10
        w = try XCTUnwrap(LockScheduler.windows(on: d, settings: s, mosque: m).first)
        XCTAssertEqual(w.start, day.time(.dhuhr).addingTimeInterval(15 * 60))
    }

    func testUpcomingIsWithin24h() {
        var s = PrayerTimesTests.settings()
        s.lockEnabled = true
        let now = PrayerTimesTests.date(2026, 4, 2, 9, 0)
        let w = LockScheduler.upcomingWindows(now: now, settings: s, mosque: .some(nil))
        XCTAssertFalse(w.isEmpty)
        XCTAssertTrue(w.allSatisfy { $0.start > now && $0.start < now.addingTimeInterval(24 * 3600) })
        XCTAssertEqual(w, w.sorted { $0.start < $1.start })
    }

    func testCurrentWindow() throws {
        var s = PrayerTimesTests.settings()
        s.lockedPrayers = [.asr]
        let d = PrayerTimesTests.date(2026, 4, 2)
        let day = try XCTUnwrap(PrayerTimesService.times(on: d, settings: s))
        let inside = day.time(.maghrib).addingTimeInterval(-5 * 60)
        XCTAssertEqual(LockScheduler.currentWindow(now: inside, settings: s, mosque: nil)?.salah, .asr)
        let outside = day.time(.maghrib).addingTimeInterval(60)
        XCTAssertNil(LockScheduler.currentWindow(now: outside, settings: s, mosque: nil))
    }

    private func name(_ s: Salah) -> String { LockScheduler.activityName(s).rawValue }
    private func wanted(_ now: Date) -> [LockWindow] {
        LockScheduler.wantedWindows(now: now, settings: PrayerTimesTests.settings(), mosque: nil)
    }

    /// نافذة واحدة لكل صلاة، والجارية تبقى حتى تنتهي
    func testOneWindowPerPrayer() throws {
        let day = try XCTUnwrap(PrayerTimesService.times(on: PrayerTimesTests.date(2026, 4, 2), settings: PrayerTimesTests.settings()))
        for now in [day.time(.fajr), day.time(.dhuhr).addingTimeInterval(-60), day.time(.maghrib), day.time(.isha).addingTimeInterval(3 * 3600)] {
            let w = wanted(now)
            XCTAssertEqual(w.count, 5)
            XCTAssertEqual(Set(w.map(\.salah)).count, 5)
        }
        let w = wanted(day.time(.maghrib))
        XCTAssertEqual(w.first?.salah, .maghrib)
        XCTAssertEqual(w.first?.day, "2026-04-02")
        XCTAssertEqual(w.first { $0.salah == .asr }?.day, "2026-04-03")
    }

    /// العصر ينتهي لحظة بداية المغرب: إن وصلت النهاية أولاً يجب ألا تُلغى نافذة المغرب
    func testWindowStartingNowIsNeverStopped() throws {
        let day = try XCTUnwrap(PrayerTimesService.times(on: PrayerTimesTests.date(2026, 4, 2), settings: PrayerTimesTests.settings()))
        let c = LockScheduler.changes(registered: [name(.asr): false, name(.maghrib): false], wanted: wanted(day.time(.maghrib)),
                                      keep: [], fromApp: false, running: .maghrib, caller: name(.asr))
        XCTAssertEqual(c.stop, [])
        XCTAssertEqual(Set(c.start.map(\.salah)), [.fajr, .dhuhr, .isha])
    }

    func testUpdatesChangedWindowsAndRemovesOldNames() {
        let w = wanted(PrayerTimesTests.date(2026, 4, 2, 9, 0))
        var registered = Dictionary(uniqueKeysWithValues: Salah.allCases.map { (name($0), true) })
        XCTAssertEqual(LockScheduler.changes(registered: registered, wanted: w, keep: [], fromApp: false), .init())
        registered[name(.asr)] = false
        registered["salah|fajr|2026-04-01"] = true
        for fromApp in [true, false] {
            let c = LockScheduler.changes(registered: registered, wanted: w, keep: [], fromApp: fromApp, running: .dhuhr)
            XCTAssertEqual(Set(c.stop), ["salah|fajr|2026-04-01", name(.asr)])
            XCTAssertEqual(c.start.map(\.salah), [.asr])
        }
    }

    func testTurningLockOffStopsEverythingButHeartbeat() {
        let c = LockScheduler.changes(registered: ["heartbeat": true, name(.asr): true], wanted: [], keep: ["heartbeat"], fromApp: true)
        XCTAssertEqual(c.stop, [name(.asr)])
    }

    func testStartAndEndFindTheirDay() throws {
        let s = PrayerTimesTests.settings()
        let day = try XCTUnwrap(PrayerTimesService.times(on: PrayerTimesTests.date(2026, 4, 2), settings: s))
        func started(_ x: Salah, _ now: Date) -> String? { LockScheduler.startedWindow(x, now: now, settings: s, mosque: nil)?.day }
        func ended(_ x: Salah, _ now: Date) -> String? { LockScheduler.endedWindow(x, now: now, settings: s, mosque: nil)?.day }
        // مسجّلة بوقت الأمس: قبل الوقت أو بعده بدقيقتين
        XCTAssertEqual(started(.asr, day.time(.asr).addingTimeInterval(-120)), "2026-04-02")
        XCTAssertEqual(started(.asr, day.time(.asr).addingTimeInterval(120)), "2026-04-02")
        XCTAssertNil(started(.asr, day.time(.dhuhr)))
        // العشاء بعد منتصف الليل تخص اليوم السابق
        XCTAssertEqual(started(.isha, PrayerTimesTests.date(2026, 4, 3, 1, 0)), "2026-04-02")
        // إيقافنا لنافذة جارية ليس خروجاً للوقت
        XCTAssertNil(ended(.asr, day.time(.asr).addingTimeInterval(600)))
        XCTAssertEqual(ended(.asr, day.time(.maghrib)), "2026-04-02")
        XCTAssertEqual(ended(.asr, day.time(.maghrib).addingTimeInterval(-90)), "2026-04-02")
    }

    /// iOS يحسب موعد كل نافذة صحيحاً، والعشاء تعبر منتصف الليل
    func testClockSchedulesFallOnTheRightDay() throws {
        for x in wanted(Date()) {
            let sch = LockScheduler.schedule(from: x.start, to: x.end)
            XCTAssertTrue(LockScheduler.matches(sch, x))
            XCTAssertNil(sch.intervalStart.day)
            let next = try XCTUnwrap(sch.nextInterval)
            XCTAssertEqual(next.start.timeIntervalSince(x.start), 0, accuracy: 1)
            XCTAssertEqual(next.end.timeIntervalSince(x.end), 0, accuracy: 1)
        }
    }

    func testShortcutRunIsNotCountedAsMonitorWake() async throws {
        let store = SharedStore.shared
        let monitor = store.wakes.filter { $0.key != CheckLockIntent.wakeKey }
        let before = Date()
        _ = try await CheckLockIntent().perform()
        XCTAssertGreaterThanOrEqual(try XCTUnwrap(store.wakes[CheckLockIntent.wakeKey]), before.addingTimeInterval(-1))
        XCTAssertEqual(store.wakes.filter { $0.key != CheckLockIntent.wakeKey }, monitor)
    }

    func testMonitorSigningProblems() {
        let family = "com.apple.developer.family-controls", group = "com.apple.security.application-groups"
        func check(_ signed: [String: Any]?, _ profile: [String: Any]? = nil) -> Int {
            MonitorSigning.problems(bundleID: "a.b.monitor", appID: "a.b", signed: signed, profile: profile).count
        }
        let good: [String: Any] = [family: true, group: ["group.x"], "application-identifier": "T.a.b.monitor"]
        XCTAssertEqual(check(good), 0)
        XCTAssertEqual(check(good, [family: true, "application-identifier": "T.*"]), 0)
        // ملف تعريف واحد لكل الأجزاء: يعمل إن طابق معرّف التطبيق المثبَّت
        XCTAssertEqual(check([family: true, group: ["group.x"], "application-identifier": "T.a.b"]), 0)
        XCTAssertEqual(check([family: true, group: ["group.x"], "application-identifier": "T.x.y"]), 1)
        XCTAssertEqual(check(good, ["application-identifier": "T.x.y"]), 2)
        XCTAssertEqual(check(nil), 1)
        XCTAssertEqual(check([group: ["group.x"]]), 1)
        XCTAssertEqual(MonitorSigning.problems(bundleID: "z.monitor", appID: "a.b", signed: good, profile: nil).count, 2)
    }

    func testReadsEntitlementsFromBinary() throws {
        let plist = try PropertyListSerialization.data(fromPropertyList: ["k": true], format: .xml, options: 0)
        let n = UInt32(plist.count + 8)
        let blob = Data([0xFA, 0xDE, 0x71, 0x71]) + Data([UInt8(n >> 24), UInt8(n >> 16 & 255), UInt8(n >> 8 & 255), UInt8(n & 255)]) + plist
        XCTAssertEqual(MonitorSigning.signedEntitlements(in: Data([1, 2, 3]) + blob + Data([9, 9]))?["k"] as? Bool, true)
        XCTAssertNil(MonitorSigning.signedEntitlements(in: Data([1, 2, 3])))
    }

    func testOldActiveLockDecodes() throws {
        let json = #"{"salah":"asr","day":"2026-04-02","since":0}"#
        let lock = try JSONDecoder().decode(ActiveLock.self, from: Data(json.utf8))
        XCTAssertEqual(lock.salah, .asr)
        XCTAssertFalse(lock.isTest)
        XCTAssertNil(lock.snoozedUntil)
    }
}

final class NotificationPlanTests: XCTestCase {
    func testRespectsLimitAndOrder() {
        let s = PrayerTimesTests.settings()
        let p = NotificationScheduler.plan(now: PrayerTimesTests.date(2026, 2, 1, 0, 0), settings: s,
                                           mosque: nil, log: PrayerLog(), days: 6, limit: 20)
        XCTAssertEqual(p.count, 20)
        XCTAssertEqual(p.map(\.date), p.map(\.date).sorted())
        XCTAssertEqual(Set(p.map(\.id)).count, p.count, "ids must be unique")
    }

    func testEachPrayerUsesItsOwnAlert() {
        var s = PrayerTimesTests.settings()
        s.setAlert(SalahAlert(kind: .silent, voice: AdhanVoice.aqib.id), for: .dhuhr)
        s.setAlert(SalahAlert(kind: .tone, voice: AdhanVoice.aqib.id), for: .asr)
        s.setAlert(SalahAlert(kind: .adhan, voice: "adhan-gone"), for: .isha)
        let p = NotificationScheduler.plan(now: PrayerTimesTests.date(2026, 2, 1, 0, 0), settings: s,
                                           mosque: nil, log: PrayerLog(), days: 1, clipExists: { _ in false })
        func adhan(_ x: Salah) -> NotificationScheduler.Planned? { p.first { $0.id.contains("adhan.") && $0.salah == x } }
        XCTAssertEqual(adhan(.fajr)?.sound, .clip("builtin-malmo.caf"))
        XCTAssertEqual(adhan(.fajr)?.adhanVoice, AdhanVoice.malmo.id)
        XCTAssertEqual(adhan(.maghrib)?.sound, .clip("builtin-aqib.caf"))
        // صامت: الإشعار يبقى بلا صوت، ولا أذان كامل
        XCTAssertEqual(adhan(.dhuhr)?.sound, .silent)
        XCTAssertNil(adhan(.dhuhr)?.adhanVoice)
        XCTAssertEqual(adhan(.asr)?.sound, .tone)
        // صوت خاص محذوف: يرجع للافتراضي
        XCTAssertEqual(adhan(.isha)?.sound, .clip("builtin-aqib.caf"))
    }

    func testOldSettingsMigrateToAlerts() throws {
        let json = #"{"latitude":41.0,"longitude":29.0,"adhanNotify":["fajr","asr"],"adhanSound":{"asr":"adhan-mine.caf"}}"#
        let s = try JSONDecoder().decode(AppSettings.self, from: Data(json.utf8))
        XCTAssertEqual(s.alert(for: .fajr), SalahAlert(kind: .adhan, voice: AdhanVoice.malmo.id))
        XCTAssertEqual(s.alert(for: .asr), SalahAlert(kind: .adhan, voice: "adhan-mine"))
        XCTAssertEqual(s.alert(for: .dhuhr), SalahAlert(kind: .silent, voice: AdhanVoice.aqib.id))
        // بعد الحفظ تُقرأ التنبيهات كما هي
        let again = try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(s))
        XCTAssertEqual(again.alerts, s.alerts)
    }

    func testClipEndsInAPauseBefore29s() {
        let rate = 1000.0
        var s = [Float](repeating: 0, count: Int(40 * rate))
        // صوت من 1 إلى 12 ث، وقفة، ثم من 12.6 إلى 27 ث، وقفة، ثم صوت حتى النهاية
        for i in 0..<s.count {
            let t = Double(i) / rate
            if (1..<12).contains(t) || (12.6..<27).contains(t) || t >= 27.8 { s[i] = 0.5 }
        }
        let (start, end) = AdhanImporter.clipRange(Array(s.prefix(Int(29 * rate))), rate: rate)
        XCTAssertEqual(Double(start) / rate, 0.9, accuracy: 0.11)
        XCTAssertEqual(Double(end) / rate, 27.4, accuracy: 0.3)
    }

    func testFajrRepeatsStopWhenLogged() {
        var s = PrayerTimesTests.settings()
        s.fajrAlarm = true
        s.fajrAlarmRepeats = 3
        let now = PrayerTimesTests.date(2026, 2, 1, 0, 0)
        let day = DayKey.of(now)
        let before = NotificationScheduler.plan(now: now, settings: s, mosque: nil, log: PrayerLog(), days: 1)
        XCTAssertEqual(before.filter { $0.id.contains("fajrrep") }.count, 3)

        var log = PrayerLog()
        log.mark(.fajr, day: day, at: .home)
        let after = NotificationScheduler.plan(now: now, settings: s, mosque: nil, log: log, days: 1)
        XCTAssertTrue(after.filter { $0.id.contains("fajrrep") }.isEmpty)
    }

    func testNothingWhenDisabled() {
        var s = PrayerTimesTests.settings()
        s.notificationsEnabled = false
        XCTAssertTrue(NotificationScheduler.plan(now: Date(), settings: s, mosque: nil, log: PrayerLog()).isEmpty)
    }
}

final class StreakAndLogTests: XCTestCase {
    private func fullDay(_ log: inout PrayerLog, _ d: Date, late: Salah? = nil) {
        for s in Salah.allCases { log.mark(s, day: DayKey.of(d), at: s == late ? .late : .mosque) }
    }

    private func ago(_ n: Int, from d: Date) -> Date { DayKey.calendar.date(byAdding: .day, value: -n, to: d)! }

    private let today = PrayerTimesTests.date(2026, 3, 20)

    func testStreakCountsEachOnTimePrayer() {
        var log = PrayerLog()
        XCTAssertEqual(Streaks.current(log: log), 0)
        log.mark(.fajr, day: DayKey.of(today), at: .home)
        log.mark(.dhuhr, day: DayKey.of(today), at: .mosque)
        XCTAssertEqual(Streaks.current(log: log), 2)
        fullDay(&log, ago(1, from: today))
        XCTAssertEqual(Streaks.current(log: log), 7)
    }

    func testUnloggedAndLateDoNotBreakStreak() {
        var log = PrayerLog()
        fullDay(&log, ago(2, from: today))
        // أمس: لم يُسجَّل الظهر، والعصر قضاء
        let y = DayKey.of(ago(1, from: today))
        log.mark(.fajr, day: y, at: .home)
        log.mark(.asr, day: y, at: .late)
        log.mark(.maghrib, day: y, at: .home)
        XCTAssertEqual(Streaks.current(log: log), 7)
    }

    func testMissedBreaksStreakAndQadaRestoresIt() {
        var log = PrayerLog()
        fullDay(&log, ago(1, from: today))
        let t = DayKey.of(today)
        log.markMissed(.fajr, day: t)
        log.mark(.dhuhr, day: t, at: .home)
        let run = Streaks.run(log: log)
        XCTAssertEqual(run.current, 1)
        XCTAssertEqual(run.previous, 5)
        XCTAssertEqual(run.brokenBy, MarkTarget.Key(salah: .fajr, day: t))
        XCTAssertEqual(Streaks.best(log: log), 5)

        log.mark(.fajr, day: t, at: .late)
        XCTAssertFalse(log.isMissed(.fajr, day: t))
        XCTAssertEqual(Streaks.current(log: log), 6)
    }

    /// رقم من تطبيق سابق: يكمل العدّ منه، ويعود للصفر مع «فاتتني»
    func testStreakContinuesFromEnteredNumber() throws {
        var log = PrayerLog()
        let t = DayKey.of(today), y = DayKey.of(ago(1, from: today))
        // انقطعت السلسلة قبل أيام، وأمس مسجّل كاملاً
        log.markMissed(.asr, day: DayKey.of(ago(5, from: today)))
        fullDay(&log, ago(1, from: today))
        log.mark(.fajr, day: t, at: .home)
        Streaks.setCurrent(850, in: &log, now: today)
        XCTAssertEqual(Streaks.current(log: log), 850)
        XCTAssertEqual(Streaks.best(log: log), 850)
        log.mark(.dhuhr, day: t, at: .home)
        XCTAssertEqual(Streaks.current(log: log), 851)
        // التراجع والتعديل القديم لا يفسدان الرقم
        log.unmark(.dhuhr, day: t)
        XCTAssertEqual(Streaks.current(log: log), 850)
        let copy = try JSONDecoder().decode(PrayerLog.self, from: JSONEncoder().encode(log))
        XCTAssertEqual(Streaks.current(log: copy), 850)
        XCTAssertEqual(Streaks.current(log: PrayerLog().merged(with: log)), 850)

        log.markMissed(.dhuhr, day: t)
        XCTAssertEqual(Streaks.run(log: log), .init(current: 0, brokenBy: .init(salah: .dhuhr, day: t), previous: 850))
        XCTAssertEqual(Streaks.best(log: log), 850)
        log.mark(.dhuhr, day: t, at: .late)
        XCTAssertEqual(Streaks.current(log: log), 850)

        // «فاتتني» قبل الإدخال داخلة في الرقم
        log.markMissed(.maghrib, day: y)
        Streaks.setCurrent(850, in: &log, now: today)
        XCTAssertEqual(Streaks.current(log: log), 850)
        // سجل فارغ
        var empty = PrayerLog()
        Streaks.setCurrent(850, in: &empty, now: today)
        XCTAssertEqual(Streaks.current(log: empty), 850)
        empty.mark(.fajr, day: t, at: .mosque)
        XCTAssertEqual(Streaks.current(log: empty), 851)
        XCTAssertEqual(Quran.number("٨٥٠"), 850)
        XCTAssertNil(Quran.number("85a"))
    }

    func testOldLogWithoutMissedDecodes() throws {
        let json = #"{"days":{"2026-01-01":{"fajr":"home"}}}"#
        let log = try JSONDecoder().decode(PrayerLog.self, from: Data(json.utf8))
        XCTAssertEqual(log.prayed(.fajr, day: "2026-01-01"), .home)
        XCTAssertTrue(log.missed.isEmpty)
    }

    func testUnmarkRemovesEmptyDay() {
        var log = PrayerLog()
        log.mark(.fajr, day: "2026-01-01", at: .home)
        log.unmark(.fajr, day: "2026-01-01")
        XCTAssertNil(log.days["2026-01-01"])
    }

    func testMergeKeepsBothSides() {
        var a = PrayerLog(), b = PrayerLog()
        a.mark(.fajr, day: "2026-01-01", at: .mosque)
        b.mark(.dhuhr, day: "2026-01-01", at: .home)
        b.mark(.fajr, day: "2026-01-01", at: .late)
        let m = a.merged(with: b)
        XCTAssertEqual(m.prayed(.fajr, day: "2026-01-01"), .mosque)
        XCTAssertEqual(m.prayed(.dhuhr, day: "2026-01-01"), .home)
    }
}

final class SettingsDecodingTests: XCTestCase {
    func testOldBlobDecodesWithDefaults() throws {
        let json = #"{"latitude":41.0,"longitude":29.0,"placeName":"Istanbul","method":"turkey","lockEnabled":true}"#
        let s = try JSONDecoder().decode(AppSettings.self, from: Data(json.utf8))
        XCTAssertEqual(s.placeName, "Istanbul")
        XCTAssertTrue(s.lockEnabled)
        XCTAssertEqual(s.emergencyDailyLimit, 3)
        XCTAssertEqual(s.adhanNotify, Set(Salah.allCases))
        XCTAssertEqual(s.highLatRule, .automatic)
    }

    func testRoundTrip() throws {
        var s = PrayerTimesTests.settings()
        s.fajrAlarm = true
        s.adhanSound["fajr"] = "adhan-x.caf"
        let back = try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(s))
        XCTAssertEqual(back, s)
    }

    func testUnknownEnumFallsBack() throws {
        let json = #"{"method":"doesNotExist"}"#
        let s = try JSONDecoder().decode(AppSettings.self, from: Data(json.utf8))
        XCTAssertEqual(s.method, AppSettings().method)
    }
}

final class TimetableParserTests: XCTestCase {
    private func t(_ text: String, _ x: CGFloat, _ y: CGFloat) -> TimetableImporter.Token {
        TimetableImporter.Token(text: text, box: CGRect(x: x, y: y, width: 0.12, height: 0.03))
    }

    func testRowLayout() {
        let tokens = [
            t("Fajr", 0.1, 0.8), t("06:45", 0.5, 0.8), t("07:15", 0.8, 0.8),
            t("Dhuhr", 0.1, 0.7), t("13:10", 0.5, 0.7), t("+10", 0.8, 0.7),
            t("Asr", 0.1, 0.6), t("15:40", 0.5, 0.6),
            t("Maghrib", 0.1, 0.5), t("18:05", 0.5, 0.5), t("18:12", 0.8, 0.5),
            t("Isha", 0.1, 0.4), t("19:30", 0.5, 0.4), t("19:45", 0.8, 0.4),
        ]
        let rows = TimetableImporter.parse(tokens, expected: nil)
        XCTAssertEqual(rows[.fajr]?.adhan, 6 * 60 + 45)
        XCTAssertEqual(rows[.fajr]?.iqama, 7 * 60 + 15)
        XCTAssertEqual(rows[.dhuhr]?.iqamaOffset, 10)
        XCTAssertEqual(rows[.dhuhr]?.iqama, 13 * 60 + 20)
        XCTAssertEqual(rows[.asr]?.adhan, 15 * 60 + 40)
        XCTAssertNil(rows[.asr]?.iqama)
        XCTAssertEqual(rows[.isha]?.iqama, 19 * 60 + 45)
    }

    func testArabicDigits() {
        XCTAssertEqual(TimetableImporter.normalizeDigits("٠٦:٤٥"), "06:45")
    }

    func testKeywordBoundaries() {
        XCTAssertTrue(TimetableImporter.labelMatches("Isha", keyword: "isha"))
        XCTAssertTrue(TimetableImporter.labelMatches("ISHAA 19:30", keyword: "isha"))
        XCTAssertFalse(TimetableImporter.labelMatches("Masjid Aisha", keyword: "isha"))
        XCTAssertFalse(TimetableImporter.labelMatches("Mosquée Nasr", keyword: "asr"))
        XCTAssertTrue(TimetableImporter.labelMatches("صلاة العشاء", keyword: "عشاء"))
    }
}

final class SkyClockTests: XCTestCase {
    private func settings() -> AppSettings {
        var s = AppSettings()
        s.latitude = 30.0444
        s.longitude = 31.2357
        return s
    }

    private func days(_ date: Date, _ s: AppSettings) -> (SkyClock.Day, SkyClock.Day, SkyClock.Day) {
        let cal = DayKey.calendar
        let start = cal.startOfDay(for: date)
        return (SkyClock.makeDay(cal.date(byAdding: .day, value: -1, to: start)!, settings: s),
                SkyClock.makeDay(start, settings: s),
                SkyClock.makeDay(cal.date(byAdding: .day, value: 1, to: start)!, settings: s))
    }

    func testAnchorsFollowRealTimes() throws {
        let s = settings()
        let date = DayKey.date("2026-06-21")!
        let (y, d, t) = days(date, s)
        let times = try XCTUnwrap(PrayerTimesService.times(on: date, settings: s))
        func hour(_ at: Date) -> Double { SkyClock.hour(at: at, yesterday: y, today: d, tomorrow: t) }
        XCTAssertEqual(hour(times.time(.dhuhr)), SkyClock.Hour.dhuhr, accuracy: 0.001)
        XCTAssertEqual(hour(times.time(.maghrib)), SkyClock.Hour.maghrib, accuracy: 0.001)
        XCTAssertEqual(hour(times.time(.isha)), SkyClock.Hour.isha, accuracy: 0.001)
        // بعد منتصف الليل: بين عشاء الأمس وفجر اليوم
        let night = hour(DayKey.calendar.startOfDay(for: date).addingTimeInterval(60))
        XCTAssertGreaterThan(night, SkyClock.Hour.isha - 24)
        XCTAssertLessThan(night, SkyClock.Hour.fajr)
    }

    func testHourIsMonotonicAcrossTheDay() {
        let s = settings()
        let date = DayKey.date("2026-12-21")!
        let (y, d, t) = days(date, s)
        var last = -Double.infinity
        for m in stride(from: 0, to: 24 * 60, by: 10) {
            let h = SkyClock.hour(at: date.addingTimeInterval(Double(m) * 60), yesterday: y, today: d, tomorrow: t)
            XCTAssertGreaterThanOrEqual(h, last)
            last = h
        }
    }

    func testSunByDayMoonAndStarsByNight() throws {
        let s = settings()
        let date = DayKey.date("2026-03-20")!
        let (y, d, t) = days(date, s)
        let times = try XCTUnwrap(PrayerTimesService.times(on: date, settings: s))

        let noon = SkyClock.state(at: times.time(.dhuhr), yesterday: y, today: d, tomorrow: t)
        XCTAssertEqual(noon.night, 0)
        XCTAssertNil(noon.moon)
        XCTAssertEqual(try XCTUnwrap(noon.sun), 0.5, accuracy: 0.1)

        let midnight = SkyClock.state(at: DayKey.calendar.startOfDay(for: date).addingTimeInterval(60),
                                      yesterday: y, today: d, tomorrow: t)
        XCTAssertEqual(midnight.night, 1)
        XCTAssertEqual(midnight.lit, 1)
        XCTAssertNotNil(midnight.moon)
        XCTAssertLessThan(try XCTUnwrap(midnight.sun), 0)

        let sunrise = SkyClock.state(at: times.sunrise, yesterday: y, today: d, tomorrow: t)
        XCTAssertEqual(try XCTUnwrap(sunrise.sun), 0, accuracy: 0.0001)
    }

    func testFallbackWithoutLocation() {
        let day = SkyClock.makeDay(DayKey.date("2026-01-01")!, settings: AppSettings())
        XCTAssertEqual(day.anchors.count, 10)
    }
}

final class LiveActivityStateTests: XCTestCase {
    func testCurrentPrayerUntilLoggedThenNext() throws {
        let s = PrayerTimesTests.settings()
        let day = try XCTUnwrap(PrayerTimesService.times(on: PrayerTimesTests.date(2026, 2, 1), settings: s))
        let now = day.time(.asr).addingTimeInterval(10 * 60)
        let key = DayKey.of(now)

        let open = try XCTUnwrap(LiveActivityController.state(now: now, settings: s, lock: nil, log: PrayerLog()))
        XCTAssertEqual(open.salah, .asr)
        XCTAssertTrue(open.canCheckIn)
        XCTAssertEqual(open.target, day.time(.maghrib))
        XCTAssertEqual(open.day, key)

        var log = PrayerLog()
        log.mark(.asr, day: key, at: .home)
        let done = try XCTUnwrap(LiveActivityController.state(now: now, settings: s, lock: nil, log: log))
        XCTAssertEqual(done.salah, .maghrib)
        XCTAssertFalse(done.canCheckIn)
    }

    func testOldStateDecodes() throws {
        let json = #"{"salahRaw":"asr","title":"العصر","time":0,"locked":false}"#
        let st = try JSONDecoder().decode(PrayerActivityAttributes.ContentState.self, from: Data(json.utf8))
        XCTAssertEqual(st.salah, .asr)
        XCTAssertEqual(try JSONDecoder().decode(PrayerActivityAttributes.self, from: Data("{}".utf8)).version, 1)
    }
}

final class AdhanImportTests: XCTestCase {
    private func fixture(_ name: String, _ ext: String) throws -> URL {
        try XCTUnwrap(Bundle(for: Self.self).url(forResource: name, withExtension: ext))
    }

    private func check(_ src: URL, storedAs ext: String) async throws {
        let v = try await AdhanImporter.importFile(src, name: " أذاني ")
        defer { AdhanLibrary.delete(v.id) }
        XCTAssertEqual(AdhanLibrary.voice(v.id)?.name, "أذاني")
        let full = try XCTUnwrap(AdhanLibrary.fullURL(v))
        XCTAssertEqual(full.pathExtension, ext)
        XCTAssertGreaterThan(try AVAudioPlayer(contentsOf: full).duration, 33)
        let clip = try AVAudioPlayer(contentsOf: XCTUnwrap(AdhanLibrary.clipURL(v))).duration
        XCTAssertGreaterThan(clip, 9)
        XCTAssertLessThan(clip, 30)
    }

    func testImportsVariableBitrateMP3() async throws {
        try await check(fixture("adhan-vbr", "mp3"), storedAs: "mp3")
    }

    /// ملف m4a باسم mp3 (شائع في مواقع التنزيل)
    func testImportsM4ANamedMP3() async throws {
        try await check(fixture("adhan-mislabeled", "mp3"), storedAs: "m4a")
    }

    func testRejectsNonAudio() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("note.mp3")
        try Data("not audio at all, just some text".utf8).write(to: url)
        do {
            _ = try await AdhanImporter.importFile(url, name: "x")
            XCTFail("should not import")
        } catch {
            XCTAssertEqual(error as? AdhanImporter.ImportError, .unsupported)
        }
    }

    func testReadsAppGroupsFromSigningProfile() {
        let xml = """
        <?xml version="1.0" encoding="UTF-8"?><plist version="1.0"><dict><key>Entitlements</key><dict>\
        <key>com.apple.security.application-groups</key><array><string>group.a</string><string>group.b</string></array>\
        </dict></dict></plist>
        """
        let data = Data([0x30, 0x82, 0x00, 0xFF]) + Data(xml.utf8) + Data([0x00, 0xA0])
        XCTAssertEqual(SigningProfile.groups(in: data), ["group.a", "group.b"])
        XCTAssertEqual(SigningProfile.groups(in: Data([1, 2, 3])), [])
    }
}

final class AdhkarCountTests: XCTestCase {
    private func tapped(_ n: Int) -> AdhkarCount {
        var t = AdhkarCount()
        for _ in 0..<n { t.tap() }
        return t
    }

    func testHoldsWhenCompleteThenNextTapCountsForNextDhikr() {
        var t = tapped(3)
        XCTAssertTrue(t.isHolding)
        XCTAssertEqual(t.index, 0)
        t.tap()
        XCTAssertEqual(t.index, 1)
        XCTAssertEqual(t.count, 1)
        XCTAssertTrue(t.isComplete(0))
    }

    /// 3 + 33 + 33 + 33 + 1 ضغطة بلا انتظار تكمل الكل
    func testFullRoundFinishes() {
        var t = tapped(103)
        XCTAssertEqual(t.counts, [3, 33, 33, 33, 1])
        XCTAssertFalse(t.finished)
        t.advance()
        XCTAssertTrue(t.finished)
        XCTAssertFalse(t.tap())
        t.reset()
        XCTAssertEqual(t, AdhkarCount())
    }

    func testAdvanceDoesNothingBeforeCompletion() {
        var t = tapped(2)
        t.advance()
        XCTAssertEqual(t.index, 0)
    }

    func testResetOnlyCurrentAndSelectKeepsCounts() {
        var t = tapped(3 + 10)
        t.select(3)
        t.tap()
        t.reset()
        XCTAssertEqual(t.counts, [3, 10, 0, 0, 0])
        t.select(1)
        XCTAssertEqual(t.count, 10)
    }

    /// بعد إكمال ذكر سبق اختياره نتجاوز المكتمل
    func testSkipsCompletedWhenAdvancing() {
        var t = AdhkarCount()
        t.select(1)
        for _ in 0..<33 { t.tap() }
        t.select(0)
        for _ in 0..<3 { t.tap() }
        t.advance()
        XCTAssertEqual(t.index, 2)
    }
}

final class SunnahTests: XCTestCase {
    private func date(_ day: String, _ hour: Int = 12) throws -> Date {
        try XCTUnwrap(DayKey.calendar.date(bySettingHour: hour, minute: 0, second: 0, of: XCTUnwrap(DayKey.date(day))))
    }

    func testWindowsAreOrderedAndInsideTheDay() throws {
        let s = PrayerTimesTests.settings()
        let day = try XCTUnwrap(PrayerTimesService.times(on: date("2026-03-10"), settings: s))
        let next = try XCTUnwrap(PrayerTimesService.times(on: date("2026-03-11"), settings: s)).time(.fajr)
        for x in Sunnah.allCases {
            let w = x.window(day: day, nextFajr: next)
            XCTAssertGreaterThan(w.duration, 0, x.rawValue)
        }
        let duha = Sunnah.duha.window(day: day, nextFajr: next)
        XCTAssertGreaterThan(duha.start, day.sunrise)
        XCTAssertLessThan(duha.end, day.time(.dhuhr))
        let third = Sunnah.lastThird(day: day, nextFajr: next)
        XCTAssertEqual(next.timeIntervalSince(third) * 3, next.timeIntervalSince(day.time(.maghrib)), accuracy: 1)
    }

    func testRawatibAreTwelveRakaatWithoutFriday() throws {
        let tuesday = try date("2026-03-10"), friday = try date("2026-03-13")
        XCTAssertEqual(Sunnah.all(on: tuesday).filter(\.isRatibah).count, 5)
        XCTAssertFalse(Sunnah.all(on: friday).contains(.beforeDhuhr))
    }

    /// قبل الفجر ما زلنا في ليلة أمس (الوتر وقيام الليل)
    func testBeforeFajrBelongsToYesterday() throws {
        let s = PrayerTimesTests.settings()
        XCTAssertEqual(DayKey.of(Sunnah.activeDate(now: try date("2026-03-10", 1), settings: s)), "2026-03-09")
        XCTAssertEqual(DayKey.of(Sunnah.activeDate(now: try date("2026-03-10", 12), settings: s)), "2026-03-10")
    }

    func testBackupKeepsSunnahAndReadsOldFiles() throws {
        let store = SharedStore.shared
        defer { store.eraseAll() }
        store.sunnah = ["2026-03-10": ["witr"]]
        let data = try JSONEncoder().encode(store.makeBackup())
        store.sunnah = ["2026-03-10": ["duha"]]
        store.restore(try JSONDecoder().decode(SharedStore.Backup.self, from: data))
        XCTAssertEqual(store.sunnah["2026-03-10"], ["witr", "duha"])

        var old = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        old["sunnah"] = nil
        let oldData = try JSONSerialization.data(withJSONObject: old)
        XCTAssertNil(try JSONDecoder().decode(SharedStore.Backup.self, from: oldData).sunnah)
    }
}

final class TravelTests: XCTestCase {
    private let day = "2026-03-10"

    private func settings(_ a: Jam, _ b: Jam = .none, until: String? = "2026-03-12") -> AppSettings {
        var s = PrayerTimesTests.settings()
        s.travel = Travel(on: true, start: "2026-03-09", until: until, dhuhrAsr: a, maghribIsha: b)
        return s
    }

    private func times(_ s: AppSettings) throws -> DayTimes {
        try XCTUnwrap(PrayerTimesService.times(on: XCTUnwrap(DayKey.date(day)), settings: s))
    }

    func testCoversOnlyChosenDays() {
        let s = settings(.none)
        XCTAssertFalse(s.isTraveling("2026-03-08"))
        XCTAssertTrue(s.isTraveling("2026-03-09"))
        XCTAssertTrue(s.isTraveling("2026-03-12"))
        XCTAssertFalse(s.isTraveling("2026-03-13"))
        XCTAssertTrue(settings(.none, until: nil).isTraveling("2027-01-01"))
        XCTAssertTrue(s.isShortened(.isha, day: day))
        XCTAssertFalse(s.isShortened(.maghrib, day: day))
    }

    /// جمع تقديم: قفل واحد من الظهر حتى المغرب، والعصر يُسجَّل من وقت الظهر
    func testEarlyJamHasOneLock() throws {
        let s = settings(.early)
        let d = try times(s)
        let w = LockScheduler.windows(on: d.date, settings: s, mosque: nil)
        XCTAssertEqual(w.map(\.salah), [.fajr, .dhuhr, .maghrib, .isha])
        let dhuhr = try XCTUnwrap(w.first { $0.salah == .dhuhr })
        XCTAssertEqual(dhuhr.start, d.time(.dhuhr))
        XCTAssertEqual(dhuhr.end, d.time(.maghrib))
        XCTAssertEqual(PrayerTimesService.startTime(.asr, day: d, settings: s), d.time(.dhuhr))
    }

    /// جمع تأخير: القفل عند العشاء، والمغرب لا يخرج وقته قبلها
    func testLateJamHasOneLock() throws {
        let s = settings(.none, .late)
        let d = try times(s)
        let w = LockScheduler.windows(on: d.date, settings: s, mosque: nil)
        XCTAssertEqual(w.map(\.salah), [.fajr, .dhuhr, .asr, .isha])
        XCTAssertEqual(PrayerTimesService.endTime(.maghrib, day: d, settings: s), PrayerTimesService.endTime(.isha, day: d, settings: s))
        XCTAssertEqual(PrayerTimesService.startTime(.isha, day: d, settings: s), d.time(.isha))
    }

    func testCheckInLogsBoth() {
        var log = PrayerLog()
        XCTAssertEqual(log.mark(.dhuhr, day: day, at: .home, settings: settings(.early)), .asr)
        XCTAssertEqual(log.prayed(.asr, day: day), .home)

        // تسجيل المجموعة وحدها أو القضاء لا يسجّل الأخرى
        log = PrayerLog()
        XCTAssertNil(log.mark(.asr, day: day, at: .home, settings: settings(.early)))
        XCTAssertNil(log.mark(.dhuhr, day: day, at: .late, settings: settings(.early)))
        XCTAssertNil(log.mark(.dhuhr, day: "2026-03-20", at: .home, settings: settings(.early)))
    }

    func testCheckInTargetFollowsJam() {
        var log = PrayerLog()
        XCTAssertEqual(settings(.early).checkInTarget(.asr, day: day, log: log), .dhuhr)
        XCTAssertNil(settings(.late).checkInTarget(.dhuhr, day: day, log: log))
        XCTAssertEqual(settings(.late).checkInTarget(.asr, day: day, log: log), .asr)
        log.markMissed(.dhuhr, day: day)
        XCTAssertEqual(settings(.early).checkInTarget(.asr, day: day, log: log), .asr)
    }

    func testNoTravelChangesNothing() throws {
        let s = PrayerTimesTests.settings()
        let d = try times(s)
        XCTAssertEqual(LockScheduler.windows(on: d.date, settings: s, mosque: nil).count, 5)
        XCTAssertEqual(PrayerTimesService.endTime(.dhuhr, day: d, settings: s), d.time(.asr))
    }
}

final class SunnahReminderTests: XCTestCase {
    func testRemindersStayInsideTheirTimes() throws {
        var s = PrayerTimesTests.settings()
        s.sunnahReminders = true
        s.sunnahOff = []
        s.sunnahTimes = ["duha": 0, "witr": 60, "qiyam": 1400]
        let d = try XCTUnwrap(PrayerTimesService.times(on: XCTUnwrap(DayKey.date("2026-03-10")), settings: s))
        let all = Sunnah.reminders(day: d, settings: s, done: [:])
        XCTAssertEqual(all.count, 7)
        func at(_ k: String) throws -> Date { try XCTUnwrap(all.first { $0.id.hasSuffix(".\(k)") }).date }
        XCTAssertGreaterThan(try at("duha"), d.sunrise)
        XCTAssertLessThan(try at("qiyam"), d.time(.fajr))
        XCTAssertGreaterThanOrEqual(try at("witr").timeIntervalSince(d.time(.isha)), -60)

        // ما سُجّل لا يُذكَّر به؛ وقيام الليل يُحسب لليلة أمس
        let left = Sunnah.reminders(day: d, settings: s, done: ["2026-03-10": ["witr"], "2026-03-09": ["qiyam"]])
        XCTAssertEqual(left.count, 5)
        s.sunnahReminders = false
        XCTAssertTrue(Sunnah.reminders(day: d, settings: s, done: [:]).isEmpty)
    }
}

final class FajrAlarmTests: XCTestCase {
    private func settings() -> AppSettings {
        var s = PrayerTimesTests.settings()
        s.fajrAlarm = true
        s.fajrAlarmSystem = true
        s.fajrAlarmScan = true
        s.fajrAlarmBefore = 10
        return s
    }
    private var midnight: Date { PrayerTimesTests.date(2026, 3, 10, 0, 0) }

    func testRingsFromBeforeFajrUntilSunrise() throws {
        let s = settings()
        let d = try XCTUnwrap(PrayerTimesService.times(on: midnight, settings: s))
        let r = FajrAlarm.rings(now: midnight, settings: s, log: PrayerLog(), done: nil, scan: false)
        XCTAssertEqual(r.first?.date, d.time(.fajr).addingTimeInterval(-600))
        let today = r.filter { $0.day == "2026-03-10" }
        XCTAssertGreaterThan(today.count, 3)
        XCTAssertTrue(today.allSatisfy { $0.date < d.sunrise })
        XCTAssertEqual(r.filter { $0.day == "2026-03-13" }.count, 1)
        // الإشعارات المتكررة تتوقف مع المنبّه الحقيقي
        let n = NotificationScheduler.plan(now: midnight, settings: s, mosque: nil, log: PrayerLog(), days: 1)
        XCTAssertTrue(n.filter { $0.id.contains("fajrrep") }.isEmpty)
    }

    func testStopsWhenLoggedOrScanned() {
        var log = PrayerLog()
        log.mark(.fajr, day: "2026-03-10", at: .home)
        let s = settings()
        XCTAssertFalse(FajrAlarm.rings(now: midnight, settings: s, log: log, done: nil, scan: true).contains { $0.day == "2026-03-10" })
        XCTAssertFalse(FajrAlarm.rings(now: midnight, settings: s, log: PrayerLog(), done: "2026-03-10", scan: true)
            .contains { $0.day == "2026-03-10" })
    }

    func testScanIsPendingOnlyAfterItRang() throws {
        let s = settings()
        let d = try XCTUnwrap(PrayerTimesService.times(on: midnight, settings: s))
        let first = FajrAlarm.firstRing(day: d, settings: s)
        let armed = ["2026-03-10": first]
        func pending(_ now: Date, _ log: PrayerLog = PrayerLog(), done: String? = nil, armed a: [String: Date]? = nil) -> String? {
            FajrAlarm.pendingScan(now: now, settings: s, log: log, armed: a ?? armed, done: done)
        }
        XCTAssertNil(pending(first.addingTimeInterval(-1)))
        XCTAssertEqual(pending(first.addingTimeInterval(60)), "2026-03-10")
        XCTAssertNil(pending(d.sunrise))
        XCTAssertNil(pending(first.addingTimeInterval(60), done: "2026-03-10"))
        XCTAssertNil(pending(first.addingTimeInterval(60), armed: [:]))
        var log = PrayerLog()
        log.mark(.fajr, day: "2026-03-10", at: .mosque)
        XCTAssertNil(pending(first.addingTimeInterval(60), log))
    }

    func testRugScore() {
        XCTAssertEqual(RugMatcher.threshold(spread: 0.1), 0.45)
        XCTAssertEqual(RugMatcher.threshold(spread: 2), 0.7)
        XCTAssertEqual(RugMatcher.score(distance: 0.3, threshold: 0.5), 1)
        XCTAssertEqual(RugMatcher.score(distance: 1.2, threshold: 0.5), 0)
        XCTAssertEqual(RugMatcher.score(distance: 0.75, threshold: 0.5), 0.5, accuracy: 0.001)
    }
}

final class QuranTests: XCTestCase {
    private let quran = Quran.shared

    /// رخصة تنزيل: النص يُنسخ كما هو
    func testTextIsVerbatim() {
        let hash = SHA256.hash(data: Quran.data("quran-uthmani", "txt")).map { String(format: "%02x", $0) }.joined()
        XCTAssertEqual(hash, "7f30c647331a61100ebf24a80507dc0fcdd9f2df97f1312b5b2dfcb982a7f326")
    }

    func testStructure() {
        XCTAssertEqual(quran.suras.count, 114)
        XCTAssertEqual(quran.text.count, 6236)
        XCTAssertEqual(quran.plain.count, 6236)
        XCTAssertEqual(quran.juz.count, 30)
        XCTAssertEqual(quran.quarters.count, 240)
        XCTAssertEqual(quran.pages.count, QuranState.pages)
        XCTAssertEqual(quran.suras.last?.range.upperBound, 6236)
        // الصفحات تغطي كل الآيات بلا تكرار
        XCTAssertEqual((1...604).flatMap { Array(quran.ayahs(onPage: $0)) }, Array(0..<6236))
    }

    func testPlaces() {
        // آية الكرسي: 2:255، صفحة 42، الجزء 3، الحزب 5
        let kursi = quran.suras[1].start + 254
        XCTAssertEqual(quran.sura(of: kursi).id, 2)
        XCTAssertEqual(quran.number(of: kursi), 255)
        XCTAssertEqual(quran.page(of: kursi), 42)
        XCTAssertEqual(quran.juz(of: kursi), 3)
        XCTAssertEqual(quran.hizb(of: kursi), 5)
        XCTAssertEqual(quran.page(of: 6235), 604)
        XCTAssertEqual(quran.reference(kursi), "البقرة ٢٥٥")
    }

    /// البسملة سطر وحدها في 112 سورة، ولا يضيع حرف بين القسمين
    func testBasmalaSplit() {
        let split = quran.suras.filter { quran.basmala($0.start) != nil }
        XCTAssertEqual(split.count, 112)
        XCTAssertNil(quran.basmala(0))
        XCTAssertNil(quran.basmala(quran.suras[8].start))
        for s in split {
            let joined = (quran.basmala(s.start) ?? "") + " " + quran.body(s.start)
            XCTAssertEqual(Array(joined.utf16), Array(quran.text[s.start].utf16))
        }
        for i in stride(from: 1, to: 6236, by: 97) where quran.number(of: i) > 1 { XCTAssertEqual(quran.body(i), quran.text[i]) }
    }

    func testTimingsMatchEveryAyah() {
        for r in Reciter.allCases {
            let t = AyahTimings.of(r)
            for s in quran.suras where r.has(s.id) {
                XCTAssertEqual(t.count(s.id), s.count, "\(r) \(s.id)")
                if r == .luhaidan { XCTAssertEqual(t.start(s.id, 1), 0) }
                for a in 1...s.count {
                    XCTAssertEqual(t.ayah(s.id, at: t.start(s.id, a)), a, "\(r) \(s.id):\(a)")
                    XCTAssertGreaterThan(t.end(s.id, a), t.start(s.id, a))
                }
                XCTAssertEqual(t.ayah(s.id, at: 99_999), s.count)
            }
        }
        XCTAssertEqual(Reciter.luhaidan.suraCount, 114)
        XCTAssertGreaterThan(Reciter.luhaidan.bytes(2), 50_000_000)
        XCTAssertEqual(Reciter.khedr.suraCount, 51)
        XCTAssertTrue(Reciter.khedr.has(20))
        XCTAssertFalse(Reciter.khedr.has(2))
        // تسجيلا الأعراف ومحمد ناقصان، فلا يُعرضان
        XCTAssertFalse(Reciter.khedr.has(7))
        XCTAssertFalse(Reciter.khedr.has(47))
        XCTAssertEqual(Reciter.khedr.remoteURL(20).absoluteString, "https://archive.org/download/012_20221105_202211/020.mp3")
    }

    /// سورة لم يسجّلها القارئ: سؤال بدل تشغيل خاطئ
    func testMissingSuraAsks() {
        let p = QuranPlayer.shared
        p.play(from: quran.suras[1].start, reciter: .khedr)
        XCTAssertEqual(p.missing, quran.suras[1].start)
        XCTAssertNil(p.ayah)
        XCTAssertFalse(p.isPlaying)
        p.missing = nil
    }

    func testSearch() {
        XCTAssertEqual(quran.search("سورة البقره").suras.map(\.id), [2])
        XCTAssertEqual(quran.search("وسع كرسيه").ayahs, [quran.suras[1].start + 254])
        XCTAssertEqual(quran.search("الصلاة خير").ayahs, [])
        XCTAssertGreaterThan(quran.search("الصلاه").ayahs.count, 40)
        // البسملة لا تُعدّ في أول كل سورة
        XCTAssertLessThan(quran.search("بسم الله الرحمن").ayahs.count, 4)
        let n = quran.search("٥٠")
        XCTAssertEqual(n.page, 50)
        XCTAssertEqual(n.suras.map(\.id), [50])
        XCTAssertTrue(quran.search("  ").isEmpty)
        XCTAssertNil(quran.search("999999999999999999999999").page)
    }

    func testWirdKeepsItsPlace() {
        var q = QuranState()
        q.markRead(1, day: "2026-03-10")
        q.markRead(2, day: "2026-03-10")
        q.markRead(2, day: "2026-03-10")
        XCTAssertEqual(q.wirdPage, 3)
        XCTAssertEqual(q.readCount("2026-03-10"), 2)
        // سورة الكهف: تُحسب في اليوم ولا تنقل الورد
        q.markRead(293, day: "2026-03-10")
        XCTAssertEqual(q.wirdPage, 3)
        XCTAssertEqual(q.readCount("2026-03-10"), 3)
        // صفحة مرّ عليها بسرعة لا توقف الورد
        q.markRead(4, day: "2026-03-10")
        XCTAssertEqual(q.wirdPage, 5)
        XCTAssertTrue(q.isDone("2026-03-10"))
        q.wirdPage = 604
        q.markRead(604, day: "2026-03-11")
        XCTAssertEqual(q.wirdPage, 1)
        XCTAssertEqual(q.khatmas, 1)
        XCTAssertEqual(QuranState.khatmaDays(goal: 20), 31)
    }

    func testReminderStopsWhenDone() {
        let now = PrayerTimesTests.date(2026, 3, 10, 0, 0)
        var q = QuranState()
        func wird() -> [NotificationScheduler.Planned] {
            NotificationScheduler.plan(now: now, settings: PrayerTimesTests.settings(), mosque: nil, log: PrayerLog(), quran: q)
                .filter(\.opensWird)
        }
        XCTAssertTrue(wird().isEmpty)
        q.reminder = 21 * 60
        XCTAssertEqual(wird().map(\.date), [PrayerTimesTests.date(2026, 3, 10, 21), PrayerTimesTests.date(2026, 3, 11, 21)])
        q.read["2026-03-10"] = [1, 2, 3, 4]
        XCTAssertEqual(wird().map(\.date), [PrayerTimesTests.date(2026, 3, 11, 21)])
    }

    func testStateSurvivesBackupAndOldData() throws {
        let store = SharedStore.shared
        defer { store.eraseAll() }
        var q = QuranState()
        q.toggleBookmark(261)
        q.wirdPage = 43
        store.quran = q
        let data = try JSONEncoder().encode(store.makeBackup())
        store.quran = QuranState()
        store.restore(try JSONDecoder().decode(SharedStore.Backup.self, from: data))
        XCTAssertEqual(store.quran, q)
        XCTAssertEqual(try JSONDecoder().decode(QuranState.self, from: Data("{\"goal\":10}".utf8)).goal, 10)
    }

    @MainActor
    func testReaderFontsAreBundled() {
        XCTAssertNotNil(UIFont(name: "AmiriQuran-Regular", size: 20))
    }
}

// MARK: - الأذكار وتعلّم الصلاة

final class AdhkarLibraryTests: XCTestCase {
    private let library = AdhkarLibrary.shared

    func testEveryCollectionIsComplete() {
        XCTAssertEqual(library.collections.count, 139)
        for c in library.collections {
            XCTAssertFalse(c.items.isEmpty, c.id)
            XCTAssertEqual(Set(c.items.map(\.id)).count, c.count, "مكرر في \(c.id)")
        }
        for id in ["morning", "evening", "sleep", "wake", "after"] { XCTAssertEqual(library[id].kind, .session) }
        for (id, item) in library.items {
            XCTAssertFalse(item.parts.isEmpty, id)
            for p in item.parts {
                if case .text(let t) = p { XCTAssertFalse(t.contains("\u{FFFD}") || t.isEmpty, id) } else { XCTAssertFalse(p.ayahTexts.isEmpty, id) }
            }
        }
    }

    /// القرآن من نص المصحف نفسه، وجزء الآية يبدأ وينتهي حيث يجب
    func testQuranPartsComeFromTheMushaf() throws {
        let rabbana = try XCTUnwrap(library.items["q2-201"]?.parts.first?.ayahTexts.first)
        XCTAssertNil(rabbana.number)
        XCTAssertTrue(Quran.normalize(rabbana.text).hasPrefix("ربنا"))
        XCTAssertTrue(Quran.shared.text[Quran.shared.suras[1].start + 200].hasSuffix(rabbana.text))
        let ikhlas = DhikrItem.Part.quran(sura: 112, ayahs: 1...4)
        XCTAssertEqual(ikhlas.ayahTexts.map(\.number), [1, 2, 3, 4])
        XCTAssertNotNil(ikhlas.basmala)
        XCTAssertNil(DhikrItem.Part.quran(sura: 2, ayahs: 255...255).basmala)
        XCTAssertNil(DhikrItem.Part.quran(sura: 1, ayahs: 1...7).basmala)
    }

    func testSearch() {
        XCTAssertTrue(library.search("السفر").collections.contains { $0.id == "c96" })
        XCTAssertTrue(library.search("المطر").collections.contains { $0.id == "c134" })
        XCTAssertTrue(library.search("الغضب").collections.contains { $0.id == "c82" })
        XCTAssertTrue(library.search("أستخيرك").items.contains { $0.id == "h324" })
        // بلا تشكيل ولو كان النص من المصحف
        XCTAssertTrue(library.search("وقنا عذاب النار").items.contains { $0.id == "q2-201" })
        XCTAssertTrue(library.search("ا").isEmpty)
    }

    func testNames() {
        XCTAssertEqual(DivineName.all.count, 99)
        XCTAssertEqual(Set(DivineName.all.map(\.name)).count, 99)
    }

    func testRunCountsAndMoves() {
        var r = AdhkarRun(targets: [1, 3])
        XCTAssertFalse(r.isStarted)
        XCTAssertTrue(r.tap())
        XCTAssertFalse(r.tap(), "الضغط الزائد لا يُحسب")
        XCTAssertEqual(r.counts, [1, 0])
        r.next()
        XCTAssertFalse(r.tap())
        XCTAssertEqual(r.remaining, 2)
        r.next()
        XCTAssertTrue(r.finished)
        r.back()
        XCTAssertEqual(r.index, 1)
        XCTAssertFalse(r.finished)
        XCTAssertTrue(AdhkarRun(targets: []).finished)
    }
}

final class AdhkarNowTests: XCTestCase {
    private let settings = PrayerTimesTests.settings()
    private func date(_ h: Int, _ m: Int = 0) -> Date { PrayerTimesTests.date(2026, 3, 10, h, m) }

    func testSessionFollowsTheDay() {
        func now(_ h: Int, _ log: PrayerLog = PrayerLog(), _ s: AdhkarState = AdhkarState()) -> AdhkarNow.Session {
            AdhkarNow.at(date(h), settings: settings, log: log, state: s).session
        }
        XCTAssertEqual(now(2), .sleep)
        XCTAssertEqual(now(8), .morning)
        XCTAssertEqual(now(12), .after)
        XCTAssertEqual(now(17), .evening)
        XCTAssertEqual(now(22), .sleep)
    }

    /// بعد تسجيل الصلاة: أذكارها أولاً، ثم أذكار الوقت بعد قراءتها
    func testAfterPrayerComesFirst() throws {
        let asr = try XCTUnwrap(PrayerTimesService.times(on: date(12), settings: settings)).time(.asr)
        let soon = asr.addingTimeInterval(20 * 60)
        var log = PrayerLog(), state = AdhkarState()
        XCTAssertEqual(AdhkarNow.at(soon, settings: settings, log: log, state: state).session, .evening)
        log.mark(.asr, day: "2026-03-10", at: .home)
        let n = AdhkarNow.at(soon, settings: settings, log: log, state: state)
        XCTAssertEqual(n.key, "after.asr")
        XCTAssertEqual(AdhkarNow.at(asr.addingTimeInterval(80 * 60), settings: settings, log: log, state: state).session, .evening)
        state.finish(n.key, day: n.day)
        XCTAssertEqual(AdhkarNow.at(soon, settings: settings, log: log, state: state).session, .evening)
    }

    /// أذكار النوم بعد منتصف الليل تُحسب لليلة نفسها
    func testNightBelongsToTheEveningBefore() {
        XCTAssertEqual(AdhkarNow.night(date(23)), "2026-03-10")
        XCTAssertEqual(AdhkarNow.night(date(1)), "2026-03-09")
    }

    func testRemindersFollowPrayerTimesAndStopWhenDone() throws {
        let now = date(0)
        var a = AdhkarState()
        func plan() -> [NotificationScheduler.Planned] {
            NotificationScheduler.plan(now: now, settings: settings, mosque: nil, log: PrayerLog(), adhkar: a).filter { $0.opensAdhkar != nil }
        }
        XCTAssertTrue(plan().isEmpty)
        a.morning = 30
        a.sleep = 22 * 60
        let fajr = try XCTUnwrap(PrayerTimesService.times(on: now, settings: settings)).time(.fajr)
        XCTAssertEqual(plan().map(\.opensAdhkar), [.morning, .sleep, .morning, .sleep])
        XCTAssertEqual(plan().first?.date, fajr.addingTimeInterval(30 * 60))
        a.finish("morning", day: "2026-03-10")
        XCTAssertEqual(plan().map(\.opensAdhkar), [.sleep, .morning, .sleep])
    }

    func testStateSurvivesBackupAndOldData() throws {
        let store = SharedStore.shared
        defer { store.eraseAll() }
        var a = AdhkarState()
        a.toggleFavorite("h97")
        a.custom = [.init(text: "دعاء", count: 3)]
        a.lessons = ["prayer.asr": 4]
        store.adhkar = a
        let data = try JSONEncoder().encode(store.makeBackup())
        store.adhkar = AdhkarState()
        store.restore(try JSONDecoder().decode(SharedStore.Backup.self, from: data))
        XCTAssertEqual(store.adhkar, a)
        XCTAssertEqual(try JSONDecoder().decode(AdhkarState.self, from: Data("{\"favorites\":[\"h1\"]}".utf8)).favorites, ["h1"])
        // لا يكبر بلا حد
        for i in 1...40 { a.finish("morning", day: String(format: "2026-05-%02d", i)) }
        XCTAssertEqual(a.done.count, 31)
        XCTAssertNil(a.done["2026-05-01"])
    }
}

final class LearnTests: XCTestCase {
    func testLessonsHaveTheRightRakahs() {
        for s in Salah.allCases {
            let steps = PrayerLesson.of(s).steps
            let n = PrayerLesson.rakahs(s)
            XCTAssertEqual(steps.filter { $0.title == "الركوع" }.count, n)
            XCTAssertEqual(steps.filter { $0.pose == .sujud }.count, n * 2)
            XCTAssertEqual(steps.filter { $0.title == "سورة بعد الفاتحة" }.count, 2)
            XCTAssertEqual(steps.filter { $0.title == "التشهّد الأول" }.count, n > 2 ? 1 : 0)
            XCTAssertEqual(steps.last?.pose, .salam)
            XCTAssertEqual(steps.map(\.rakah).max(), n)
            // كل خطوة فيها قول وصل نصها من المكتبة
            for st in steps where st.detail.hasSuffix(":") { XCTAssertFalse(st.say.isEmpty, "\(s) \(st.title)") }
        }
        let loud = { (s: Salah) in PrayerLesson.of(s).steps.filter { $0.title == "الفاتحة" }.map { $0.detail.contains("الفاتحة جهراً") } }
        XCTAssertEqual(loud(.isha), [true, true, false, false])
        XCTAssertEqual(loud(.fajr), [true, true])
        XCTAssertEqual(loud(.asr), [false, false, false, false])
    }

    func testGuidesPointToRealDuas() {
        XCTAssertEqual(Set(Guide.everything.map(\.id)).count, 13)
        for g in Guide.everything {
            XCTAssertFalse(g.subtitle.isEmpty, g.id)
            for id in g.steps.flatMap(\.dhikr) { XCTAssertNotNil(AdhkarLibrary.shared.items[id], id) }
        }
    }

    /// أسطر التدريب هي نص المكتبة نفسه
    func testTashahhudLinesMatchTheLibrary() {
        for (id, lines) in zip(["h69", "h70"], TrainingView.tashahhud) {
            XCTAssertEqual(AdhkarLibrary.shared.items[id]?.parts, [.text(lines.joined(separator: " "))])
        }
    }

    func testSearchFindsLessonsAndSteps() {
        XCTAssertEqual(LearnIndex.search(Salah.fajr.name).first?.target, .prayer(.fajr, step: nil))
        XCTAssertEqual(LearnIndex.search("غسل").first?.target, .guide("ghusl"))
        guard case .prayer(.isha, let step?)? = LearnIndex.search("الركوع").first?.target else { return XCTFail() }
        XCTAssertEqual(PrayerLesson.of(.isha).steps[step].title, "الركوع")
        XCTAssertTrue(LearnIndex.search("zz").isEmpty)
    }

    func testDrawingPath() {
        let box = Drawing.path("M10 20 L30 20 C30 30 20 40 10 40 Z").boundingRect
        XCTAssertEqual(box.minX, 10, accuracy: 0.01)
        XCTAssertEqual(box.maxY, 40, accuracy: 0.01)
    }
}
