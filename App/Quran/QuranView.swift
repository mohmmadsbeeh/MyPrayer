import SwiftUI

/// صفحة القرآن: الورد، وتابع القراءة، والفهرس، والبحث
struct QuranView: View {
    @Environment(AppModel.self) private var model
    @State private var tab: Tab = .suras
    @State private var query = ""
    @State private var hits = Quran.Hits()
    @State private var showWird = false
    @FocusState private var searching: Bool

    enum Tab: CaseIterable {
        case suras, juz, bookmarks
        var title: LocalizedStringKey {
            switch self {
            case .suras: return "السور"
            case .juz: return "الأجزاء"
            case .bookmarks: return "العلامات"
            }
        }
    }

    private var quran: Quran { Quran.shared }
    private var state: QuranState { model.quran }
    private var reciter: Reciter { Reciter(rawValue: state.reciter) ?? .luhaidan }
    private var today: String { DayKey.of(Date()) }

    /// يقرأ من مكان غير مكان الورد
    private var aside: Int? {
        guard let p = state.page, let w = state.wirdPage, p != w, p + 1 != w else { return nil }
        return p
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                searchField
                if query.isEmpty {
                    wirdCard
                    if let aside { continueCard(aside) }
                    tabs
                    switch tab {
                    case .suras: ForEach(quran.suras) { SuraRow(sura: $0, reciter: reciter) }
                    case .juz: ForEach(quran.juz.indices, id: \.self) { juzRow($0) }
                    case .bookmarks: bookmarks
                    }
                    credit
                } else {
                    results
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.immediately)
        .background(Theme.background.ignoresSafeArea())
        .foregroundStyle(Theme.paper)
        .navigationTitle("القرآن")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: query) { _, q in hits = quran.search(q) }
        .sheet(isPresented: $showWird) { WirdSheet() }
    }

    // MARK: Search

    private var searchField: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").foregroundStyle(Theme.paperMute)
            TextField("", text: $query, prompt: Text("سورة، كلمة من آية، أو رقم صفحة").foregroundStyle(Theme.paperMute))
                .focused($searching)
                .submitLabel(.search)
                .autocorrectionDisabled()
            if !query.isEmpty {
                Button { query = ""; searching = false } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.paperMute).frame(width: 44, height: 44)
                }
                .accessibilityLabel(Text("مسح البحث"))
            }
        }
        .padding(.leading, 14)
        .padding(.trailing, query.isEmpty ? 14 : 0)
        .frame(minHeight: 48)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(searching ? Theme.brand : Theme.outline, lineWidth: 1))
    }

    @ViewBuilder private var results: some View {
        if hits.isEmpty {
            Text("لا نتائج").foregroundStyle(Theme.paperMute).frame(maxWidth: .infinity).padding(.top, 40)
        }
        if let p = hits.page {
            Button { model.openQuran(page: p) } label: {
                rowLabel(badge: nil, icon: "book.pages", title: Text("صفحة \(Format.number(p))"),
                         detail: Text(verbatim: quran.sura(of: quran.ayahs(onPage: p).lowerBound).name), page: nil)
            }
            .buttonStyle(PressableStyle())
        }
        ForEach(hits.suras) { SuraRow(sura: $0, reciter: reciter) }
        ForEach(hits.ayahs, id: \.self) { ayahRow($0) }
    }

    // MARK: Cards

    private var wirdCard: some View {
        let read = state.readCount(today)
        let start = state.wirdPage ?? state.page ?? 1
        let done = Double((state.wirdPage ?? 1) - 1) / Double(QuranState.pages)
        return VStack(spacing: 14) {
            HStack(spacing: 14) {
                ZStack {
                    Circle().stroke(Theme.outline, lineWidth: 6)
                    Circle().trim(from: 0, to: min(1, Double(read) / Double(max(1, state.goal))))
                        .stroke(Theme.azure, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    if state.isDone(today) {
                        Image(systemName: "checkmark").font(.system(size: 22, weight: .bold)).foregroundStyle(Theme.azure)
                    } else {
                        Text(Format.number(read)).font(.app(size: 24, .bold)).monospacedDigit()
                    }
                }
                .environment(\.layoutDirection, .leftToRight)
                .frame(width: 66, height: 66)
                .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("ورد اليوم").font(.app(size: 19, .semibold))
                    Text(state.isDone(today) ? "اكتمل، تقبّل الله" : "قرأت \(Format.number(read)) من \(Format.number(state.goal))")
                        .font(.app(.callout)).foregroundStyle(Theme.paperMute)
                }
                .accessibilityElement(children: .combine)
                Spacer(minLength: 0)
                Button { showWird = true } label: {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 16, weight: .medium))
                        .frame(width: 44, height: 44)
                        .background(Theme.cardAlt, in: Circle())
                }
                .accessibilityLabel(Text("إعدادات الورد"))
            }
            Button { model.openWird() } label: {
                HStack {
                    Image(systemName: "book.fill").font(.system(size: 15))
                    Text(state.page == nil ? "ابدأ القراءة" : "اقرأ من صفحة \(Format.number(start))")
                    Text(verbatim: "· " + quran.sura(of: quran.ayahs(onPage: start).lowerBound).name).opacity(0.85)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(FlatButtonStyle(kind: .primary))
            VStack(spacing: 6) {
                ProgressView(value: done).tint(Theme.azure)
                HStack {
                    Text("الختمة \(done.formatted(.percent.precision(.fractionLength(0)).locale(Format.locale)))")
                    Spacer()
                    if state.khatmas > 0 { Text("ختمات: \(Format.number(state.khatmas))") } else { Text("باقي \(Counted.pages(QuranState.pages - (state.wirdPage ?? 1) + 1))") }
                }
                .font(.app(.caption)).foregroundStyle(Theme.paperMute)
            }
        }
        .buttonStyle(PressableStyle())
        .padding(16)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.cardCorner))
        .overlay(RoundedRectangle(cornerRadius: Theme.cardCorner).stroke(Theme.outline, lineWidth: 1))
    }

    private func continueCard(_ p: Int) -> some View {
        Button { model.openQuran(page: p) } label: {
            rowLabel(badge: nil, icon: "bookmark.fill", title: Text("تابع القراءة"),
                     detail: Text(verbatim: quran.sura(of: quran.ayahs(onPage: p).lowerBound).name), page: p)
        }
        .buttonStyle(PressableStyle())
    }

    // MARK: Index

    private var tabs: some View {
        HStack(spacing: 0) {
            ForEach(Tab.allCases, id: \.self) { t in
                let on = t == tab
                Button { tab = t } label: {
                    Text(t.title)
                        .font(.app(.callout, on ? .semibold : .regular))
                        .foregroundStyle(on ? Theme.mint : Theme.paperMute)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background { if on { Capsule().fill(Theme.mintSoft) } }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(4)
        .background(Theme.card, in: Capsule())
        .sensoryFeedback(.selection, trigger: tab)
    }

    private func juzRow(_ i: Int) -> some View {
        let a = quran.juz[i]
        return Button { model.openQuran(page: quran.page(of: a), ayah: a) } label: {
            rowLabel(badge: i + 1, icon: nil, title: Text(verbatim: quran.opening(a)).font(.custom("AmiriQuran-Regular", size: 20)),
                     detail: Text("الجزء \(Format.number(i + 1)) · \(quran.reference(a))"), page: quran.page(of: a))
        }
        .buttonStyle(PressableStyle())
    }

    @ViewBuilder private var bookmarks: some View {
        if state.bookmarks.isEmpty {
            Text("اضغط على أي آية وأنت تقرأ، ثم «علامة».")
                .font(.app(.callout)).foregroundStyle(Theme.paperMute)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 28)
        }
        ForEach(state.bookmarks, id: \.self) { a in
            ayahRow(a).contextMenu {
                Button(role: .destructive) { model.updateQuran { $0.toggleBookmark(a) } } label: { Label("إزالة العلامة", systemImage: "bookmark.slash") }
            }
        }
    }

    private func ayahRow(_ a: Int) -> some View {
        Button {
            searching = false
            model.openQuran(page: quran.page(of: a), ayah: a)
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: quran.body(a))
                    .font(.custom("AmiriQuran-Regular", size: 20))
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                HStack {
                    Text(verbatim: quran.reference(a)).foregroundStyle(Theme.azure)
                    Spacer()
                    Text("صفحة \(Format.number(quran.page(of: a)))").foregroundStyle(Theme.paperMute)
                }
                .font(.app(.footnote, .medium))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 18))
            .contentShape(RoundedRectangle(cornerRadius: 18))
        }
        .buttonStyle(PressableStyle())
    }

    private var credit: some View {
        VStack(alignment: .leading, spacing: 4) {
            Link("نص المصحف: مشروع تنزيل tanzil.net", destination: URL(string: "https://tanzil.net")!)
            Link("تلاوة محمد اللحيدان: mp3quran.net", destination: URL(string: "https://mp3quran.net")!)
            Link("تلاوة أحمد خضر: surahquran.com", destination: URL(string: "https://surahquran.com")!)
        }
        .font(.app(.footnote))
        .tint(Theme.paperMute)
        .padding(.horizontal, 4)
        .padding(.top, 8)
    }
}

