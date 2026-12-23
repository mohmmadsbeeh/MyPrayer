import SwiftUI

/// مجموعة أدعية في صفحة واحدة
struct DhikrListView: View {
    let collection: DhikrCollection
    @State private var beads = false

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                if let note = collection.note {
                    Label { Text(verbatim: note).lineSpacing(4) } icon: { Image(systemName: "info.circle") }
                        .font(.app(.callout))
                        .foregroundStyle(Theme.sand)
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Theme.sandSoft.opacity(0.6), in: RoundedRectangle(cornerRadius: 16))
                }
                if collection.id == "tasbih" {
                    Button { beads = true } label: {
                        Label("افتح السبحة", systemImage: "circle.dotted").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(FlatButtonStyle(kind: .outline))
                }
                ForEach(collection.sections.indices, id: \.self) { i in
                    let s = collection.sections[i]
                    if let title = s.title {
                        Text(verbatim: title).font(.app(size: 19, .semibold)).padding(.horizontal, 4).padding(.top, 8)
                            .accessibilityAddTraits(.isHeader)
                    }
                    ForEach(s.items) { DhikrCard(item: $0) }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 24)
        }
        .innerPage(collection.title)
        .fullScreenCover(isPresented: $beads) {
            AdhkarView(salah: nil, day: DayKey.of(Date())) { beads = false }.preferredColorScheme(.dark)
        }
    }
}

/// بطاقة ذكر: النص، فضله، المصدر، والحفظ والمشاركة والعدّ
struct DhikrCard<Extra: View>: View {
    @Environment(AppModel.self) private var model
    let item: DhikrItem
    let showsHeart: Bool
    let extra: Extra
    @State private var count = 0

    init(item: DhikrItem, showsHeart: Bool = true, @ViewBuilder extra: () -> Extra = { EmptyView() }) {
        self.item = item
        self.showsHeart = showsHeart
        self.extra = extra()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            DhikrText(parts: item.parts, size: model.adhkar.fontSize)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let v = item.virtue, !v.isEmpty {
                Text(verbatim: v).font(.app(.subheadline)).foregroundStyle(Theme.sand).lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 0) {
                Text(verbatim: item.source).font(.app(.footnote)).foregroundStyle(Theme.paperMute).lineLimit(2)
                Spacer(minLength: 8)
                if item.count > 1 { counter }
                ShareLink(item: item.plain) {
                    Image(systemName: "square.and.arrow.up").font(.system(size: 16)).foregroundStyle(Theme.paperMute).frame(width: 44, height: 44)
                }
                .accessibilityLabel(Text("مشاركة"))
                if showsHeart { FavoriteButton(id: item.id).padding(.trailing, -10) }
                extra
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 4)
        .cardSurface()
        .contextMenu {
            Button { UIPasteboard.general.string = item.plain } label: { Label("نسخ", systemImage: "doc.on.doc") }
        }
    }

    /// يعدّ إلى العدد المطلوب، ثم يبدأ من جديد
    private var counter: some View {
        let done = count >= item.count
        return Button { count = done ? 0 : count + 1 } label: {
            HStack(spacing: 5) {
                if done { Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)) }
                Text("\(Format.number(count)) / \(Format.number(item.count))").monospacedDigit()
            }
            .font(.app(size: 14, .semibold))
            .foregroundStyle(done ? Theme.charcoal : Theme.mint)
            .padding(.horizontal, 12)
            .frame(minHeight: 32)
            .background(done ? Theme.mint : Theme.mintSoft, in: Capsule())
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .sensoryFeedback(trigger: count) { _, n in n == item.count ? .success : .impact(weight: .light) }
        .accessibilityLabel(Text("عدّ"))
    }
}

/// «المزيد من الأذكار»: أبواب حصن المسلم
struct MoreAdhkarView: View {
    @State private var query = ""
    private let chapters = AdhkarLibrary.shared.all(.chapter)

    private var shown: [DhikrCollection] {
        let q = Quran.normalize(query).trimmingCharacters(in: .whitespacesAndNewlines)
        return q.isEmpty ? chapters : chapters.filter { Quran.normalize($0.title).contains(q) }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                SearchField(prompt: "ابحث: السفر، المطر، الغضب...", query: $query)
                if shown.isEmpty {
                    Text("لا نتائج").foregroundStyle(Theme.paperMute).padding(.top, 40)
                } else {
                    LazyVStack(spacing: 0) {
                        ForEach(Array(shown.enumerated()), id: \.element.id) { i, c in
                            if i > 0 { Rectangle().fill(Theme.hairline).frame(height: 1).padding(.horizontal, 16) }
                            NavigationLink { DhikrListView(collection: c) } label: {
                                LinkCell(title: c.title, count: c.count > 1 ? c.count : nil, chevron: true)
                            }
                            .buttonStyle(PressableStyle())
                        }
                    }
                    .padding(.vertical, 4)
                    .cardSurface()
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.immediately)
        .innerPage(String(localized: "المزيد من الأذكار"))
    }
}

