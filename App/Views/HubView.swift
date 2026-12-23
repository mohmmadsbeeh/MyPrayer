import SwiftUI

/// وجهات صفحة «المزيد». أي منها يمكن تثبيته في شاشة اليوم.
enum HubItem: String, CaseIterable, Identifiable {
    case sunnah, travel, fajr, lock, learn
    case quran, adhkar, qibla, calendar
    case progress, mosque

    enum Group: CaseIterable {
        case prayer, dhikr, progress

        var title: LocalizedStringKey {
            switch self {
            case .prayer: return "الصلاة"
            case .dhikr: return "القرآن والذكر"
            case .progress: return "التقدّم والمسجد"
            }
        }
        var tint: Color {
            switch self {
            case .prayer: return Theme.mint
            case .dhikr: return Theme.azure
            case .progress: return Theme.sand
            }
        }
        var soft: Color {
            switch self {
            case .prayer: return Theme.mintSoft
            case .dhikr: return Theme.azureSoft
            case .progress: return Theme.sandSoft
            }
        }
        var items: [HubItem] { HubItem.allCases.filter { $0.group == self } }
    }

    var id: String { rawValue }

    var group: Group {
        switch self {
        case .sunnah, .travel, .fajr, .lock, .learn: return .prayer
        case .quran, .adhkar, .qibla, .calendar: return .dhikr
        case .progress, .mosque: return .progress
        }
    }

    var title: LocalizedStringKey {
        switch self {
        case .sunnah: return "السنن"
        case .travel: return "وضع السفر"
        case .fajr: return "منبّه الفجر"
        case .lock: return "القفل"
        case .learn: return "تعلّم"
        case .quran: return "القرآن"
        case .adhkar: return "الأذكار"
        case .qibla: return "القبلة"
        case .calendar: return "التقويم"
        case .progress: return "التقدّم"
        case .mosque: return "مسجدي"
        }
    }

    var icon: String {
        switch self {
        case .sunnah: return "moon.fill"
        case .travel: return "airplane"
        case .fajr: return "alarm.fill"
        case .lock: return "lock.fill"
        case .learn: return "lightbulb.fill"
        case .quran: return "book.fill"
        case .adhkar: return "circle.dotted"
        case .qibla: return "location.north.fill"
        case .calendar: return "calendar"
        case .progress: return "chart.bar.fill"
        case .mosque: return "building.columns.fill"
        }
    }

    static let maxPinned = 6
}

extension EnvironmentValues {
    /// الانتقال إلى تبويب آخر من داخل صفحة
    @Entry var switchTab: (AppTab) -> Void = { _ in }
}

/// يفتح وجهة: تبويباً، أو شاشة كاملة (الأذكار)، أو صفحة داخلية
struct HubLink<Label: View>: View {
    @Environment(AppModel.self) private var model
    @Environment(\.switchTab) private var switchTab
    let item: HubItem
    @ViewBuilder var label: Label
    @State private var open = false

    var body: some View {
        switch item {
        case .lock: Button { switchTab(.lock) } label: { label }
        case .progress: Button { switchTab(.progress) } label: { label }
        case .adhkar:
            Button { open = true } label: { label }
                .fullScreenCover(isPresented: $open) {
                    AdhkarView(salah: PrayerTimesService.current(at: Date(), settings: model.settings).map {
                                   model.settings.checkInTarget($0, day: DayKey.of(Date()), log: model.log) ?? $0
                               },
                               day: DayKey.of(Date())) { open = false }
                        .preferredColorScheme(.dark)
                }
        case .sunnah: Button { open = true } label: { label }.sheet(isPresented: $open) { SunnahSheet() }
        case .travel: Button { open = true } label: { label }.sheet(isPresented: $open) { TravelSheet() }
        case .quran: NavigationLink { QuranView() } label: { label }
        case .fajr: NavigationLink { FajrAlarmView() } label: { label }
        case .learn: NavigationLink { LearnView() } label: { label }
        case .qibla: NavigationLink { QiblaView() } label: { label }
        case .calendar: NavigationLink { HijriCalendarView() } label: { label }
        case .mosque: NavigationLink { MosqueView() } label: { label }
        }
    }
}

/// تبويب «المزيد»: كل الأدوات في مربعات، والإعدادات في الترس
struct HubView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    ForEach(HubItem.Group.allCases, id: \.self) { g in
                        VStack(alignment: .leading, spacing: 12) {
                            Text(g.title)
                                .font(.app(size: 19, .semibold))
                                .padding(.horizontal, 4)
                                .accessibilityAddTraits(.isHeader)
                            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())], spacing: 10) {
                                ForEach(g.items) { HubTile(item: $0) }
                            }
                        }
                    }
                    Text("اضغط مطوّلاً على أي مربع لتثبيته في شاشة اليوم.")
                        .font(.app(.footnote))
                        .foregroundStyle(Theme.paperMute)
                        .padding(.horizontal, 4)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .scrollIndicators(.hidden)
            .safeAreaInset(edge: .top, spacing: 0) { topBar }
            .background(Theme.background.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
        }
        .foregroundStyle(Theme.paper)
    }

    private var topBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "moon.stars.fill").font(.system(size: 18)).foregroundStyle(Theme.mint)
            Text("صلاتي").font(.app(size: 20, .bold)).foregroundStyle(.white)
            Spacer()
            NavigationLink { SettingsView() } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 19, weight: .medium))
                    .foregroundStyle(Theme.paper)
                    .frame(width: 44, height: 44)
                    .background(Theme.card, in: Circle())
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel(Text("الإعدادات"))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
        .background(Theme.background.ignoresSafeArea(edges: .top))
    }
}

private struct HubTile: View {
    @Environment(AppModel.self) private var model
    let item: HubItem

    var body: some View {
        let pinned = model.isPinned(item)
        HubLink(item: item) {
            HStack(spacing: 11) {
                Image(systemName: item.icon)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(item.group.tint)
                    .frame(width: 44, height: 44)
                    .background(item.group.soft, in: RoundedRectangle(cornerRadius: 14))
                Text(item.title)
                    .font(.app(size: 17, .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 70)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(Theme.outline, lineWidth: 1))
            .overlay(alignment: .topTrailing) {
                if pinned {
                    Image(systemName: "pin.fill").font(.system(size: 10)).foregroundStyle(Theme.mint).padding(10)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: 20))
        }
        .buttonStyle(PressableStyle())
        .contextMenu {
            Button { model.togglePin(item) } label: {
                Label(pinned ? "إزالة من شاشة اليوم" : "تثبيت في شاشة اليوم", systemImage: pinned ? "pin.slash" : "pin")
            }
            .disabled(!pinned && model.pinned.count >= HubItem.maxPinned)
        }
        .accessibilityHint(pinned ? Text("مثبّت في شاشة اليوم") : Text(verbatim: ""))
    }
}
