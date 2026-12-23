import Foundation
import Adhan

struct DayTimes {
    let date: Date
    let times: [Salah: Date]
    let sunrise: Date

    func time(_ s: Salah) -> Date { times[s] ?? date }
}

extension CalcMethod {
    var adhan: CalculationMethod {
        switch self {
        case .turkey: return .turkey
        case .ummAlQura: return .ummAlQura
        case .muslimWorldLeague: return .muslimWorldLeague
        case .egyptian: return .egyptian
        case .karachi: return .karachi
        case .dubai: return .dubai
        case .kuwait: return .kuwait
        case .qatar: return .qatar
        case .singapore: return .singapore
        case .northAmerica: return .northAmerica
        case .moonsightingCommittee: return .moonsightingCommittee
        case .tehran: return .tehran
        }
    }
}

enum PrayerTimesService {
    static func parameters(_ settings: AppSettings, coordinates: Coordinates) -> CalculationParameters {
        var params = settings.method.adhan.params
        params.madhab = settings.hanafiAsr ? .hanafi : .shafi
        switch settings.highLatRule {
        case .automatic: params.highLatitudeRule = HighLatitudeRule.recommended(for: coordinates)
        case .middleOfTheNight: params.highLatitudeRule = .middleOfTheNight
        case .seventhOfTheNight: params.highLatitudeRule = .seventhOfTheNight
        case .twilightAngle: params.highLatitudeRule = .twilightAngle
        }
        return params
    }

    static func times(on date: Date, settings: AppSettings) -> DayTimes? {
        guard let lat = settings.latitude, let lon = settings.longitude else { return nil }
        let cal = DayKey.calendar
        let comps = cal.dateComponents([.year, .month, .day], from: date)
        let coords = Coordinates(latitude: lat, longitude: lon)
        guard let p = PrayerTimes(coordinates: coords, date: comps,
                                  calculationParameters: parameters(settings, coordinates: coords)) else { return nil }
        let raw: [Salah: Date] = [.fajr: p.fajr, .dhuhr: p.dhuhr, .asr: p.asr, .maghrib: p.maghrib, .isha: p.isha]
        var times: [Salah: Date] = [:]
        for (s, t) in raw {
            times[s] = t.addingTimeInterval(TimeInterval(settings.adjustment(for: s) * 60))
        }
        return DayTimes(date: cal.startOfDay(for: date), times: times, sunrise: p.sunrise)
    }

    static func iqama(_ s: Salah, adhan: Date, mosque: Mosque?) -> Date? {
        guard let mosque else { return nil }
        if let m = mosque.fixedMinutes(for: s) {
            // آمن عند تغيير التوقيت الصيفي: نضبط الساعة والدقيقة مباشرة
            let cal = DayKey.calendar
            return cal.date(bySettingHour: (m / 60) % 24, minute: m % 60, second: 0, of: adhan)
        }
        return adhan.addingTimeInterval(TimeInterval(mosque.offset(for: s) * 60))
    }

    /// متى يمكن تسجيلها: وقتها، أو وقت الأولى في جمع التقديم
    static func startTime(_ s: Salah, day: DayTimes, settings: AppSettings) -> Date {
        if let j = settings.jam(s, day: DayKey.of(day.date)), j.mode == .early { return day.time(j.first) }
        return day.time(s)
    }

    /// نهاية وقت الصلاة: الفجر حتى الشروق، والعشاء حتى فجر اليوم التالي.
    /// مع الجمع في السفر: وقت الأولى يمتد حتى نهاية وقت الثانية.
    static func endTime(_ s: Salah, day: DayTimes, settings: AppSettings, nextDay: DayTimes? = nil) -> Date {
        if let j = settings.jam(s, day: DayKey.of(day.date)), s == j.first {
            return endTime(j.second, day: day, settings: settings, nextDay: nextDay)
        }
        switch s {
        case .fajr: return day.sunrise
        case .dhuhr: return day.time(.asr)
        case .asr: return day.time(.maghrib)
        case .maghrib: return day.time(.isha)
        case .isha:
            if let nextDay { return nextDay.time(.fajr) }
            let next = DayKey.calendar.date(byAdding: .day, value: 1, to: day.date) ?? day.date
            return times(on: next, settings: settings)?.time(.fajr) ?? day.time(.isha).addingTimeInterval(6 * 3600)
        }
    }

    /// الصلاة القادمة بعد "now" (اليوم أو غداً)
    static func next(after now: Date, settings: AppSettings) -> (salah: Salah, time: Date)? {
        for offset in 0...1 {
            guard let d = DayKey.calendar.date(byAdding: .day, value: offset, to: now),
                  let day = times(on: d, settings: settings) else { continue }
            for s in Salah.allCases where day.time(s) > now {
                return (s, day.time(s))
            }
        }
        return nil
    }

    /// الصلاة التي دخل وقتها حالياً (اليوم)
    static func current(at now: Date, settings: AppSettings) -> Salah? {
        guard let day = times(on: now, settings: settings) else { return nil }
        return Salah.allCases.last { day.time($0) <= now }
    }

    /// اتجاه القبلة بالدرجات من الشمال الجغرافي
    static func qiblaDirection(latitude: Double, longitude: Double) -> Double {
        Qibla(coordinates: Coordinates(latitude: latitude, longitude: longitude)).direction
    }
}
