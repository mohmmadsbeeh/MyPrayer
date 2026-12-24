import SwiftUI

/// وجهة داخل «تعلّم الصلاة»
enum LearnTarget: Hashable {
    case prayer(Salah, step: Int?)
    case guide(String)
    case training(Training)
    case article(String)
}

/// ما يُحفظ للصلاة
enum Training: Hashable {
    case sura(Int)
    case tashahhud

    static let shortSuras = [103, 108, 112, 113, 114]

    var title: String {
        switch self {
        case .sura(let n): return Quran.shared.suras[n - 1].name
        case .tashahhud: return String(localized: "التشهد")
        }
    }

    var key: String {
        switch self {
        case .sura(let n): return "train.\(n)"
        case .tashahhud: return "train.tashahhud"
        }
    }
}

/// صفحة «تعلّم الصلاة»: الصلوات الخمس خطوة خطوة، الطهارة، التدريب على الحفظ، والصلوات الخاصة
struct LearnView: View {
    @Environment(AppModel.self) private var model
    @State private var query = ""
    @State private var lesson: LessonTarget?
    @State private var settings = false
    @State private var showSuras: Bool

    init(showSuras: Bool = false) { _showSuras = State(initialValue: showSuras) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                SearchField(prompt: "ابحث عن درس أو خطوة", query: $query)
                if query.trimmingCharacters(in: .whitespaces).count < 2 {
                    SectionTitle("الصلوات الخمس").padding(.top, 6)
                    HStack(spacing: 7) { ForEach(Salah.allCases) { s in prayerTile(s) } }
                    SectionTitle("الطهارة").padding(.top, 10)
                    purification
                    SectionTitle("التدريب").padding(.top, 10)
                    training
                    SectionTitle("صلوات خاصة").padding(.top, 10)
                    HairGrid(count: Guide.special.count) { i in
                        let g = Guide.special[i]
                        NavigationLink { GuideDetail(guide: g) } label: {
                            LinkCell(title: Article.pick(g.title), subtitle: g.subtitle, chevron: true)
                        }
                    }
                    SectionTitle("مقالات").padding(.top, 10)
                    articles
                } else {
                    results
                }
            }
            .buttonStyle(PressableStyle())
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.immediately)
        .innerPage(String(localized: "تعلّم الصلاة"))
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { settings = true } label: { Image(systemName: "gearshape") }
                    .tint(Theme.paper)
                    .accessibilityLabel(Text("إعدادات الدروس"))
            }
        }
        .sheet(isPresented: $settings) { LearnSettings() }
        .fullScreenCover(item: $lesson) { LessonView(target: $0).preferredColorScheme(.dark).tint(Theme.brand) }
    }

    // MARK: الصلوات الخمس

    private func prayerTile(_ s: Salah) -> some View {
        let l = PrayerLesson.of(s)
        let at = model.adhkar.lessons[l.key] ?? 0
        return Button { lesson = LessonTarget(salah: s) } label: {
            VStack(spacing: 2) {
                Spacer(minLength: 0)
                Text(verbatim: s.name).font(.app(size: 16, .semibold))
                Text(verbatim: PrayerLesson.rakahsText(s)).font(.app(size: 12))
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(0.5), radius: 3)
            .padding(.horizontal, 4)
            .padding(.bottom, 13)
            .frame(maxWidth: .infinity)
            .frame(height: 104)
            .background {
                Canvas { ctx, size in
                    SkyPainter.draw(&ctx, size: size, state: .preset(for: s), horizonY: Double(size.height) * 0.7, time: 3, flip: true, tree: 0, starSize: 0.8)
                }
                LinearGradient(colors: [.black.opacity(0), .black.opacity(0.62)], startPoint: .center, endPoint: .bottom)
            }
            .overlay(alignment: .bottom) {
                if at > 0 {
                    ProgressLine(value: Double(at) / Double(l.steps.count), track: .white.opacity(0.35)).frame(height: 4)
                        .padding(.horizontal, 8).padding(.bottom, 5)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .contentShape(RoundedRectangle(cornerRadius: 16))
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(at > 0 ? Text("\(at * 100 / l.steps.count)٪") : Text(verbatim: ""))
    }

    // MARK: الطهارة

    private var purification: some View {
        let art: [Drawing] = [.tap, .jug, .soil]
        return HStack(spacing: 0) {
            ForEach(Array(Guide.purification.enumerated()), id: \.element.id) { i, g in
                if i > 0 { Rectangle().fill(Theme.hairline).frame(width: 1).padding(.vertical, 14) }
                NavigationLink { GuideDetail(guide: g) } label: {
                    VStack(spacing: 3) {
                        Artwork(drawing: art[i]).frame(height: 44).padding(.bottom, 4)
                        Text(verbatim: Article.pick(g.title)).font(.app(size: 17, .medium))
                        Text(verbatim: g.subtitle).font(.app(size: 13)).foregroundStyle(Theme.paperMute)
                            .multilineTextAlignment(.center).lineLimit(2)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 14)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(Rectangle())
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .cardSurface()
    }

    // MARK: التدريب

    @ViewBuilder private var training: some View {
        HStack(spacing: 10) {
            trainingCard(.sura(1), String(localized: "7 آيات"), lights: true)
            trainingCard(.tashahhud, String(localized: "يُقرأ في الجلوس"), lights: false)
        }
        VStack(spacing: 0) {
            Button { withAnimation(.easeOut(duration: 0.2)) { showSuras.toggle() } } label: {
                HStack(spacing: 10) {
                    Text("سور قصيرة").font(.app(size: 17, .medium))
                    Spacer()
                    Text(Format.number(Training.shortSuras.count)).font(.app(size: 15)).foregroundStyle(Theme.paperMute)
                    Image(systemName: "chevron.down").font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.mint)
                        .rotationEffect(.degrees(showSuras ? 180 : 0))
                }
                .padding(.horizontal, 16)
                .frame(minHeight: 56)
                .contentShape(Rectangle())
            }
            .accessibilityValue(showSuras ? Text("مفتوحة") : Text("مغلقة"))
            if showSuras {
                ForEach(Training.shortSuras, id: \.self) { n in
                    Rectangle().fill(Theme.hairline).frame(height: 1).padding(.horizontal, 16)
                    NavigationLink { TrainingView(training: .sura(n)) } label: {
                        LinkCell(title: Training.sura(n).title, subtitle: model.adhkar.lessons[Training.sura(n).key] == nil ? nil : String(localized: "حفظتها"),
                                 chevron: true)
                    }
                }
            }
        }
        .cardSurface()
    }

    private func trainingCard(_ t: Training, _ subtitle: String, lights: Bool) -> some View {
        NavigationLink { TrainingView(training: t) } label: {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(verbatim: t == .sura(1) ? String(localized: "الفاتحة") : t.title).font(.app(size: 18, .semibold))
                    if model.adhkar.lessons[t.key] != nil {
                        Image(systemName: "checkmark.circle.fill").font(.system(size: 15)).foregroundStyle(Theme.mint).accessibilityLabel(Text("حفظتها"))
                    }
                }
                Text(verbatim: subtitle).font(.app(size: 13.5)).foregroundStyle(.white.opacity(0.85))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, minHeight: 88, alignment: .leading)
            .background { ArchHall(lights: lights) }
            .clipShape(RoundedRectangle(cornerRadius: 18))
            .contentShape(RoundedRectangle(cornerRadius: 18))
        }
    }

    // MARK: المقالات والبحث

    private var articles: some View {
        VStack(spacing: 0) {
            ForEach(Array(Article.all.enumerated()), id: \.element.id) { i, a in
                if i > 0 { Rectangle().fill(Theme.hairline).frame(height: 1).padding(.horizontal, 16) }
                NavigationLink { ArticleDetail(article: a) } label: { LinkCell(title: Article.pick(a.title), chevron: true) }
            }
        }
        .padding(.vertical, 4)
        .cardSurface()
    }

    @ViewBuilder private var results: some View {
        let hits = LearnIndex.search(query)
        if hits.isEmpty {
            Text("لا نتائج").foregroundStyle(Theme.paperMute).frame(maxWidth: .infinity).padding(.top, 40)
        } else {
            VStack(spacing: 0) {
                ForEach(Array(hits.enumerated()), id: \.offset) { i, h in
                    if i > 0 { Rectangle().fill(Theme.hairline).frame(height: 1).padding(.horizontal, 16) }
                    let cell = LinkCell(title: h.title, subtitle: h.subtitle, chevron: true)
                    switch h.target {
                    case .prayer(let s, let step): Button { lesson = LessonTarget(salah: s, step: step) } label: { cell }
                    case .guide(let id): NavigationLink { if let g = Guide.everything.first(where: { $0.id == id }) { GuideDetail(guide: g) } } label: { cell }
                    case .training(let t): NavigationLink { TrainingView(training: t) } label: { cell }
                    case .article(let id): NavigationLink { if let a = Article.all.first(where: { $0.id == id }) { ArticleDetail(article: a) } } label: { cell }
                    }
                }
            }
            .padding(.vertical, 4)
            .cardSurface()
        }
    }
}

/// بحث في الدروس وخطواتها
enum LearnIndex {
    struct Hit {
        let title: String
        var subtitle: String?
        let target: LearnTarget
    }

    /// العنوان والنص الذي يُبحث فيه
    private static let entries: [(hit: Hit, title: String, text: String)] = {
        var out: [(Hit, String)] = []
        for s in Salah.allCases {
            out.append((Hit(title: String(localized: "صلاة \(s.name)"), subtitle: PrayerLesson.rakahsText(s), target: .prayer(s, step: nil)), ""))
        }
        for t in [Training.sura(1), .tashahhud] + Training.shortSuras.map(Training.sura) {
            out.append((Hit(title: t.title, subtitle: String(localized: "التدريب"), target: .training(t)), ""))
        }
        for g in Guide.everything {
            out.append((Hit(title: Article.pick(g.title), subtitle: g.subtitle, target: .guide(g.id)), ""))
        }
        // خطوات الصلاة من أطول درس، كل خطوة مرة واحدة
        var seen: Set<String> = []
        for (i, step) in PrayerLesson.of(.isha).steps.enumerated() where seen.insert(step.title).inserted {
            out.append((Hit(title: step.title, subtitle: String(localized: "من خطوات الصلاة"), target: .prayer(.isha, step: i)), step.detail))
        }
        for g in Guide.everything {
            for step in g.steps {
                out.append((Hit(title: Article.pick(step.title), subtitle: Article.pick(g.title), target: .guide(g.id)), Article.pick(step.detail)))
            }
        }
        for a in Article.all { out.append((Hit(title: Article.pick(a.title), subtitle: String(localized: "مقال"), target: .article(a.id)), "")) }
        return out.map { ($0.0, Quran.normalize($0.0.title), Quran.normalize($0.1)) }
    }()

    /// ما طابق عنوانه أولاً، ثم ما ورد في شرحه
    static func search(_ query: String, limit: Int = 30) -> [Hit] {
        let q = Quran.normalize(query).trimmingCharacters(in: .whitespacesAndNewlines)
        guard q.count >= 2 else { return [] }
        let first = entries.filter { $0.title.contains(q) }
        let rest = entries.filter { !$0.title.contains(q) && $0.text.contains(q) }
        return (first + rest).prefix(limit).map(\.hit)
    }
}

/// أروقة مسجد في الليل خلف بطاقتي التدريب
private struct ArchHall: View {
    let lights: Bool

    var body: some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height
            ctx.fill(Path(CGRect(origin: .zero, size: size)),
                     with: .linearGradient(Gradient(colors: [Color(red: 0.07, green: 0.12, blue: 0.12), Color(red: 0.05, green: 0.08, blue: 0.09)]),
                                           startPoint: .zero, endPoint: CGPoint(x: 0, y: h)))
            let floor = h * 0.74
            // العقود تصغر كلما ابتعدت (إلى يسار البطاقة، بعيداً عن النص)
            for (x, k) in [(0.38, 1.0), (0.22, 0.86), (0.08, 0.74)] {
                let aw = w * 0.15 * k, top = h * (0.16 + (1 - k) * 0.5), cx = w * x
                var p = Path()
                p.move(to: CGPoint(x: cx - aw / 2, y: floor))
                p.addLine(to: CGPoint(x: cx - aw / 2, y: top + aw * 0.75))
                p.addQuadCurve(to: CGPoint(x: cx, y: top), control: CGPoint(x: cx - aw / 2, y: top + aw * 0.2))
                p.addQuadCurve(to: CGPoint(x: cx + aw / 2, y: top + aw * 0.75), control: CGPoint(x: cx + aw / 2, y: top + aw * 0.2))
                p.addLine(to: CGPoint(x: cx + aw / 2, y: floor))
                p.closeSubpath()
                let glow = lights ? Color(red: 0.95, green: 0.70, blue: 0.38) : Color(red: 0.42, green: 0.62, blue: 0.66)
                ctx.fill(p, with: .linearGradient(Gradient(colors: [glow.opacity(0.34 * k), glow.opacity(0.08)]),
                                                  startPoint: CGPoint(x: cx, y: top), endPoint: CGPoint(x: cx, y: floor)))
                // انعكاس الضوء على الأرض
                var beam = Path()
                beam.move(to: CGPoint(x: cx - aw / 2, y: floor))
                beam.addLine(to: CGPoint(x: cx + aw / 2, y: floor))
                beam.addLine(to: CGPoint(x: cx + aw * 0.95, y: h))
                beam.addLine(to: CGPoint(x: cx - aw * 0.15, y: h))
                beam.closeSubpath()
                ctx.fill(beam, with: .color(glow.opacity(0.10 * k)))
                if lights {
                    let y = top + aw * 0.95, r = 2.2 * k
                    ctx.stroke(Path { $0.move(to: CGPoint(x: cx, y: top)); $0.addLine(to: CGPoint(x: cx, y: y)) }, with: .color(glow.opacity(0.35)), lineWidth: 0.7)
                    ctx.fill(Path(ellipseIn: CGRect(x: cx - r * 3, y: y - r * 3, width: r * 6, height: r * 6)), with: .color(glow.opacity(0.18)))
                    ctx.fill(Path(ellipseIn: CGRect(x: cx - r, y: y - r, width: r * 2, height: r * 2)), with: .color(Color(red: 1, green: 0.86, blue: 0.58)))
                }
            }
            ctx.fill(Path(CGRect(x: 0, y: floor, width: w, height: 0.8)), with: .color(.white.opacity(0.08)))
        }
        .accessibilityHidden(true)
    }
}

