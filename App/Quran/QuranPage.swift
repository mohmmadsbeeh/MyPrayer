import SwiftUI
import UIKit

/// ما يتغيّر في الصفحة وهي مفتوحة
struct PageStyle: Equatable {
    var fontSize = 25.0
    var playing: Int?
    var selected: Int?
    var bookmarks: Set<Int> = []
}

/// صفحة واحدة من المصحف: نص متصل، وإطار باسم السورة عند بدايتها
final class QuranPageController: UIViewController, NSLayoutManagerDelegate {
    let page: Int
    var onTap: ((Int?) -> Void)?
    /// آية تُعرض عند فتح الصفحة (نتيجة بحث أو علامة)
    var focus: Int?

    private let textView = UITextView(usingTextLayoutManager: false)
    private var style: PageStyle
    /// مكان كل آية (مع رقمها) ومكان الرقم وحده
    private var ranges: [Int: NSRange] = [:]
    private var markers: [Int: NSRange] = [:]
    private var builtWidth: CGFloat = 0

    static let ink = UIColor(Theme.paper)

    init(page: Int, style: PageStyle) {
        self.page = page
        self.style = style
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        textView.backgroundColor = .clear
        textView.isEditable = false
        textView.isSelectable = false
        textView.showsVerticalScrollIndicator = false
        textView.textContainer.lineFragmentPadding = 0
        textView.contentInsetAdjustmentBehavior = .never
        textView.semanticContentAttribute = .forceRightToLeft
        textView.layoutManager.delegate = self
        textView.layoutManager.allowsNonContiguousLayout = false
        textView.frame = view.bounds
        textView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        textView.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped)))
        view.addSubview(textView)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        guard view.bounds.width > 0 else { return }
        if builtWidth != view.bounds.width { build() } else { center() }
    }

    // MARK: Text

    private func build() {
        builtWidth = view.bounds.width
        textView.textContainerInset = UIEdgeInsets(top: 6, left: 20, bottom: 16, right: 20)
        let quran = Quran.shared
        let size = CGFloat(style.fontSize)
        let font = UIFont(name: "AmiriQuran-Regular", size: size) ?? .systemFont(ofSize: size)

        func paragraph(_ alignment: NSTextAlignment, after: CGFloat = 0) -> NSParagraphStyle {
            let p = NSMutableParagraphStyle()
            p.alignment = alignment
            p.baseWritingDirection = .rightToLeft
            p.paragraphSpacing = after
            return p
        }
        let body: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: Self.ink, .paragraphStyle: paragraph(.justified)]
        let centered: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: Self.ink, .paragraphStyle: paragraph(.center, after: 4)]

        let out = NSMutableAttributedString()
        ranges = [:]
        markers = [:]
        for i in quran.ayahs(onPage: page) {
            let s = quran.sura(of: i)
            if i == s.start {
                if out.length > 0 { out.append(NSAttributedString(string: "\n", attributes: body)) }
                let banner = NSTextAttachment()
                banner.image = Self.banner(s, width: builtWidth - 40)
                let line = NSMutableAttributedString(attachment: banner)
                line.append(NSAttributedString(string: "\n"))
                line.addAttributes([.paragraphStyle: paragraph(.center, after: 6), .font: UIFont.systemFont(ofSize: 4)],
                                   range: NSRange(location: 0, length: line.length))
                out.append(line)
                if let b = quran.basmala(i) { out.append(NSAttributedString(string: b + "\n", attributes: centered)) }
            }
            let start = out.length
            out.append(NSAttributedString(string: quran.body(i) + " ", attributes: body))
            let mark = out.length
            out.append(NSAttributedString(string: "\u{06DD}" + Quran.digits(quran.number(of: i)), attributes: body))
            markers[i] = NSRange(location: mark, length: out.length - mark)
            ranges[i] = NSRange(location: start, length: out.length - start)
            out.append(NSAttributedString(string: " ", attributes: body))
        }
        textView.attributedText = out
        ranges.keys.forEach { paint($0) }
        center()
        if let target = focus ?? style.playing { reveal(target, animated: false) }
    }

    private func paint(_ i: Int) {
        guard let r = ranges[i], let m = markers[i] else { return }
        let t = textView.textStorage
        t.addAttribute(.foregroundColor, value: style.playing == i ? UIColor(Theme.mint) : Self.ink, range: r)
        t.addAttribute(.foregroundColor, value: style.bookmarks.contains(i) ? UIColor(Theme.alarm) : Theme.uiGold, range: m)
        if style.selected == i { t.addAttribute(.backgroundColor, value: UIColor(Theme.mintSoft), range: r) }
        else { t.removeAttribute(.backgroundColor, range: r) }
    }

    private var contentHeight: CGFloat {
        textView.layoutManager.ensureLayout(for: textView.textContainer)
        return textView.layoutManager.usedRect(for: textView.textContainer).height + textView.textContainerInset.top + textView.textContainerInset.bottom
    }

    /// صفحة قصيرة (الفاتحة مثلاً): النص في وسط الشاشة
    private func center() {
        let used = contentHeight
        let top = max(0, (view.bounds.height - used) / 2)
        if abs(textView.contentInset.top - top) > 0.5 {
            textView.contentInset.top = top
            textView.contentOffset.y = -top
        }
    }

    func apply(_ new: PageStyle) {
        let old = style
        guard new != old else { return }
        style = new
        guard builtWidth > 0 else { return }
        if new.fontSize != old.fontSize { return build() }
        var touched = Set([old.playing, new.playing, old.selected, new.selected].compactMap { $0 })
        touched.formUnion(old.bookmarks.symmetricDifference(new.bookmarks))
        textView.textStorage.beginEditing()
        touched.forEach(paint)
        textView.textStorage.endEditing()
        if let p = new.playing, p != old.playing { reveal(p, animated: view.window != nil) }
    }

    private func reveal(_ i: Int, animated: Bool) {
        guard let r = ranges[i], view.bounds.height > 0 else { return }
        let lm = textView.layoutManager
        let glyphs = lm.glyphRange(forCharacterRange: r, actualCharacterRange: nil)
        let rect = lm.boundingRect(forGlyphRange: glyphs, in: textView.textContainer).offsetBy(dx: 0, dy: textView.textContainerInset.top)
        let bottom = max(-textView.contentInset.top, contentHeight - view.bounds.height)
        let y = textView.contentOffset.y
        if rect.minY >= y, rect.maxY <= y + view.bounds.height { return }
        textView.setContentOffset(CGPoint(x: 0, y: min(bottom, max(-textView.contentInset.top, rect.minY - view.bounds.height * 0.2))),
                                  animated: animated)
    }

    // MARK: Touch

    @objc private func tapped(_ g: UITapGestureRecognizer) {
        var p = g.location(in: textView)
        p.x -= textView.textContainerInset.left
        p.y -= textView.textContainerInset.top
        let lm = textView.layoutManager
        let glyph = lm.glyphIndex(for: p, in: textView.textContainer)
        let line = lm.lineFragmentUsedRect(forGlyphAt: glyph, effectiveRange: nil).insetBy(dx: -8, dy: 0)
        let char = lm.characterIndexForGlyph(at: glyph)
        onTap?(line.contains(p) ? ranges.first { NSLocationInRange(char, $0.value) }?.key : nil)
    }

    /// علامة الوقف ورقم الآية لا يبدآن سطراً: يبقيان مع الكلمة قبلهما
    func layoutManager(_ layoutManager: NSLayoutManager, shouldBreakLineByWordBeforeCharacterAt charIndex: Int) -> Bool {
        guard let s = layoutManager.textStorage?.mutableString, charIndex < s.length else { return true }
        let c = s.character(at: charIndex)
        return !((0x06D6...0x06DD).contains(c) || c == 0x06E9)
    }

    // MARK: Banner

    /// إطار اسم السورة
    static func banner(_ s: Surah, width: CGFloat) -> UIImage {
        let size = CGSize(width: width, height: 58)
        return UIGraphicsImageRenderer(size: size).image { _ in
            let gold = Theme.uiGold
            let frame = CGRect(origin: .zero, size: size).insetBy(dx: 1, dy: 6)
            let path = UIBezierPath(roundedRect: frame, cornerRadius: 12)
            Theme.uiCard.setFill()
            path.fill()
            gold.withAlphaComponent(0.55).setStroke()
            path.lineWidth = 1
            path.stroke()
            let inner = UIBezierPath(roundedRect: frame.insetBy(dx: 4, dy: 4), cornerRadius: 9)
            gold.withAlphaComponent(0.25).setStroke()
            inner.stroke()
            // نجمة ثمانية على الجانبين
            for x in [frame.minX + 28, frame.maxX - 28] {
                for turn in [0, CGFloat.pi / 4] {
                    let star = UIBezierPath(rect: CGRect(x: -6, y: -6, width: 12, height: 12))
                    star.apply(CGAffineTransform(rotationAngle: turn).concatenating(CGAffineTransform(translationX: x, y: frame.midY)))
                    gold.withAlphaComponent(0.8).setStroke()
                    star.stroke()
                }
            }
            let title = NSAttributedString(string: "سورة \(s.name)", attributes: [
                .font: UIFont(name: "Amiri-Regular", size: 25) ?? .systemFont(ofSize: 25), .foregroundColor: gold])
            let t = title.size()
            title.draw(at: CGPoint(x: (width - t.width) / 2, y: frame.midY - t.height / 2))
        }
    }
}

