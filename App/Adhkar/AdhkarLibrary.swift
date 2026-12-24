import SwiftUI

/// ذكر أو دعاء واحد بمصدره
struct DhikrItem: Identifiable, Equatable {
    enum Part: Equatable {
        case text(String)
        /// آيات من نص المصحف نفسه؛ `words` لجزء من آية واحدة
        case quran(sura: Int, ayahs: ClosedRange<Int>, words: ClosedRange<Int>? = nil)
    }

    let id: String
    let parts: [Part]
    var source = ""
    var count = 1
    /// فضله أو متى يُقال
    var virtue: String?

    /// للنسخ والمشاركة
    var plain: String {
        let body = parts.map { p in
            switch p {
            case .text(let t): return t
            case .quran: return "﴿\(p.ayahTexts.map(\.text).joined(separator: " "))﴾"
            }
        }.joined(separator: "\n")
        return source.isEmpty ? body : "\(body)\n\n[\(source)]"
    }
}

extension DhikrItem.Part {
    /// نص الآيات مع رقم كل آية (بلا رقم لجزء من آية)
    var ayahTexts: [(text: String, number: Int?)] {
        guard case .quran(let sura, let ayahs, let words) = self else { return [] }
        let quran = Quran.shared
        guard quran.suras.indices.contains(sura - 1), quran.suras[sura - 1].count >= ayahs.upperBound else { return [] }
        let start = quran.suras[sura - 1].start
        if let words {
            // القطع على البايتات كي لا تنفصل العلامات عن حروفها
            let all = quran.text[start + ayahs.lowerBound - 1].utf16.split(separator: 0x20)
            guard all.indices.contains(words.upperBound) else { return [] }
            return [(all[words].map { String(decoding: Array($0), as: UTF16.self) }.joined(separator: " "), nil)]
        }
        return ayahs.map { (quran.body(start + $0 - 1), $0) }
    }

    /// البسملة قبل سورة تُقرأ من أولها
    var basmala: String? {
        guard case .quran(let sura, let ayahs, nil) = self, ayahs.lowerBound == 1, ayahs.count > 1 else { return nil }
        return Quran.shared.basmala(Quran.shared.suras[sura - 1].start)
    }

    /// نص الإملاء الحديث للبحث
    fileprivate var searchText: String {
        switch self {
        case .text(let t): return Quran.normalize(t)
        case .quran(let sura, let ayahs, _):
            let start = Quran.shared.suras[sura - 1].start
            return ayahs.map { Quran.shared.plain[start + $0 - 1] }.joined(separator: " ")
        }
    }
}

struct DhikrCollection: Identifiable, Equatable {
    /// جلسة تُقرأ ذكراً ذكراً، قسم من «جميع الأدعية»، صفحة، مجموعة، أو باب من «المزيد من الأذكار»
    enum Kind: String { case session, set, page, group, chapter }
    struct Section: Equatable {
        let title: String?
        let items: [DhikrItem]
    }

    let id: String
    let title: String
    let kind: Kind
    let sections: [Section]
    var note: String?

    var items: [DhikrItem] { sections.flatMap(\.items) }
    var count: Int { sections.reduce(0) { $0 + $1.items.count } }
}

/// كل الأذكار (adhkar.json). المصادر في docs/ADHKAR_CREDITS.md
final class AdhkarLibrary {
    static let shared = AdhkarLibrary()

    let items: [String: DhikrItem]
    let collections: [DhikrCollection]
    private let byID: [String: DhikrCollection]

    subscript(_ id: String) -> DhikrCollection {
        byID[id] ?? DhikrCollection(id: id, title: "", kind: .set, sections: [])
    }

    func all(_ kind: DhikrCollection.Kind) -> [DhikrCollection] { collections.filter { $0.kind == kind } }

    private struct File: Decodable {
        struct Segment: Decodable {
            let part: DhikrItem.Part
            private enum Keys: String, CodingKey { case q, w }

            init(from decoder: Decoder) throws {
                if let s = try? decoder.singleValueContainer().decode(String.self) {
                    part = .text(s)
                    return
                }
                let c = try decoder.container(keyedBy: Keys.self)
                let q = try c.decode([Int].self, forKey: .q)
                let w = try c.decodeIfPresent([Int].self, forKey: .w)
                guard q.count == 3, q[1] <= q[2], w.map({ $0.count == 2 && $0[0] <= $0[1] }) ?? true else {
                    throw DecodingError.dataCorruptedError(forKey: .q, in: c, debugDescription: "bad range")
                }
                part = .quran(sura: q[0], ayahs: q[1]...q[2], words: w.map { $0[0]...$0[1] })
            }
        }
        struct Item: Decodable { let t: [Segment], s: String?, n: Int?, v: String? }
        struct Section: Decodable { let title: String?, items: [String] }
        struct Collection: Decodable { let id: String, title: String, kind: String, sections: [Section], note: String? }
        let items: [String: Item], collections: [Collection]
    }

