import SwiftUI

/// أذكار تُقرأ ذكراً ذكراً (id = معرّف المجموعة)
struct AdhkarTarget: Identifiable, Equatable {
    let id: String
    let now: AdhkarNow
}

/// العدّ داخل جلسة أذكار: كم مرة قيل كل ذكر، وأين وصل
struct AdhkarRun: Equatable {
    /// جلسات لم تكتمل، حتى يكمل من حيث توقف (ما دام التطبيق مفتوحاً)
    static var saved: [String: AdhkarRun] = [:]

    let targets: [Int]
    private(set) var counts: [Int]
    private(set) var index = 0
    private(set) var finished = false

    init(targets: [Int]) {
        self.targets = targets
        counts = Array(repeating: 0, count: targets.count)
        finished = targets.isEmpty
    }

    var isStarted: Bool { index > 0 || counts.contains { $0 > 0 } }
    var remaining: Int { finished ? 0 : max(0, targets[index] - counts[index]) }
    var isComplete: Bool { remaining == 0 }

    /// يعدّ مرة. النتيجة: هل اكتمل بها هذا الذكر؟ الضغط الزائد لا يُحسب
    mutating func tap() -> Bool {
        guard !finished, !isComplete else { return false }
        counts[index] += 1
        return isComplete
    }

    mutating func next() {
        guard !finished else { return }
        if index + 1 < targets.count { index += 1 } else { finished = true }
    }

    mutating func back() {
        if finished { finished = false } else if index > 0 { index -= 1 }
    }
}

