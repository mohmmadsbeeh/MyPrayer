import Foundation
import Adhan

struct DayTimes {
    let date: Date
    let times: [Salah: Date]
    let sunrise: Date

    func time(_ s: Salah) -> Date { times[s]! }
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
    static func times(on date: Date, settings: AppSettings) -> DayTimes? {
        guard let lat = settings.latitude, let lon = settings.longitude else { return nil }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = .current
        let comps = cal.dateComponents([.year, .month, .day], from: date)
        var params = settings.method.adhan.params
        params.madhab = settings.hanafiAsr ? .hanafi : .shafi
        guard let p = PrayerTimes(coordinates: Coordinates(latitude: lat, longitude: lon),
                                  date: comps,
                                  calculationParameters: params) else { return nil }
        let raw: [Salah: Date] = [.fajr: p.fajr, .dhuhr: p.dhuhr, .asr: p.asr, .maghrib: p.maghrib, .isha: p.isha]
        var times: [Salah: Date] = [:]
        for (s, t) in raw {
            times[s] = t.addingTimeInterval(TimeInterval(settings.adjustment(for: s) * 60))
        }
        return DayTimes(date: date, times: times, sunrise: p.sunrise)
    }

    static func iqama(_ s: Salah, adhan: Date, mosque: Mosque?) -> Date? {
        guard let mosque else { return nil }
        if let m = mosque.fixedMinutes(for: s) {
            return Calendar.current.startOfDay(for: adhan).addingTimeInterval(TimeInterval(m * 60))
        }
        return adhan.addingTimeInterval(TimeInterval(mosque.offset(for: s) * 60))
    }

    /// نهاية وقت الصلاة: الفجر حتى الشروق، والعشاء حتى فجر اليوم التالي
    static func endTime(_ s: Salah, day: DayTimes, settings: AppSettings) -> Date {
        switch s {
        case .fajr: return day.sunrise
        case .dhuhr: return day.time(.asr)
        case .asr: return day.time(.maghrib)
        case .maghrib: return day.time(.isha)
        case .isha:
            let next = Calendar.current.date(byAdding: .day, value: 1, to: day.date) ?? day.date
            return times(on: next, settings: settings)?.time(.fajr) ?? day.time(.isha).addingTimeInterval(6 * 3600)
        }
    }

    /// الصلاة القادمة بعد "now" (اليوم أو غداً)
    static func next(after now: Date, settings: AppSettings) -> (salah: Salah, time: Date)? {
        for offset in 0...1 {
            guard let d = Calendar.current.date(byAdding: .day, value: offset, to: now),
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
}