    private init() {
        let file = try? JSONDecoder().decode(File.self, from: Quran.data("adhkar", "json"))
        var items: [String: DhikrItem] = [:]
        for (id, i) in file?.items ?? [:] {
            items[id] = DhikrItem(id: id, parts: i.t.map(\.part), source: i.s ?? "", count: i.n ?? 1, virtue: i.v)
        }
        self.items = items
        collections = (file?.collections ?? []).map { c in
            DhikrCollection(id: c.id, title: c.title, kind: .init(rawValue: c.kind) ?? .set,
                            sections: c.sections.map { .init(title: $0.title, items: $0.items.compactMap { items[$0] }) },
                            note: c.note)
        }
        byID = Dictionary(collections.map { ($0.id, $0) }) { a, _ in a }
    }

    // MARK: البحث

    struct Hits {
        var collections: [DhikrCollection] = []
        var items: [DhikrItem] = []
        var isEmpty: Bool { collections.isEmpty && items.isEmpty }
    }

    /// نص كل ذكر للبحث، بترتيب ظهوره
    private lazy var index: [(item: DhikrItem, text: String)] = {
        var seen: Set<String> = []
        return collections.flatMap(\.items).filter { seen.insert($0.id).inserted }
            .map { ($0, $0.parts.map(\.searchText).joined(separator: " ")) }
    }()

    func search(_ query: String, limit: Int = 40) -> Hits {
        let q = Quran.normalize(query).trimmingCharacters(in: .whitespacesAndNewlines)
        guard q.count >= 2 else { return Hits() }
        // «سفر» تجد «السفر»
        let bare = q.hasPrefix("ال") && q.count > 4 ? String(q.dropFirst(2)) : q
        return Hits(collections: collections.filter { Quran.normalize($0.title).contains(bare) },
                    items: Array(index.lazy.filter { $0.text.contains(q) }.prefix(limit)).map(\.item))
    }
}

/// نص الذكر: الدعاء بخط أميري، والقرآن بالرسم العثماني بين قوسين مزهّرين
struct DhikrText: View {
    let parts: [DhikrItem.Part]
    var size: Double = 24
    var alignment: TextAlignment = .leading

    var body: some View {
        parts.indices.reduce(Text(verbatim: "")) { t, i in
            t + (i == 0 ? Text(verbatim: "") : Text(verbatim: gap(before: i))) + text(parts[i], opens: opens(i), closes: opens(i + 1))
        }
        .lineSpacing(size * 0.3)
        .multilineTextAlignment(alignment)
        .environment(\.layoutDirection, .rightToLeft)
        .fixedSize(horizontal: false, vertical: true)
    }

    /// آيتان متتاليتان من سورة واحدة تبقيان في قوس واحد
    private func follows(_ i: Int) -> Bool {
        guard parts.indices.contains(i), i > 0, case .quran(let s, let a, _) = parts[i],
              case .quran(let s0, let a0, _) = parts[i - 1] else { return false }
        return s == s0 && a.lowerBound == a0.upperBound + 1
    }

    private func opens(_ i: Int) -> Bool { !follows(i) }
    private func gap(before i: Int) -> String {
        if follows(i) { return " " }
        if case .quran = parts[i], parts[i].basmala != nil { return "\n\n" }
        return "\n"
    }

    private func text(_ p: DhikrItem.Part, opens: Bool, closes: Bool) -> Text {
        switch p {
        case .text(let t): return Text(verbatim: t).font(.naskh(size: size))
        case .quran:
            let font = Font.custom("AmiriQuran-Regular", size: size)
            func mark(_ s: String) -> Text { Text(verbatim: s).font(.naskh(size: size)).foregroundColor(Theme.gold) }
            var out = Text(verbatim: "")
            if let b = p.basmala { out = out + Text(verbatim: b + "\n").font(font).foregroundColor(Theme.mint) }
            if opens { out = out + mark("﴿") }
            let ayahs = p.ayahTexts
            for (i, a) in ayahs.enumerated() {
                out = out + Text(verbatim: a.text).font(font)
                if let n = a.number, ayahs.count > 1 || !closes || !opens {
                    out = out + Text(verbatim: "\u{00A0}\u{06DD}" + Quran.digits(n)).font(font).foregroundColor(Theme.gold)
                }
                if i < ayahs.count - 1 { out = out + Text(verbatim: " ") }
            }
            return closes ? out + mark("\u{2060}﴾") : out
        }
    }
}
