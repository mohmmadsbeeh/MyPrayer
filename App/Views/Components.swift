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