/// تقليب الصفحات كالمصحف: الصفحة التالية على اليسار
struct QuranPager: UIViewControllerRepresentable {
    @Binding var page: Int
    var style: PageStyle
    var focus: Int?
    var onTap: (Int?) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIViewController(context: Context) -> UIPageViewController {
        let c = UIPageViewController(transitionStyle: .scroll, navigationOrientation: .horizontal, options: [.interPageSpacing: 12])
        // الاتجاه ثابت مهما كانت لغة الجهاز، والقلب في مصدر الصفحات
        c.view.semanticContentAttribute = .forceLeftToRight
        c.dataSource = context.coordinator
        c.delegate = context.coordinator
        let first = context.coordinator.make(page)
        first.focus = focus
        c.setViewControllers([first], direction: .forward, animated: false)
        return c
    }

    func updateUIViewController(_ c: UIPageViewController, context: Context) {
        let k = context.coordinator
        k.parent = self
        k.live.allObjects.forEach { $0.apply(style) }
        guard !k.moving, let shown = (c.viewControllers?.first as? QuranPageController)?.page, shown != page else { return }
        // الأمام في المصحف = إلى اليسار
        let next = k.make(page)
        let near = abs(page - shown) == 1
        k.moving = near
        c.setViewControllers([next], direction: page > shown ? .reverse : .forward, animated: near) { _ in
            DispatchQueue.main.async { k.moving = false }
        }
    }

