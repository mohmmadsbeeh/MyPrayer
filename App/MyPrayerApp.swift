import BackgroundTasks
import SwiftUI
import UIKit
import UserNotifications
import WidgetKit

extension Notification.Name {
    static let prayerLoggedExternally = Notification.Name("prayerLoggedExternally")
    static let checkInRequested = Notification.Name("checkInRequested")
}

/// طلب فتح نافذة التسجيل من إشعار أو أداة (يبقى محفوظاً إن وصل قبل أن تجهز الواجهة)
enum PendingCheckIn {
    static var value: MarkTarget.Key?

    static func set(_ s: Salah, day: String) {
        value = .init(salah: s, day: day)
        NotificationCenter.default.post(name: .checkInRequested, object: nil)
    }

    static func take() -> MarkTarget.Key? {
        defer { value = nil }
        return value
    }

    /// myprayer://checkin?salah=asr&day=2026-12-22
    static func handle(_ url: URL) {
        guard url.scheme == "myprayer", url.host == "checkin",
              let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems,
              let raw = items.first(where: { $0.name == "salah" })?.value, let s = Salah(rawValue: raw),
              let day = items.first(where: { $0.name == "day" })?.value else { return }
        set(s, day: day)
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    static let refreshID = "com.myprayer.app.refresh"

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        NotificationScheduler.registerCategories()
        BGTaskScheduler.shared.register(forTaskWithIdentifier: Self.refreshID, using: nil) { task in
            guard let task = task as? BGAppRefreshTask else { return }
            Self.handleRefresh(task)
        }
        Self.scheduleRefresh()
        return true
    }

    /// تجديد التنبيهات في الخلفية حتى لو لم يُفتح التطبيق (iOS يحدد التوقيت الفعلي)
    static func scheduleRefresh() {
        let req = BGAppRefreshTaskRequest(identifier: refreshID)
        req.earliestBeginDate = Date(timeIntervalSinceNow: 6 * 3600)
        try? BGTaskScheduler.shared.submit(req)
    }

    private static func handleRefresh(_ task: BGAppRefreshTask) {
        scheduleRefresh()
        LockScheduler.reschedule()
        NotificationScheduler.reschedule {
            WidgetCenter.shared.reloadAllTimelines()
            task.setTaskCompleted(success: true)
        }
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        // احتياط زر الـ Shield لا حاجة له والتطبيق مفتوح
        if notification.request.identifier == NotificationScheduler.shieldCheckInID {
            completionHandler([])
            return
        }
        completionHandler([.banner, .sound, .list])
    }

    /// الضغط على إشعار صلاة أو على «صلّيت»: يفتح نافذة التسجيل
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let info = response.notification.request.content.userInfo
        if [NotificationScheduler.actionPrayed, UNNotificationDefaultActionIdentifier].contains(response.actionIdentifier),
           let raw = info["salah"] as? String, let s = Salah(rawValue: raw), let day = info["day"] as? String {
            PendingCheckIn.set(s, day: day)
        }
        completionHandler()
    }
}

@main
struct MyPrayerApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var model = AppModel()
    @State private var location = LocationProvider()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .environment(location)
                .tint(Theme.brand)
                .onAppear {
                    location.onUpdate = { loc in Task { await model.setLocation(loc) } }
                    SyncService.start { model.reloadFromStore() }
                    model.refresh()
                }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active {
                        model.reloadFromStore()
                        UNUserNotificationCenter.current()
                            .removeDeliveredNotifications(withIdentifiers: [NotificationScheduler.shieldCheckInID])
                        if let k = PendingCheckIn.take() { model.requestCheckIn(k.salah, day: k.day) }
                        if model.settings.hasLocation, !model.settings.manualLocation { location.request() }
                    } else if phase == .background {
                        AppDelegate.scheduleRefresh()
                    }
                }
                .onReceive(NotificationCenter.default.publisher(for: .prayerLoggedExternally)) { _ in
                    model.reloadFromStore()
                }
                .onReceive(NotificationCenter.default.publisher(for: .checkInRequested)) { _ in
                    if let k = PendingCheckIn.take() { model.requestCheckIn(k.salah, day: k.day) }
                }
                .onOpenURL { PendingCheckIn.handle($0) }
        }
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var model
    /// شاشة وقت الصلاة المعروضة الآن
    @State private var lockScreen: LockPresentation?
    /// أُغلقت الشاشة أثناء هذه المهلة فلا نعيد فتحها حتى يعود القفل
    @State private var dismissedSnooze: Date?

    struct LockPresentation: Identifiable {
        let lock: ActiveLock
        var id: String { "\(lock.day)|\(lock.salah.rawValue)" }
    }

    var body: some View {
        @Bindable var model = model
        Group {
            if model.settings.onboarded {
                MainTabs()
            } else {
                OnboardingView()
            }
        }
        .preferredColorScheme(.dark)
        .tint(Theme.brand)
        .font(.app())
        .sheet(item: $model.milestone) { m in
            MilestoneView(milestone: m)
                .presentationDetents([.medium])
        }
        .sheet(item: $model.checkInRequest) { t in CheckInSheet(target: t) }
        // مع قفل قائم: شاشة وقت الصلاة مباشرة، بلا شريط
        .fullScreenCover(item: $lockScreen) { p in
            PrayerTimeScreen(lock: p.lock) {
                if let until = model.activeLock?.snoozedUntil { dismissedSnooze = until }
                lockScreen = nil
            }
        }
        .onChange(of: model.activeLock, initial: true) { _, lock in present(lock) }
        .onChange(of: model.settings.onboarded) { _, _ in present(model.activeLock) }
    }

    private func present(_ lock: ActiveLock?) {
        guard model.settings.onboarded, let lock, lockScreen == nil else { return }
        if let until = lock.snoozedUntil, until == dismissedSnooze { return }
        lockScreen = LockPresentation(lock: lock)
    }
}

