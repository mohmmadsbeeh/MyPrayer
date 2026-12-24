import SwiftUI

struct LessonTarget: Identifiable, Equatable {
    let salah: Salah
    /// خطوة من البحث؛ وإلا يكمل من حيث توقف
    var step: Int?
    var id: String { "\(salah.rawValue)|\(step ?? -1)" }
}

/// درس صلاة: خطوة في كل شاشة، برسم الوضعية وما يُقال فيها
struct LessonView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let target: LessonTarget
    private let lesson: PrayerLesson
    /// فارغ قبل أن يُقرأ التقدّم المحفوظ
    @State private var index: Int?
    @State private var forward = true

    init(target: LessonTarget) {
        self.target = target
        lesson = PrayerLesson.of(target.salah)
        _index = State(initialValue: target.step)
    }

    /// درس اكتمل يبدأ من أوله
    private var saved: Int {
        let at = model.adhkar.lessons[lesson.key] ?? 0
        return at < lesson.steps.count ? at : 0
    }
    private var at: Int { index ?? saved }

    var body: some View {
        VStack(spacing: 0) {
            StepHeader(title: String(localized: "صلاة \(target.salah.name)"), step: at, total: lesson.steps.count) { dismiss() }
            if at < lesson.steps.count { page(lesson.steps[at]) } else { ending }
        }
        .foregroundStyle(Theme.paper)
        .background(Theme.background.ignoresSafeArea())
        .sensoryFeedback(.selection, trigger: at)
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }

    private func page(_ step: PrayerLesson.Step) -> some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 14) {
                    Artwork(drawing: step.pose.art)
                        .frame(maxWidth: 300)
                        .padding(.vertical, 6)
                        .frame(maxWidth: .infinity)
                        .cardSurface(Theme.cardCorner)
                    Text(verbatim: place(step)).font(.app(size: 14, .medium)).foregroundStyle(Theme.mint)
                        .padding(.horizontal, 14).padding(.vertical, 5)
                        .background(Theme.mintSoft, in: Capsule())
                    Text(verbatim: step.title).font(.app(size: 25, .bold)).multilineTextAlignment(.center).accessibilityAddTraits(.isHeader)
                    Text(verbatim: step.detail).font(.app(size: 17)).foregroundStyle(Theme.paper.opacity(0.88))
                        .lineSpacing(5).multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                    if !step.say.isEmpty {
                        DhikrText(parts: step.say, size: model.adhkar.fontSize + 2, alignment: .center)
                            .foregroundStyle(Theme.flameLight)
                            .frame(maxWidth: .infinity)
                            .padding(18)
                            .cardSurface(18)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
            .id(at)
            .transition(reduceMotion ? .opacity : .push(from: forward ? .trailing : .leading))
            HStack(spacing: 10) {
                if at > 0 {
                    Button { move(false) } label: { Text("السابق").frame(maxWidth: 110) }.buttonStyle(FlatButtonStyle(kind: .outline))
                }
                Button { move(true) } label: { Text(at + 1 < lesson.steps.count ? "التالي" : "إنهاء").frame(maxWidth: .infinity) }
                    .buttonStyle(FlatButtonStyle(kind: .primary))
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 8)
        }
        .clipped()
        .modifier(StepSwipe(next: { move(true) }, back: { move(false) }))
    }

    private func place(_ step: PrayerLesson.Step) -> String {
        if step.rakah > 0 {
            return String(localized: "الركعة \(Format.number(step.rakah)) من \(Format.number(PrayerLesson.rakahs(target.salah)))")
        }
        return at == 0 ? String(localized: "قبل الصلاة") : String(localized: "آخر الصلاة")
    }

    private func move(_ next: Bool) {
        let to = min(lesson.steps.count, max(0, at + (next ? 1 : -1)))
        guard to != at else { return }
        forward = next
        withAnimation(.easeOut(duration: 0.28)) { index = to }
        model.updateAdhkar { $0.lessons[lesson.key] = to }
    }

    private var ending: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "checkmark").font(.system(size: 34, weight: .bold)).foregroundStyle(Theme.mint)
                .frame(width: 92, height: 92).background(Theme.mintSoft, in: Circle())
            Text("أكملت صلاة \(target.salah.name)").font(.app(size: 25, .bold)).multilineTextAlignment(.center)
            Text("المصدر: \(PrayerLesson.source). بعض التفاصيل تختلف بين المذاهب.")
                .font(.app(.footnote)).foregroundStyle(Theme.paperMute).multilineTextAlignment(.center).lineSpacing(4)
            Spacer()
            Button { dismiss() } label: { Text("الحمد لله").frame(maxWidth: .infinity) }.buttonStyle(FlatButtonStyle(kind: .primary))
            Button { forward = false; index = 0 } label: { Text("أعد الدرس").frame(maxWidth: .infinity) }.buttonStyle(FlatButtonStyle(kind: .outline))
        }
        .padding(24)
        .frame(maxWidth: .infinity)
    }
}