    final class Coordinator: NSObject, UIPageViewControllerDataSource, UIPageViewControllerDelegate {
        var parent: QuranPager
        /// الصفحات الحيّة (الظاهرة وجاراتها)
        let live = NSHashTable<QuranPageController>.weakObjects()
        var moving = false

        init(_ parent: QuranPager) { self.parent = parent }

        func make(_ page: Int) -> QuranPageController {
            let c = QuranPageController(page: page, style: parent.style)
            c.onTap = { [weak self] in self?.parent.onTap($0) }
            live.add(c)
            return c
        }

        private func neighbor(_ c: UIViewController, _ by: Int) -> UIViewController? {
            guard let p = (c as? QuranPageController)?.page, (1...QuranState.pages).contains(p + by) else { return nil }
            return make(p + by)
        }

        func pageViewController(_ p: UIPageViewController, viewControllerBefore c: UIViewController) -> UIViewController? { neighbor(c, 1) }
        func pageViewController(_ p: UIPageViewController, viewControllerAfter c: UIViewController) -> UIViewController? { neighbor(c, -1) }

        func pageViewController(_ p: UIPageViewController, willTransitionTo pending: [UIViewController]) { moving = true }

        func pageViewController(_ p: UIPageViewController, didFinishAnimating finished: Bool,
                                previousViewControllers: [UIViewController], transitionCompleted completed: Bool) {
            moving = false
            if let shown = (p.viewControllers?.first as? QuranPageController)?.page, shown != parent.page { parent.page = shown }
        }
    }
}