/// شاشة كاملة: ذكر واحد في كل مرة. اضغط في أي مكان للعدّ، ثم ينتقل وحده.
struct AdhkarSession: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let target: AdhkarTarget
    private let collection: DhikrCollection
    private let items: [DhikrItem]

    @State private var run: AdhkarRun
    @State private var forward = true
    @State private var taps = 0
    @State private var completions = 0
    /// اكتمل الذكر وينتظر لحظة قبل الانتقال
    @State private var holding = false

    init(target: AdhkarTarget, run: AdhkarRun? = nil) {
        self.target = target
        collection = AdhkarLibrary.shared[target.id]
        items = collection.items
        let fresh = AdhkarRun(targets: items.map(\.count))
        let saved = AdhkarRun.saved[target.now.key + target.now.day]
        _run = State(initialValue: run ?? (saved?.targets == fresh.targets ? saved! : fresh))
    }

    private var key: String { target.now.key + target.now.day }

    var body: some View {
        VStack(spacing: 0) {
            StepHeader(title: collection.title, step: run.finished ? items.count : run.index, total: items.count) { dismiss() }
            if run.finished { ending } else { page }
        }
        .foregroundStyle(Theme.paper)
        .background(Theme.background.ignoresSafeArea())
        .sensoryFeedback(.impact(weight: .light), trigger: taps)
        .sensoryFeedback(.success, trigger: completions)
        .onChange(of: run) { _, r in
            AdhkarRun.saved[key] = r.finished || !r.isStarted ? nil : r
            if r.finished { model.updateAdhkar { $0.finish(target.now.key, day: target.now.day) } }
        }
        // قراءة هادئة: لا تنطفئ الشاشة في منتصف الذكر
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }

    // MARK: الذكر

    private var page: some View {
        let item = items[run.index]
        return VStack(spacing: 0) {
            GeometryReader { g in
                ScrollView {
                    VStack(spacing: 18) {
                        DhikrText(parts: item.parts, size: model.adhkar.fontSize + 2, alignment: .center)
                            .frame(maxWidth: .infinity)
                            .textSelection(.disabled)
                        if let v = item.virtue {
                            Text(verbatim: v).font(.app(.callout)).foregroundStyle(Theme.sand)
                                .multilineTextAlignment(.center).lineSpacing(4)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        if !item.source.isEmpty {
                            Text(verbatim: item.source).font(.app(.footnote)).foregroundStyle(Theme.paperMute).multilineTextAlignment(.center)
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.vertical, 20)
                    .frame(maxWidth: .infinity, minHeight: g.size.height)
                    .contentShape(Rectangle())
                    .onTapGesture(perform: tap)
                }
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.basedOnSize)
            }
            .id(run.index)
            .transition(reduceMotion ? .opacity : .push(from: forward ? .trailing : .leading))
            controls(item)
        }
        .clipped()
        .modifier(StepSwipe(next: { move(true) }, back: { move(false) }))
    }

    private func controls(_ item: DhikrItem) -> some View {
        VStack(spacing: 10) {
            HStack {
                arrow("chevron.backward", "السابق") { move(false) }.disabled(run.index == 0).opacity(run.index == 0 ? 0.35 : 1)
                Spacer()
                Button(action: tap) { counter(item) }.buttonStyle(PressableStyle())
                    .accessibilityLabel(Text("عدّ"))
                    .accessibilityValue(Text("\(Format.number(run.counts[run.index])) من \(Format.number(item.count))"))
                Spacer()
                arrow("chevron.forward", "التالي") { move(true) }
            }
            HStack {
                FavoriteButton(id: item.id)
                Spacer()
                Text(item.count == 1 ? "مرة واحدة" : "\(Format.number(run.counts[run.index])) من \(Format.number(item.count))")
                    .font(.app(.footnote)).foregroundStyle(Theme.paperMute).monospacedDigit()
                Spacer()
                ShareLink(item: item.plain) { Image(systemName: "square.and.arrow.up").font(.system(size: 17)).frame(width: 52, height: 44) }
                    .foregroundStyle(Theme.paperMute)
                    .accessibilityLabel(Text("مشاركة"))
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 8)
        .padding(.bottom, 6)
    }

    private func counter(_ item: DhikrItem) -> some View {
        let done = run.counts[run.index]
        return ZStack {
            Circle().stroke(Theme.cardAlt, lineWidth: 7)
            Circle().trim(from: 0, to: Double(done) / Double(item.count))
                .stroke(Theme.mint, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.easeOut(duration: 0.2), value: done)
            if run.isComplete {
                Image(systemName: "checkmark").font(.system(size: 32, weight: .bold)).foregroundStyle(Theme.mint)
            } else {
                Text(Format.number(run.remaining)).font(.app(size: 36, .bold)).monospacedDigit()
                    .contentTransition(.numericText(countsDown: true))
            }
        }
        // الدوران ينعكس في الواجهة العربية فتبدأ الحلقة من الأسفل
        .environment(\.layoutDirection, .leftToRight)
        .frame(width: 104, height: 104)
        .contentShape(Circle())
    }

    private func arrow(_ icon: String, _ label: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 18, weight: .semibold)).frame(width: 52, height: 52).background(Theme.card, in: Circle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(Text(label))
    }

    // MARK: العدّ والتنقل

    private func tap() {
        guard !holding else { return }
        if run.isComplete { return move(true) }
        taps += 1
        guard run.tap() else { return }
        completions += 1
        holding = true
        let at = run.index
        Task {
            try? await Task.sleep(for: .milliseconds(320))
            // انتقل بيده أثناء الانتظار
            guard holding, run.index == at, !run.finished else { holding = false; return }
            move(true)
        }
    }

    private func move(_ next: Bool) {
        holding = false
        forward = next
        withAnimation(.easeOut(duration: 0.28)) { if next { run.next() } else { run.back() } }
    }

    // MARK: النهاية

    private var ending: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "checkmark").font(.system(size: 34, weight: .bold)).foregroundStyle(Theme.mint)
                .frame(width: 92, height: 92).background(Theme.mintSoft, in: Circle())
            Text("تقبّل الله").font(.app(size: 28, .bold))
            Text("أكملت \(collection.title)").font(.app(.body)).foregroundStyle(Theme.paperMute)
            Spacer()
            Button { dismiss() } label: { Text("الحمد لله").frame(maxWidth: .infinity) }.buttonStyle(FlatButtonStyle(kind: .primary))
            Button { forward = false; run = AdhkarRun(targets: run.targets) } label: { Text("من البداية").frame(maxWidth: .infinity) }
                .buttonStyle(FlatButtonStyle(kind: .outline))
        }
        .padding(24)
        .frame(maxWidth: .infinity)
    }
}

struct FavoriteButton: View {
    @Environment(AppModel.self) private var model
    let id: String

    var body: some View {
        let on = model.adhkar.favorites.contains(id)
        Button { model.updateAdhkar { $0.toggleFavorite(id) } } label: {
            Image(systemName: on ? "heart.fill" : "heart").font(.system(size: 18))
                .foregroundStyle(on ? Theme.alarm : Theme.paperMute)
                .frame(width: 52, height: 44)
        }
        .buttonStyle(PressableStyle())
        .sensoryFeedback(.selection, trigger: on)
        .accessibilityLabel(on ? Text("إزالة من أذكاري") : Text("إضافة إلى أذكاري"))
    }
}
