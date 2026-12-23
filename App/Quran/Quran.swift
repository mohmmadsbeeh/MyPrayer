import Foundation

struct Surah: Identifiable, Hashable {
    /// 1 إلى 114
    let id: Int
    let name: String
    let latin: String
    let count: Int
    let isMeccan: Bool
    /// رقم أول آية في المصحف كله (من 0)
    let start: Int

    var range: Range<Int> { start..<(start + count) }
}

/// نص المصحف (تنزيل، الرسم العثماني) وتقسيماته. الآية = رقمها في المصحف كله من 0 إلى 6235.
/// ملف النص منسوخ كما هو ولا يجوز تغييره (شرط الرخصة).
final class Quran {
    static let shared = Quran()

    let suras: [Surah]
    let text: [String]
    /// أول آية في كل جزء وربع وصفحة
    let juz: [Int]
    let quarters: [Int]
    let pages: [Int]
    /// نص الإملاء الحديث بلا تشكيل، للبحث
    private(set) lazy var plain: [String] = Self.lines("quran-simple-clean").enumerated().map { i, t in
        let bare = basmalaLength(i) == nil ? t : t.split(separator: " ").dropFirst(4).joined(separator: " ")
        return Self.normalize(bare)
    }

    private struct Meta: Decodable {
        struct Sura: Decodable { let name: String, latin: String, ayahs: Int, meccan: Bool }
        let suras: [Sura], juz: [Int], quarters: [Int], pages: [Int]
    }

    static func data(_ name: String, _ ext: String) -> Data {
        Bundle.main.url(forResource: name, withExtension: ext).flatMap { try? Data(contentsOf: $0) } ?? Data()
    }

    /// أسطر «سورة|آية|نص». القطع على البايتات: حرف مشكول بعد الفاصل يلتصق به في String
    private static func lines(_ name: String) -> [String] {
        data(name, "txt").split(separator: 0x0A).compactMap { line in
            guard let f = line.first, (0x30...0x39).contains(f) else { return nil }
            let parts = line.split(separator: 0x7C, maxSplits: 2)
            return parts.count == 3 ? String(decoding: parts[2], as: UTF8.self) : nil
        }
    }

    private init() {
        let meta = (try? JSONDecoder().decode(Meta.self, from: Self.data("quran-meta", "json")))
            ?? Meta(suras: [], juz: [0], quarters: [0], pages: [0])
        var at = 0
        suras = meta.suras.enumerated().map { i, s in
            defer { at += s.ayahs }
            return Surah(id: i + 1, name: s.name, latin: s.latin, count: s.ayahs, isMeccan: s.meccan, start: at)
        }
        juz = meta.juz
        quarters = meta.quarters
        pages = meta.pages
        text = Self.lines("quran-uthmani")
    }

    // MARK: أين

    /// آخر موضع في قائمة مرتّبة لا يتجاوز الآية
    private static func slot(_ starts: [Int], _ ayah: Int) -> Int {
        var lo = 0, hi = starts.count
        while lo < hi {
            let mid = (lo + hi) / 2
            if starts[mid] <= ayah { lo = mid + 1 } else { hi = mid }
        }
        return max(0, lo - 1)
    }

    private lazy var suraStarts = suras.map(\.start)

    func sura(of ayah: Int) -> Surah { suras[Self.slot(suraStarts, ayah)] }
    /// رقم الآية داخل سورتها
    func number(of ayah: Int) -> Int { ayah - sura(of: ayah).start + 1 }
    func page(of ayah: Int) -> Int { Self.slot(pages, ayah) + 1 }
    func juz(of ayah: Int) -> Int { Self.slot(juz, ayah) + 1 }
    /// 1 إلى 60
    func hizb(of ayah: Int) -> Int { Self.slot(quarters, ayah) / 4 + 1 }