/// صف في الفهرس
private func rowLabel(badge: Int?, icon: String?, title: Text, detail: Text, page: Int?) -> some View {
    HStack(spacing: 12) {
        if let badge {
            StarBadge(number: badge)
        } else if let icon {
            Image(systemName: icon).font(.system(size: 16, weight: .medium)).foregroundStyle(Theme.azure)
                .frame(width: 40, height: 40)
                .background(Theme.azureSoft, in: Circle())
        }
        VStack(alignment: .leading, spacing: 1) {
            title.font(.app(size: 18, .semibold)).lineLimit(1)
            detail.font(.app(.footnote)).foregroundStyle(Theme.paperMute).lineLimit(1)
        }
        Spacer(minLength: 4)
        if let page {
            Text(Format.number(page)).font(.app(.callout, .medium)).foregroundStyle(Theme.paperMute).monospacedDigit()
                .accessibilityLabel(Text("صفحة \(page)"))
        }
    }
    .padding(.horizontal, 14)
    .padding(.vertical, 10)
    .frame(maxWidth: .infinity, minHeight: 64)
    .background(Theme.card, in: RoundedRectangle(cornerRadius: 18))
    .contentShape(RoundedRectangle(cornerRadius: 18))
}

/// نجمة ثمانية فيها الرقم
private struct StarBadge: View {
    let number: Int

