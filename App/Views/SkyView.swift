import SwiftUI

/// مشهد متحرك يتبع وقت الشمس الحقيقي: شمس بين الشروق والمغرب، قمر ونجوم ليلاً،
/// شجرة وعشب ومسجد بعيد تضيء نوافذه بعد المغرب. الحركة هادئة وتتوقف مع «تقليل الحركة».
struct SkyView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var direction

    /// خط الأفق نسبة لارتفاع الرسم
    var horizon: Double = 0.6
    /// أو: ارتفاع الأرض بالنقاط من الأسفل (يتقدّم على horizon)
    var ground: Double?
    var tree: Double = 1
    var text: SkyPainter.TextSpot = .none
    /// تظليل خلف النص
    var shade: Double = 0

    @State private var clock = SkyClock()

    var body: some View {
        let settings = model.settings
        let still = reduceMotion, flip = direction == .rightToLeft
        // مع «تقليل الحركة» تتحدّث السماء كل نصف دقيقة فقط، بلا غيوم أو وميض
        TimelineView(.animation(minimumInterval: still ? 30 : 1.0 / 20)) { tl in
            Canvas(rendersAsynchronously: true) { ctx, size in
                let state = clock.state(at: tl.date, settings: settings)
                let hy = ground.map { Double(size.height) - $0 } ?? Double(size.height) * horizon
                SkyPainter.draw(&ctx, size: size, state: state, horizonY: hy,
                                time: still ? 3 : tl.date.timeIntervalSinceReferenceDate,
                                flip: flip, tree: tree, text: text, shade: shade)
            }
        }
        .accessibilityHidden(true)
    }
}
