import BackgroundTasks
import SwiftUI
import UIKit
import UserNotifications
import WidgetKit

extension Notification.Name {
    static let prayerLoggedExternally = Notification.Name("prayerLoggedExternally")
    static let checkInRequested = Notification.Name("checkInRequested")
    static let wirdRequested = Notification.Name("wirdRequested")
    static let adhkarRequested = Notification.Name("adhkarRequested")
}

/// طلب فتح نافذة التسجيل من إشعار أو أداة (يبقى محفوظاً إن وصل قبل أن تجهز الواجهة)
enum PendingCheckIn {
    static var value: MarkTarget.Key?
    /// ضُغط تذكير الورد: يُفتح المصحف حين تجهز الواجهة
    static var wird = false
    /// ضُغط تذكير الأذكار: تُفتح أذكار ذلك الوقت
    static var adhkar: AdhkarNow.Session?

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
        AdhanLibrary.installBuiltinClips()
        BGTaskScheduler.shared.register(forTaskWithIdentifier: Self.refreshID, using: nil) { task in
            guard let task = task as? BGAppRefreshTask else { return }
            Self.handleRefresh(task)
        }
        Self.scheduleRefresh()
        return true
    }

    /// تنزيل سورة اكتمل والتطبيق مغلق
    func application(_ application: UIApplication, handleEventsForBackgroundURLSession identifier: String,
                     completionHandler: @escaping () -> Void) {
        QuranAudio.shared.backgroundDone = completionHandler
    }

    /// تجديد التنبيهات في الخلفية حتى لو لم يُفتح التطبيق (iOS يحدد التوقيت الفعلي)
    static func scheduleRefresh() {
        let req = BGAppRefreshTaskRequest(identifier: refreshID)
        req.earliestBeginDate = Date(timeIntervalSinceNow: 6 * 3600)
        try? BGTaskScheduler.shared.submit(req)
    }

    private static func handleRefresh(_ task: BGAppRefreshTask) {
        scheduleRefresh()
        LockScheduler.syncNow()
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
        // التطبيق مفتوح وقت الأذان: الأذان كاملاً بدل المقطع (يحترم زر الصامت)
        if let voice = Self.adhanVoice(notification) {
            DispatchQueue.main.async { AdhanPlayer.shared.play(voice, respectSilent: true) }
            completionHandler([.banner, .list])
            return
        }
        completionHandler([.banner, .sound, .list])
    }

    /// صوت الأذان الكامل لإشعار أذان، إن كان تنبيه الصلاة ما زال «أذان»
    private static func adhanVoice(_ n: UNNotification) -> AdhanVoice? {
        let info = n.request.content.userInfo
        guard let id = info[NotificationScheduler.adhanVoiceKey] as? String,
              let raw = info["salah"] as? String, let s = Salah(rawValue: raw),
              SharedStore.shared.settings.alert(for: s).kind == .adhan else { return nil }
        return AdhanLibrary.voice(id)
    }

    /// الضغط على إشعار صلاة أو على «صلّيت»: يفتح نافذة التسجيل
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let info = response.notification.request.content.userInfo
        // فتح إشعار الأذان وقت الأذان: يُشغَّل الأذان كاملاً (التسجيل يأتي بعد الصلاة من «صلّيت»)
        if response.actionIdentifier == UNNotificationDefaultActionIdentifier,
           Date().timeIntervalSince(response.notification.date) < 15 * 60,
           let voice = Self.adhanVoice(response.notification) {
            DispatchQueue.main.async { AdhanPlayer.shared.play(voice) }
            completionHandler()
            return
        }
        if info[NotificationScheduler.wirdKey] != nil {
            PendingCheckIn.wird = true
            NotificationCenter.default.post(name: .wirdRequested, object: nil)
        }
        if let raw = info[NotificationScheduler.adhkarKey] as? String, let s = AdhkarNow.Session(rawValue: raw) {
            PendingCheckIn.adhkar = s
            NotificationCenter.default.post(name: .adhkarRequested, object: nil)
        }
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
                        openWird()
                        openAdhkar()
                        if model.settings.hasLocation, !model.settings.manualLocation { location.request() }
                    } else if phase == .background {
                        AppDelegate.scheduleRefresh()
                    }
                }
                .onReceive(NotificationCenter.default.publisher(for: .prayerLoggedExternally)) { _ in
                    model.reloadFromStore()
                }
                .onReceive(NotificationCenter.default.publisher(for: .wirdRequested)) { _ in openWird() }
                .onReceive(NotificationCenter.default.publisher(for: .adhkarRequested)) { _ in openAdhkar() }
                .onReceive(NotificationCenter.default.publisher(for: .checkInRequested)) { _ in
                    if let k = PendingCheckIn.take() { model.requestCheckIn(k.salah, day: k.day) }
                }
                .onOpenURL { PendingCheckIn.handle($0) }
        }
    }

    private func openWird() {
        guard PendingCheckIn.wird else { return }
        PendingCheckIn.wird = false
        model.openWird()
    }

    private func openAdhkar() {
        guard let s = PendingCheckIn.adhkar else { return }
        PendingCheckIn.adhkar = nil
        model.openAdhkar(s)
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    /// الشاشة الكاملة المعروضة الآن: منبّه الفجر أو وقت الصلاة
    @State private var cover: Cover?
    /// أُغلقت الشاشة أثناء هذه المهلة فلا نعيد فتحها حتى يعود القفل
    @State private var dismissedSnooze: Date?

    enum Cover: Identifiable {
        case lock(ActiveLock)
        /// منبّه الفجر ينتظر تصوير السجادة
        case wake(String)

        var id: String {
            switch self {
            case .lock(let l): return "\(l.day)|\(l.salah.rawValue)"
            case .wake(let day): return "wake|\(day)"
            }
        }
        var isWake: Bool { if case .wake = self { return true } else { return false } }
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
        .fullScreenCover(item: $cover) { c in
            switch c {
            case .lock(let lock):
                PrayerTimeScreen(lock: lock) {
                    if let until = model.activeLock?.snoozedUntil { dismissedSnooze = until }
                    cover = nil
                }
            case .wake(let day):
                RugScanView(mode: .wake) { _ in
                    FajrAlarm.finish(day)
                    cover = nil
                    Task {
                        // بعد إغلاق الشاشة: وقت الصلاة إن كان القفل قائماً
                        try? await Task.sleep(for: .milliseconds(600))
                        present(model.activeLock)
                    }
                }
                .onAppear { FajrAlarm.silence() }
            }
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            switch phase {
            case .active: present(model.activeLock)
            case .background: if cover?.isWake == true { leaveWake() }
            default: break
            }
        }
        .onChange(of: model.activeLock, initial: true) { _, lock in present(lock) }
        .onChange(of: model.settings.onboarded) { _, _ in present(model.activeLock) }
    }

    private func present(_ lock: ActiveLock?) {
        guard model.settings.onboarded else { return }
        if let day = FajrAlarm.pendingScanNow() {
            if cover?.isWake == true { FajrAlarm.silence() } else { cover = .wake(day) }
            return
        }
        // سُجّلت الصلاة أو أشرقت الشمس والشاشة مفتوحة
        if cover?.isWake == true { cover = nil }
        guard let lock, cover == nil else { return }
        if let until = lock.snoozedUntil, until == dismissedSnooze { return }
        cover = .lock(lock)
    }

    /// خرج من التطبيق بلا تصوير: يرنّ من جديد بعد ثوانٍ
    private func leaveWake() {
        let app = UIApplication.shared
        var id = UIBackgroundTaskIdentifier.invalid
        id = app.beginBackgroundTask { app.endBackgroundTask(id) }
        FajrAlarm.ringAgain(after: 15)
        Task {
            await FajrAlarm.waitForSync()
            app.endBackgroundTask(id)
        }
    }
}