/// تدريب على الحفظ: سطر سطر، مع التلاوة للسور، ووضع يخفي النص ليختبر نفسه
struct TrainingView: View {
    @Environment(AppModel.self) private var model
    let training: Training
    @State private var testing: Bool
    @State private var revealed: Set<Int> = []
    private let player = QuranPlayer.shared

    init(training: Training, testing: Bool = false) {
        self.training = training
        _testing = State(initialValue: testing)
    }

    /// التشهد ثم الصلاة الإبراهيمية، بنفس نص مكتبة الأذكار (h69 وh70)
    static let tashahhud: [[String]] = [
        ["التَّحِيَّاتُ لِلَّهِ، وَالصَّلَواتُ، وَالطَّيِّباتُ،",
         "السَّلاَمُ عَلَيْكَ أَيُّهَا النَّبِيُّ وَرَحْمَةُ اللَّهِ وَبَرَكَاتُهُ،",
         "السَّلاَمُ عَلَيْنَا وَعَلَى عِبَادِ اللَّهِ الصَّالِحِينَ.",
         "أَشْهَدُ أَنْ لاَ إِلَهَ إِلاَّ اللَّهُ",
         "وَأَشْهَدُ أَنَّ مُحَمَّداً عَبْدُهُ وَرَسولُهُ"],
        ["اللَّهُمَّ صَلِّ عَلَى مُحَمَّدٍ، وَعَلَى آلِ مُحَمَّدٍ،",
         "كَمَا صَلَّيتَ عَلَى إِبْرَاهِيمَ، وَعَلَى آلِ إِبْرَاهِيمَ،",
         "إِنَّكَ حَمِيدٌ مَجِيدٌ،",
         "اللَّهُمَّ بَارِكْ عَلَى مُحَمَّدٍ وَعَلَى آلِ مُحَمَّدٍ،",
         "كَمَا بَارَكْتَ عَلَى إِبْرَاهِيمَ وَعَلَى آلِ إِبْرَاهِيمَ،",
         "إِنَّكَ حَمِيدٌ مَجِيدٌ"],
    ]

    private struct Line: Identifiable {
        let id: Int
        let part: DhikrItem.Part
        /// رقم الآية في المصحف
        var ayah: Int?
        var header: String?
    }

    private var lines: [Line] {
        switch training {
        case .sura(let n):
            let s = Quran.shared.suras[n - 1]
            return (1...s.count).map { Line(id: $0, part: .quran(sura: n, ayahs: $0...$0), ayah: s.start + $0 - 1) }
        case .tashahhud:
            var id = 0
            return zip(["التشهّد", "الصلاة على النبي ﷺ"], Self.tashahhud).flatMap { title, texts in
                texts.enumerated().map { i, t in
                    id += 1
                    return Line(id: id, part: .text(t), header: i == 0 ? title : nil)
                }
            }
        }
    }

    private var sura: Surah? { if case .sura(let n) = training { return Quran.shared.suras[n - 1] } else { return nil } }
    /// القارئ المختار إن سجّل السورة
    private var reciter: Reciter {
        let mine = Reciter(rawValue: model.quran.reciter) ?? .luhaidan
        return sura.map { mine.has($0.id) } ?? true ? mine : .luhaidan
    }
    /// السورة تُتلى الآن من هذه الصفحة أو غيرها
    private var isPlaying: Bool { player.isPlaying && sura.map { s in player.ayah.map { s.range.contains($0) } ?? false } ?? false }