/// حجم النص وإعادة الدروس من البداية
private struct LearnSettings: View {
    @Environment(AppModel.self) private var model
    @State private var confirm = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("إعدادات الدروس").font(.app(size: 24, .bold))
                TextSizeRow()
                Button { confirm = true } label: { Text("ابدأ كل الدروس من جديد").frame(maxWidth: .infinity) }
                    .buttonStyle(FlatButtonStyle(kind: .outline))
                    .disabled(model.adhkar.lessons.isEmpty).opacity(model.adhkar.lessons.isEmpty ? 0.5 : 1)
                Text("بعض تفاصيل الصلاة تختلف بين المذاهب. اتّبع ما تعلّمته من إمامك.")
                    .font(.app(.footnote)).foregroundStyle(Theme.paperMute)
            }
            .padding(.horizontal, 16)
            .padding(.top, 26)
            .padding(.bottom, 20)
        }
        .scrollBounceBehavior(.basedOnSize)
        .sheetChrome(height: 400)
        .confirmationDialog("تبدأ كل الدروس من أولها؟", isPresented: $confirm, titleVisibility: .visible) {
            Button("ابدأ من جديد", role: .destructive) { model.updateAdhkar { $0.lessons = [:] } }
            Button("إلغاء", role: .cancel) {}
        }
    }
}
