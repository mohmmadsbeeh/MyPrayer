import Foundation
import Security

/// نسخة من البيانات المشتركة في سلسلة المفاتيح، للتواقيع التي لا تعمل فيها مجموعة التطبيقات:
/// التطبيق وإضافاته الموقّعة بنفس ملف التعريف ترى نفس العناصر.
/// بيانات فارغة = «حُذفت القيمة» (حتى لا ترجع الإضافة إلى نسخة قديمة عندها).
enum KeychainMirror {
    private static let service = "com.myprayer.shared"

    private static func query(_ key: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: key]
    }

    /// nil: لا يوجد عنصر. بيانات فارغة: القيمة محذوفة.
    static func read(_ key: String) -> Data? {
        var q = query(key)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess else { return nil }
        return out as? Data ?? Data()
    }

    @discardableResult
    static func write(_ data: Data?, _ key: String) -> Bool {
        let attrs: [String: Any] = [kSecValueData as String: data ?? Data(),
                                    kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        var status = SecItemUpdate(query(key) as CFDictionary, attrs as CFDictionary)
        if status == errSecItemNotFound {
            status = SecItemAdd(query(key).merging(attrs) { _, new in new } as CFDictionary, nil)
        }
        // نسخة قديمة أسوأ من لا شيء
        if status != errSecSuccess { remove(key) }
        return status == errSecSuccess
    }

    static func remove(_ key: String) { SecItemDelete(query(key) as CFDictionary) }
}
