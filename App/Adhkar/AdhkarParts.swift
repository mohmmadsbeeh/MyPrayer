import SwiftUI

/// بطاقة بعمودين تفصل خطوط رفيعة بين خاناتها
struct HairGrid<Cell: View>: View {
    let count: Int
    @ViewBuilder let cell: (Int) -> Cell

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(stride(from: 0, to: count, by: 2)), id: \.self) { i in
                if i > 0 { Rectangle().fill(Theme.hairline).frame(height: 1).padding(.horizontal, 16) }
                HStack(spacing: 0) {
                    cell(i).frame(maxWidth: .infinity, maxHeight: .infinity)
                    Rectangle().fill(Theme.hairline).frame(width: 1).padding(.vertical, 9)
                    if i + 1 < count {
                        cell(i + 1).frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        Color.clear.frame(maxWidth: .infinity)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 4)
        .cardSurface()
    }
}

/// خانة أو صف: عنوان، سطر توضيح، عدد، وسهم
struct LinkCell: View {
    let title: String
    var subtitle: String?
    var count: Int?
    var chevron = false

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: title).font(.app(size: 17, .medium)).lineLimit(2).minimumScaleFactor(0.8)
                if let subtitle {
                    Text(verbatim: subtitle).font(.app(size: 13.5)).foregroundStyle(Theme.paperMute).lineLimit(2)
                }
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            if let count { Text(Format.number(count)).font(.app(size: 15)).foregroundStyle(Theme.paperMute) }
            if chevron { Chevron() }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, minHeight: 56, maxHeight: .infinity)
        .contentShape(Rectangle())
    }
}

/// سهم الدخول (يتبع اتجاه اللغة)
struct Chevron: View {
    var body: some View {
        Image(systemName: "chevron.forward").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.paperMute)
    }
}

/// حقل بحث أعلى الصفحة
struct SearchField: View {
    let prompt: LocalizedStringKey
    @Binding var query: String
    @FocusState private var searching: Bool

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").foregroundStyle(Theme.paperMute)
            TextField("", text: $query, prompt: Text(prompt).foregroundStyle(Theme.paperMute))
                .focused($searching)
                .submitLabel(.search)
                .autocorrectionDisabled()
            if !query.isEmpty {
                Button { query = ""; searching = false } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.paperMute).frame(width: 44, height: 44)
                }
                .accessibilityLabel(Text("مسح البحث"))
            }
        }
        .padding(.leading, 14)
        .padding(.trailing, query.isEmpty ? 14 : 0)
        .frame(minHeight: 50)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(searching ? Theme.brand : Theme.outline, lineWidth: 1))
    }
}

struct SectionTitle: View {
    let title: LocalizedStringKey
    init(_ title: LocalizedStringKey) { self.title = title }

    var body: some View {
        Text(title).font(.app(size: 19, .semibold)).padding(.horizontal, 4).accessibilityAddTraits(.isHeader)
    }
}

/// رأس شاشة كاملة فيها خطوات: إغلاق، عنوان، أين وصلت، وشريط تقدّم
struct StepHeader: View {
    let title: String
    let step: Int
    let total: Int
    let close: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            ZStack {
                VStack(spacing: 1) {
                    Text(verbatim: title).font(.app(size: 17, .semibold))
                    Text("\(Format.number(min(step + 1, total))) من \(Format.number(total))")
                        .font(.app(.footnote)).foregroundStyle(Theme.paperMute).monospacedDigit()
                }
                HStack {
                    Button(action: close) {
                        Image(systemName: "xmark").font(.system(size: 16, weight: .semibold)).frame(width: 44, height: 44)
                            .background(Theme.card, in: Circle())
                    }
                    .accessibilityLabel(Text("إغلاق"))
                    Spacer()
                }
            }
            ProgressLine(value: Double(step) / Double(max(1, total))).frame(height: 4)
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }
}

struct ProgressLine: View {
    let value: Double
    var track = Theme.cardAlt

    var body: some View {
        GeometryReader { g in
            Capsule().fill(track)
                .overlay(alignment: .leading) {
                    Capsule().fill(Theme.mint).frame(width: g.size.width * min(1, max(0, value)))
                }
        }
        .animation(.easeOut(duration: 0.25), value: value)
        .accessibilityHidden(true)
    }
}

/// السحب إلى اليمين يجلب التالي (كتقليب صفحة عربية)، وإلى اليسار السابق
struct StepSwipe: ViewModifier {
    let next: () -> Void
    let back: () -> Void

    func body(content: Content) -> some View {
        content.simultaneousGesture(DragGesture(minimumDistance: 30).onEnded { g in
            guard abs(g.translation.width) > 60, abs(g.translation.width) > abs(g.translation.height) * 1.6 else { return }
            let forward = (g.translation.width > 0) == Format.isRTL
            if forward { next() } else { back() }
        })
    }
}

/// حجم نص الأذكار والدروس
struct TextSizeRow: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("حجم النص").font(.app(size: 16, .semibold))
            HStack(spacing: 14) {
                Text(verbatim: "أ").font(.naskh(size: 18))
                Slider(value: Binding(get: { model.adhkar.fontSize }, set: { v in model.updateAdhkar { $0.fontSize = v } }),
                       in: AdhkarState.fontSizes, step: 2)
                    .tint(Theme.brand)
                    .accessibilityLabel(Text("حجم النص"))
                Text(verbatim: "أ").font(.naskh(size: 32))
            }
            Text(verbatim: "سُبْحَانَ اللهِ وَبِحَمْدِهِ").font(.naskh(size: model.adhkar.fontSize))
                .frame(maxWidth: .infinity, minHeight: 64)
        }
        .padding(16)
        .cardSurface()
    }
}

extension View {
    func cardSurface(_ corner: CGFloat = 20) -> some View {
        background(Theme.card, in: RoundedRectangle(cornerRadius: corner))
            .overlay(RoundedRectangle(cornerRadius: corner).stroke(Theme.outline.opacity(0.6), lineWidth: 1))
    }

    /// صفحة داخلية: خلفية داكنة وعنوان صغير
    func innerPage(_ title: String) -> some View {
        scrollIndicators(.hidden)
            .background(Theme.background.ignoresSafeArea())
            .foregroundStyle(Theme.paper)
            .navigationTitle(Text(verbatim: title))
            .navigationBarTitleDisplayMode(.inline)
    }

    /// نافذة سفلية بشكل بقية النوافذ
    func sheetChrome(height: CGFloat) -> some View {
        foregroundStyle(Theme.paper)
            .presentationDetents([.height(height), .large])
            .presentationDragIndicator(.visible)
            .presentationBackground(Theme.background)
            .presentationCornerRadius(28)
    }
}
