import SwiftUI
import UIKit

struct ReaderTarget: Identifiable, Equatable {
    let id = UUID()
    let page: Int
    /// آية تُحدَّد عند الفتح
    var ayah: Int?
}

/// شاشة القراءة: صفحة المصحف، وتحتها أزرار التلاوة أو أزرار الآية المحددة
struct QuranReader: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    private let target: ReaderTarget
    @State private var page: Int
    @State private var selected: Int?
    @State private var showReciters = false
    @State private var copied = false

    private var player: QuranPlayer { QuranPlayer.shared }
    private var quran: Quran { Quran.shared }
    private var state: QuranState { model.quran }
    private var reciter: Reciter { Reciter(rawValue: state.reciter) ?? .luhaidan }
    /// الظاهر في الشريط: من يقرأ الآن، أو المختار
    private var voice: Reciter { player.ayah == nil ? reciter : player.reciter }
    private var today: String { DayKey.of(Date()) }
    private var first: Int { quran.ayahs(onPage: page).lowerBound }

    /// كم ثانية على الصفحة حتى تُحسب مقروءة
    private static let dwell = 8.0

    init(target: ReaderTarget) {
        self.target = target
        _page = State(initialValue: min(max(target.page, 1), QuranState.pages))
        _selected = State(initialValue: target.ayah)
    }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            QuranPager(page: $page,
                       style: PageStyle(fontSize: state.fontSize, playing: player.ayah, selected: selected, bookmarks: Set(state.bookmarks)),
                       focus: target.ayah) { tapped in
                selected = tapped == selected ? nil : tapped
                copied = false
            }
            .environment(\.layoutDirection, .leftToRight)
            pageLine
            Group {
                if let selected { ayahBar(selected) } else { playerBar }
            }
            .frame(height: 64)
            .padding(.horizontal, 12)
            .padding(.bottom, 4)
        }
        .foregroundStyle(Theme.paper)
        .font(.app())
        .background(Theme.background.ignoresSafeArea())
        .task(id: "\(page)|\(scenePhase == .active)") {
            guard scenePhase == .active else { return }
            model.updateQuran { $0.page = page }
            try? await Task.sleep(for: .seconds(Self.dwell))
            guard !Task.isCancelled else { return }
            model.updateQuran { $0.markRead(page, day: today) }
        }
        .onChange(of: page) { _, _ in
            if let s = selected, !quran.ayahs(onPage: page).contains(s) { selected = nil }
        }
        // الصفحة تتبع القارئ ما دام المستخدم معه في نفس الصفحة
        .onChange(of: player.ayah) { old, new in
            guard let new else { return }
            let p = quran.page(of: new)
            if let old, p != page, quran.page(of: old) == page { page = p }
        }
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        .sensoryFeedback(.success, trigger: state.isDone(today)) { old, new in !old && new }
        .sheet(isPresented: $showReciters) { ReciterSheet(sura: quran.sura(of: player.ayah ?? first)) }
        .alert("تعذّر التشغيل", isPresented: Binding(get: { player.error != nil }, set: { if !$0 { player.error = nil } })) {
            Button("حسناً", role: .cancel) {}
        } message: {
            Text(player.error ?? "")
        }
        .alert("السورة غير متوفّرة", isPresented: Binding(get: { player.missing != nil }, set: { if !$0 { player.missing = nil } }),
               presenting: player.missing) { ayah in
            Button("استمع بصوت \(Reciter.luhaidan.name)") { player.play(from: ayah, reciter: .luhaidan) }
            Button("إلغاء", role: .cancel) {}
        } message: { ayah in
            Text("لا يوجد تسجيل لسورة \(quran.sura(of: ayah).name) بصوت \(reciter.name).")
        }
    }

    // MARK: Top

    private var topBar: some View {
        HStack(spacing: 8) {
            Button { dismiss() } label: { circle("chevron.down") }
                .accessibilityLabel(Text("إغلاق"))
            Spacer(minLength: 0)
            VStack(spacing: 0) {
                Text("سورة \(quran.sura(of: first).name)").font(.app(size: 18, .semibold))
                Text("الجزء \(Format.number(quran.juz(of: first))) · الحزب \(Format.number(quran.hizb(of: first)))")
                    .font(.app(.caption)).foregroundStyle(Theme.paperMute)
            }
            .lineLimit(1)
            .accessibilityElement(children: .combine)
            Spacer(minLength: 0)
            Menu {
                ControlGroup {
                    Button { resize(-2) } label: { Label("أصغر", systemImage: "textformat.size.smaller") }
                        .disabled(state.fontSize <= 17)
                    Button { resize(2) } label: { Label("أكبر", systemImage: "textformat.size.larger") }
                        .disabled(state.fontSize >= 45)
                }
                Button { model.updateQuran { $0.wirdPage = page } } label: { Label("اجعل وردي من هذه الصفحة", systemImage: "flag") }
                Button { showReciters = true } label: { Label("القارئ والتنزيل", systemImage: "waveform") }
            } label: { circle("ellipsis") }
                .accessibilityLabel(Text("خيارات القراءة"))
        }
        .buttonStyle(PressableStyle())
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
    }

    private func circle(_ icon: String) -> some View {
        Image(systemName: icon)
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(Theme.paper)
            .frame(width: 44, height: 44)
            .background(Theme.card, in: Circle())
            .contentShape(Circle())
    }

    private func resize(_ by: Double) { model.updateQuran { $0.fontSize = min(45, max(17, $0.fontSize + by)) } }

    // MARK: Bottom

    private var pageLine: some View {
        ZStack {
            Text(Format.number(page)).font(.app(.callout, .medium)).foregroundStyle(Theme.paperMute)
                .accessibilityLabel(Text("صفحة \(page)"))
            HStack(spacing: 5) {
                let done = state.isDone(today)
                Image(systemName: done ? "checkmark.circle.fill" : "book.fill").font(.system(size: 12))
                Text("\(Format.number(state.readCount(today))) من \(Format.number(state.goal))").monospacedDigit()
            }
            .font(.app(.caption, .medium))
            .foregroundStyle(state.isDone(today) ? Theme.mint : Theme.paperMute)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("ورد اليوم: \(state.readCount(today)) من \(state.goal)"))
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 6)
    }

    private var playerBar: some View {
        HStack(spacing: 4) {
            Button { showReciters = true } label: {
                HStack(spacing: 6) {
                    Image(systemName: "waveform").font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.azure)
                    Text(voice.name).font(.app(.subheadline, .medium)).lineLimit(1).minimumScaleFactor(0.75)
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .accessibilityLabel(Text("القارئ: \(voice.name)"))
            // أزرار التشغيل لا تُعكس في العربية
            HStack(spacing: 2) {
                iconButton("repeat.1", "تكرار الآية", on: player.repeats) { player.repeats.toggle() }
                iconButton("backward.end.fill", "الآية السابقة") { player.skip(-1) }
                    .disabled(player.ayah == nil)
                Button { togglePlay() } label: {
                    ZStack {
                        Circle().fill(Theme.brand)
                        if player.isLoading, player.isPlaying { ProgressView().tint(.white) } else {
                            Image(systemName: player.isPlaying ? "pause.fill" : "play.fill").font(.system(size: 18)).foregroundStyle(.white)
                        }
                    }
                    .frame(width: 48, height: 48)
                }
                .accessibilityLabel(player.isPlaying ? Text("إيقاف مؤقت") : Text("استمع"))
                iconButton("forward.end.fill", "الآية التالية") { player.skip(1) }
                    .disabled(player.ayah == nil)
            }
            .environment(\.layoutDirection, .leftToRight)
        }
        .buttonStyle(PressableStyle())
        .padding(.leading, 16)
        .padding(.trailing, 8)
        .frame(maxHeight: .infinity)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.cardCorner))
        .overlay(RoundedRectangle(cornerRadius: Theme.cardCorner).stroke(Theme.outline, lineWidth: 1))
    }

    private func iconButton(_ icon: String, _ label: LocalizedStringKey, on: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(on ? Theme.mint : Theme.paper)
                .frame(width: 44, height: 44)
                .background { if on { Circle().fill(Theme.mintSoft) } }
                .contentShape(Rectangle())
        }
        .accessibilityLabel(Text(label))
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    /// يكمل التلاوة إن كانت في هذه الصفحة، وإلا يبدأ من أولها
    private func togglePlay() {
        if player.isPlaying { return player.pause() }
        if let a = player.ayah, quran.ayahs(onPage: page).contains(a) { return player.resume() }
        player.play(from: first, reciter: reciter)
    }

    private func ayahBar(_ i: Int) -> some View {
        let marked = state.bookmarks.contains(i)
        return HStack(spacing: 0) {
            action("play.fill", "استمع") {
                player.play(from: i, reciter: reciter)
                selected = nil
            }
            action(marked ? "bookmark.fill" : "bookmark", marked ? "إزالة" : "علامة", tint: marked ? Theme.alarm : Theme.mint) {
                model.updateQuran { $0.toggleBookmark(i) }
            }
            action(copied ? "checkmark" : "doc.on.doc", copied ? "نُسخت" : "نسخ") {
                UIPasteboard.general.string = shareText(i)
                copied = true
            }
            ShareLink(item: shareText(i)) { actionLabel("square.and.arrow.up", "مشاركة", Theme.mint) }
            action("xmark", "إغلاق", tint: Theme.paperMute) { selected = nil }
        }
        .buttonStyle(PressableStyle())
        .padding(.horizontal, 6)
        .frame(maxHeight: .infinity)
        .background(Theme.cardAlt, in: RoundedRectangle(cornerRadius: Theme.cardCorner))
        .overlay(RoundedRectangle(cornerRadius: Theme.cardCorner).stroke(Theme.outline, lineWidth: 1))
    }

    private func action(_ icon: String, _ label: LocalizedStringKey, tint: Color = Theme.mint, action: @escaping () -> Void) -> some View {
        Button(action: action) { actionLabel(icon, label, tint) }
    }

    private func actionLabel(_ icon: String, _ label: LocalizedStringKey, _ tint: Color) -> some View {
        VStack(spacing: 3) {
            Image(systemName: icon).font(.system(size: 17, weight: .medium)).foregroundStyle(tint).frame(height: 22)
            Text(label).font(.app(.caption)).foregroundStyle(Theme.paper).lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, minHeight: 56)
        .contentShape(Rectangle())
    }

    private func shareText(_ i: Int) -> String { "﴿\(quran.body(i))﴾ [\(quran.reference(i))]" }
}

