import SwiftUI
import UIKit

/// لون بقيم 0...1
struct SkyRGB: Equatable {
    var r: Double, g: Double, b: Double

    init(_ r: Double, _ g: Double, _ b: Double) { self.r = r; self.g = g; self.b = b }
    init(_ hex: UInt32) {
        self.init(Double((hex >> 16) & 0xFF) / 255, Double((hex >> 8) & 0xFF) / 255, Double(hex & 0xFF) / 255)
    }

    func mix(_ o: SkyRGB, _ t: Double) -> SkyRGB {
        SkyRGB(r + (o.r - r) * t, g + (o.g - g) * t, b + (o.b - b) * t)
    }

    func color(_ opacity: Double = 1) -> Color { Color(red: r, green: g, blue: b, opacity: opacity) }
}

/// حالة السماء في لحظة واحدة
struct SkyState: Equatable {
    var top: SkyRGB
    var mid: SkyRGB
    var horizon: SkyRGB
    /// 0 نهار ... 1 ليل (النجوم)
    var night: Double
    /// تقدّم الشمس بين الشروق (0) والمغرب (1)
    var sun: Double?
    /// تقدّم القمر بين المغرب (0) والشروق التالي (1)
    var moon: Double?
    /// إضاءة نوافذ المسجد
    var lit: Double
    /// 1 عند الشروق والمغرب: ضوء دافئ على الأرض
    var warm: Double = 0
}

/// ألوان السماء على مقياس 24 ساعة (نفس إطارات النموذج)
enum SkyPalette {
    static func wrap(_ h: Double) -> Double { ((h.truncatingRemainder(dividingBy: 24)) + 24).truncatingRemainder(dividingBy: 24) }

    /// 1 ليلاً، 0 نهاراً، وتدرّج بين المغرب والعشاء وبين الفجر والشروق
    static func night(_ hour: Double) -> Double {
        let h = wrap(hour)
        if h >= 20.4 || h <= 4.4 { return 1 }
        if h > 19, h < 20.4 { return (h - 19) / 1.4 }
        if h > 4.4, h < 5.9 { return 1 - (h - 4.4) / 1.5 }
        return 0
    }

    /// ضوء الشروق والغروب على المشهد
    static func warm(_ hour: Double) -> Double {
        let h = wrap(hour)
        return min(1, max(0, 1 - abs(h - 18.4) / 1.6) + max(0, 1 - abs(h - 6) / 1.2))
    }

    /// إطارات اللون: [ساعة، أعلى، وسط، أفق]
    static let keys: [(Double, UInt32, UInt32, UInt32)] = [
        (0, 0x050816, 0x0A1030, 0x161C3C),
        (4.6, 0x0A1230, 0x1F2A5A, 0x463C6C),
        (5.5, 0x1C2C5E, 0x6B5B8E, 0xE58E62),
        (6.5, 0x3D6AA8, 0x9FB6D6, 0xF6C08A),
        (9, 0x3F84C6, 0x86BCE6, 0xCFE6F5),
        (13, 0x2C7CC8, 0x6FB2E8, 0xBFE0F6),
        (15.8, 0x3A7FBE, 0x8DBFE2, 0xEFD8A8),
        (17.8, 0x3D5F9A, 0xC08A7A, 0xF3A55C),
        (18.8, 0x2A2F66, 0xA24F6A, 0xF07A45),
        (19.6, 0x141A44, 0x3C2F63, 0x7A4060),
        (20.5, 0x070C24, 0x0F1638, 0x1C2448),
        (24, 0x050816, 0x0A1030, 0x161C3C),
    ]

    static func colors(_ hour: Double) -> [SkyRGB] {
        let h = wrap(hour)
        var i = 0
        while i < keys.count - 2, keys[i + 1].0 < h { i += 1 }
        let a = keys[i], b = keys[i + 1]
        var t = (h - a.0) / (b.0 - a.0)
        t = t * t * (3 - 2 * t)
        return [SkyRGB(a.1).mix(SkyRGB(b.1), t), SkyRGB(a.2).mix(SkyRGB(b.2), t), SkyRGB(a.3).mix(SkyRGB(b.3), t)]
    }
}

