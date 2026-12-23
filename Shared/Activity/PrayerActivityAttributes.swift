import ActivityKit
import Foundation

/// نشاط حيّ: الصلاة الحالية (أو القادمة) مع عدّ تنازلي وزر «صلّيت»، على شاشة القفل والجزيرة الديناميكية
struct PrayerActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        /// الصلاة المعروضة
        var salahRaw: String
        /// يومها (لرابط التسجيل)
        var day: String
        /// سطر صغير: «حان وقتها» / «القادمة» / «القفل يرجع بعد»…
        var headline: String
        /// نهاية العدّ التنازلي
        var target: Date
        /// ما بعد العدّ: «حتى المغرب» / «حتى الأذان»…
        var targetLabel: String
        /// يظهر «صلّيت»
        var canCheckIn: Bool
        var locked: Bool

        init(salahRaw: String, day: String, headline: String, target: Date, targetLabel: String,
             canCheckIn: Bool, locked: Bool) {
            self.salahRaw = salahRaw
            self.day = day
            self.headline = headline
            self.target = target
            self.targetLabel = targetLabel
            self.canCheckIn = canCheckIn
            self.locked = locked
        }

        // متسامح مع حالة النسخة السابقة (salahRaw, title, time, locked) حتى يمكن إنهاؤها
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            let old = try? decoder.container(keyedBy: OldKeys.self)
            salahRaw = (try? c.decode(String.self, forKey: .salahRaw)) ?? "fajr"
            day = (try? c.decode(String.self, forKey: .day)) ?? ""
            headline = (try? c.decode(String.self, forKey: .headline)) ?? (try? old?.decode(String.self, forKey: .title)) ?? ""
            target = (try? c.decode(Date.self, forKey: .target)) ?? (try? old?.decode(Date.self, forKey: .time)) ?? Date()
            targetLabel = (try? c.decode(String.self, forKey: .targetLabel)) ?? ""
            canCheckIn = (try? c.decode(Bool.self, forKey: .canCheckIn)) ?? false
            locked = (try? c.decode(Bool.self, forKey: .locked)) ?? false
        }

        private enum OldKeys: String, CodingKey { case title, time }

        var salah: Salah { Salah(rawValue: salahRaw) ?? .fajr }
        var checkInURL: URL? { URL(string: "myprayer://checkin?salah=\(salahRaw)&day=\(day)") }
    }

    /// يتغيّر مع شكل الحالة: نشاط بنسخة أقدم يُنهى ويُبدأ من جديد
    var version: Int = 2

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = (try? c.decode(Int.self, forKey: .version)) ?? 1
    }
}
