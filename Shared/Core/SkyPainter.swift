import SwiftUI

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
}

/// يرسم السماء والأرض والمسجد. يعمل في التطبيق والأدوات (Canvas).
enum SkyPainter {
    private struct Star { let x, y, r, b, f, p: Double }
    private struct Cloud { let x, y, s, v, a: Double }

    private static let field: (stars: [Star], clouds: [Cloud]) = {
        var seed = 7.0
        func rnd() -> Double {
            seed = (seed * 16807).truncatingRemainder(dividingBy: 2147483647)
            return seed / 2147483647
        }
        let stars = (0..<110).map { _ in
            Star(x: rnd(), y: pow(rnd(), 1.4), r: 0.4 + rnd() * 1.1, b: 0.4 + rnd() * 0.6,
                 f: 0.6 + rnd() * 1.8, p: rnd() * 6.3)
        }
        let clouds = (0..<4).map { _ in
            Cloud(x: rnd() * 1.4, y: 0.66 + rnd() * 0.18, s: 0.07 + rnd() * 0.06,
                  v: 0.004 + rnd() * 0.006, a: 0.6 + rnd() * 0.4)
        }
        return (stars, clouds)
    }()

    private static let puffs: [(Double, Double, Double)] = [(0, 0, 1), (0.9, 0.15, 0.75), (-0.85, 0.2, 0.7), (0.35, -0.35, 0.7), (-0.3, -0.25, 0.6)]

    private static let ground = Color(red: 0x14 / 255, green: 0x13 / 255, blue: 0x12 / 255)
    private static let moonColor = SkyRGB(0xF4EFE0)
    private static let lamp = SkyRGB(1, 190 / 255, 110 / 255)

