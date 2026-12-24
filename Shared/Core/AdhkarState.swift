import Foundation

/// ما يخصّ المستخدم في صفحتي «الأذكار» و«تعلّم الصلاة». لا يؤثر على السلسلة.
struct AdhkarState: Codable, Equatable {
    /// ذكر أضافه المستخدم
    struct Custom: Codable, Equatable, Identifiable {
        var id = UUID().uuidString
        var text: String
        var note = ""
        var count = 1
    }

    static let fontSizes = 20.0...36.0
    /// دقائق بعد الفجر أو العصر
    static let offsets = [15, 30, 45, 60, 90]

    /// أرقام الأذكار المحفوظة، الأحدث أولاً
    var favorites: [String] = []
    var custom: [Custom] = []
    /// الأذكار المكتملة: dayKey -> المفاتيح (`AdhkarNow.key`)
    var done: [String: Set<String>] = [:]
    var fontSize = 24.0
    /// تذكير الصباح: دقائق بعد الفجر، والمساء: دقائق بعد العصر، والنوم: دقائق من منتصف الليل
    var morning: Int?
    var evening: Int?
    var sleep: Int?
    /// أين وصل في كل درس: معرّف الدرس -> الخطوة التالية
    var lessons: [String: Int] = [:]

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = AdhkarState()
        func v<T: Decodable>(_ k: CodingKeys, _ def: T) -> T { (try? c.decode(T.self, forKey: k)) ?? def }
        favorites = v(.favorites, d.favorites)
        custom = v(.custom, d.custom)
        done = v(.done, d.done)
        fontSize = v(.fontSize, d.fontSize)
        morning = try? c.decode(Int.self, forKey: .morning)
        evening = try? c.decode(Int.self, forKey: .evening)
        sleep = try? c.decode(Int.self, forKey: .sleep)
        lessons = v(.lessons, d.lessons)
    }

    var hasReminder: Bool { morning != nil || evening != nil || sleep != nil }

    func isDone(_ key: String, day: String) -> Bool { done[day]?.contains(key) == true }

    /// يحفظ آخر شهر فقط
    mutating func finish(_ key: String, day: String) {
        done[day, default: []].insert(key)
        if done.count > 31 { for old in done.keys.sorted().dropLast(31) { done[old] = nil } }
    }

    mutating func toggleFavorite(_ id: String) {
        if let at = favorites.firstIndex(of: id) { favorites.remove(at: at) } else { favorites.insert(id, at: 0) }
    }
}