enum AppTab: CaseIterable, Hashable {
    case today, progress, lock, more

    var title: LocalizedStringKey {
        switch self {
        case .today: return "اليوم"
        case .progress: return "التقدّم"
        case .lock: return "القفل"
        case .more: return "المزيد"
        }
    }

    var icon: String {
        switch self {
        case .today: return "house.fill"
        case .progress: return "chart.bar.fill"
        case .lock: return "lock.fill"
        case .more: return "square.grid.2x2.fill"
        }
    }
}

struct MainTabs: View {
    @Environment(AppModel.self) private var model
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
        @Bindable var model = model
        // تبويب واحد يُبنى في كل مرة، والتنقل فوري بلا حركة
        Group {
            switch tab {
            case .today: TodayView()
            case .progress: StatsView()
            case .lock: LockView()
            case .more: HubView()
            }
        }
        .environment(\.switchTab) { tab = $0 }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.background)
        .overlay(alignment: .bottom) {
            VStack(spacing: 8) {
                AdhanBar()
                QuranBar()
                UndoBar()
            }
            .padding(.bottom, 8)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { TabPill(selection: $tab) }
        .ignoresSafeArea(.keyboard)
        .fullScreenCover(item: $model.reader) { t in QuranReader(target: t).preferredColorScheme(.dark).tint(Theme.brand) }
        .fullScreenCover(item: $model.adhkarSession) { t in AdhkarSession(target: t).preferredColorScheme(.dark).tint(Theme.brand) }
    }
}

/// شريط تبويبات عائم؛ التبويب المختار داخل كبسولة
struct TabPill: View {
    @Binding var selection: AppTab

    var body: some View {
        HStack(spacing: 0) {
            ForEach(AppTab.allCases, id: \.self) { t in
                let on = t == selection
                Button { selection = t } label: {
                    VStack(spacing: 3) {
                        Image(systemName: t.icon).font(.system(size: 19, weight: .medium)).frame(height: 24)
                        Text(t.title).font(.app(.caption, on ? .semibold : .regular)).lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .foregroundStyle(on ? Theme.mint : Theme.paperMute)
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .background { if on { Capsule().fill(Theme.mintSoft) } }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(5)
        .background(Theme.card.opacity(0.97), in: Capsule())
        .overlay(Capsule().stroke(Theme.outline, lineWidth: 1))
        .shadow(color: .black.opacity(0.35), radius: 14, y: 6)
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 2)
        // المحتوى يتلاشى خلف الشريط
        .background {
            LinearGradient(colors: [Theme.background.opacity(0), Theme.background.opacity(0.9)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
                .allowsHitTesting(false)
        }
        .sensoryFeedback(.selection, trigger: selection)
    }
}

struct MilestoneView: View {
    let milestone: Milestone
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 18) {
            Text(Format.number(milestone.rawValue))
                .font(.app(size: 64, .bold))
                .foregroundStyle(Theme.mosqueGreenLight)
                .monospacedDigit()
            Text(milestone.title).font(.app(.title2, .bold))
            Text(milestone.message).multilineTextAlignment(.center).foregroundStyle(Theme.paperMute)
            Button { dismiss() } label: { Text("الحمد لله").frame(maxWidth: .infinity) }
                .buttonStyle(FlatButtonStyle(kind: .primary))
        }
        .padding(28)
        .foregroundStyle(Theme.paper)
        .presentationBackground(Theme.background)
    }
}