    var body: some View {
        ZStack {
            ForEach([0.0, 45.0], id: \.self) { turn in
                RoundedRectangle(cornerRadius: 5).stroke(Theme.azure.opacity(0.55), lineWidth: 1.2).frame(width: 29, height: 29)
                    .rotationEffect(.degrees(turn))
            }
            Text(Format.number(number)).font(.app(size: 13, .semibold)).monospacedDigit()
        }
        .frame(width: 42, height: 42)
        .accessibilityHidden(true)
    }
}

private struct SuraRow: View {
    @Environment(AppModel.self) private var model
    let sura: Surah
    let reciter: Reciter

    private var audio: QuranAudio { QuranAudio.shared }

    var body: some View {
        let item = QuranAudio.Item(reciter, sura.id)
        let page = Quran.shared.page(of: sura.start)
        Button { model.openQuran(page: page) } label: {
            rowLabel(badge: sura.id, icon: nil, title: Text(verbatim: sura.name), detail: detail(item), page: page)
        }
        .buttonStyle(PressableStyle())
        .contextMenu {
            if reciter.has(sura.id) {
                Button {
                    QuranPlayer.shared.play(from: sura.start, reciter: reciter)
                    model.openQuran(page: page)
                } label: { Label("استمع", systemImage: "play.fill") }
                if audio.downloaded.contains(item) {
                    Button(role: .destructive) { audio.delete(item) } label: { Label("حذف التنزيل", systemImage: "trash") }
                } else if audio.progress[item] != nil {
                    Button { audio.cancel(item) } label: { Label("إلغاء التنزيل", systemImage: "xmark") }
                } else {
                    Button { audio.download(item) } label: {
                        Label("تنزيل (\(reciter.bytes(sura.id).formatted(.byteCount(style: .file).locale(Format.locale))))", systemImage: "arrow.down.circle")
                    }
                }
            } else {
                Text("غير متوفّرة بصوت \(reciter.name)")
            }
        }
    }

