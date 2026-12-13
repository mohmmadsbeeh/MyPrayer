import Foundation
import FamilyControls

/// تخزين مشترك بين التطبيق والإضافات عبر App Group
final class SharedStore {
    static let shared = SharedStore()

    private let defaults = AppGroup.defaults
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    private enum Key {
        static let settings = "settings.v1"
        static let log = "log.v1"
        static let mosque = "mosque.v1"
        static let selection = "selection.v1"
        static let activeLock = "activeLock.v1"
        static let emergency = "emergency.v1"
    }

    private func load<T: Decodable>(_ key: String) -> T? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? decoder.decode(T.self, from: data)
    }

    private func save<T: Encodable>(_ value: T?, _ key: String) {
        if let value, let data = try? encoder.encode(value) {
            defaults.set(data, forKey: key)
        } else {
            defaults.removeObject(forKey: key)
        }
    }

    var settings: AppSettings {
        get { load(Key.settings) ?? AppSettings() }
        set { save(newValue, Key.settings) }
    }

    var log: PrayerLog {
        get { load(Key.log) ?? PrayerLog() }
        set { save(newValue, Key.log) }
    }

    var mosque: Mosque? {
        get { load(Key.mosque) }
        set { save(newValue, Key.mosque) }
    }

    var selection: FamilyActivitySelection {
        get { load(Key.selection) ?? FamilyActivitySelection() }
        set { save(newValue, Key.selection) }
    }

    var activeLock: ActiveLock? {
        get { load(Key.activeLock) }
        set { save(newValue, Key.activeLock) }
    }

    /// مفاتيح "day|salah" لصلوات فُكّ قفلها طارئاً (حتى لا يُعاد القفل)
    var emergencyUnlocks: [String] {
        get { load(Key.emergency) ?? [] }
        set { save(Array(newValue.suffix(400)), Key.emergency) }
    }

    var hasSelection: Bool {
        let s = selection
        return !s.applicationTokens.isEmpty || !s.categoryTokens.isEmpty || !s.webDomainTokens.isEmpty
    }
}
