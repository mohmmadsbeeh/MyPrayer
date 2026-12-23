import SwiftUI

struct ArcKnob: Identifiable {
    let id: String
    let at: Double
    let icon: String
    let label: String
    var value = ""
    var selected = false
}

struct ArcMark: Hashable {
    let at: Double
    var big = false
}

struct ArcCaption: Hashable {
    let at: Double
    let text: String
}

private let arcHalf = 54.4 * Double.pi / 180

/// قوس بمقابض تُسحب: يوم كامل (السنن) أو أيام السفر. المواضع من 0 إلى 1 باتجاه القراءة.
struct ArcDial<Center: View>: View {
    var knobs: [ArcKnob]
    var marks: [ArcMark] = []
    var captions: [ArcCaption] = []
    var startLabel: String
    var endLabel: String
    /// ألوان المسار على طوله
    var stops: [Gradient.Stop]
    var onDrag: (String, Double) -> Void
    var onEnd: (String) -> Void
    @ViewBuilder var center: Center

    @Environment(\.layoutDirection) private var direction
    @State private var dragging: String?

    fileprivate struct Geometry {
        let size: CGSize
        let flip: Bool
        var chord: Double { size.width * 0.82 }
        var radius: Double { chord / 2 / sin(arcHalf) }
        var top: Double { size.height * 0.31 }
        var middle: CGPoint { CGPoint(x: size.width / 2, y: top + radius) }
        var sagitta: Double { radius * (1 - cos(arcHalf)) }

        /// نقطة على القوس، أو خارجه بمسافة
        func point(_ f: Double, out: Double = 0) -> CGPoint {
            let a = (flip ? 1 - f : f) * 2 * arcHalf - arcHalf
            return CGPoint(x: middle.x + (radius + out) * sin(a), y: middle.y - (radius + out) * cos(a))
        }

        func fraction(at p: CGPoint) -> Double {
            let a = atan2(p.x - middle.x, middle.y - p.y)
            let f = min(1, max(0, (a + arcHalf) / (2 * arcHalf)))
            return flip ? 1 - f : f
        }
    }

    var body: some View {
        GeometryReader { g in
            let geo = Geometry(size: g.size, flip: direction == .rightToLeft)
            ZStack {
                Path { p in
                    p.addLines(stride(from: 0, through: 1, by: 0.02).map { geo.point($0) })
                }
                .stroke(LinearGradient(stops: gradient(geo), startPoint: .leading, endPoint: .trailing),
                        style: StrokeStyle(lineWidth: 13, lineCap: .round, lineJoin: .round))

                ForEach(marks, id: \.self) { m in
                    Circle().fill(.white.opacity(0.9))
                        .frame(width: m.big ? 6 : 4, height: m.big ? 6 : 4)
                        .position(geo.point(m.at))
                }
                ForEach(captions, id: \.self) { c in caption(c, geo) }

                endCaption(startLabel, geo.point(0))
                endCaption(endLabel, geo.point(1))

                center
                    .environment(\.layoutDirection, direction)
                    .frame(maxWidth: geo.chord * 0.72)
                    .position(x: g.size.width / 2, y: geo.top + geo.sagitta * 0.86)
                    .allowsHitTesting(false)

                ForEach(knobs) { k in knob(k, geo) }
            }
            .frame(width: g.size.width, height: g.size.height)
            .coordinateSpace(name: "arc")
        }
        .aspectRatio(2.1, contentMode: .fit)
        // الإحداثيات كلها من اليسار، والقلب للعربية داخل Geometry
        .environment(\.layoutDirection, .leftToRight)
        .background(LinearGradient(colors: [Color(red: 0.07, green: 0.20, blue: 0.21), Color(red: 0.12, green: 0.27, blue: 0.28)],
                                   startPoint: .top, endPoint: .bottom),
                    in: RoundedRectangle(cornerRadius: Theme.cardCorner))
        .overlay(RoundedRectangle(cornerRadius: Theme.cardCorner).stroke(Theme.outline, lineWidth: 1))
        .sensoryFeedback(.selection, trigger: dragging)
    }

    private func gradient(_ geo: Geometry) -> [Gradient.Stop] {
        let w = max(1, geo.size.width)
        return stops
            .map { Gradient.Stop(color: $0.color, location: geo.point($0.location).x / w) }
            .sorted { $0.location < $1.location }
    }