/// «أذكاري»: ما حفظه وما أضافه بيده
struct MyAdhkarView: View {
    @Environment(AppModel.self) private var model
    @State private var editing: AdhkarState.Custom?
    @State private var deleting: AdhkarState.Custom?

    var body: some View {
        let saved = model.adhkar.favorites.compactMap { AdhkarLibrary.shared.items[$0] }
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                if saved.isEmpty, model.adhkar.custom.isEmpty { empty }
                if !model.adhkar.custom.isEmpty {
                    SectionTitle("أضفتها")
                    ForEach(model.adhkar.custom) { c in custom(c) }
                }
                if !saved.isEmpty {
                    SectionTitle("المحفوظة").padding(.top, 8)
                    ForEach(saved) { DhikrCard(item: $0) }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 24)
        }
        .innerPage(String(localized: "أذكاري"))
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { editing = .init(text: "") } label: { Image(systemName: "plus") }
                    .tint(Theme.paper)
                    .accessibilityLabel(Text("أضف ذكراً"))
            }
        }
        .sheet(item: $editing) { DhikrEditor(custom: $0) }
        .confirmationDialog("حذف هذا الذكر؟", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                            titleVisibility: .visible, presenting: deleting) { c in
            Button("حذف", role: .destructive) { model.updateAdhkar { $0.custom.removeAll { $0.id == c.id } } }
            Button("إلغاء", role: .cancel) {}
        }
    }

    private var empty: some View {
        VStack(spacing: 14) {
            Image(systemName: "heart").font(.system(size: 40)).foregroundStyle(Theme.paperMute)
            Text("اضغط القلب على أي ذكر ليظهر هنا، أو أضف دعاءك بنفسك.")
                .foregroundStyle(Theme.paperMute).multilineTextAlignment(.center)
            Button { editing = .init(text: "") } label: { Text("أضف ذكراً").frame(maxWidth: .infinity) }
                .buttonStyle(FlatButtonStyle(kind: .primary))
        }
        .padding(.horizontal, 24)
        .padding(.top, 70)
        .frame(maxWidth: .infinity)
    }

    private func custom(_ c: AdhkarState.Custom) -> some View {
        DhikrCard(item: DhikrItem(id: c.id, parts: [.text(c.text)], count: max(1, c.count), virtue: c.note.isEmpty ? nil : c.note), showsHeart: false) {
            Menu {
                Button { editing = c } label: { Label("تعديل", systemImage: "pencil") }
                Button(role: .destructive) { deleting = c } label: { Label("حذف", systemImage: "trash") }
            } label: {
                Image(systemName: "ellipsis").font(.system(size: 17)).foregroundStyle(Theme.paperMute).frame(width: 44, height: 44)
            }
            .accessibilityLabel(Text("خيارات"))
        }
    }
}

/// إضافة ذكر أو تعديله
private struct DhikrEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State var custom: AdhkarState.Custom
    @FocusState private var writing: Bool

    private var text: String { custom.text.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("ذكر جديد").font(.app(size: 24, .bold))
                TextField("", text: $custom.text, prompt: Text("اكتب الذكر أو الدعاء").foregroundStyle(Theme.paperMute), axis: .vertical)
                    .font(.naskh(size: 22)).lineLimit(4...10).focused($writing)
                    .padding(16).cardSurface(18)
                TextField("", text: $custom.note, prompt: Text("ملاحظة (اختياري)").foregroundStyle(Theme.paperMute))
                    .padding(.horizontal, 16).frame(minHeight: 52).cardSurface(18)
                Stepper(value: $custom.count, in: 1...1000) {
                    Text("العدد: \(Format.number(custom.count))").monospacedDigit()
                }
                .padding(.horizontal, 16).frame(minHeight: 56).cardSurface(18)
                HStack(spacing: 8) {
                    ForEach([1, 3, 7, 33, 100], id: \.self) { n in
                        Button { custom.count = n } label: {
                            Text(Format.number(n)).font(.app(size: 16, .medium)).foregroundStyle(custom.count == n ? Theme.mint : Theme.paper)
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .background(custom.count == n ? Theme.mintSoft : Theme.card, in: RoundedRectangle(cornerRadius: Theme.corner))
                        }
                        .buttonStyle(PressableStyle())
                    }
                }
                Button(action: save) { Text("حفظ").frame(maxWidth: .infinity) }
                    .buttonStyle(FlatButtonStyle(kind: .primary))
                    .disabled(text.isEmpty).opacity(text.isEmpty ? 0.5 : 1)
            }
            .padding(.horizontal, 16)
            .padding(.top, 26)
            .padding(.bottom, 20)
        }
        .scrollDismissesKeyboard(.interactively)
        .sheetChrome(height: 560)
        .onAppear { writing = custom.text.isEmpty }
    }

    private func save() {
        var c = custom
        c.text = text
        model.updateAdhkar { a in
            if let at = a.custom.firstIndex(where: { $0.id == c.id }) { a.custom[at] = c } else { a.custom.insert(c, at: 0) }
        }
        dismiss()
    }
}
