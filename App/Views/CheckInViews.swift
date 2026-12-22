import SwiftUI
import UIKit

// MARK: - شاشة وقت الصلاة (مع قفل قائم)

/// تظهر مباشرة عند فتح التطبيق وفيه قفل: «صلّيت» / «ذكّرني لاحقاً» / «تخطٍّ طارئ»،
/// ثم أذكار ما بعد الصلاة (اختيارية).
struct PrayerTimeScreen: View {
    @Environment(AppModel.self) private var model
    let lock: ActiveLock
    let close: () -> Void

    private enum Step { case actions, confirmSkip, adhkar }
    @State private var step: Step = .actions
    @State private var inMosque = false

    /// الحالة الحية للقفل (قد يتغيّر بالمهلة أو من الإضافات)
    private var current: ActiveLock { model.activeLock ?? lock }
    private var name: String { lock.salah.name(on: DayKey.date(lock.day) ?? Date()) }

    var body: some View {
        ZStack {
            Theme.charcoal.ignoresSafeArea()
            if step == .adhkar {
                AdhkarCounter(done: close)
                    .transition(.opacity)
            } else {
                VStack(spacing: 0) {
                    sky
                    actions
                }
                .transition(.opacity)
            }
        }
        .overlay(alignment: .bottom) { UndoBar().padding(.bottom, 24) }
        .animation(.easeOut(duration: 0.2), value: step)
        .foregroundStyle(Theme.paper)
        .preferredColorScheme(.dark)
        .onChange(of: model.activeLock) { _, new in
            switch step {
            case .adhkar:
                // «تراجع» أعاد القفل
                if new != nil { step = .actions }
            case .actions, .confirmSkip:
                // انتهى القفل من مكان آخر (خروج الوقت، تسجيل خارجي)
                if new == nil { close() }
            }
        }
    }

    // MARK: السماء والعنوان

