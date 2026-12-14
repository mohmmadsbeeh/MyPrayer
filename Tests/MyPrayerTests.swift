import CoreGraphics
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
        s.autoUnlockMinutes = 5
        let w = LockScheduler.windows(on: PrayerTimesTests.date(2026, 4, 2), settings: s, mosque: nil)
        XCTAssertEqual(w.map(\.salah), [.fajr, .isha])
        for x in w { XCTAssertGreaterThanOrEqual(x.end.timeIntervalSince(x.start), 15 * 60) }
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
        s.autoUnlockMinutes = 30
        let d = PrayerTimesTests.date(2026, 4, 2)
        let day = try XCTUnwrap(PrayerTimesService.times(on: d, settings: s))
        let inside = day.time(.asr).addingTimeInterval(10 * 60)
        XCTAssertEqual(LockScheduler.currentWindow(now: inside, settings: s, mosque: nil)?.salah, .asr)
        let outside = day.time(.asr).addingTimeInterval(45 * 60)
        XCTAssertNil(LockScheduler.currentWindow(now: outside, settings: s, mosque: nil))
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

    func testDisabledPrayerIsSkipped() {
        var s = PrayerTimesTests.settings()
        s.adhanNotify = [.fajr]
        let p = NotificationScheduler.plan(now: PrayerTimesTests.date(2026, 2, 1, 0, 0), settings: s,
                                           mosque: nil, log: PrayerLog(), days: 2)
        XCTAssertTrue(p.allSatisfy { $0.salah == nil || $0.salah == .fajr })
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

    func testStreakCountsOnlyOnTime() {
        let today = PrayerTimesTests.date(2026, 3, 20)
        var log = PrayerLog()
        fullDay(&log, ago(1, from: today))
        fullDay(&log, ago(2, from: today))
        fullDay(&log, ago(3, from: today), late: .asr) // قضاء يكسر السلسلة
        fullDay(&log, ago(4, from: today))
        XCTAssertEqual(Streaks.current(log: log, today: today), 2)
        fullDay(&log, today)
        XCTAssertEqual(Streaks.current(log: log, today: today), 3)
        XCTAssertEqual(Streaks.best(log: log), 3)
    }

    func testIncompleteTodayDoesNotBreakStreak() {
        let today = PrayerTimesTests.date(2026, 3, 20)
        var log = PrayerLog()
        fullDay(&log, ago(1, from: today))
        log.mark(.fajr, day: DayKey.of(today), at: .home)
        XCTAssertEqual(Streaks.current(log: log, today: today), 1)
    }

    /// دقيقة بعد أذان الظهر: لا يعتمد على المنطقة الزمنية للجهاز
    private func afterDhuhr(_ settings: AppSettings) -> Date {
        PrayerTimesService.times(on: PrayerTimesTests.date(2026, 3, 20), settings: settings)!
            .time(.dhuhr).addingTimeInterval(60)
    }

    func testPrayerStreakGrowsWithEachPrayer() {
        let settings = PrayerTimesTests.settings()
        let now = afterDhuhr(settings)
        let today = DayKey.of(now)
        var log = PrayerLog()
        XCTAssertEqual(Streaks.prayers(log: log, settings: settings, now: now), 0)
        log.mark(.fajr, day: today, at: .home)
        XCTAssertEqual(Streaks.prayers(log: log, settings: settings, now: now), 1)
        log.mark(.dhuhr, day: today, at: .mosque)
        XCTAssertEqual(Streaks.prayers(log: log, settings: settings, now: now), 2)
        fullDay(&log, ago(1, from: now))
        XCTAssertEqual(Streaks.prayers(log: log, settings: settings, now: now), 7)
    }

    func testPrayerStreakBreaksOnMissedOrLate() {
        let settings = PrayerTimesTests.settings()
        let now = afterDhuhr(settings)
        let today = DayKey.of(now)
        var log = PrayerLog()
        fullDay(&log, ago(1, from: now))
        log.mark(.dhuhr, day: today, at: .home) // الفجر فات
        XCTAssertEqual(Streaks.prayers(log: log, settings: settings, now: now), 1)
        log.mark(.fajr, day: today, at: .late)
        XCTAssertEqual(Streaks.prayers(log: log, settings: settings, now: now), 1)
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
