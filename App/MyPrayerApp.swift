import BackgroundTasks
import SwiftUI
import UIKit
import UserNotifications
import WidgetKit

extension Notification.Name {
    static let prayerLoggedExternally = Notification.Name("prayerLoggedExternally")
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
        completionHandler([.banner, .sound, .list])
    }

    /// زر «صلّيت» على إشعار الأذان
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let info = response.notification.request.content.userInfo
        if [NotificationScheduler.actionHome, NotificationScheduler.actionMosque].contains(response.actionIdentifier),
           let raw = info["salah"] as? String, let s = Salah(rawValue: raw), let day = info["day"] as? String {
            let place: PrayedWhere = response.actionIdentifier == NotificationScheduler.actionMosque ? .mosque : .home
            LockScheduler.markPrayed(s, day: day, at: LockScheduler.quickPlace(s, day: day, preferred: place))
            NotificationScheduler.reschedule()
            NotificationCenter.default.post(name: .prayerLoggedExternally, object: nil)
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
                        if model.settings.hasLocation, !model.settings.manualLocation { location.request() }
                    } else if phase == .background {
                        AppDelegate.scheduleRefresh()
                    }
                }
                .onReceive(NotificationCenter.default.publisher(for: .prayerLoggedExternally)) { _ in
                    model.reloadFromStore()
                }
        }
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var model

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
        .sheet(item: $model.milestone) { m in
            MilestoneView(milestone: m)
                .presentationDetents([.medium])
        }
    }
}

struct MainTabs: View {
    init() {
        let a = UITabBarAppearance()
        a.configureWithOpaqueBackground()
        a.backgroundColor = Theme.uiCard
        a.shadowColor = .clear
        UITabBar.appearance().standardAppearance = a
        UITabBar.appearance().scrollEdgeAppearance = a

        let n = UINavigationBarAppearance()
        n.configureWithOpaqueBackground()
        n.backgroundColor = Theme.uiBackground
        n.shadowColor = .clear
        n.titleTextAttributes = [.foregroundColor: UIColor.white]
        n.largeTitleTextAttributes = [.foregroundColor: UIColor.white]
        UINavigationBar.appearance().standardAppearance = n
        UINavigationBar.appearance().scrollEdgeAppearance = n
    }

    var body: some View {
        TabView {
            TodayView()
                .tabItem { Label("اليوم", systemImage: "clock.fill") }
            LockView()
                .tabItem { Label("القفل", systemImage: "lock.shield.fill") }
            MosqueView()
                .tabItem { Label("مسجدي", systemImage: "building.columns.fill") }
            StatsView()
                .tabItem { Label("الإحصائيات", systemImage: "chart.bar.fill") }
            MoreView()
                .tabItem { Label("المزيد", systemImage: "ellipsis.circle.fill") }
        }
    }
}

struct MoreView: View {
    var body: some View {
        NavigationStack {
            List {
                Section {
                    NavigationLink { QiblaView() } label: { Label("القبلة", systemImage: "location.north.circle.fill") }
                    NavigationLink { HijriCalendarView() } label: { Label("التقويم الهجري", systemImage: "calendar") }
                    NavigationLink { ArticlesView() } label: { Label("مقالات", systemImage: "book.fill") }
                }
                Section {
                    NavigationLink { SettingsView() } label: { Label("الإعدادات", systemImage: "gearshape.fill") }
                }
            }
            .themedList()
            .navigationTitle("المزيد")
        }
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
            Text(milestone.title).font(.title.bold())
            Text(milestone.message).multilineTextAlignment(.center).foregroundStyle(.secondary)
            Button("الحمد لله") { dismiss() }
                .buttonStyle(.borderedProminent)
        }
        .padding(28)
    }
}
