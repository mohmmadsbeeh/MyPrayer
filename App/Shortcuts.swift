import AppIntents

/// يقفل التطبيقات إن كان وقت صلاة لم تُسجَّل. يشغّله الاختصار التلقائي «عند فتح تطبيق» في الخلفية،
/// فيعمل القفل حتى مع توقيع لا يوقظ فيه iOS إضافة المراقبة.
struct CheckLockIntent: AppIntent {
    static var title: LocalizedStringResource = "اقفل إن كان وقت الصلاة"
    static var description = IntentDescription("يقفل التطبيقات المختارة إن دخل وقت صلاة ولم تسجّلها. لا يفعل شيئاً في غير ذلك.")
    static var openAppWhenRun = false
    /// يعمل والشاشة مقفلة أيضاً
    static var authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed
    static let wakeKey = "shortcut"

    func perform() async throws -> some IntentResult {
        SharedStore.shared.recordWake(Self.wakeKey)
        LockScheduler.syncNow()
        return .result()
    }
}

/// اختصارات Siri (في التطبيق فقط حتى لا تتكرر من الأداة)
struct SalatiShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: MarkCurrentPrayerIntent(),
                    phrases: ["سجّل صلاتي في \(.applicationName)"],
                    shortTitle: "سجّل صلاتي",
                    systemImageName: "checkmark.circle")
        AppShortcut(intent: CheckLockIntent(),
                    phrases: ["اقفل وقت الصلاة في \(.applicationName)"],
                    shortTitle: "اقفل إن كان وقت الصلاة",
                    systemImageName: "lock")
    }
}
