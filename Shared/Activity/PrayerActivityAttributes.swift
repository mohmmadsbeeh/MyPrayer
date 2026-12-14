import ActivityKit
import Foundation

/// نشاط حيّ: عدّ تنازلي للصلاة القادمة (أو حالة القفل) على شاشة القفل والجزيرة الديناميكية
struct PrayerActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var salahRaw: String
        var title: String
        var time: Date
        var locked: Bool
    }
}
