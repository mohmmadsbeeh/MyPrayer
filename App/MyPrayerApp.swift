import SwiftUI

@main
struct MyPrayerApp: App {
    @State private var model = AppModel()
    @State private var location = LocationProvider()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .environment(location)
                .environment(\.locale, Locale(identifier: "ar"))
                .environment(\.layoutDirection, .rightToLeft)
                .tint(Theme.brand)
                .onAppear {
                    location.onUpdate = { loc in Task { await model.setLocation(loc) } }
                    model.refresh()
                }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active {
                        model.refresh()
                        if model.settings.hasLocation { location.request() }
                    }
                }
        }
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if model.settings.onboarded {
            MainTabs()
        } else {
            OnboardingView()
        }
    }
}

struct MainTabs: View {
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
            SettingsView()
                .tabItem { Label("الإعدادات", systemImage: "gearshape.fill") }
        }
    }
}