    private func detail(_ item: QuranAudio.Item) -> Text {
        let base = sura.isMeccan ? Text("مكية · \(Counted.ayahs(sura.count))") : Text("مدنية · \(Counted.ayahs(sura.count))")
        if audio.downloaded.contains(item) { return base + Text(verbatim: " · ") + Text("منزّلة") }
        if let p = audio.progress[item] {
            return base + Text(verbatim: " · ") + Text("جارٍ التنزيل \(p.formatted(.percent.precision(.fractionLength(0)).locale(Format.locale)))")
        }
        return base
    }
}

/// كم صفحة في اليوم، ومتى التذكير، ومن أين
struct WirdSheet: View {
    @Environment(AppModel.self) private var model
    private var state: QuranState { model.quran }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("الورد اليومي").font(.app(size: 24, .bold))
                    Text("ختمة كل \(Counted.days(QuranState.khatmaDays(goal: state.goal)))").font(.app(.callout)).foregroundStyle(Theme.paperMute)
                }
                Text("صفحات في اليوم").font(.app(size: 16, .semibold)).padding(.top, 4)
                HStack(spacing: 8) {
                    ForEach(QuranState.goals, id: \.self) { g in
                        let on = g == state.goal
                        Button { model.updateQuran { $0.goal = g } } label: {
                            Text(Format.number(g))
                                .font(.app(size: 19, on ? .bold : .medium))
                                .foregroundStyle(on ? Theme.azure : Theme.paper)
                                .frame(maxWidth: .infinity, minHeight: 52)
                                .background(on ? Theme.azureSoft : Theme.card, in: RoundedRectangle(cornerRadius: Theme.corner))
                                .overlay(RoundedRectangle(cornerRadius: Theme.corner).stroke(on ? Theme.azure.opacity(0.7) : Theme.outline, lineWidth: 1))
                        }
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
                Text("\(Format.number(20)) صفحة = جزء كامل.").font(.app(.footnote)).foregroundStyle(Theme.paperMute)
                VStack(spacing: 0) {
                    Toggle("تذكير", isOn: Binding(get: { state.reminder != nil }, set: { on in model.updateQuran { $0.reminder = on ? 21 * 60 : nil } }))
                        .tint(Theme.brandDark)
                        .frame(minHeight: 52)
                    if let m = state.reminder {
                        Divider().overlay(Theme.hairline)
                        DatePicker("الوقت", selection: Binding(
                            get: { DayKey.date(Date(), minute: m) ?? Date() },
                            set: { d in model.updateQuran { $0.reminder = DayKey.minute(of: d) } }), displayedComponents: .hourAndMinute)
                            .frame(minHeight: 52)
                    }
                }
                .padding(.horizontal, 16)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 18))
                if (state.wirdPage ?? 1) > 1 {
                    Button { model.updateQuran { $0.wirdPage = 1 } } label: { Text("ابدأ ختمة جديدة من أول المصحف").frame(maxWidth: .infinity) }
                        .buttonStyle(FlatButtonStyle(kind: .outline))
                }
                Text("تُحسب الصفحة بعد ثوانٍ من القراءة. لو قرأت من مكان آخر، سورة الكهف مثلاً، يبقى وردك في مكانه.")
                    .font(.app(.footnote)).foregroundStyle(Theme.paperMute)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .buttonStyle(PressableStyle())
            .padding(.horizontal, 16)
            .padding(.top, 26)
            .padding(.bottom, 20)
        }
        .scrollBounceBehavior(.basedOnSize)
        .foregroundStyle(Theme.paper)
        .sensoryFeedback(.selection, trigger: state.goal)
        .presentationDetents([.height(470), .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Theme.background)
        .presentationCornerRadius(28)
    }
}

/// المعدود بصيغته الصحيحة: ٧ آيات، ٢٨٦ آية
private enum Counted {
    private static func isFew(_ n: Int) -> Bool { (3...10).contains(n % 100) }

    static func ayahs(_ n: Int) -> String { isFew(n) ? String(localized: "\(Format.number(n)) آيات") : String(localized: "\(Format.number(n)) آية") }
    static func pages(_ n: Int) -> String { isFew(n) ? String(localized: "\(Format.number(n)) صفحات") : String(localized: "\(Format.number(n)) صفحة") }
    static func days(_ n: Int) -> String {
        if isFew(n) { return String(localized: "\(Format.number(n)) أيام") }
        return n % 100 > 10 ? String(localized: "\(Format.number(n)) يوماً") : String(localized: "\(Format.number(n)) يوم")
    }
}
