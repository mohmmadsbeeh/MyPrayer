import SwiftUI

/// السلسلة كبيرة مع شعلة: عند فتح التطبيق تشتعل الشعلة ويعدّ الرقم حتى السلسلة الحالية
struct StreakHero: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let count: Int

    @State private var shown = 0
    @State private var lit = false
    @State private var burst = false
    /// مرة عند كل فتح للتطبيق، لا عند كل تبديل تبويب
    private static var introPending = true

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Text(Format.number(shown))
                    .font(.app(size: 64, .bold))
                    .monospacedDigit()
                    .contentTransition(.numericText(value: Double(shown)))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                FlameView(alive: count > 0)
                    .frame(width: 50, height: 58)
                    .scaleEffect(lit ? 1 : 0.2, anchor: .bottom)
                    .opacity(lit ? 1 : 0)
                    .background {
                        // ومضة تتوسّع مرة واحدة خلف الشعلة
                        Circle()
                            .fill(RadialGradient(colors: [Theme.flameLight.opacity(0.75), Theme.flame.opacity(0)],
                                                 center: .center, startRadius: 2, endRadius: 60))
                            .frame(width: 120, height: 120)
                            .scaleEffect(burst ? 1.5 : 0.2)
                            .opacity(burst || !lit ? 0 : 1)
                    }
            }
            .frame(height: 72)
            Text(count > 0 ? "صلاة متتالية في وقتها" : "ابدأ سلسلتك بصلاتك القادمة")
                .font(.app(.callout, .medium))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("السلسلة: \(count) صلاة في وقتها"))
        .onAppear { Self.introPending ? play() : settle() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { Self.introPending = true }
            if phase == .active, Self.introPending { play() }
        }
        .onChange(of: count) { old, new in
            withAnimation(.easeOut(duration: 0.4)) { shown = new }
            if new > old { ignite() }
        }
    }

    private func settle() {
        shown = count
        lit = true
        burst = true
    }

    private func play() {
        Self.introPending = false
        guard !reduceMotion else { return settle() }
        shown = 0
        withAnimation(.easeOut(duration: 0.8).delay(0.15)) { shown = count }
        ignite(delay: 0.15)
    }

    private func ignite(delay: Double = 0) {
        guard !reduceMotion else { return settle() }
        lit = false
        burst = false
        withAnimation(.spring(response: 0.45, dampingFraction: 0.5).delay(delay)) { lit = true }
        withAnimation(.easeOut(duration: 0.9).delay(delay + 0.1)) { burst = true }
    }
}

/// شعلة بطبقتين تتمايلان بإيقاعين مختلفين؛ رمادية عندما تكون السلسلة صفراً
struct FlameView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var alive = true
    @State private var outer = false
    @State private var inner = false

    var body: some View {
        ZStack {
            FlameShape(sway: outer ? 1 : -1)
                .fill(LinearGradient(colors: alive ? [Theme.flameTop, Theme.flame] : [Theme.ring, Theme.outline],
                                     startPoint: .top, endPoint: .bottom))
            FlameCore(sway: inner ? 1 : -1)
                .fill(LinearGradient(colors: alive ? [Theme.flameLight, Theme.gold] : [Theme.paperMute, Theme.ring],
                                     startPoint: .top, endPoint: .bottom))
        }
        .onAppear {
            guard alive, !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 0.85).repeatForever(autoreverses: true)) { outer = true }
            withAnimation(.easeInOut(duration: 0.55).repeatForever(autoreverses: true)) { inner = true }
        }
        .accessibilityHidden(true)
    }
}

/// مرسومة على لوحة 100×116؛ رأس الشعلة وحده يتمايل
private struct FlameShape: Shape {
    var sway: CGFloat
    var animatableData: CGFloat {
        get { sway }
        set { sway = newValue }
    }

    func path(in r: CGRect) -> Path {
        func p(_ x: CGFloat, _ y: CGFloat, _ k: CGFloat = 0) -> CGPoint {
            CGPoint(x: r.minX + (x + sway * k) / 100 * r.width, y: r.minY + (y - sway * k * 0.4) / 116 * r.height)
        }
        var s = Path()
        s.move(to: p(56, 4, 4))
        s.addCurve(to: p(90, 70), control1: p(60, 24, 3), control2: p(88, 38, 1))
        s.addCurve(to: p(50, 114), control1: p(91, 97), control2: p(73, 114))
        s.addCurve(to: p(10, 72), control1: p(27, 114), control2: p(9, 97))
        s.addCurve(to: p(26, 36, -2), control1: p(11, 56), control2: p(20, 46, -1))
        s.addCurve(to: p(38, 50), control1: p(29, 44, -1), control2: p(33, 48))
        s.addCurve(to: p(56, 4, 4), control1: p(34, 32, 1), control2: p(42, 12, 3))
        s.closeSubpath()
        return s
    }
}

private struct FlameCore: Shape {
    var sway: CGFloat
    var animatableData: CGFloat {
        get { sway }
        set { sway = newValue }
    }

    func path(in r: CGRect) -> Path {
        func p(_ x: CGFloat, _ y: CGFloat, _ k: CGFloat = 0) -> CGPoint {
            CGPoint(x: r.minX + (x + sway * k) / 100 * r.width, y: r.minY + (y - sway * k * 0.6) / 116 * r.height)
        }
        var s = Path()
        s.move(to: p(54, 54, 3))
        s.addCurve(to: p(71, 88), control1: p(57, 66, 2), control2: p(71, 72))
        s.addCurve(to: p(50, 109), control1: p(71, 101), control2: p(62, 109))
        s.addCurve(to: p(29, 89), control1: p(38, 109), control2: p(29, 101))
        s.addCurve(to: p(38, 69, -1), control1: p(29, 80), control2: p(34, 75))
        s.addCurve(to: p(45, 76), control1: p(40, 73), control2: p(42, 75))
        s.addCurve(to: p(54, 54, 3), control1: p(43, 67, 1), control2: p(47, 59, 2))
        s.closeSubpath()
        return s
    }
}