/// التلاوة تعمل والمصحف مغلق: شريط فوق التبويبات
struct QuranBar: View {
    @Environment(AppModel.self) private var model
    private var player: QuranPlayer { QuranPlayer.shared }

    var body: some View {
        if let a = player.ayah {
            HStack(spacing: 4) {
                Button { model.openQuran(page: Quran.shared.page(of: a)) } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "waveform").foregroundStyle(Theme.azure)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(verbatim: Quran.shared.reference(a)).font(.app(.callout, .semibold))
                            Text(player.reciter.name).font(.app(.caption)).foregroundStyle(Theme.paperMute)
                        }
                        Spacer(minLength: 8)
                    }
                    .contentShape(Rectangle())
                }
                .accessibilityHint(Text("يفتح المصحف"))
                Button { player.toggle() } label: {
                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill").font(.system(size: 18)).frame(width: 44, height: 44)
                }
                .accessibilityLabel(player.isPlaying ? Text("إيقاف مؤقت") : Text("استمع"))
                Button { player.stop() } label: {
                    Image(systemName: "xmark").font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.paperMute).frame(width: 44, height: 44)
                }
                .accessibilityLabel(Text("إيقاف"))
            }
            .buttonStyle(PressableStyle())
            .padding(.leading, 16)
            .padding(.trailing, 6)
            .frame(minHeight: 54)
            .background(Theme.cardAlt, in: RoundedRectangle(cornerRadius: Theme.corner))
            .overlay(RoundedRectangle(cornerRadius: Theme.corner).stroke(Theme.outline, lineWidth: 1))
            .foregroundStyle(Theme.paper)
            .padding(.horizontal, 16)
        }
    }
}

