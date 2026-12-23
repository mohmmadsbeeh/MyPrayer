import Foundation

/// أين وصل المستخدم في القرآن: آخر صفحة، الورد اليومي، والعلامات
struct QuranState: Codable, Equatable {
    static let pages = 604
    static let goals = [1, 2, 4, 5, 10, 20]

    /// آخر صفحة مفتوحة (فارغة قبل أول قراءة)
    var page: Int?
    /// الصفحة التي يبدأ منها الورد القادم؛ لا تتحرّك إن قرأ من مكان آخر (سورة الكهف مثلاً)
    var wirdPage: Int?
    var khatmas = 0
    /// صفحات الورد في اليوم
    var goal = 4
    /// الصفحات المقروءة كل يوم: dayKey -> أرقام الصفحات
    var read: [String: Set<Int>] = [:]
    /// آيات بعلامة (رقم الآية في المصحف كله، من 0)
    var bookmarks: [Int] = []
    var reciter = "luhaidan"
    var fontSize = 25.0
    /// وقت تذكير الورد بالدقائق من منتصف الليل (فارغ = بلا تذكير)
    var reminder: Int?

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = QuranState()
        func v<T: Decodable>(_ k: CodingKeys, _ def: T) -> T { (try? c.decode(T.self, forKey: k)) ?? def }
        page = try? c.decode(Int.self, forKey: .page)
        wirdPage = try? c.decode(Int.self, forKey: .wirdPage)
        khatmas = v(.khatmas, d.khatmas)
        goal = v(.goal, d.goal)
        read = v(.read, d.read)
        bookmarks = v(.bookmarks, d.bookmarks)
        reciter = v(.reciter, d.reciter)
        fontSize = v(.fontSize, d.fontSize)
        reminder = try? c.decode(Int.self, forKey: .reminder)
    }

    func readCount(_ day: String) -> Int { read[day]?.count ?? 0 }
    func isDone(_ day: String) -> Bool { readCount(day) >= goal }

    /// كم يوماً تأخذ الختمة على هذا الورد
    static func khatmaDays(goal: Int) -> Int { (pages + goal - 1) / max(1, goal) }

    /// صفحة بقي عليها القارئ وقتاً كافياً
    mutating func markRead(_ p: Int, day: String) {
        guard (1...Self.pages).contains(p) else { return }
        read[day, default: []].insert(p)
        // صفحة أو صفحتان مرّ عليهما بسرعة لا توقفان الورد
        let next = wirdPage ?? p
        if (next...(next + 2)).contains(p) {
            if p == Self.pages { khatmas += 1 }
            wirdPage = p == Self.pages ? 1 : p + 1
        }
        if read.count > 60 {
            for old in read.keys.sorted().prefix(read.count - 60) { read[old] = nil }
        }
    }

    mutating func toggleBookmark(_ ayah: Int) {
        if let at = bookmarks.firstIndex(of: ayah) { bookmarks.remove(at: at) } else { bookmarks.insert(ayah, at: 0) }
    }
}
