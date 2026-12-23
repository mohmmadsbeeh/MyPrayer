import Foundation

// MARK: - تنبيه كل صلاة

/// أذان / نغمة / صامت
enum AlertKind: String, Codable, CaseIterable, Identifiable {
    case adhan, tone, silent
    var id: String { rawValue }

    var title: String {
        switch self {
        case .adhan: return String(localized: "أذان")
        case .tone: return String(localized: "نغمة")
        case .silent: return String(localized: "صامت")
        }
    }

    var symbol: String {
        switch self {
        case .adhan: return "speaker.wave.2.fill"
        case .tone: return "bell.fill"
        case .silent: return "speaker.slash.fill"
        }
    }
}

struct SalahAlert: Codable, Equatable {
    var kind: AlertKind
    /// معرّف صوت الأذان (يبقى محفوظاً حتى مع «نغمة» أو «صامت»)
    var voice: String
}

// MARK: - أصوات الأذان

/// صوت أذان: مضمّن في التطبيق (رخصة مفتوحة) أو أضافه المستخدم على جهازه.
/// لكل صوت ملفان: مقطع الإشعار (<30 ث، caf) في Library/Sounds، والأذان الكامل للتشغيل داخل التطبيق.
struct AdhanVoice: Identifiable, Hashable {
    let id: String
    let name: String
    let isBuiltin: Bool
    /// فيه «الصلاة خير من النوم»
    var fajr = false
    /// إسناد الرخصة (للمضمّنة)
    var credit: String?

    /// اسم مقطع الإشعار
    var clipFile: String { "\(id).caf" }

    static let aqib = AdhanVoice(id: "builtin-aqib", name: String(localized: "عاقب عزيز"), isBuiltin: true,
                                 credit: "The Adhan – Aaqib Azeez · CC0 · Wikimedia Commons")
    static let malmo = AdhanVoice(id: "builtin-malmo", name: String(localized: "أذان الفجر · مسجد مالمو"), isBuiltin: true,
                                  fajr: true,
                                  credit: "Eid al-Fitr Fajr azan at Malmö Mosque · Islamic Center Malmö · CC BY 3.0 · trimmed and converted")
    static let beautiful = AdhanVoice(id: "builtin-beautiful", name: String(localized: "أذان هادئ"), isBuiltin: true,
                                      credit: "Beautiful adhan · Adam-synagda · CC0 · Wikimedia Commons")
    static let icr = AdhanVoice(id: "builtin-icr", name: String(localized: "عاصم جاويد"), isBuiltin: true,
                                credit: "ICR Friday 1st Adhan · Asim Javed · CC0 · archive.org")

    static let builtins: [AdhanVoice] = [aqib, malmo, beautiful, icr]

    /// الافتراضي: الفجر بأذان مالمو، والباقي بأذان عاقب عزيز
    static func defaultID(for s: Salah) -> String { s == .fajr ? malmo.id : aqib.id }
}

/// مكتبة الأصوات على الجهاز (مشتركة بين التطبيق والإضافات)
enum AdhanLibrary {
    /// الأذان الكامل للأصوات الخاصة
    static var fullFolder: URL? { AppGroup.directory(AppGroup.isShared ? "Adhans" : "Library/Adhans") }

    /// الملف الكامل كما أضافه المستخدم (mp3 أو m4a أو غيرهما)
    private static func fullFile(_ id: String) -> URL? {
        guard let folder = fullFolder,
              let files = try? FileManager.default.contentsOfDirectory(atPath: folder.path),
              let name = files.first(where: { $0.hasPrefix(id + ".") }) else { return nil }
        return folder.appendingPathComponent(name)
    }

    private static var namesURL: URL? { fullFolder?.appendingPathComponent("names.json") }

    static func names() -> [String: String] {
        guard let url = namesURL, let data = try? Data(contentsOf: url),
              let d = try? JSONDecoder().decode([String: String].self, from: data) else { return [:] }
        return d
    }

    static func setName(_ name: String?, for id: String) {
        var d = names()
        d[id] = name
        if let url = namesURL, let data = try? JSONEncoder().encode(d) { try? data.write(to: url, options: .atomic) }
    }

    /// الأصوات التي أضافها المستخدم (ومنها ملفات النسخ السابقة)
    static func customVoices() -> [AdhanVoice] {
        guard let folder = AppGroup.soundsFolder,
              let files = try? FileManager.default.contentsOfDirectory(atPath: folder.path) else { return [] }
        let n = names()
        return files
            .filter { $0.hasPrefix("adhan-") && $0.hasSuffix(".caf") }
            .map { ($0 as NSString).deletingPathExtension }
            .map { id in
                AdhanVoice(id: id, name: n[id] ?? id.replacingOccurrences(of: "adhan-", with: ""), isBuiltin: false)
            }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    static func all() -> [AdhanVoice] { AdhanVoice.builtins + customVoices() }

    static func voice(_ id: String) -> AdhanVoice? {
        if let b = AdhanVoice.builtins.first(where: { $0.id == id }) { return b }
        return customVoices().first { $0.id == id }
    }

    static func clipExists(_ id: String) -> Bool {
        // بلا مجموعة مشتركة لا ترى الإضافة ملفات التطبيق: نثق بالاختيار (iOS يبحث في مجلد التطبيق)
        if !AppGroup.isShared, !AppGroup.isApp { return true }
        guard let folder = AppGroup.soundsFolder else { return false }
        return FileManager.default.fileExists(atPath: folder.appendingPathComponent("\(id).caf").path)
    }

    /// الأذان الكامل للتشغيل داخل التطبيق (أو المقطع إن لم يوجد غيره)
    static func fullURL(_ v: AdhanVoice) -> URL? {
        if v.isBuiltin { return Bundle.main.url(forResource: v.id, withExtension: "m4a") }
        if let full = fullFile(v.id) { return full }
        return AppGroup.soundsFolder?.appendingPathComponent(v.clipFile)
    }

    static func clipURL(_ v: AdhanVoice) -> URL? {
        if let url = AppGroup.soundsFolder?.appendingPathComponent(v.clipFile),
           FileManager.default.fileExists(atPath: url.path) { return url }
        return v.isBuiltin ? Bundle.main.url(forResource: v.id, withExtension: "caf") : nil
    }

    /// ينسخ مقاطع الأصوات المضمّنة إلى مجلد الأصوات المشترك، فيجدها iOS أياً كان من جدول الإشعار
    static func installBuiltinClips() {
        guard let folder = AppGroup.soundsFolder else { return }
        let fm = FileManager.default
        for v in AdhanVoice.builtins {
            guard let src = Bundle.main.url(forResource: v.id, withExtension: "caf") else { continue }
            let dst = folder.appendingPathComponent(v.clipFile)
            let srcSize = (try? fm.attributesOfItem(atPath: src.path)[.size] as? Int) ?? 0
            let dstSize = (try? fm.attributesOfItem(atPath: dst.path)[.size] as? Int) ?? -1
            if srcSize != dstSize {
                try? fm.removeItem(at: dst)
                try? fm.copyItem(at: src, to: dst)
            }
        }
    }

    static func delete(_ id: String) {
        guard id.hasPrefix("adhan-") else { return }
        if let f = AppGroup.soundsFolder { try? FileManager.default.removeItem(at: f.appendingPathComponent("\(id).caf")) }
        if let f = fullFile(id) { try? FileManager.default.removeItem(at: f) }
        setName(nil, for: id)
    }
}
