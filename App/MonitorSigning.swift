import Foundation

/// هل وُقّع الجزء الذي يقفل التطبيقات (ActivityMonitor) بالصلاحيات التي يحتاجها؟
/// أدوات التوقيع قد تحذف صلاحية أو تغيّر معرّفاً، فيتجاهل iOS الإضافة بلا أي خطأ.
/// مجرَّب على الجهاز: مع ملف تعريف واحد لكل الأجزاء، لا يوقظ iOS الإضافة إلا إن كان معرّف التطبيق
/// المثبَّت هو نفسه المعرّف الذي في الشهادة.
enum MonitorSigning {
    /// فارغة = سليم. nil = لا يمكن القراءة
    static func problems() -> [String]? {
        guard let folder = Bundle.main.builtInPlugInsURL?.appendingPathComponent("ActivityMonitor.appex") else { return nil }
        guard let info = NSDictionary(contentsOf: folder.appendingPathComponent("Info.plist")),
              let id = info["CFBundleIdentifier"] as? String,
              let binary = try? Data(contentsOf: folder.appendingPathComponent("ActivityMonitor"), options: .mappedIfSafe)
        else { return ["الجزء غير موجود في التطبيق"] }
        let profile = (try? Data(contentsOf: folder.appendingPathComponent("embedded.mobileprovision")))
            .flatMap(SigningProfile.entitlements)
        return problems(bundleID: id, appID: Bundle.main.bundleIdentifier ?? "", signed: signedEntitlements(in: binary), profile: profile)
    }

    static func problems(bundleID: String, appID: String, signed: [String: Any]?, profile: [String: Any]?) -> [String] {
        var out: [String] = []
        // iOS يشترط أن يبدأ معرّف الإضافة بمعرّف التطبيق
        if !bundleID.hasPrefix(appID + ".") { out.append("معرّفه لا يتبع التطبيق") }
        guard let signed else { return out + ["توقيعه بلا صلاحيات"] }
        let family = "com.apple.developer.family-controls"
        if signed[family] as? Bool != true { out.append("إذن القفل ناقص") }
        if (signed["com.apple.security.application-groups"] as? [String] ?? []).isEmpty { out.append("المجموعة المشتركة ناقصة") }
        if let id = identifier(signed["application-identifier"]), !matches(id, bundleID), !matches(id, appID) {
            out.append("معرّف الحزمة لا يطابق الشهادة. المطلوب: \(id)")
        }
        if let profile {
            if profile[family] as? Bool != true { out.append("ملف التعريف بلا إذن القفل") }
            if let id = identifier(profile["application-identifier"]), !matches(id, bundleID), !matches(id, appID) {
                out.append("ملف التعريف لمعرّف آخر")
            }
        }
        return out
    }

    /// «TEAM.com.x.app» بلا معرّف الفريق. غياب القيمة ليس خطأ
    private static func identifier(_ value: Any?) -> String? {
        guard let full = value as? String, let dot = full.firstIndex(of: ".") else { return nil }
        return String(full[full.index(after: dot)...])
    }

    private static func matches(_ id: String, _ bundleID: String) -> Bool {
        id.hasSuffix("*") ? bundleID.hasPrefix(id.dropLast()) : id == bundleID
    }

    /// الصلاحيات من توقيع الملف التنفيذي نفسه (كتلة 0xFADE7171: الطول ثم plist)
    static func signedEntitlements(in binary: Data) -> [String: Any]? {
        guard let magic = binary.range(of: Data([0xFA, 0xDE, 0x71, 0x71]), options: .backwards),
              magic.upperBound + 4 <= binary.endIndex else { return nil }
        let length = binary[magic.upperBound..<(magic.upperBound + 4)].reduce(0) { $0 << 8 | Int($1) }
        let end = magic.lowerBound + length
        guard length > 8, end <= binary.endIndex else { return nil }
        return (try? PropertyListSerialization.propertyList(from: Data(binary[(magic.upperBound + 4)..<end]), format: nil)) as? [String: Any]
    }
}