    var body: some View {
        let done = model.adhkar.lessons[training.key] != nil
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                if let s = sura, let b = Quran.shared.basmala(s.start) {
                    Text(verbatim: b).font(.custom("AmiriQuran-Regular", size: model.adhkar.fontSize)).foregroundStyle(Theme.mint)
                        .frame(maxWidth: .infinity).padding(.vertical, 4)
                }
                ForEach(lines) { row($0) }
                Text(testing ? "اقرأ من حفظك، ثم اضغط السطر لتتأكد." : (sura == nil ? "المصدر: البخاري 831 و3370 · مسلم 402 و406" : "اضغط أي آية لتسمعها."))
                    .font(.app(.footnote)).foregroundStyle(Theme.paperMute).padding(.horizontal, 4)
                if let e = player.error, sura != nil { Text(verbatim: e).font(.app(.footnote)).foregroundStyle(Theme.alarm).padding(.horizontal, 4) }
                Button { model.updateAdhkar { $0.lessons[training.key] = done ? nil : 1 } } label: {
                    Label(done ? "حفظتها" : "علّمها كمحفوظة", systemImage: done ? "checkmark.circle.fill" : "circle").frame(maxWidth: .infinity)
                }
                .buttonStyle(FlatButtonStyle(kind: .outline))
                .foregroundStyle(done ? Theme.mint : Theme.paper)
                .padding(.top, 6)
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 24)
        }
        .innerPage(training.title)
        .safeAreaInset(edge: .bottom, spacing: 0) { bar }
        .sensoryFeedback(.selection, trigger: testing)
    }

    private func row(_ l: Line) -> some View {
        let hidden = testing && !revealed.contains(l.id)
        let now = l.ayah != nil && player.ayah == l.ayah
        return VStack(alignment: .leading, spacing: 10) {
            if let h = l.header { Text(verbatim: h).font(.app(size: 19, .semibold)).padding(.horizontal, 4).padding(.top, 8) }
            Button { tap(l) } label: {
                HStack(alignment: .center, spacing: 12) {
                    Text(Format.number(l.id)).font(.app(size: 14, .semibold)).foregroundStyle(Theme.mint)
                        .frame(width: 30, height: 30).background(Theme.mintSoft, in: Circle())
                    DhikrText(parts: [l.part], size: model.adhkar.fontSize + 1)
                        .foregroundStyle(now ? Theme.mint : Theme.paper)
                        .blur(radius: hidden ? 9 : 0)
                        .opacity(hidden ? 0.55 : 1)
                        .accessibilityHidden(hidden)
                    Spacer(minLength: 0)
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .cardSurface(18)
                .overlay(RoundedRectangle(cornerRadius: 18).stroke(now ? Theme.mint.opacity(0.7) : .clear, lineWidth: 1.5))
                .contentShape(RoundedRectangle(cornerRadius: 18))
            }
            .buttonStyle(PressableStyle())
            .animation(.easeOut(duration: 0.2), value: hidden)
        }
    }

    private func tap(_ l: Line) {
        if testing {
            if revealed.remove(l.id) == nil { revealed.insert(l.id) }
        } else if let a = l.ayah {
            player.play(from: a, reciter: reciter, single: true)
        }
    }

    private var bar: some View {
        HStack(spacing: 10) {
            if let s = sura {
                Button {
                    if isPlaying { player.pause() }
                    else if let a = player.ayah, s.range.contains(a) { player.resume() }
                    else { player.play(from: s.start, reciter: reciter, single: true) }
                } label: {
                    Label(isPlaying ? "إيقاف مؤقت" : "استمع", systemImage: isPlaying ? "pause.fill" : "play.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(FlatButtonStyle(kind: .primary))
            }
            Button { testing.toggle(); revealed = [] } label: {
                Label(testing ? "أظهر النص" : "اختبر حفظك", systemImage: testing ? "eye" : "eye.slash").frame(maxWidth: .infinity)
            }
            .buttonStyle(FlatButtonStyle(kind: sura == nil ? .primary : .outline))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Theme.background)
    }
}
