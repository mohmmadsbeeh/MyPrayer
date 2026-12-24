import SwiftUI

/// صفحة «الأذكار»: ما وقته الآن، ثم أذكار اليوم، ثم كل الأدعية والمجموعات
struct AdhkarHome: View {
    @Environment(AppModel.self) private var model
    var now: Date?
    @State private var query = ""
    @State private var reminders = false
    private let library = AdhkarLibrary.shared

    private static let tiles: [AdhkarNow.Session] = [.morning, .evening, .after, .wake]
    private static let sets = ["mine", "names", "prayer", "quran", "sunnah", "ruqyah-sunnah", "ruqyah-quran", "tasbih", "hamd", "istighfar"]

    var body: some View {
        ScrollViewReader { scroll in
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    SearchField(prompt: "ابحث في الأدعية: السفر، المطر، الغضب...", query: $query)
                    if query.trimmingCharacters(in: .whitespaces).count < 2 {
                        TimelineView(.periodic(from: .now, by: 60)) { t in nowCard(now ?? t.date) }
                        tiles
                        all(scroll)
                        groups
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
        }
        .innerPage(String(localized: "الأذكار"))
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { reminders = true } label: { Image(systemName: model.adhkar.hasReminder ? "bell.fill" : "bell") }
                    .tint(Theme.paper)
                    .accessibilityLabel(Text("تذكير الأذكار"))
            }
        }
        .sheet(isPresented: $reminders) { AdhkarReminders() }
    }

    // MARK: الآن

    private func nowCard(_ date: Date) -> some View {
        let n = AdhkarNow.at(date, settings: model.settings, log: model.log, state: model.adhkar)
        let c = library[n.session.rawValue]
        let done = model.adhkar.isDone(n.key, day: n.day)
        let started = model.adhkarSession == nil && AdhkarRun.saved[n.key + n.day] != nil
        return Button { model.openAdhkar(n) } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(done ? "الآن · قرأتها اليوم" : "الآن · \(Counted.adhkar(c.count))")
                        .font(.app(size: 13.5, .medium)).foregroundStyle(.white.opacity(0.85))
                    Text(verbatim: c.title).font(.app(size: 25, .bold)).foregroundStyle(.white)
                        .lineLimit(1).minimumScaleFactor(0.7)
                }
                Spacer(minLength: 0)
                Group {
                    if done { Image(systemName: "checkmark").font(.system(size: 18, weight: .bold)).accessibilityLabel(Text("تم")) }
                    else { Text(started ? "أكمل" : "ابدأ").font(.app(size: 17, .semibold)) }
                }
                .foregroundStyle(Theme.charcoal)
                .padding(.horizontal, 20)
                .frame(minHeight: 44)
                .background(Theme.mint, in: Capsule())
            }
            .padding(.horizontal, 18)
            .frame(maxWidth: .infinity, minHeight: 98)
            .background { Waves() }
            .clipShape(RoundedRectangle(cornerRadius: Theme.cardCorner))
            .contentShape(RoundedRectangle(cornerRadius: Theme.cardCorner))
        }
        .accessibilityElement(children: .combine)
    }

    private var tiles: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())], spacing: 10) {
            ForEach(Self.tiles, id: \.self) { s in
                let n = AdhkarNow.opened(s, at: now ?? Date(), settings: model.settings)
                Button { model.openAdhkar(n) } label: {
                    HStack(spacing: 6) {
                        Text(verbatim: library[s.rawValue].title).font(.app(size: 17, .semibold)).lineLimit(1).minimumScaleFactor(0.7)
                        Spacer(minLength: 0)
                        if model.adhkar.isDone(n.key, day: n.day) {
                            Image(systemName: "checkmark.circle.fill").font(.system(size: 16)).foregroundStyle(Theme.mint)
                                .accessibilityLabel(Text("تم"))
                        }
                    }
                    .padding(.horizontal, 16)
                    .frame(maxWidth: .infinity, minHeight: 64)
                    .cardSurface()
                    .contentShape(RoundedRectangle(cornerRadius: 20))
                }
            }
        }
    }

    // MARK: جميع الأدعية

    @ViewBuilder private func all(_ scroll: ScrollViewProxy) -> some View {
        HStack {
            SectionTitle("جميع الأدعية")
            Spacer()
            Button { withAnimation { scroll.scrollTo("groups", anchor: .top) } } label: {
                Label("المجموعات", systemImage: "arrow.down").labelStyle(TrailingIcon())
                    .font(.app(size: 15, .medium)).foregroundStyle(Theme.mint)
                    .frame(minHeight: 44)
            }
        }
        .padding(.top, 4)
        .padding(.bottom, -8)
        HairGrid(count: Self.sets.count) { i in
            let id = Self.sets[i]
            switch id {
            case "mine": NavigationLink { MyAdhkarView() } label: { LinkCell(title: String(localized: "أذكاري")) }
            case "names": NavigationLink { NamesView() } label: { LinkCell(title: String(localized: "أسماء الله الحسنى")) }
            default: NavigationLink { DhikrListView(collection: library[id]) } label: { LinkCell(title: library[id].title) }
            }
        }
        VStack(spacing: 0) {
            NavigationLink { MoreAdhkarView() } label: {
                LinkCell(title: String(localized: "المزيد من الأذكار"), subtitle: String(localized: "الاستخارة، السفر، المطر، الغضب..."),
                         count: library.all(.chapter).count, chevron: true)
            }
            Rectangle().fill(Theme.hairline).frame(height: 1).padding(.horizontal, 16)
            NavigationLink { DhikrListView(collection: library["jami"]) } label: {
                LinkCell(title: library["jami"].title, subtitle: String(localized: "أدعية جامعة في صفحة واحدة"), chevron: true)
            }
        }
        .padding(.vertical, 4)
        .cardSurface()
    }

    @ViewBuilder private var groups: some View {
        let g = library.all(.group)
        SectionTitle("المجموعات").padding(.top, 8).id("groups")
        HairGrid(count: g.count) { i in
            NavigationLink { DhikrListView(collection: g[i]) } label: { LinkCell(title: g[i].title, count: g[i].count) }
        }
    }

    // MARK: البحث

    @ViewBuilder private var results: some View {
        let hits = library.search(query)
        if hits.isEmpty {
            Text("لا نتائج").foregroundStyle(Theme.paperMute).frame(maxWidth: .infinity).padding(.top, 40)
        }
        if !hits.collections.isEmpty {
            VStack(spacing: 0) {
                ForEach(Array(hits.collections.enumerated()), id: \.element.id) { i, c in
                    if i > 0 { Rectangle().fill(Theme.hairline).frame(height: 1).padding(.horizontal, 16) }
                    if c.kind == .session, let s = AdhkarNow.Session(rawValue: c.id) {
                        Button { model.openAdhkar(s) } label: { LinkCell(title: c.title, count: c.count, chevron: true) }
                    } else {
                        NavigationLink { DhikrListView(collection: c) } label: { LinkCell(title: c.title, count: c.count, chevron: true) }
                    }
                }
            }
            .padding(.vertical, 4)
            .cardSurface()
        }
        LazyVStack(spacing: 12) { ForEach(hits.items) { DhikrCard(item: $0) } }
    }
}

