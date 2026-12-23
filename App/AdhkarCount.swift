import Foundation

/// أذكار ما بعد الصلاة: كل ذكر بعدده
struct Dhikr: Equatable {
    /// مشكّلاً، للعرض الكبير
    let arabic: String
    /// بلا تشكيل، للصف السفلي وقارئ الشاشة
    let short: String
    let latin: String
    let latinShort: String
    let count: Int

    static let afterPrayer: [Dhikr] = [
        .init(arabic: "أَسْتَغْفِرُ اللهَ", short: "أستغفر الله",
              latin: "Astaghfirullah", latinShort: "Astaghfirullah", count: 3),
        .init(arabic: "سُبْحَانَ اللهِ", short: "سبحان الله",
              latin: "SubhanAllah", latinShort: "SubhanAllah", count: 33),
        .init(arabic: "الْحَمْدُ للهِ", short: "الحمد لله",
              latin: "Alhamdulillah", latinShort: "Alhamdulillah", count: 33),
        .init(arabic: "اللهُ أَكْبَرُ", short: "الله أكبر",
              latin: "Allahu Akbar", latinShort: "Allahu Akbar", count: 33),
        .init(arabic: "لَا إِلَهَ إِلَّا اللهُ وَحْدَهُ لَا شَرِيكَ لَهُ، لَهُ الْمُلْكُ وَلَهُ الْحَمْدُ وَهُوَ عَلَى كُلِّ شَيْءٍ قَدِيرٌ",
              short: "لا إله إلا الله",
              latin: "La ilaha illallahu wahdahu la sharika lah, lahul-mulku wa lahul-hamd, wa huwa 'ala kulli shay'in qadir",
              latinShort: "Tahlil", count: 1),
    ]
}

/// حالة السبحة: عدد كل ذكر، والذكر الحالي. بعد اكتمال ذكر تبقى حبّاته مضيئة لحظة
/// (`isHolding`) قبل الانتقال، والضغطة في هذه اللحظة تُحسب للذكر التالي.
struct AdhkarCount: Equatable {
    let items: [Dhikr]
    private(set) var counts: [Int]
    private(set) var index = 0
    private(set) var finished = false

    init(items: [Dhikr] = Dhikr.afterPrayer) {
        self.items = items
        counts = Array(repeating: 0, count: items.count)
    }

    var current: Dhikr { items[index] }
    var count: Int { counts[index] }
    var isHolding: Bool { !finished && isComplete(index) }

    func isComplete(_ i: Int) -> Bool { counts[i] >= items[i].count }

    /// يعدّ واحدة. النتيجة: هل اكتمل بها الذكر الحالي؟
    @discardableResult
    mutating func tap() -> Bool {
        if isHolding { advance() }
        guard !finished else { return false }
        counts[index] += 1
        return isComplete(index)
    }

    /// إلى الذكر التالي غير المكتمل، أو النهاية
    mutating func advance() {
        guard isHolding else { return }
        if let next = items.indices.first(where: { $0 > index && !isComplete($0) }) {
            index = next
        } else {
            finished = true
        }
    }

    mutating func select(_ i: Int) {
        guard items.indices.contains(i) else { return }
        index = i
        finished = false
    }

    /// يعيد عدّ الذكر الحالي، أو الأذكار كلها بعد النهاية
    mutating func reset() {
        if finished { self = AdhkarCount(items: items) } else { counts[index] = 0 }
    }
}