    /// فوق القوس؛ على الجانبين يبتعد النص عنه
    private func caption(_ c: ArcCaption, _ geo: Geometry) -> some View {
        let p = geo.point(c.at, out: 24)
        let side = (p.x - geo.middle.x) / geo.chord
        return Text(c.text)
            .font(.app(.caption, .medium))
            .foregroundStyle(.white.opacity(0.92))
            .fixedSize()
            // إطار بلا حجم: النص يمتد من طرفه القريب من القوس ولا يغيّر حجم الرسم
            .frame(width: 0, height: 0, alignment: side > 0.12 ? .leading : (side < -0.12 ? .trailing : .center))
            .position(p)
    }

    private func endCaption(_ text: String, _ p: CGPoint) -> some View {
        Text(text).font(.app(.caption)).foregroundStyle(.white.opacity(0.75)).fixedSize().position(x: p.x, y: p.y + 22)
    }

    private func knob(_ k: ArcKnob, _ geo: Geometry) -> some View {
        let active = k.selected || dragging == k.id
        return Image(systemName: k.icon)
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(Theme.brandDark)
            .frame(width: 36, height: 36)
            .background(.white, in: Circle())
            .background { Circle().fill(.white.opacity(0.22)).padding(-8).opacity(active ? 1 : 0) }
            .shadow(color: .black.opacity(0.35), radius: 4, y: 2)
            .frame(width: 52, height: 52)
            .contentShape(Circle())
            .position(geo.point(k.at))
            .zIndex(active ? 1 : 0)
            .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named("arc"))
                .onChanged { v in
                    dragging = k.id
                    // لمسة بلا سحب تختار المقبض ولا تحرّكه
                    if hypot(v.translation.width, v.translation.height) > 4 { onDrag(k.id, geo.fraction(at: v.location)) }
                    else { onDrag(k.id, k.at) }
                }
                .onEnded { _ in
                    dragging = nil
                    onEnd(k.id)
                })
            .accessibilityElement()
            .accessibilityLabel(Text(k.label))
            .accessibilityValue(Text(k.value))
            .accessibilityAdjustableAction { d in
                onDrag(k.id, min(1, max(0, k.at + (d == .increment ? 0.02 : -0.02))))
                onEnd(k.id)
            }
    }
}

/// رأس ورقة: عنوان ومفتاح وسطر شرح
struct SheetHeader: View {
    let title: LocalizedStringKey
    let detail: LocalizedStringKey
    @Binding var isOn: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Toggle(isOn: $isOn) { Text(title).font(.app(size: 24, .bold)) }
                .tint(Theme.brandDark)
            Text(detail).font(.app(.callout)).foregroundStyle(Theme.paperMute)
        }
    }
}

/// مربع داخل ورقة: ممتلئ إن كان مفعّلاً، وإطار فقط إن كان مطفأ
struct SheetTile<Content: View>: View {
    let icon: String
    let title: String
    let on: Bool
    let tap: () -> Void
    @ViewBuilder var content: Content

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(on ? Theme.mint : Theme.paperMute)
                .frame(width: 34, height: 34)
                .background(on ? Theme.mintSoft : Theme.cardAlt, in: Circle())
            VStack(alignment: .leading, spacing: 5) {
                Text(title)
                    .font(.app(size: 16, .semibold))
                    .foregroundStyle(on ? Theme.paper : Theme.paperMute)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if on { content }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, minHeight: 80)
        .background(on ? Theme.cardAlt : .clear, in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Theme.outline, lineWidth: 1))
        .contentShape(RoundedRectangle(cornerRadius: 18))
        .onTapGesture(perform: tap)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }
}

/// كبسولة قيمة داخل مربع
struct ValuePill: View {
    let text: String

    var body: some View {
        HStack(spacing: 5) {
            Text(text).monospacedDigit()
            Image(systemName: "chevron.down").font(.system(size: 10, weight: .semibold))
        }
        .font(.app(.callout, .medium))
        .foregroundStyle(Theme.mint)
        .lineLimit(1)
        .padding(.horizontal, 10)
        .frame(minHeight: 30)
        .background(Theme.mintSoft, in: Capsule())
    }
}