extension SkyState {
    /// سماء نموذجية لكل صلاة (حين لا تتوفر الأوقات، مثل شاشة الحجب)
    static func preset(for s: Salah) -> SkyState {
        let p: (hour: Double, sun: Double?, moon: Double?)
        switch s {
        case .fajr: p = (5.2, nil, 0.92)
        case .dhuhr: p = (13, 0.55, nil)
        case .asr: p = (15.8, 0.78, nil)
        case .maghrib: p = (18.7, 1.0, nil)
        case .isha: p = (20.6, nil, 0.25)
        }
        let (hour, sun, moon) = (p.hour, p.sun, p.moon)
        let c = SkyPalette.colors(hour), n = SkyPalette.night(hour)
        return SkyState(top: c[0], mid: c[1], horizon: c[2], night: n, sun: sun, moon: moon,
                        lit: max(n, SkyPalette.night(hour - 0.6) * 0.6), warm: SkyPalette.warm(hour))
    }
}

/// يرسم المشهد كاملاً: سماء الوقت الحالي، جبال، مسجد بعيد، شجرة وعشب.
/// يعمل في التطبيق والأدوات وشاشة الحجب (Canvas).
enum SkyPainter {
    private struct Star { let x, y, r, b, f, p: Double }
    private struct Cloud { let x, y, s, v, a: Double }
    private struct Leaf { let x, y, r: Double }
    private struct Blade { let x, d, h, lean, p: Double; let tone: Int }
    private struct Firefly { let x, y, p, f: Double }
    private typealias Pt = (x: Double, y: Double)

    /// أين النص فوق السماء؟ الشمس والقمر يبتعدان عنه
    enum TextSpot { case none, side, center }

    /// عشوائي ثابت: نفس المشهد في كل مرة
    private struct Dice {
        var seed: Double
        mutating func roll() -> Double {
            seed = (seed * 16807).truncatingRemainder(dividingBy: 2147483647)
            return seed / 2147483647
        }
    }

    private static let stars: [Star] = {
        var d = Dice(seed: 7)
        return (0..<110).map { _ in
            let x = d.roll(), y = pow(d.roll(), 1.4), r = 0.4 + d.roll() * 1.1, b = 0.4 + d.roll() * 0.6
            return Star(x: x, y: y, r: r, b: b, f: 0.6 + d.roll() * 1.8, p: d.roll() * 6.3)
        }
    }()

    private static let clouds: [Cloud] = {
        var d = Dice(seed: 11)
        return (0..<4).map { _ in
            let x = d.roll() * 1.4, y = 0.3 + d.roll() * 0.4, s = 0.05 + d.roll() * 0.05
            return Cloud(x: x, y: y, s: s, v: 0.004 + d.roll() * 0.006, a: 0.5 + d.roll() * 0.4)
        }
    }()

    private static let puffs: [(Double, Double, Double)] = [(0, 0, 1), (0.9, 0.15, 0.75), (-0.85, 0.2, 0.7), (0.35, -0.35, 0.7), (-0.3, -0.25, 0.6)]

    /// كتل أوراق الشجرة (نسبة لارتفاعها، والأصل عند أسفل الجذع)
    private static let lobes: [Leaf] = [
        Leaf(x: 0, y: -0.80, r: 0.15), Leaf(x: -0.15, y: -0.70, r: 0.15), Leaf(x: 0.16, y: -0.71, r: 0.15),
        Leaf(x: -0.27, y: -0.55, r: 0.135), Leaf(x: 0.28, y: -0.56, r: 0.13), Leaf(x: 0, y: -0.60, r: 0.20),
        Leaf(x: -0.13, y: -0.46, r: 0.12), Leaf(x: 0.14, y: -0.46, r: 0.12),
        Leaf(x: -0.35, y: -0.44, r: 0.08), Leaf(x: 0.36, y: -0.45, r: 0.08),
    ]

