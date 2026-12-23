import SwiftUI

/// ورقة وضع السفر: حتى متى، وهل نجمع
struct TravelSheet: View {
    @Environment(AppModel.self) private var model
    /// آخر موضع على القوس = بلا نهاية
    private static let steps = 14
    @State private var draft: Int?

    private var today: String { DayKey.of(Date()) }
    private var active: Bool { model.settings.isTraveling(today) }

    private func date(_ step: Int) -> Date { DayKey.calendar.date(byAdding: .day, value: step, to: Date()) ?? Date() }

    /// موضع النهاية المحفوظة
    private var saved: Int {
        guard let until = model.settings.travel.until, let end = DayKey.date(until) else { return Self.steps }
        let days = DayKey.calendar.dateComponents([.day], from: DayKey.calendar.startOfDay(for: Date()), to: end).day ?? 0
        return min(max(days, 0), Self.steps - 1)
    }

    private var step: Int { draft ?? (active ? saved : 1) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                SheetHeader(title: "وضع السفر", detail: "القصر والجمع في السفر.", isOn: Binding(get: { active }, set: { set(on: $0) }))
                Group {
                    dial
                    HStack(spacing: 10) {
                        jamTile("الظهر والعصر", \.dhuhrAsr)
                        jamTile("المغرب والعشاء", \.maghribIsha)
                    }
                }
                .opacity(active ? 1 : 0.45)
                .disabled(!active)
                Text("الظهر والعصر والعشاء ركعتان. مع الجمع يصير قفل واحد للصلاتين، وتسجيل واحد يسجّلهما معاً. شروط القصر والجمع ومدّتهما تختلف بين المذاهب.")
                    .font(.app(.footnote))
                    .foregroundStyle(Theme.paperMute)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 16)
            .padding(.top, 26)
            .padding(.bottom, 20)
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        .foregroundStyle(Theme.paper)
        .presentationDetents([.height(480), .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Theme.background)
        .presentationCornerRadius(28)
    }

    private func set(on: Bool) {
        model.update { s in
            s.travel.on = on
            if on {
                s.travel.start = today
                s.travel.until = DayKey.of(date(1))
            }
        }
    }

    private var dial: some View {
        let n = Double(Self.steps)
        let at = Double(step) / n
        let rest = Color.white.opacity(0.24)
        return ArcDial(
            knobs: [.init(id: "until", at: at, icon: "calendar", label: String(localized: "نهاية السفر"),
                          value: step == Self.steps ? String(localized: "بلا نهاية") : Format.gregorian(date(step)), selected: true)],
            marks: (1..<Self.steps).filter { $0 != step }.map { .init(at: Double($0) / n, big: $0 == 7) },
            captions: [.init(at: 0.5, text: String(localized: "أسبوع"))],
            startLabel: String(localized: "اليوم"), endLabel: String(localized: "بلا نهاية"),
            stops: [.init(color: Theme.mint, location: 0), .init(color: Theme.mint, location: at),
                    .init(color: rest, location: min(1, at + 0.001)), .init(color: rest, location: 1)],
            onDrag: { _, f in draft = Int((f * n).rounded()) },
            onEnd: { _ in
                guard let d = draft else { return }
                let until = d == Self.steps ? nil : DayKey.of(date(d))
                if until != model.settings.travel.until { model.update { $0.travel.until = until } }
                draft = nil
            }
        ) {
            VStack(spacing: 0) {
                if step == Self.steps {
                    Text("بلا نهاية").font(.app(size: 28, .bold)).foregroundStyle(.white)
                } else {
                    Text("حتى").font(.app(.callout)).foregroundStyle(.white.opacity(0.85))
                    Text(Format.shortDate(date(step))).font(.app(size: 25, .bold)).foregroundStyle(.white)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.6)
        }
        .sensoryFeedback(.selection, trigger: step)
    }

    private func jamTile(_ title: LocalizedStringResource, _ key: WritableKeyPath<Travel, Jam>) -> some View {
        let jam = model.settings.travel[keyPath: key]
        return Menu {
            Picker(String(localized: title), selection: Binding(get: { jam }, set: { v in model.update { $0.travel[keyPath: key] = v } })) {
                ForEach(Jam.allCases) { Text($0.title).tag($0) }
            }
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.app(size: 16, .semibold)).foregroundStyle(Theme.paper).lineLimit(1).minimumScaleFactor(0.7)
                ValuePill(text: jam.title)
            }
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, minHeight: 80, alignment: .leading)
            .background(jam == .none ? .clear : Theme.cardAlt, in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(Theme.outline, lineWidth: 1))
            .contentShape(RoundedRectangle(cornerRadius: 18))
        }
    }
}
