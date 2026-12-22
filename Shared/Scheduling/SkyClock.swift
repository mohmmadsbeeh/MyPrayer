import Foundation

/// يحوّل الوقت الحقيقي إلى «ساعة سماء» مربوطة بأوقات الشروق والصلوات الفعلية،
/// فيتبع لون السماء والشمس والقمر الموقع والفصل.
/// يحفظ حساب كل يوم، فالرسم 24 مرة بالثانية لا يعيد حساب أوقات الصلاة.
final class SkyClock {
    /// نقطة ربط: وقت حقيقي ← ساعة على مقياس السماء (0...24)
    struct Anchor { let time: Date; let hour: Double }

    struct Day {
        let anchors: [Anchor]
        let sunrise: Date
        let maghrib: Date
    }

    /// ساعات مقياس السماء لكل نقطة (نفس إطارات النموذج)
    enum Hour {
        static let fajr = 4.6
        static let dawn = 5.5          // قبل الشروق بربع ساعة
        static let morning = 6.5       // بعد الشروق بساعة
        static let forenoon = 9.0      // منتصف الضحى
        static let dhuhr = 13.0
        static let asr = 15.8
        static let golden = 17.8       // قبل المغرب بـ45 دقيقة
        static let maghrib = 18.8
        static let dusk = 19.6         // منتصف ما بين المغرب والعشاء
        static let isha = 20.5
    }

    private var settings: AppSettings?
    private var days: [Date: Day] = [:]

    func state(at now: Date, settings: AppSettings) -> SkyState {
        if settings != self.settings {
            self.settings = settings
            days = [:]
        }
        let cal = DayKey.calendar
        let start = cal.startOfDay(for: now)
        let yesterday = day(cal.date(byAdding: .day, value: -1, to: start) ?? start)
        let today = day(start)
        let tomorrow = day(cal.date(byAdding: .day, value: 1, to: start) ?? start)
        return Self.state(at: now, yesterday: yesterday, today: today, tomorrow: tomorrow)
    }

    private func day(_ start: Date) -> Day {
        if let d = days[start] { return d }
        if days.count > 8 { days = [:] }
        let d = Self.makeDay(start, settings: settings ?? AppSettings())
        days[start] = d
        return d
    }

    // MARK: حساب خالص (قابل للاختبار)

    static func makeDay(_ start: Date, settings: AppSettings) -> Day {
        let t: DayTimes = PrayerTimesService.times(on: start, settings: settings) ?? fallback(start)
        let sunrise = t.sunrise, maghrib = t.time(.maghrib)
        let morning = sunrise.addingTimeInterval(3600)
        let raw: [Anchor] = [
            .init(time: t.time(.fajr), hour: Hour.fajr),
            .init(time: sunrise.addingTimeInterval(-15 * 60), hour: Hour.dawn),
            .init(time: morning, hour: Hour.morning),
            .init(time: mid(morning, t.time(.dhuhr)), hour: Hour.forenoon),
            .init(time: t.time(.dhuhr), hour: Hour.dhuhr),
            .init(time: t.time(.asr), hour: Hour.asr),
            .init(time: maghrib.addingTimeInterval(-45 * 60), hour: Hour.golden),
            .init(time: maghrib, hour: Hour.maghrib),
            .init(time: mid(maghrib, t.time(.isha)), hour: Hour.dusk),
            .init(time: t.time(.isha), hour: Hour.isha),
        ]
        // في الشتاء أو العروض العالية قد تتقاطع النقاط: نُبقي الترتيب الزمني فقط
        var anchors: [Anchor] = []
        for a in raw where anchors.last.map({ a.time > $0.time }) ?? true {
            anchors.append(a)
        }
        return Day(anchors: anchors, sunrise: sunrise, maghrib: maghrib)
    }

    /// أوقات تقريبية عند غياب الموقع
    static func fallback(_ start: Date) -> DayTimes {
        let cal = DayKey.calendar
        func at(_ h: Int, _ m: Int) -> Date { cal.date(bySettingHour: h, minute: m, second: 0, of: start) ?? start }
        return DayTimes(date: start,
                        times: [.fajr: at(5, 0), .dhuhr: at(12, 30), .asr: at(15, 45),
                                .maghrib: at(18, 30), .isha: at(20, 0)],
                        sunrise: at(6, 30))
    }