/// موج هادئ خلف بطاقة «الآن»
private struct Waves: View {
    var body: some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height
            ctx.fill(Path(CGRect(origin: .zero, size: size)),
                     with: .linearGradient(Gradient(colors: [Color(red: 0.10, green: 0.36, blue: 0.39), Color(red: 0.07, green: 0.27, blue: 0.31)]),
                                           startPoint: .zero, endPoint: CGPoint(x: w, y: h)))
            func wave(_ y: Double, _ amp: Double, _ shift: Double, _ opacity: Double) {
                var p = Path()
                p.move(to: CGPoint(x: 0, y: h))
                p.addLine(to: CGPoint(x: 0, y: h * y))
                for x in stride(from: 0.0, through: 1.0, by: 0.02) {
                    p.addLine(to: CGPoint(x: w * x, y: h * (y + amp * sin((x * 1.5 + shift) * 2 * .pi))))
                }
                p.addLine(to: CGPoint(x: w, y: h))
                p.closeSubpath()
                ctx.fill(p, with: .color(Theme.mint.opacity(opacity)))
            }
            wave(0.62, 0.16, 0.10, 0.10)
            wave(0.78, 0.12, 0.45, 0.12)
        }
        .accessibilityHidden(true)
    }
}

private struct TrailingIcon: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 5) { configuration.title; configuration.icon.font(.system(size: 13, weight: .semibold)) }
    }
}

