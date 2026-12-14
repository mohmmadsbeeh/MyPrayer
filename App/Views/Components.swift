import SwiftUI
import UIKit

/// زر يجب الضغط عليه مطوّلاً (لمنع الفتح بالخطأ)
struct HoldButton: View {
    let title: LocalizedStringKey
    var seconds: Double = 3
    var color: Color = .red
    let action: () -> Void

    @State private var progress: CGFloat = 0

    var body: some View {
        Text(title)
            .font(.app(.subheadline, .semibold))
            .foregroundStyle(color)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(alignment: .leading) {
                GeometryReader { g in
                    Rectangle().fill(color.opacity(0.25)).frame(width: g.size.width * progress)
                }
            }
            .background(color.opacity(0.08))
            .clipShape(Capsule())
            .contentShape(Capsule())
            .onLongPressGesture(minimumDuration: seconds, pressing: { pressing in
                if pressing {
                    withAnimation(.linear(duration: seconds)) { progress = 1 }
                } else {
                    withAnimation(.easeOut(duration: 0.2)) { progress = 0 }
                }
            }, perform: {
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                action()
                progress = 0
            })
            .accessibilityAddTraits(.isButton)
            .accessibilityHint(Text("اضغط مطوّلاً للتأكيد"))
            .accessibilityAction { action() }
    }
}

struct Card<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) { content }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

extension View {
    /// خلفية داكنة موحّدة للقوائم والنماذج
    func themedList() -> some View {
        scrollContentBackground(.hidden)
            .background(Theme.background)
            .listSectionSpacing(18)
            .environment(\.defaultMinListRowHeight, 50)
    }

    /// صفوف القوائم بلون البطاقات بدل الرمادي الافتراضي
    func themedRows() -> some View {
        listRowBackground(Theme.card)
            .listRowSeparatorTint(.white.opacity(0.07))
    }

    /// إظهار/إخفاء تبويب مع الإبقاء على حالته
    func tabPage(_ active: Bool) -> some View {
        opacity(active ? 1 : 0)
            .scaleEffect(active ? 1 : 0.985)
            .allowsHitTesting(active)
            .accessibilityHidden(!active)
    }
}

/// صلاة يريد المستخدم تسجيلها
struct MarkTarget: Identifiable, Equatable {
    let salah: Salah
    let day: String
    /// خرج وقتها
    let isLate: Bool
    var id: String { "\(day)|\(salah.rawValue)" }

    struct Key: Equatable, Hashable {
        let salah: Salah
        let day: String
    }
}

extension View {
    /// نافذة «أين صلّيت؟» مع خيار القضاء
    func markPrayerDialog(_ target: Binding<MarkTarget?>, model: AppModel) -> some View {
        let t = target.wrappedValue
        let title = t.map { String(localized: "صلاة \($0.salah.name(on: DayKey.date($0.day) ?? Date()))") } ?? ""
        return confirmationDialog(title,
                                  isPresented: Binding(get: { target.wrappedValue != nil },
                                                       set: { if !$0 { target.wrappedValue = nil } }),
                                  titleVisibility: .visible,
                                  presenting: t) { t in
            let order: [PrayedWhere] = t.isLate ? [.late, .mosque, .home] : [.mosque, .home, .late]
            ForEach(order, id: \.self) { place in
                Button(place.name) { model.markPrayed(t.salah, day: t.day, at: place) }
            }
            Button("لم أصلِّ", role: .destructive) { model.markMissed(t.salah, day: t.day) }
            Button("إلغاء", role: .cancel) {}
        } message: { t in
            Text(t.isLate ? "خرج وقت هذه الصلاة، هل صلّيتها قضاءً؟" : "أين صلّيت؟")
        }
    }
}

/// شريط يظهر عندما تكون التطبيقات مقفلة الآن
struct ActiveLockBanner: View {
    @Environment(AppModel.self) private var model
    let lock: ActiveLock
    @State private var target: MarkTarget?
    @State private var limitReached = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "lock.fill").font(.app(.title2)).foregroundStyle(Theme.flame).accessibilityHidden(true)
                Text(lock.isTest ? String(localized: "تجربة القفل مفعّلة")
                                 : String(localized: "التطبيقات مقفلة لصلاة \(lock.salah.name(on: DayKey.date(lock.day) ?? Date()))"))
                    .font(.app(.headline))
                    .foregroundStyle(.white)
            }
            Text(lock.isTest ? "افتح أحد التطبيقات المقفلة لترى شاشة القفل." : "صلِّ ثم سجّل صلاتك، وتُفتح التطبيقات.")
                .font(.app(.subheadline))
                .foregroundStyle(.white.opacity(0.8))

            Button {
                if lock.isTest { model.emergencyUnlock() } else { target = model.markTarget(lock.salah, day: lock.day) }
            } label: {
                Text(lock.isTest ? "إنهاء التجربة" : "صلّيت ✓")
                    .font(.app(.headline))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(Theme.warningButton)
                    .foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }

            if !lock.isTest {
                if let left = model.emergencyRemainingToday, left == 0 {
                    Text("استنفدت مرات الفك الطارئ لليوم.")
                        .font(.app(.footnote)).foregroundStyle(.white.opacity(0.8))
                } else {
                    HoldButton(title: "فك طارئ (اضغط مطوّلاً ٣ ثوانٍ)", color: .white) {
                        if !model.emergencyUnlock() { limitReached = true }
                    }
                    if let left = model.emergencyRemainingToday {
                        Text("متبقٍ اليوم: \(left)").font(.app(.caption)).foregroundStyle(.white.opacity(0.7))
                    }
                }
            }
        }
        .padding(18)
        .background(Theme.warningBg)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Theme.warningBorder, lineWidth: 1.5))
        .markPrayerDialog($target, model: model)
        .alert("استنفدت مرات الفك الطارئ لليوم.", isPresented: $limitReached) { Button("حسناً") {} }
    }
}

/// تنبيه عند سحب إذن مدة استخدام الجهاز
struct ScreenTimeRevokedBanner: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("القفل متوقف: سُحب إذن «مدة استخدام الجهاز»", systemImage: "exclamationmark.shield.fill")
                .font(.app(.headline))
            Text("أعد السماح ليعمل قفل التطبيقات وقت الصلاة.").font(.app(.subheadline))
            Button("السماح من جديد") { Task { await model.requestScreenTime() } }
                .buttonStyle(.borderedProminent)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(.white)
        .background(Theme.warningBg)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Theme.warningBorder, lineWidth: 1.5))
    }
}
