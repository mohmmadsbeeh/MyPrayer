import DeviceActivity
import Foundation

/// مزامنة عبر iCloud (مخزن المفاتيح والقيم) بدون أي خادم خاص.
/// يزامن سجل الصلوات والمسجد والإعدادات العامة بين أجهزتك.
enum SyncService {
    private static let kvs = NSUbiquitousKeyValueStore.default
    private static let logKey = "log"
    private static let mosqueKey = "mosque"
    private static var observer: NSObjectProtocol?

    private static var enabled: Bool { SharedStore.shared.settings.iCloudSync }

    /// يبدأ الاستماع لتغييرات iCloud ويسحب آخر نسخة
    @MainActor
    static func start(onChange: @escaping @MainActor () -> Void) {
        guard observer == nil else { return }
        observer = NotificationCenter.default.addObserver(
            forName: NSUbiquitousKeyValueStore.didChangeExternallyNotificationName,
            object: kvs, queue: .main
        ) { _ in
            Task { @MainActor in
                if pull() { onChange() }
            }
        }
        kvs.synchronize()
        if pull() { onChange() }
    }

    /// يدمج بيانات iCloud في المخزن المحلي. يعيد true إن تغيّر شيء.
    @discardableResult
    static func pull() -> Bool {
        guard enabled else { return false }
        let st = SharedStore.shared
        var changed = false
        if let data = kvs.data(forKey: logKey),
           let remote = try? JSONDecoder().decode(PrayerLog.self, from: data) {
            let local = st.log
            let merged = local.merged(with: remote)
            if merged != local {
                st.updateLog { $0 = $0.merged(with: remote) }
                changed = true
            }
        }
        if st.mosque == nil, let data = kvs.data(forKey: mosqueKey),
           let remote = try? JSONDecoder().decode(Mosque.self, from: data) {
            st.mosque = remote
            changed = true
        }
        return changed
    }

    static func push() {
        guard enabled else { return }
        let st = SharedStore.shared
        if let data = try? JSONEncoder().encode(st.log) { kvs.set(data, forKey: logKey) }
        if let m = st.mosque, let data = try? JSONEncoder().encode(m) {
            kvs.set(data, forKey: mosqueKey)
        } else {
            kvs.removeObject(forKey: mosqueKey)
        }
        kvs.synchronize()
    }

    static func eraseCloud() {
        kvs.removeObject(forKey: logKey)
        kvs.removeObject(forKey: mosqueKey)
        kvs.synchronize()
    }
}

enum DeviceActivityCenterHelper {
    static func stopAll() { DeviceActivityCenter().stopMonitoring() }
}
