import SwiftUI
import UIKit

/// صفحة الأذكار: اسم الصلاة وحالتها، الذكر بخط النسخ، وسبحة تضيء حبّة مع كل ضغطة.
/// اضغط في أي مكان للعدّ. اختيارية، ولا تؤثر على السلسلة.
struct AdhkarView: View {
    @Environment(AppModel.self) private var model
    /// الصلاة المعروضة في الأعلى (nil قبل الفجر)
    let salah: Salah?
    let day: String
    let done: () -> Void

    @State private var adhkar: AdhkarCount
    @State private var taps = 0
    @State private var completions = 0
    @State private var target: MarkTarget?
    @State private var confirmMissed = false

    init(salah: Salah?, day: String, adhkar: AdhkarCount = AdhkarCount(), done: @escaping () -> Void) {
        self.salah = salah
        self.day = day
        self.done = done
        _adhkar = State(initialValue: adhkar)
    }

    private var arabicUI: Bool { Format.isRTL }
    private var name: String? { salah.map { $0.name(on: DayKey.date(day) ?? Date()) } }

    /// الصلاة ما زالت بلا تسجيل
    private var pending: Salah? {
        guard let salah, model.prayed(salah, day: day) == nil, !model.isMissed(salah, day: day) else { return nil }
        return salah
    }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            header.padding(.top, 10)
            dhikr
            BeadRing(adhkar: adhkar)
                .frame(maxWidth: 270, maxHeight: 270)
                .padding(.vertical, 8)
                .accessibilityElement()
                .accessibilityLabel(Text(adhkar.finished ? String(localized: "تقبّل الله") : (arabicUI ? adhkar.current.short : adhkar.current.latin)))
                .accessibilityValue(Text("\(adhkar.count) / \(adhkar.current.count)"))
                .accessibilityAddTraits(.isButton)
                .accessibilityAction(.default, tap)
            Spacer(minLength: 0)
            names
            hint
            Spacer(minLength: 0)
            buttons
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(Theme.paper)
        .background { backdrop }
        .contentShape(Rectangle())
        .onTapGesture(perform: tap)
        .sensoryFeedback(.impact(weight: .light), trigger: taps)
        .sensoryFeedback(.success, trigger: completions)
        .sheet(item: $target) { CheckInSheet(target: $0) }
        .confirmationDialog("تأكيد: فاتتك صلاة \(name ?? "")؟", isPresented: $confirmMissed, titleVisibility: .visible) {
            Button("فاتتني", role: .destructive) {
                if let salah = pending { model.markMissed(salah, day: day) }
            }
            Button("إلغاء", role: .cancel) {}
        } message: {
            Text("السلسلة بترجع للصفر.")
        }
    }

    // MARK: الأعلى

    private var topBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "moon.stars.fill").font(.system(size: 18)).foregroundStyle(Theme.mint)
            Text("صلاتي").font(.app(size: 18, .bold)).foregroundStyle(.white)
        }
        .frame(maxWidth: .infinity, minHeight: 44)
        .overlay(alignment: .leading) {
            Button(action: done) {
                Image(systemName: "xmark")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.paperMute)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel(Text("إغلاق"))
        }
        .padding(.horizontal, 8)
    }

    private var header: some View {
        VStack(spacing: 0) {
            Text(name ?? String(localized: "الأذكار")).font(.app(size: 36, .bold)).foregroundStyle(.white)
            status.font(.app(.callout)).foregroundStyle(Theme.mint)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .padding(.horizontal, 20)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var status: some View {
        let now = Date()
        if let s = pending, let end = LockScheduler.prayerEnd(s, day: day, settings: model.settings) {
            if end > now {
                HStack(spacing: 5) {
                    Text("باقي")
                    Text(timerInterval: now...end, countsDown: true).monospacedDigit()
                    Text("حتى خروج الوقت")
                }
            } else {
                Text("خرج وقتها")
            }
        } else {
            Text("أذكار بعد الصلاة")
        }
    }

    // MARK: الذكر

    private var dhikr: some View {
        let d = adhkar.current
        let long = d.arabic.count > 40
        return VStack(spacing: 2) {
            Text(adhkar.finished ? "تَقَبَّلَ اللهُ" : d.arabic)
                .font(.naskh(size: long && !adhkar.finished ? 25 : 48))
                .foregroundStyle(.white)
            if !arabicUI, !adhkar.finished {
                Text(d.latin).font(.app(long ? .footnote : .title3)).foregroundStyle(Theme.flameLight)
            }
        }
        .multilineTextAlignment(.center)
        .minimumScaleFactor(0.6)
        .padding(.horizontal, 24)
        .frame(height: arabicUI ? 108 : 132)
        .id(adhkar.finished ? -1 : adhkar.index)
        .transition(.opacity)
        .accessibilityHidden(true)
    }

    // MARK: صف الأذكار

    private var names: some View {
        ViewThatFits(in: .horizontal) {
            nameRow(spacing: 14)
            nameRow(spacing: 8)
            ScrollView(.horizontal) { nameRow(spacing: 14) }.scrollIndicators(.hidden)
        }
        .padding(.horizontal, 12)
    }

    private func nameRow(spacing: CGFloat) -> some View {
        HStack(spacing: spacing) {
            ForEach(adhkar.items.indices, id: \.self) { i in
                let on = !adhkar.finished && i == adhkar.index
                Button { withAnimation(.easeOut(duration: 0.2)) { adhkar.select(i) } } label: {
                    HStack(spacing: 3) {
                        if adhkar.isComplete(i) {
                            Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).foregroundStyle(Theme.mint)
                        }
                        Text(arabicUI ? adhkar.items[i].short : adhkar.items[i].latinShort)
                            .font(.app(.footnote, on ? .bold : .regular))
                            .foregroundStyle(on ? Theme.flameLight : Theme.paperMute)
                    }
                    .fixedSize()
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressableStyle())
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }

    private var hint: some View {
        VStack(spacing: 0) {
            Text("اضغط في أي مكان للعدّ")
                .font(.app(.callout))
                .opacity(adhkar.finished ? 0 : 1)
            Button { withAnimation(.easeOut(duration: 0.25)) { adhkar.reset() } } label: {
                Label("إعادة العدّ", systemImage: "arrow.counterclockwise")
                    .font(.app(.callout, .medium))
                    .foregroundStyle(Theme.mint)
                    .padding(.horizontal, 16)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressableStyle())
        }
    }

    // MARK: الأزرار

    /// صلاة بلا تسجيل: «صلّيت» (ومعها «فاتتني» بعد خروج الوقت). غير ذلك: «تمّ».
    /// بعد التسجيل يأخذ شريط «تراجع» مكان الأزرار 5 ثوانٍ.
    private var buttons: some View {
        VStack(spacing: 10) {
            if model.undo != nil {
                UndoBar().frame(minHeight: 54)
            } else if let s = pending {
                let t = model.markTarget(s, day: day)
                Button { target = t } label: { Text("صلّيت").frame(maxWidth: .infinity) }
                    .buttonStyle(PageButtonStyle(fill: Theme.brandDark, text: .white))
                if t.isLate {
                    Button { confirmMissed = true } label: { Text("فاتتني").frame(maxWidth: .infinity) }
                        .buttonStyle(PageButtonStyle(fill: Theme.mintSoft, text: Theme.mint))
                }
            } else {
                Button(action: done) { Text("تمّ").frame(maxWidth: .infinity) }
                    .buttonStyle(PageButtonStyle(fill: Theme.brandDark, text: .white))
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 8)
        .padding(.bottom, 14)
    }

    /// ليل أخضر يغمق نحو الأسفل
    private var backdrop: some View {
        ZStack {
            Theme.background
            RadialGradient(colors: [Theme.brandDark.opacity(0.55), .clear],
                           center: UnitPoint(x: 0.5, y: 0.12), startRadius: 0, endRadius: 520)
        }
        .ignoresSafeArea()
    }

    // MARK: العدّ

    private func tap() {
        guard !adhkar.finished else { return }
        taps += 1
        var completed = false
        withAnimation(.easeOut(duration: 0.18)) { completed = adhkar.tap() }
        guard completed else { return }
        completions += 1
        // الحبّات كلها مضيئة لحظة، ثم الذكر التالي
        let i = adhkar.index
        Task {
            try? await Task.sleep(for: .milliseconds(650))
            guard adhkar.index == i else { return }
            withAnimation(.easeInOut(duration: 0.3)) { adhkar.advance() }
        }
    }
}

// MARK: - السبحة

/// حبّة لكل عدّة، تمتلئ مع عقارب الساعة من الأعلى، والحبّة الحالية ذهبية
private struct BeadRing: View {
    let adhkar: AdhkarCount

    var body: some View {
        let total = adhkar.current.count
        GeometryReader { g in
            let side = min(g.size.width, g.size.height)
            let bead = side * (total > 10 ? 0.074 : 0.11)
            let radius = (side - side * 0.11) / 2
            let center = CGPoint(x: g.size.width / 2, y: g.size.height / 2)
            ZStack {
                Circle()
                    .stroke(Theme.brandMid.opacity(0.55), lineWidth: 1.5)
                    .frame(width: radius * 2, height: radius * 2)
                    .position(center)
                ForEach(0..<total, id: \.self) { i in
                    let a = Double(i) / Double(total) * 2 * .pi - .pi / 2
                    Bead(state: state(i), size: bead)
                        .position(x: center.x + radius * cos(a), y: center.y + radius * sin(a))
                }
                label(side: side).position(center)
            }
        }
        .aspectRatio(1, contentMode: .fit)
        // الدوران مع عقارب الساعة في كل اللغات
        .environment(\.layoutDirection, .leftToRight)
    }

    private func state(_ i: Int) -> Bead.State {
        if adhkar.finished || adhkar.isComplete(adhkar.index) { return .lit }
        if i == adhkar.count - 1 { return .current }
        return i < adhkar.count ? .lit : .off
    }

    @ViewBuilder
    private func label(side: CGFloat) -> some View {
        if adhkar.finished {
            Image(systemName: "checkmark").font(.system(size: side * 0.24, weight: .bold)).foregroundStyle(Theme.mint)
        } else {
            VStack(spacing: -side * 0.03) {
                Text("\(adhkar.count)")
                    .font(.app(size: side * 0.3, .bold))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .contentTransition(.numericText(value: Double(adhkar.count)))
                Text("/ \(adhkar.current.count)")
                    .font(.app(size: side * 0.085))
                    .foregroundStyle(Theme.paperMute)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .frame(maxWidth: side * 0.66)
        }
    }
}

private struct Bead: View {
    enum State { case off, lit, current }
    let state: State
    let size: CGFloat

    var body: some View {
        ZStack {
            ball(light: Color(red: 0.27, green: 0.42, blue: 0.43), dark: Color(red: 0.15, green: 0.27, blue: 0.29))
            ball(light: Color(red: 0.75, green: 0.96, blue: 0.90), dark: Color(red: 0.36, green: 0.70, blue: 0.61))
                .opacity(state == .lit ? 1 : 0)
            ball(light: Color(red: 1, green: 0.94, blue: 0.74), dark: Color(red: 0.85, green: 0.68, blue: 0.36))
                .opacity(state == .current ? 1 : 0)
        }
        .frame(width: size, height: size)
        .overlay {
            Circle()
                .stroke(Theme.flameLight.opacity(0.65), lineWidth: 1.5)
                .padding(-size * 0.22)
                .opacity(state == .current ? 1 : 0)
        }
    }

    private func ball(light: Color, dark: Color) -> some View {
        Circle().fill(RadialGradient(colors: [light, dark], center: UnitPoint(x: 0.36, y: 0.3),
                                     startRadius: 0, endRadius: size * 0.75))
    }
}

private struct PageButtonStyle: ButtonStyle {
    let fill: Color
    let text: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.app(.body, .semibold))
            .foregroundStyle(text)
            .frame(minHeight: 54)
            .background(fill, in: RoundedRectangle(cornerRadius: 18))
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}