/// اختيار القارئ وتنزيل السورة
struct ReciterSheet: View {
    @Environment(AppModel.self) private var model
    let sura: Surah
    @State private var confirmDelete = false

    private var audio: QuranAudio { QuranAudio.shared }
    private var reciter: Reciter { Reciter(rawValue: model.quran.reciter) ?? .luhaidan }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("القارئ").font(.app(size: 24, .bold))
                ForEach(Reciter.allCases) { row($0) }
                Text("للاستماع بلا إنترنت").font(.app(size: 17, .semibold)).padding(.top, 8)
                downloadRow
                if !audio.downloaded.isEmpty {
                    Button { confirmDelete = true } label: {
                        HStack {
                            Text("حذف كل التنزيلات")
                            Spacer()
                            Text(audio.totalBytes.formatted(.byteCount(style: .file).locale(Format.locale))).foregroundStyle(Theme.paperMute)
                        }
                        .font(.app(.callout))
                        .foregroundStyle(Theme.alarm)
                        .padding(.horizontal, 16)
                        .frame(minHeight: 48)
                        .contentShape(Rectangle())
                    }
                    .confirmationDialog("حذف كل التنزيلات؟", isPresented: $confirmDelete, titleVisibility: .visible) {
                        Button("حذف", role: .destructive) { audio.deleteAll() }
                    }
                }
                Text("التلاوات برواية حفص عن عاصم. يمكن تنزيل أي سورة بالضغط مطوّلاً عليها في الفهرس.")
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
        .presentationDetents([.height(460), .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Theme.background)
        .presentationCornerRadius(28)
    }