enum AppTab: CaseIterable, Hashable {
    case today, progress, lock, settings

    var title: LocalizedStringKey {
        switch self {
        case .today: return "اليوم"
        case .progress: return "التقدّم"
        case .lock: return "القفل"
        case .settings: return "الإعدادات"
        }
    }

    var icon: String {
        switch self {
        case .today: return "house.fill"
        case .progress: return "chart.bar.fill"
        case .lock: return "lock.fill"
        case .settings: return "gearshape.fill"
        }
    }
}

struct MainTabs: View {
    @State private var tab: AppTab = .today

    init() {
        let n = UINavigationBarAppearance()
        n.configureWithOpaqueBackground()
        n.backgroundColor = Theme.uiBackground
        n.shadowColor = .clear
        n.titleTextAttributes = [.foregroundColor: UIColor.white, .font: AppFont.ui(.semibold, 17)]
        n.largeTitleTextAttributes = [.foregroundColor: UIColor.white, .font: AppFont.ui(.bold, 30)]
        UINavigationBar.appearance().standardAppearance = n
        UINavigationBar.appearance().scrollEdgeAppearance = n
    }

    var body: some View {
        // كل التبويبات تبقى حيّة، والتنقل بينها بتلاشٍ ناعم
        ZStack {
            TodayView().tabPage(tab == .today)
            StatsView().tabPage(tab == .progress)
            LockView().tabPage(tab == .lock)
            SettingsHome().tabPage(tab == .settings)
        }
        .overlay(alignment: .bottom) { UndoBar().padding(.bottom, 8) }
        .safeAreaInset(edge: .bottom, spacing: 0) { FloatingTabBar(selection: $tab) }
        .ignoresSafeArea(.keyboard)
    }
}

/// شريط التبويبات العائم
struct FloatingTabBar: View {
    @Binding var selection: AppTab
    @Namespace private var pill

    var body: some View {
        HStack(spacing: 4) {
            ForEach(AppTab.allCases, id: \.self) { t in
                let on = t == selection
                Button {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) { selection = t }
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: t.icon).font(.system(size: 19, weight: .semibold))
                        Text(t.title).font(.app(.caption, on ? .semibold : .medium))
                    }
                    .foregroundStyle(on ? Theme.brand : .white.opacity(0.85))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background {
                        if on {
                            Capsule().fill(Theme.tabSelected)
                                .matchedGeometryEffect(id: "pill", in: pill)
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(5)
        .background {
            Capsule().fill(Theme.card.opacity(0.94))
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(Capsule().stroke(.white.opacity(0.09), lineWidth: 1))
                .shadow(color: .black.opacity(0.35), radius: 16, y: 6)
        }
        .padding(.horizontal, 18)
        .padding(.bottom, 4)
        .sensoryFeedback(.selection, trigger: selection)
    }
}

/// تبويب الإعدادات: الأدوات والمسجد والإعدادات
struct SettingsHome: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        NavigationStack {
            List {
                Group {
                    Section {
                        NavigationLink { MosqueView() } label: {
                            row("مسجدي", model.mosque?.name, "building.columns.fill")
                        }
                        NavigationLink { SettingsView() } label: {
                            row("أوقات الصلاة والتنبيهات", model.settings.placeName, "slider.horizontal.3")
                        }
                    }
                    Section {
                        NavigationLink { QiblaView() } label: { row("القبلة", nil, "location.north.line.fill") }
                        NavigationLink { HijriCalendarView() } label: { row("التقويم الهجري", nil, "calendar") }
                        NavigationLink { ArticlesView() } label: { row("مقالات", nil, "book.fill") }
                    }
                }
                .themedRows()
            }
            .themedList()
            .navigationTitle("الإعدادات")
        }
    }

    private func row(_ title: LocalizedStringKey, _ detail: String?, _ icon: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.brand)
                .frame(width: 34, height: 34)
                .background(Theme.rowButton, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.app(.body, .medium))
                if let detail, !detail.isEmpty {
                    Text(detail).font(.app(.caption)).foregroundStyle(.white.opacity(0.55)).lineLimit(1)
                }
            }
        }
        .padding(.vertical, 2)
    }
}

struct MilestoneView: View {
    let milestone: Milestone
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "flame.fill")
                .font(.system(size: 64))
                .foregroundStyle(Theme.gold)
                .accessibilityHidden(true)
            Text(milestone.title).font(.app(.title, .bold))
            Text(milestone.message).multilineTextAlignment(.center).foregroundStyle(.secondary)
            Button("الحمد لله") { dismiss() }
                .buttonStyle(.borderedProminent)
        }
        .padding(28)
    }
}