    private static func circle(_ x: Double, _ y: Double, _ r: Double) -> Path {
        Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r))
    }

    /// - horizonY: خط الأفق بالنقاط من الأعلى
    /// - time: ثوانٍ للحركة الهادئة (ثابتة عند «تقليل الحركة»)
    /// - mirrored: المسجد يساراً بدل اليمين
    /// - mosqueScale: حجم المسجد نسبة لعرض الرسم
    static func draw(_ ctx: inout GraphicsContext, size: CGSize, state s: SkyState,
                     horizonY hy: Double, time t: Double, mirrored: Bool = false, mosqueScale: Double = 1) {
        let w = Double(size.width), h = Double(size.height)
        guard w > 0, h > 0 else { return }
        let n = s.night, arc = hy * 0.88

        // التدرّج
        ctx.fill(Path(CGRect(origin: .zero, size: size)),
                 with: .linearGradient(Gradient(stops: [.init(color: s.top.color(), location: 0),
                                                        .init(color: s.mid.color(), location: 0.62),
                                                        .init(color: s.horizon.color(), location: 1)]),
                                       startPoint: .zero, endPoint: CGPoint(x: 0, y: hy)))

        // النجوم
        if n > 0 {
            for st in field.stars {
                let a = n * st.b * (0.6 + 0.4 * sin(t * st.f + st.p))
                ctx.fill(circle(st.x * w, st.y * hy * 0.92, st.r),
                         with: .color(Color(red: 1, green: 250 / 255, blue: 235 / 255, opacity: a)))
            }
        }

        // الشمس
        if let sp = s.sun, sp > -0.15, sp < 1.15 {
            let e = max(0, sin(.pi * sp)), low = 1 - e
            let x = w * (0.1 + 0.8 * sp), y = hy - sin(.pi * sp) * arc, sr = w * 0.05
            let warm = SkyRGB(1, 150 / 255, 80 / 255)
            ctx.fill(Path(CGRect(x: 0, y: 0, width: w, height: hy)),
                     with: .radialGradient(Gradient(colors: [warm.color(0.55 * low * low), warm.color(0)]),
                                           center: CGPoint(x: x, y: hy), startRadius: 0, endRadius: w * 0.95))
            let col = SkyRGB(1, 165 / 255, 90 / 255).mix(SkyRGB(1, 248 / 255, 226 / 255), min(1, e * 1.6))
            let r = sr * (4 + 2 * low)
            ctx.fill(circle(x, y, r),
                     with: .radialGradient(Gradient(colors: [col.color(0.5), col.color(0)]),
                                           center: CGPoint(x: x, y: y), startRadius: sr * 0.6, endRadius: r))
            ctx.fill(circle(x, y, sr), with: .color(col.color()))
        }

        // القمر (هلال)
        if let mp = s.moon, mp >= 0, mp <= 1 {
            let x = w * (0.14 + 0.72 * mp), y = hy - sin(.pi * mp) * arc * 0.8, r = w * 0.042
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
        let ca = 0.38 + 0.28 * (1 - n)
        for k in field.clouds {
            let x = ((k.x + t * k.v).truncatingRemainder(dividingBy: 1.4) - 0.2) * w
            let y = k.y * hy, r = k.s * w
            var p = Path()
            for (dx, dy, rr) in puffs {
                p.addEllipse(in: CGRect(x: x + dx * r - rr * r, y: y + dy * r - rr * r * 0.62,
                                        width: 2 * rr * r, height: 2 * rr * r * 0.62))
            }
            ctx.fill(p, with: .color(cc.color(ca * k.a)))
        }

        // الأرض والمسجد
        var g = ctx
        if mirrored {
            g.translateBy(x: w, y: 0)
            g.scaleBy(x: -1, y: 1)
        }
        var hill = Path()
        hill.move(to: CGPoint(x: 0, y: hy + w * 0.01))
        hill.addQuadCurve(to: CGPoint(x: w * 0.5, y: hy), control: CGPoint(x: w * 0.3, y: hy - w * 0.055))
        hill.addLine(to: CGPoint(x: w, y: hy - w * 0.008))
        hill.addLine(to: CGPoint(x: w, y: h))
        hill.addLine(to: CGPoint(x: 0, y: h))
        hill.closeSubpath()
        g.fill(hill, with: .color(ground))

        // وحدات المسجد: مثبّت على الحافة اليمنى بحجم m
        let m = w * mosqueScale
        func X(_ u: Double) -> Double { w - (1 - u) * m }
        func rect(_ u: Double, _ top: Double, _ wd: Double, _ ht: Double) -> Path {
            Path(CGRect(x: X(u), y: hy - top * m, width: wd * m, height: ht * m))
        }
        var mosque = Path()
        mosque.addPath(rect(0.54, 0.07, 0.24, 0.075))                    // الجسم
        mosque.addPath(circle(X(0.66), hy - 0.07 * m, 0.085 * m))       // القبة
        mosque.addPath(rect(0.657, 0.195, 0.006, 0.045))                 // العمود
        mosque.addPath(circle(X(0.66), hy - 0.198 * m, 0.008 * m))      // الكرة
        mosque.addPath(rect(0.82, 0.3, 0.028, 0.305))                    // المئذنة
        mosque.addPath(rect(0.81, 0.22, 0.048, 0.012))                   // الشرفة
        var cone = Path()
        cone.move(to: CGPoint(x: X(0.818), y: hy - 0.3 * m))
        cone.addLine(to: CGPoint(x: X(0.834), y: hy - 0.365 * m))
        cone.addLine(to: CGPoint(x: X(0.85), y: hy - 0.3 * m))
        cone.closeSubpath()
        mosque.addPath(cone)
        g.fill(mosque, with: .color(ground))

        if s.lit > 0 {
            var windows = Path()
            for u in [0.575, 0.615, 0.69, 0.73] {
                windows.addPath(rect(u, 0.045, 0.014, 0.03))
                windows.addPath(circle(X(u + 0.007), hy - 0.045 * m, 0.007 * m))
            }
            windows.addPath(rect(0.829, 0.27, 0.01, 0.025))
            g.fill(windows, with: .color(lamp.color(0.85 * s.lit)))
        }
    }
}