extension Counted {
    static func adhkar(_ n: Int) -> String {
        switch n {
        case 1: return String(localized: "ذكر واحد")
        case 2: return String(localized: "ذكران")
        case _ where (3...10).contains(n % 100): return String(localized: "\(Format.number(n)) أذكار")
        default: return String(localized: "\(Format.number(n)) ذكراً")
        }
    }
}

/// التذكير بأذكار الصباح والمساء والنوم
struct AdhkarReminders: View {
    @Environment(AppModel.self) private var model
    private var state: AdhkarState { model.adhkar }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("تذكير الأذكار").font(.app(size: 24, .bold))
                VStack(spacing: 0) {
                    offset("أذكار الصباح", "بعد الفجر", \.morning)
                    line
                    offset("أذكار المساء", "بعد العصر", \.evening)
                    line
                    toggle("أذكار النوم", \.sleep, on: 22 * 60 + 30)
                    if let m = state.sleep {
                        DatePicker("الوقت", selection: Binding(
                            get: { DayKey.date(Date(), minute: m) ?? Date() },
                            set: { d in model.updateAdhkar { $0.sleep = DayKey.minute(of: d) } }), displayedComponents: .hourAndMinute)
                            .frame(minHeight: 52)
                    }
                }
                .padding(.horizontal, 16)
                .cardSurface(18)
                Text(model.settings.notificationsEnabled ? "إذا قرأتها قبل الوقت، لا يصلك التذكير." : "الإشعارات متوقفة. شغّلها من الإعدادات ليصلك التذكير.")
                    .font(.app(.footnote)).foregroundStyle(Theme.paperMute)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 16)
            .padding(.top, 26)
            .padding(.bottom, 20)
        }
        .scrollBounceBehavior(.basedOnSize)
        .sheetChrome(height: 460)
    }

    private var line: some View { Divider().overlay(Theme.hairline) }

    private func toggle(_ title: LocalizedStringKey, _ key: WritableKeyPath<AdhkarState, Int?>, on value: Int) -> some View {
        Toggle(title, isOn: Binding(get: { state[keyPath: key] != nil },
                                    set: { on in model.updateAdhkar { $0[keyPath: key] = on ? value : nil } }))
            .tint(Theme.brandDark)
            .frame(minHeight: 52)
    }

    @ViewBuilder private func offset(_ title: LocalizedStringKey, _ after: LocalizedStringKey, _ key: WritableKeyPath<AdhkarState, Int?>) -> some View {
        toggle(title, key, on: 30)
        if let m = state[keyPath: key] {
            HStack {
                Text(after)
                Spacer()
                Picker(after, selection: Binding(get: { m }, set: { v in model.updateAdhkar { $0[keyPath: key] = v } })) {
                    ForEach(AdhkarState.offsets, id: \.self) { Text("\(Format.number($0)) دقيقة").tag($0) }
                }
                .labelsHidden()
                .tint(Theme.mint)
            }
            .frame(minHeight: 52)
        }
    }
}