    private static let leaves: (dark: [Leaf], mid: [Leaf], light: [Leaf]) = {
        var d = Dice(seed: 41)
        var dark: [Leaf] = [], mid: [Leaf] = [], light: [Leaf] = []
        for l in lobes {
            dark.append(l)
            for _ in 0..<26 {
                let a = d.roll() * 6.283, k = l.r * (0.86 + d.roll() * 0.22)
                dark.append(Leaf(x: l.x + cos(a) * k, y: l.y + sin(a) * k * 0.92, r: 0.014 + d.roll() * 0.02))
            }
            for _ in 0..<20 {
                let a = d.roll() * 6.283, k = l.r * d.roll().squareRoot() * 0.95
                mid.append(Leaf(x: l.x + cos(a) * k + 0.02, y: l.y + sin(a) * k * 0.9 - 0.02, r: 0.014 + d.roll() * 0.026))
            }
            for _ in 0..<13 {
                let a = -2.1 + d.roll() * 2.3, k = l.r * (0.35 + d.roll() * 0.6)
                light.append(Leaf(x: l.x + cos(a) * k + 0.02, y: l.y + sin(a) * k * 0.9 - 0.01, r: 0.008 + d.roll() * 0.016))
            }
        }
        return (dark, mid, light)
    }()

    private static let blades: [Blade] = {
        var d = Dice(seed: 97)
        return (0..<230).map { _ in
            let x = d.roll(), depth = d.roll(), h = 0.5 + d.roll() * 0.8, lean = (d.roll() - 0.5) * 0.6, p = d.roll() * 6.3
            let tone = d.roll() < 0.22 ? 2 : (d.roll() < 0.5 ? 1 : 0)
            return Blade(x: x, d: depth, h: h, lean: lean, p: p, tone: tone)
        }
    }()

    private static let fireflies: [Firefly] = {
        var d = Dice(seed: 23)
        return (0..<14).map { _ in
            let x = d.roll(), y = d.roll(), p = d.roll() * 6.3
            return Firefly(x: x, y: y, p: p, f: 0.4 + d.roll() * 0.8)
        }
    }()

    /// نفس خلفية التطبيق: تذوب فيها الأرض
    private static let ground = SkyRGB(0x0C1419)
    private static let moonColor = SkyRGB(0xF4EFE0)
    private static let nightLand = SkyRGB(0x103039)
    private static let sunset = SkyRGB(0.75, 0.42, 0.22)