    static func state(at now: Date, yesterday: Day, today: Day, tomorrow: Day) -> SkyState {
        let h = hour(at: now, yesterday: yesterday, today: today, tomorrow: tomorrow)
        let n = night(h)

        let sun = progress(now, today.sunrise, today.maghrib)
        var moon: Double?
        if now >= today.maghrib {
            moon = progress(now, today.maghrib, tomorrow.sunrise)
        } else if now < today.sunrise {
            moon = progress(now, yesterday.maghrib, today.sunrise)
        }

        let c = colors(h)
        return SkyState(top: c[0], mid: c[1], horizon: c[2], night: n,
                        sun: sun, moon: moon, lit: max(n, night(h - 0.6) * 0.6))
    }

    /// الساعة على مقياس السماء (قد تكون خارج 0...24؛ تُلفّ عند التلوين)
    static func hour(at now: Date, yesterday: Day, today: Day, tomorrow: Day) -> Double {
        let all = yesterday.anchors.map { Anchor(time: $0.time, hour: $0.hour - 24) }
            + today.anchors
            + tomorrow.anchors.map { Anchor(time: $0.time, hour: $0.hour + 24) }
        var list: [Anchor] = []
        for a in all where list.last.map({ a.time > $0.time }) ?? true { list.append(a) }
        guard let first = list.first, let last = list.last else { return 12 }
        if now <= first.time { return first.hour }
        if now >= last.time { return last.hour }
        for i in 0..<(list.count - 1) where now < list[i + 1].time {
            let a = list[i], b = list[i + 1]
            let t = now.timeIntervalSince(a.time) / b.time.timeIntervalSince(a.time)
            return a.hour + (b.hour - a.hour) * t
        }
        return last.hour
    }

    static func progress(_ now: Date, _ from: Date, _ to: Date) -> Double {
        let span = to.timeIntervalSince(from)
        guard span > 0 else { return 0 }
        return now.timeIntervalSince(from) / span
    }

    static func wrap(_ h: Double) -> Double { ((h.truncatingRemainder(dividingBy: 24)) + 24).truncatingRemainder(dividingBy: 24) }

    /// 1 ليلاً، 0 نهاراً، وتدرّج بين المغرب والعشاء وبين الفجر والشروق
    static func night(_ hour: Double) -> Double {
        let h = wrap(hour)
        if h >= 20.4 || h <= 4.4 { return 1 }
        if h > 19, h < 20.4 { return (h - 19) / 1.4 }
        if h > 4.4, h < 5.9 { return 1 - (h - 4.4) / 1.5 }
        return 0
    }

    /// إطارات اللون: [ساعة، أعلى، وسط، أفق]
    static let keys: [(Double, UInt32, UInt32, UInt32)] = [
        (0, 0x050816, 0x0A1030, 0x161C3C),
        (4.6, 0x0A1230, 0x1F2A5A, 0x463C6C),
        (5.5, 0x1C2C5E, 0x6B5B8E, 0xE58E62),
        (6.5, 0x3D6AA8, 0x9FB6D6, 0xF6C08A),
        (9, 0x3F84C6, 0x86BCE6, 0xCFE6F5),
        (13, 0x2C7CC8, 0x6FB2E8, 0xBFE0F6),
        (15.8, 0x3A7FBE, 0x8DBFE2, 0xEFD8A8),
        (17.8, 0x3D5F9A, 0xC08A7A, 0xF3A55C),
        (18.8, 0x2A2F66, 0xA24F6A, 0xF07A45),
        (19.6, 0x141A44, 0x3C2F63, 0x7A4060),
        (20.5, 0x070C24, 0x0F1638, 0x1C2448),
        (24, 0x050816, 0x0A1030, 0x161C3C),
    ]

    static func colors(_ hour: Double) -> [SkyRGB] {
        let h = wrap(hour)
        var i = 0
        while i < keys.count - 2, keys[i + 1].0 < h { i += 1 }
        let a = keys[i], b = keys[i + 1]
        var t = (h - a.0) / (b.0 - a.0)
        t = t * t * (3 - 2 * t)
        return [SkyRGB(a.1).mix(SkyRGB(b.1), t), SkyRGB(a.2).mix(SkyRGB(b.2), t), SkyRGB(a.3).mix(SkyRGB(b.3), t)]
    }

    private static func mid(_ a: Date, _ b: Date) -> Date { a.addingTimeInterval(b.timeIntervalSince(a) / 2) }
}