    private var sky: some View {
        ZStack(alignment: .top) {
            LinearGradient(colors: Theme.sky(lock.salah), startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea(edges: .top)
            VStack(spacing: 6) {
                Text(lock.isTest ? "تجربة القفل" : "مقفل بواسطة صلاتي")
                    .font(.app(.footnote, .medium))
                    .opacity(0.85)
                Text(name)
                    .font(.app(size: 46, .bold))
                Text("حان وقت صلاة \(name)")
                    .font(.app(.callout))
                    .opacity(0.92)
                countdown
                    .padding(.top, 14)
            }
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(0.3), radius: 12, y: 1)
            .padding(.top, 36)
            .padding(.horizontal, 24)
        }
        .frame(maxHeight: .infinity)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var countdown: some View {
        let now = Date()
        if let until = current.snoozedUntil, until > now {
            VStack(spacing: 0) {
                Text(timerInterval: now...until, countsDown: true)
                    .font(.app(size: 32, .semibold)).monospacedDigit()
                Text("القفل يرجع بعدها").font(.app(.subheadline)).opacity(0.9)
            }
        } else if !lock.isTest, let end = LockScheduler.prayerEnd(lock.salah, day: lock.day, settings: model.settings), end > now {
            VStack(spacing: 0) {
                Text(timerInterval: now...end, countsDown: true)
                    .font(.app(size: 32, .semibold)).monospacedDigit()
                Text("باقي حتى خروج الوقت").font(.app(.subheadline)).opacity(0.9)
            }
        }
    }

    // MARK: الأزرار

    @ViewBuilder
    private var actions: some View {
        VStack(spacing: 10) {
            if step == .confirmSkip {
                confirmSkip
            } else {
                Button(action: prayed) {
                    Text("صلّيت").frame(maxWidth: .infinity)
                }
                .buttonStyle(FlatButtonStyle(kind: .primary))

                if current.isSnoozed {
                    Button(action: close) { Text("متابعة").frame(maxWidth: .infinity) }
                        .buttonStyle(FlatButtonStyle(kind: .outline))
                } else {
                    Button(action: snooze) {
                        Text("ذكّرني لاحقاً · \(model.settings.snoozeMinutes) د").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(FlatButtonStyle(kind: .outline))
                }

                HStack {
                    if !lock.isTest {
                        Button { inMosque.toggle() } label: {
                            Label("في المسجد", systemImage: inMosque ? "checkmark" : "building.columns")
                                .font(.app(.footnote, .medium))
                                .padding(.horizontal, 12)
                                .frame(minHeight: 36)
                                .background(inMosque ? Theme.mosqueGreen : .clear,
                                            in: RoundedRectangle(cornerRadius: Theme.corner))
                                .overlay(RoundedRectangle(cornerRadius: Theme.corner)
                                    .stroke(inMosque ? Theme.mosqueGreen : Theme.outline, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(inMosque ? .isSelected : [])
                    }
                    Spacer()
                    if !lock.isTest {
                        Button("تخطٍّ طارئ") { step = .confirmSkip }
                            .font(.app(.footnote))
                            .foregroundStyle(Theme.paperMute)
                            .underline()
                            .frame(minHeight: 44)
                    }
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 18)
        .padding(.bottom, 12)
    }

    @ViewBuilder
    private var confirmSkip: some View {
        let left = model.emergencyRemainingToday
        VStack(alignment: .leading, spacing: 12) {
            if let left, left == 0 {
                Text("استنفدت مرات التخطي الطارئ لليوم.")
                    .font(.app(.callout, .medium))
                Button { step = .actions } label: { Text("رجوع").frame(maxWidth: .infinity) }
                    .buttonStyle(FlatButtonStyle(kind: .outline))
            } else {
                Text("إذا تخطّيت، ما رح يرجع القفل لصلاة \(name).")
                    .font(.app(.callout, .medium))
                if let left {
                    Text("متبقٍ اليوم: \(left)").font(.app(.footnote)).foregroundStyle(Theme.paperMute)
                }
                Button(action: skip) { Text("تخطٍّ").frame(maxWidth: .infinity) }
                    .buttonStyle(FlatButtonStyle(kind: .danger))
                Button { step = .actions } label: { Text("رجوع").frame(maxWidth: .infinity) }
                    .buttonStyle(FlatButtonStyle(kind: .outline))
            }
        }
        .padding(14)
        .overlay(RoundedRectangle(cornerRadius: Theme.corner).stroke(Theme.alarm.opacity(0.7), lineWidth: 1))
    }

    private func prayed() {
        if lock.isTest {
            model.emergencyUnlock()
            close()
            return
        }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        model.markPrayed(lock.salah, day: lock.day, at: inMosque ? .mosque : .home)
        step = .adhkar
    }

    private func snooze() {
        model.snooze()
        close()
    }

    private func skip() {
        if model.emergencyUnlock() { close() } else { step = .confirmSkip }
    }
}

// MARK: - أذكار ما بعد الصلاة

/// عدّاد كبير في الوسط: اضغط في أي مكان للعدّ. اختيارية، ولا تؤثر على السلسلة.
struct AdhkarCounter: View {
    let done: () -> Void

    struct Dhikr {
        let arabic: String
        let latin: String
        let count: Int
    }

    static let items: [Dhikr] = [
        .init(arabic: "أستغفر الله", latin: "Astaghfirullah", count: 3),
        .init(arabic: "سبحان الله", latin: "SubhanAllah", count: 33),
        .init(arabic: "الحمد لله", latin: "Alhamdulillah", count: 33),
        .init(arabic: "الله أكبر", latin: "Allahu Akbar", count: 33),
        .init(arabic: "لا إله إلا الله وحده لا شريك له، له الملك وله الحمد وهو على كل شيء قدير",
              latin: "La ilaha illallahu wahdahu la sharika lah, lahul-mulku wa lahul-hamd, wa huwa 'ala kulli shay'in qadir",
              count: 1),
    ]

    /// النص العربي في الواجهة العربية فقط، والنقحرة في غيرها
    private var arabicUI: Bool { Bundle.main.preferredLocalizations.first?.hasPrefix("ar") ?? true }

    @State private var index = 0
    @State private var count = 0
    @State private var taps = 0

    private var finished: Bool { index >= Self.items.count }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("أذكار بعد الصلاة").font(.app(.footnote, .medium)).foregroundStyle(Theme.paperMute)
                Spacer()
                Button(finished ? "تمّ" : "تخطٍّ", action: done)
                    .font(.app(.callout, .semibold))
                    .frame(minWidth: 44, minHeight: 44)
            }
            .padding(.horizontal, 20)

            Spacer()

            if finished {
                Text("تقبّل الله")
                    .font(.app(size: 34, .bold))
            } else {
                let d = Self.items[index]
                Text(arabicUI ? d.arabic : d.latin)
                    .font(.app(size: d.count == 1 ? 22 : 34, .bold))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 28)
                    .frame(minHeight: 120)
                Text("\(count)")
                    .font(.app(size: 88, .semibold))
                    .monospacedDigit()
                    .contentTransition(.numericText(value: Double(count)))
                Text("من \(d.count)")
                    .font(.app(.callout))
                    .foregroundStyle(Theme.paperMute)
            }

            Spacer()

            HStack(spacing: 6) {
                ForEach(Self.items.indices, id: \.self) { i in
                    Rectangle()
                        .fill(i < index ? Theme.mosqueGreen : (i == index ? Theme.paper : Theme.hairline))
                        .frame(height: 3)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, finished ? 28 : 12)

            if finished {
                Button(action: done) { Text("تمّ").frame(maxWidth: .infinity) }
                    .buttonStyle(FlatButtonStyle(kind: .primary))
                    .padding(.horizontal, 20)
                    .padding(.bottom, 20)
            } else {
                Text("اضغط في أي مكان للعدّ")
                    .font(.app(.footnote))
                    .foregroundStyle(Theme.paperMute)
                    .padding(.bottom, 24)
            }
        }
        .foregroundStyle(Theme.paper)
        .contentShape(Rectangle())
        .onTapGesture(perform: tap)
        .sensoryFeedback(.impact(weight: .light), trigger: taps)
        .accessibilityAction(named: Text("عدّ"), tap)
    }

    private func tap() {
        guard !finished else { return }
        taps += 1
        withAnimation(.easeOut(duration: 0.15)) {
            count += 1
            if count >= Self.items[index].count {
                index += 1
                count = 0
            }
        }
    }
}

// MARK: - نافذة التسجيل (بلا قفل)

/// ورقة سفلية: صلّيت في الوقت / صلّيت قضاءً / فاتتني / إلغاء، مع «في المسجد»
struct CheckInSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let target: MarkTarget
    @State private var inMosque = false

    private var date: Date { DayKey.date(target.day) ?? Date() }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                Text("صلاة \(target.salah.name(on: date))").font(.app(.title2, .bold))
                Text(target.isLate ? String(localized: "خرج وقتها") : Format.gregorian(date))
                    .font(.app(.subheadline))
                    .foregroundStyle(Theme.paperMute)
            }
            .padding(.bottom, 14)

            if !target.isLate {
                row("صلّيت في الوقت") { log(inMosque ? .mosque : .home) }
            }
            row("صلّيت قضاءً") { log(.late) }
            row("فاتتني", color: Theme.alarm) {
                model.markMissed(target.salah, day: target.day)
                dismiss()
            }

            HStack {
                if !target.isLate {
                    Button { inMosque.toggle() } label: {
                        Label("في المسجد", systemImage: inMosque ? "checkmark" : "building.columns")
                            .font(.app(.footnote, .medium))
                            .padding(.horizontal, 12)
                            .frame(minHeight: 36)
                            .background(inMosque ? Theme.mosqueGreen : .clear,
                                        in: RoundedRectangle(cornerRadius: Theme.corner))
                            .overlay(RoundedRectangle(cornerRadius: Theme.corner)
                                .stroke(inMosque ? Theme.mosqueGreen : Theme.outline, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(inMosque ? .isSelected : [])
                }
                Spacer()
                Button("إلغاء") { dismiss() }
                    .font(.app(.callout))
                    .foregroundStyle(Theme.paperMute)
                    .frame(minHeight: 44)
            }
            .padding(.top, 14)
        }
        .padding(20)
        .foregroundStyle(Theme.paper)
        .presentationDetents([.height(target.isLate ? 260 : 320)])
        .presentationBackground(Theme.charcoal)
        .presentationCornerRadius(12)
    }

    private func log(_ place: PrayedWhere) {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        model.markPrayed(target.salah, day: target.day, at: place)
        dismiss()
    }

    private func row(_ title: LocalizedStringKey, color: Color = Theme.paper, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title).font(.app(.body, .medium)).foregroundStyle(color)
                Spacer()
            }
            .frame(minHeight: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .overlay(alignment: .top) { Rectangle().fill(Theme.hairline).frame(height: 1) }
    }
}

// MARK: - «تم التسجيل · تراجع»

/// شريط يظهر 5 ثوانٍ بعد كل تسجيل؛ بعدها يصبح التسجيل نهائياً
struct UndoBar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let u = model.undo {
            HStack(spacing: 16) {
                Text("تم التسجيل").font(.app(.callout, .medium))
                Button("تراجع") { model.undoLast() }
                    .font(.app(.callout, .semibold))
                    .foregroundStyle(Theme.mosqueGreenLight)
                    .frame(minHeight: 44)
            }
            .padding(.horizontal, 18)
            .background(Color(white: 0.16), in: RoundedRectangle(cornerRadius: Theme.corner))
            .overlay(RoundedRectangle(cornerRadius: Theme.corner).stroke(Theme.outline, lineWidth: 1))
            .foregroundStyle(Theme.paper)
            .transition(.opacity)
            .task(id: u.id) {
                try? await Task.sleep(for: .seconds(5))
                if model.undo?.id == u.id { model.undo = nil }
            }
        }
    }
}

// MARK: - أزرار مسطّحة

struct FlatButtonStyle: ButtonStyle {
    enum Kind { case primary, outline, danger }
    let kind: Kind

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.app(.body, kind == .outline ? .medium : .bold))
            .foregroundStyle(kind == .primary ? Theme.charcoal : (kind == .danger ? .white : Theme.paper))
            .frame(minHeight: kind == .primary ? 52 : 46)
            .background {
                switch kind {
                case .primary: RoundedRectangle(cornerRadius: Theme.corner).fill(Theme.paper)
                case .danger: RoundedRectangle(cornerRadius: Theme.corner).fill(Theme.alarm)
                case .outline: RoundedRectangle(cornerRadius: Theme.corner).stroke(Theme.outline, lineWidth: 1)
                }
            }
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}