    private static func circle(_ x: Double, _ y: Double, _ r: Double) -> Path {
        Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r))
    }

    /// - horizonY: خط الأفق بالنقاط من الأعلى
    /// - time: ثوانٍ للحركة الهادئة (ثابتة عند «تقليل الحركة»)
    /// - flip: الشجرة يساراً (مقابل نص محاذى لليمين)
    /// - tree: حجم الشجرة (0 = بلا شجرة)
    /// - text: مكان النص فوق السماء
    /// - shade: تظليل السماء خلف النص
    static func draw(_ ctx: inout GraphicsContext, size: CGSize, state s: SkyState,
                     horizonY hy: Double, time t: Double, flip: Bool = false, tree: Double = 1,
                     text: TextSpot = .none, shade: Double = 0, starSize: Double = 1) {
        let w = Double(size.width), h = Double(size.height)
        guard w > 0, h > 0, hy > 0 else { return }
        // وحدة القياس: المشهد يبقى متناسباً في الشاشة الكاملة وفي شريط الأداة
        let u = min(w, hy * 1.5)

        drawSky(&ctx, w: w, h: h, hy: hy, u: u, s: s, t: t, flip: flip, text: text, shade: shade, starSize: starSize)

        var land = ctx
        if flip {
            land.translateBy(x: w, y: 0)
            land.scaleBy(x: -1, y: 1)
        }
        drawLand(&land, w: w, h: h, base: hy, u: u, s: s, t: t, tree: tree)
        drawLife(&ctx, w: w, base: hy, u: u, s: s, t: t, flip: flip, lower: text == .center ? 0.27 : 0)

        // تذوب الأرض في خلفية التطبيق
        let from = hy + 0.04 * u, to = min(h, hy + 0.2 * u)
        if to > from {
            ctx.fill(Path(CGRect(x: 0, y: from, width: w, height: h - from)),
                     with: .linearGradient(Gradient(colors: [ground.color(0), ground.color(1)]),
                                           startPoint: CGPoint(x: 0, y: from), endPoint: CGPoint(x: 0, y: to)))
        }
    }

    // MARK: السماء

    private static func drawSky(_ ctx: inout GraphicsContext, w: Double, h: Double, hy: Double, u: Double,
                                s: SkyState, t: Double, flip: Bool, text: TextSpot, shade: Double, starSize: Double) {
        let n = s.night, arc = hy * 0.72, rise = hy * 0.96
        /// موضع الشمس أو القمر أفقياً (0 بداية المسار، 1 نهايته) بعيداً عن النص
        func across(_ p: Double) -> Double {
            switch text {
            case .none: return w * (0.1 + 0.8 * p)
            case .side: return w * (flip ? 0.12 + 0.44 * p : 0.44 + 0.44 * p)
            case .center: return w * (flip ? 0.84 : 0.16)
            }
        }

        ctx.fill(Path(CGRect(x: 0, y: 0, width: w, height: h)),
                 with: .linearGradient(Gradient(stops: [.init(color: s.top.color(), location: 0),
                                                        .init(color: s.mid.color(), location: 0.62),
                                                        .init(color: s.horizon.color(), location: 1)]),
                                       startPoint: .zero, endPoint: CGPoint(x: 0, y: hy)))

        if n > 0 {
            for st in stars {
                let a = n * st.b * (0.6 + 0.4 * sin(t * st.f + st.p))
                ctx.fill(circle(st.x * w, st.y * hy * 0.9, st.r * starSize),
                         with: .color(Color(red: 1, green: 250 / 255, blue: 235 / 255, opacity: a)))
            }
        }

        // التظليل قبل الشمس والقمر حتى لا يبهتا
        if shade > 0 {
            let dark = SkyRGB(0x081018)
            let from: CGPoint, to: CGPoint
            switch text {
            case .center: (from, to) = (.zero, CGPoint(x: 0, y: hy))
            case .none, .side: (from, to) = (CGPoint(x: flip ? w : 0, y: 0), CGPoint(x: flip ? 0 : w, y: 0))
            }
            ctx.fill(Path(CGRect(x: 0, y: 0, width: w, height: h)),
                     with: .linearGradient(Gradient(stops: [.init(color: dark.color(shade), location: 0),
                                                            .init(color: dark.color(shade * 0.3), location: 0.6),
                                                            .init(color: dark.color(0), location: 1)]),
                                           startPoint: from, endPoint: to))
        }

        // الشمس
        if let sp = s.sun, sp > -0.15, sp < 1.15 {
            let e = max(0, sin(.pi * sp)), low = 1 - e
            let x = across(sp), y = rise - e * arc, sr = u * 0.06
            let warm = SkyRGB(1, 150 / 255, 80 / 255)
            ctx.fill(Path(CGRect(x: 0, y: 0, width: w, height: hy)),
                     with: .radialGradient(Gradient(colors: [warm.color(0.55 * low * low), warm.color(0)]),
                                           center: CGPoint(x: x, y: hy), startRadius: 0, endRadius: w * 0.95))
            let col = SkyRGB(1, 165 / 255, 90 / 255).mix(SkyRGB(1, 248 / 255, 226 / 255), min(1, e * 1.6))
            let r = sr * (4.5 + 2 * low)
            ctx.fill(circle(x, y, r),
                     with: .radialGradient(Gradient(colors: [col.color(0.55), col.color(0)]),
                                           center: CGPoint(x: x, y: y), startRadius: sr * 0.6, endRadius: r))
            ctx.fill(circle(x, y, sr), with: .color(col.color()))
        }

        // القمر (هلال)، بعيداً عن الشجرة
        if let mp = s.moon, mp >= 0, mp <= 1 {
            let x = text == .side ? w * ((flip ? 0.50 : 0.40) + 0.10 * mp) : across(mp), y = rise - sin(.pi * mp) * arc * 0.85, r = u * 0.055
            let a = min(1, 0.3 + n)
            let glow = SkyRGB(225 / 255, 228 / 255, 1)
            ctx.fill(circle(x, y, r * 5),
                     with: .radialGradient(Gradient(colors: [glow.color(0.2 * a), glow.color(0)]),
                                           center: CGPoint(x: x, y: y), startRadius: r, endRadius: r * 5))
            ctx.drawLayer { l in
                l.opacity = a
                l.fill(circle(x, y, r), with: .color(moonColor.color()))
                l.blendMode = .destinationOut
                l.fill(circle(x + r * 0.48, y - r * 0.22, r * 0.9), with: .color(.black))
            }
        }

        // الغيوم
        let cc = SkyRGB(1, 1, 1).mix(s.horizon, 0.4).mix(SkyRGB(34 / 255, 40 / 255, 70 / 255), n * 0.85)
        let ca = (0.34 + 0.2 * (1 - n)) * (text == .center ? 0.4 : 1)
        for k in clouds {
            let x = ((k.x + t * k.v).truncatingRemainder(dividingBy: 1.4) - 0.2) * w
            let y = k.y * hy, r = k.s * u * 1.1
            var p = Path()
            for (dx, dy, rr) in puffs {
                p.addEllipse(in: CGRect(x: x + dx * r - rr * r, y: y + dy * r - rr * r * 0.5,
                                        width: 2 * rr * r, height: rr * r))
            }
            ctx.fill(p, with: .color(cc.color(ca * k.a)))
        }
    }

    // MARK: الأرض

    /// سلسلة تلال ناعمة من نقاط (x نسبة للعرض، y ارتفاع فوق الأفق بوحدة القياس)
    private static func ridge(_ pts: [Pt], w: Double, h: Double, base: Double, u: Double) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: -2, y: h))
        p.addLine(to: CGPoint(x: -2, y: base - pts[0].y * u))
        for i in 1..<pts.count {
            let a = pts[i - 1], b = pts[i], mx = (a.x + b.x) / 2 * w
            p.addCurve(to: CGPoint(x: b.x * w, y: base - b.y * u),
                       control1: CGPoint(x: mx, y: base - a.y * u), control2: CGPoint(x: mx, y: base - b.y * u))
        }
        p.addLine(to: CGPoint(x: w + 2, y: h))
        p.closeSubpath()
        return p
    }

    private static func drawLand(_ g: inout GraphicsContext, w: Double, h: Double, base: Double, u: Double,
                                 s: SkyState, t: Double, tree: Double) {
        /// لون نهاري ← ضباب الأفق ← ضوء الغروب ← الليل
        func tint(_ day: UInt32, _ haze: Double) -> SkyRGB {
            SkyRGB(day).mix(sunset, s.warm * 0.28).mix(s.horizon, haze).mix(nightLand, s.night * 0.74)
        }
        func hills(_ pts: [Pt], _ c: SkyRGB) {
            g.fill(ridge(pts, w: w, h: h, base: base, u: u), with: .color(c.color()))
        }

        hills([(0, 0.10), (0.16, 0.17), (0.36, 0.09), (0.56, 0.20), (0.78, 0.12), (1.01, 0.21)], tint(0x6E93AE, 0.42))
        hills([(0, 0.05), (0.2, 0.075), (0.42, 0.13), (0.62, 0.07), (0.84, 0.125), (1.01, 0.09)], tint(0x4C7F86, 0.22))
        drawMosque(&g, x: w * 0.40, y: base - 0.052 * u, m: u * 0.62, color: tint(0x2F5A60, 0.10), lit: s.lit)
        hills([(0, 0.03), (0.25, 0.045), (0.5, 0.02), (0.75, 0.055), (1.01, 0.03)], tint(0x3F7F63, 0.10))
        hills([(0, -0.035), (0.3, -0.012), (0.62, -0.03), (0.82, 0.012), (1.01, 0)], tint(0x4E9152, 0.04))

        if tree > 0 {
            drawTree(&g, x: w * 0.80, y: base + 0.035 * u, h: u * 0.62 * tree, sway: sin(t * 0.7) * 0.004,
                     trunk: tint(0x4A3524, 0),
                     tones: [tint(0x215B45, 0.02), tint(0x34795A, 0.03),
                             tint(0x67AE72, 0.05).mix(SkyRGB(1, 0.8, 0.45), s.warm * 0.18 * (1 - s.night))])
        }

        // مرج أمامي
        let meadow = ridge([(0, -0.075), (0.3, -0.05), (0.6, -0.072), (1.01, -0.045)], w: w, h: h, base: base, u: u)
        g.fill(meadow, with: .linearGradient(Gradient(colors: [tint(0x5C9A4E, 0.03).color(), tint(0x2F5F3F, 0).color()]),
                                             startPoint: CGPoint(x: 0, y: base), endPoint: CGPoint(x: 0, y: base + 0.16 * u)))

        // عشب وسنابل تتمايل
        let tones = [tint(0x3B7345, 0), tint(0x79B05A, 0), tint(0xC7A65A, 0)]
        var stems = [Path(), Path(), Path()]
        var ears = Path()
        for b in blades {
            let x = b.x * w, y = base + (0.07 + b.d * 0.09) * u, bh = b.h * 0.055 * u
            let lean = (b.lean + sin(t * 1.1 + b.p) * 0.14) * bh
            stems[b.tone].move(to: CGPoint(x: x, y: y))
            stems[b.tone].addQuadCurve(to: CGPoint(x: x + lean, y: y - bh), control: CGPoint(x: x + lean * 0.3, y: y - bh * 0.6))
            if b.tone == 2 {
                ears.addEllipse(in: CGRect(x: x + lean - u * 0.0035, y: y - bh - u * 0.010, width: u * 0.007, height: u * 0.020))
            }
        }
        let style = StrokeStyle(lineWidth: max(0.8, u * 0.0036), lineCap: .round)
        for i in 0..<3 { g.stroke(stems[i], with: .color(tones[i].color(0.9)), style: style) }
        g.fill(ears, with: .color(tones[2].color()))
    }

    /// مسجد بقبة ومئذنة؛ y أسفل الجدار، m وحدة حجمه
    private static func drawMosque(_ g: inout GraphicsContext, x: Double, y: Double, m: Double, color: SkyRGB, lit: Double) {
        func X(_ a: Double) -> Double { x + (a - 0.7) * m }
        func rect(_ a: Double, _ top: Double, _ wd: Double, _ ht: Double) -> Path {
            Path(CGRect(x: X(a), y: y - top * m, width: wd * m, height: ht * m))
        }
        // كل جزء وحده: الأشكال المتداخلة في مسار واحد قد تلغي بعضها
        var cone = Path()
        cone.move(to: CGPoint(x: X(0.818), y: y - 0.3 * m))
        cone.addLine(to: CGPoint(x: X(0.834), y: y - 0.365 * m))
        cone.addLine(to: CGPoint(x: X(0.85), y: y - 0.3 * m))
        cone.closeSubpath()
        let parts = [
            rect(0.54, 0.07, 0.24, 0.16),                 // الجسم
            circle(X(0.66), y - 0.07 * m, 0.085 * m),     // القبة
            rect(0.657, 0.195, 0.006, 0.045),             // العمود
            circle(X(0.66), y - 0.198 * m, 0.008 * m),    // الكرة
            rect(0.82, 0.3, 0.028, 0.4),                  // المئذنة
            rect(0.81, 0.22, 0.048, 0.012),               // الشرفة
            cone,
        ]
        for p in parts { g.fill(p, with: .color(color.color())) }

        if lit > 0 {
            let lamp = GraphicsContext.Shading.color(SkyRGB(1, 190 / 255, 110 / 255).color(0.9 * lit))
            for a in [0.575, 0.615, 0.69, 0.73] {
                g.fill(rect(a, 0.045, 0.014, 0.03), with: lamp)
                g.fill(circle(X(a + 0.007), y - 0.045 * m, 0.007 * m), with: lamp)
            }
            g.fill(rect(0.829, 0.27, 0.01, 0.025), with: lamp)
        }
    }

    private static func drawTree(_ g: inout GraphicsContext, x: Double, y: Double, h: Double, sway: Double,
                                 trunk: SkyRGB, tones: [SkyRGB]) {
        var body = Path()
        body.move(to: CGPoint(x: x - 0.045 * h, y: y + 0.01 * h))
        body.addQuadCurve(to: CGPoint(x: x - 0.022 * h, y: y - 0.42 * h), control: CGPoint(x: x - 0.02 * h, y: y - 0.1 * h))
        body.addLine(to: CGPoint(x: x + 0.022 * h, y: y - 0.42 * h))
        body.addQuadCurve(to: CGPoint(x: x + 0.05 * h, y: y + 0.01 * h), control: CGPoint(x: x + 0.02 * h, y: y - 0.1 * h))
        body.closeSubpath()
        g.fill(body, with: .color(trunk.color()))

        var branches = Path()
        for (y1, x2, y2) in [(-0.26, -0.2, -0.47), (-0.3, 0.2, -0.5), (-0.36, -0.06, -0.6)] {
            branches.move(to: CGPoint(x: x, y: y + y1 * h))
            branches.addLine(to: CGPoint(x: x + x2 * h, y: y + y2 * h))
        }
        g.stroke(branches, with: .color(trunk.color()), style: StrokeStyle(lineWidth: 0.018 * h, lineCap: .round))

        for (layer, move, tone) in [(leaves.dark, 1.0, tones[0]), (leaves.mid, 1.6, tones[1]), (leaves.light, 2.2, tones[2])] {
            var p = Path()
            for l in layer {
                p.addPath(circle(x + (l.x - sway * move * l.y * 2) * h, y + l.y * h, l.r * h))
            }
            g.fill(p, with: .color(tone.color()))
        }
    }

    // MARK: طيور نهاراً، ويراعات ليلاً

    private static func drawLife(_ g: inout GraphicsContext, w: Double, base: Double, u: Double,
                                 s: SkyState, t: Double, flip: Bool, lower: Double) {
        let n = s.night
        if n < 0.6 {
            var birds = Path()
            for (bx, by, size, p) in [(0.44, 0.40, 1.0, 0.0), (0.52, 0.44, 0.8, 1.7), (0.38, 0.47, 0.65, 3.0)] {
                let x = ((flip ? 1 - bx : bx) + sin(t * 0.12 + p) * 0.03) * w
                let y = (by + lower + sin(t * 0.3 + p) * 0.012) * base
                let q = size * u * 0.034, f = sin(t * 4 + p) * 0.35 + 0.25
                let bend = q * 0.42 * f + q * 0.12
                birds.move(to: CGPoint(x: x - q, y: y - q * f))
                birds.addQuadCurve(to: CGPoint(x: x, y: y), control: CGPoint(x: x - q * 0.35, y: y - bend))
                birds.addQuadCurve(to: CGPoint(x: x + q, y: y - q * f), control: CGPoint(x: x + q * 0.35, y: y - bend))
            }
            g.stroke(birds, with: .color(s.top.mix(SkyRGB(0.05, 0.08, 0.14), 0.75).color(0.8 * (1 - n))),
                     style: StrokeStyle(lineWidth: u * 0.006, lineCap: .round, lineJoin: .round))
        }
        if n > 0.4 {
            for f in fireflies {
                let a = n * max(0, sin(t * f.f + f.p)) * 0.9
                g.fill(circle((f.x + sin(t * 0.2 + f.p) * 0.02) * w, base + (f.y * 0.2 - 0.08) * u, u * 0.005),
                       with: .color(SkyRGB(1, 226 / 255, 140 / 255).color(a)))
            }
        }
    }
}

/// صورة سماء مربّعة بزوايا مدوّرة (مكان الأيقونة في شاشة الحجب)
enum SkyImage {
    struct Tile: View {
        let state: SkyState
        let side: CGFloat

        var body: some View {
            Canvas { ctx, size in
                SkyPainter.draw(&ctx, size: size, state: state, horizonY: Double(size.height) * 0.78, time: 3,
                                tree: 0.9, starSize: 0.8)
            }
            .frame(width: side, height: side)
            .clipShape(RoundedRectangle(cornerRadius: side * 0.225, style: .continuous))
        }
    }

    /// يُرسم على الخيط الرئيسي؛ يعيد nil إن تعذّر
    static func render(_ state: SkyState, side: CGFloat = 180, scale: CGFloat = 2) -> UIImage? {
        let make: () -> UIImage? = {
            MainActor.assumeIsolated {
                let r = ImageRenderer(content: Tile(state: state, side: side))
                r.scale = scale
                r.isOpaque = false
                return r.uiImage
            }
        }
        return Thread.isMainThread ? make() : DispatchQueue.main.sync(execute: make)
    }
}
