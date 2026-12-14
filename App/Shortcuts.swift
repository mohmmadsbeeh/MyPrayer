import AppIntents

/// اختصارات Siri (في التطبيق فقط حتى لا تتكرر من الأداة)
struct SalatiShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: MarkCurrentPrayerIntent(),
                    phrases: ["سجّل صلاتي في \(.applicationName)", "Log my prayer in \(.applicationName)"],
                    shortTitle: "سجّل صلاتي",
                    systemImageName: "checkmark.circle")
    }
}