    func ayahs(onPage p: Int) -> Range<Int> {
        let i = min(max(p, 1), pages.count) - 1
        return pages[i]..<(i + 1 < pages.count ? pages[i + 1] : text.count)
    }

    /// طول البسملة المكتوبة في أول الآية الأولى (بوحدات UTF-16)، بلا المسافة بعدها.
    /// في الفاتحة هي الآية نفسها، والتوبة بلا بسملة.
    func basmalaLength(_ ayah: Int) -> Int? {
        let s = sura(of: ayah)
        guard ayah == s.start, s.id != 1, s.id != 9 else { return nil }
        var spaces = 0
        for (i, u) in text[ayah].utf16.enumerated() where u == 0x20 {
            spaces += 1
            if spaces == 4 { return i }
        }
        return nil
    }

    func basmala(_ ayah: Int) -> String? {
        basmalaLength(ayah).map { String(decoding: Array(text[ayah].utf16.prefix($0)), as: UTF16.self) }
    }

    /// نص الآية بلا بسملة السورة
    func body(_ ayah: Int) -> String {
        guard let n = basmalaLength(ayah) else { return text[ayah] }
        return String(decoding: Array(text[ayah].utf16.dropFirst(n + 1)), as: UTF16.self)
    }

    /// أول كلمات الآية (بلا علامة الربع)
    func opening(_ ayah: Int, words: Int = 3) -> String {
        body(ayah).utf16.split(separator: 0x20)
            .filter { $0.first != 0x06DE }
            .prefix(words)
            .map { String(decoding: Array($0), as: UTF16.self) }
            .joined(separator: " ")
    }

    /// «البقرة ٢٥٥»
    func reference(_ ayah: Int) -> String { "\(sura(of: ayah).name) \(Self.digits(number(of: ayah)))" }

    static func digits(_ n: Int) -> String {
        String(String.UnicodeScalarView(String(n).unicodeScalars.compactMap { UnicodeScalar(0x0660 + $0.value - 0x30) }))
    }

    /// عدد مكتوب بأي أرقام: 50 أو ٥٠
    static func number(_ s: String) -> Int? {
        let t = s.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty else { return nil }
        var n = 0
        for u in t.unicodeScalars {
            guard u.properties.numericType == .decimal, let v = u.properties.numericValue, n < 1_000_000 else { return nil }
            n = n * 10 + Int(v)
        }
        return n
    }

    // MARK: البحث

    struct Hits {
        var page: Int?
        var suras: [Surah] = []
        var ayahs: [Int] = []
        var isEmpty: Bool { page == nil && suras.isEmpty && ayahs.isEmpty }
    }

    /// يوحّد الهمزات والتاء المربوطة والألف المقصورة ويحذف التشكيل
    static func normalize(_ s: String) -> String {
        var out = String.UnicodeScalarView()
        for u in s.unicodeScalars {
            switch u.value {
            case 0x0623, 0x0625, 0x0622, 0x0671: out.append("ا")
            case 0x0649, 0x0626: out.append("ي")
            case 0x0624: out.append("و")
            case 0x0629: out.append("ه")
            case 0x0640, 0x064B...0x065F, 0x0670: continue
            default: out.append(u)
            }
        }
        return String(out).lowercased()
    }

    func search(_ query: String, limit: Int = 60) -> Hits {
        let q = Self.normalize(query).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return Hits() }
        var h = Hits()
        if let number = Self.number(q) {
            if (1...pages.count).contains(number) { h.page = number }
            if (1...suras.count).contains(number) { h.suras = [suras[number - 1]] }
            return h
        }
        let bare = q.hasPrefix("سوره ") ? String(q.dropFirst(5)) : q
        h.suras = suras.filter { Self.normalize($0.name).contains(bare) || $0.latin.lowercased().contains(bare) }
        if q.count >= 2 {
            for (i, t) in plain.enumerated() where t.contains(q) {
                h.ayahs.append(i)
                if h.ayahs.count == limit { break }
            }
        }
        return h
    }
}
