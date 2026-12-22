import SwiftUI

/// سماء متحركة تتبع وقت الشمس الحقيقي: شمس بين الشروق والمغرب، قمر ونجوم ليلاً،
/// ومسجد تضيء نوافذه بعد المغرب. الحركة هادئة وتتوقف مع «تقليل الحركة».
struct SkyView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// خط الأفق نسبة لارتفاع الرسم
    var horizon: Double = 0.6
    /// أو: ارتفاع الأرض بالنقاط من الأسفل (يتقدّم على horizon)
    var ground: Double?
    /// المسجد يساراً (مقابل نص محاذى لليمين)
    var mirrored = false
    var mosqueScale: Double = 1

    @State private var clock = SkyClock()

    var body: some View {
        let settings = model.settings
        let still = reduceMotion
        // مع «تقليل الحركة» تتحدّث السماء كل نصف دقيقة فقط، بلا غيوم أو وميض
        TimelineView(.animation(minimumInterval: still ? 30 : 1.0 / 24)) { tl in
            Canvas { ctx, size in
                let state = clock.state(at: tl.date, settings: settings)
                let hy = ground.map { Double(size.height) - $0 } ?? Double(size.height) * horizon
                SkyPainter.draw(&ctx, size: size, state: state, horizonY: hy,
                                time: still ? 0 : tl.date.timeIntervalSinceReferenceDate,
                                mirrored: mirrored, mosqueScale: mosqueScale)
            }
        }
        .accessibilityHidden(true)
    }
}