    private func row(_ r: Reciter) -> some View {
        let on = r == reciter
        return Button {
            model.updateQuran { $0.reciter = r.rawValue }
            QuranPlayer.shared.change(to: r)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "waveform")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(on ? Theme.azure : Theme.paperMute)
                    .frame(width: 40, height: 40)
                    .background(on ? Theme.azureSoft : Theme.cardAlt, in: Circle())
                VStack(alignment: .leading, spacing: 1) {
                    Text(r.name).font(.app(size: 17, on ? .semibold : .regular))
                    Text(r.suraCount == 114 ? "المصحف كامل" : "\(Format.number(r.suraCount)) سورة")
                        .font(.app(.footnote)).foregroundStyle(Theme.paperMute)
                }
                Spacer()
                if on { Image(systemName: "checkmark").foregroundStyle(Theme.mint).font(.system(size: 16, weight: .bold)) }
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 64)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(on ? Theme.brand : Theme.outline, lineWidth: 1))
            .contentShape(RoundedRectangle(cornerRadius: 18))
        }
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private var downloadRow: some View {
        let item = QuranAudio.Item(reciter, sura.id)
        let progress = audio.progress[item]
        let done = audio.downloaded.contains(item)
        let exists = reciter.has(sura.id)
        return Button {
            if done { audio.delete(item) } else if progress != nil { audio.cancel(item) } else { audio.download(item) }
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("سورة \(sura.name)").font(.app(size: 16, .medium))
                    Group {
                        if !exists { Text("غير متوفّرة بصوت \(reciter.name)") }
                        else if done { Text("منزّلة") }
                        else if let progress { Text("جارٍ التنزيل \(progress.formatted(.percent.precision(.fractionLength(0)).locale(Format.locale)))") }
                        else if audio.failed == item { Text("تعذّر التنزيل، حاول من جديد").foregroundStyle(Theme.alarm) }
                        else { Text(reciter.bytes(sura.id).formatted(.byteCount(style: .file).locale(Format.locale))) }
                    }
                    .font(.app(.footnote)).foregroundStyle(Theme.paperMute)
                }
                Spacer()
                if exists {
                    Image(systemName: done ? "trash" : (progress != nil ? "xmark" : "arrow.down"))
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(done ? Theme.alarm : Theme.mint)
                        .frame(width: 40, height: 40)
                        .background(Theme.cardAlt, in: Circle())
                }
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 64)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(Theme.outline, lineWidth: 1))
            .contentShape(RoundedRectangle(cornerRadius: 18))
        }
        .disabled(!exists)
        .accessibilityHint(done ? Text("يحذف التنزيل") : (progress != nil ? Text("يلغي التنزيل") : Text("ينزّل السورة")))
    }
}
