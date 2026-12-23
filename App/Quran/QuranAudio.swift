import Foundation
import Observation

/// القرّاء: ملف لكل سورة مع توقيت كل آية. التلاوات لا تُحفظ في المستودع.
enum Reciter: String, CaseIterable, Identifiable {
    case luhaidan, khedr

    var id: String { rawValue }

    var name: String {
        switch self {
        case .luhaidan: return String(localized: "محمد اللحيدان")
        case .khedr: return String(localized: "أحمد خضر")
        }
    }

    private var folder: String {
        switch self {
        case .luhaidan: return "https://cdn.mp3quran.net/audio/muhammad-luhaidan/r1"
        case .khedr: return "https://archive.org/download/012_20221105_202211"
        }
    }

    /// بايت في الثانية (معدّل ثابت 128)
    private static let rate = 16_000.0

    /// بعض القرّاء لم يسجّلوا كل السور
    func has(_ sura: Int) -> Bool { AyahTimings.of(self).count(sura) > 0 }

    var suraCount: Int { (1...114).filter(has).count }

    static func fileName(_ sura: Int) -> String { String(format: "%03d.mp3", sura) }

    func remoteURL(_ sura: Int) -> URL {
        URL(string: "\(folder)/\(Self.fileName(sura))")!
    }

    func bytes(_ sura: Int) -> Int64 { Int64(AyahTimings.of(self).end(sura) * Self.rate) }
}

/// بداية ونهاية كل آية داخل ملف سورتها، بالثواني
struct AyahTimings {
    /// لكل سورة: بداية ونهاية متتاليتان بالميلي ثانية
    private let raw: [[Int]]
    private static var cache: [Reciter: AyahTimings] = [:]

    static func of(_ r: Reciter) -> AyahTimings {
        if let hit = cache[r] { return hit }
        let raw = (try? JSONDecoder().decode([[Int]].self, from: Quran.data("timings-\(r.rawValue)", "json"))) ?? []
        let t = AyahTimings(raw: raw)
        cache[r] = t
        return t
    }

    func count(_ sura: Int) -> Int { raw.indices.contains(sura - 1) ? raw[sura - 1].count / 2 : 0 }

    /// الآية من 1. الأولى تبدأ من أول الملف (الاستعاذة والبسملة قبلها)، إلا إن سبقها كلام آخر في التسجيل.
    func start(_ sura: Int, _ ayah: Int) -> Double {
        guard ayah >= 1, ayah <= count(sura) else { return 0 }
        return Double(raw[sura - 1][(ayah - 1) * 2]) / 1000
    }

    func end(_ sura: Int, _ ayah: Int? = nil) -> Double {
        let n = ayah ?? count(sura)
        guard n >= 1, n <= count(sura) else { return 0 }
        return Double(raw[sura - 1][n * 2 - 1]) / 1000
    }

    /// الآية المقروءة عند هذه الثانية
    func ayah(_ sura: Int, at seconds: Double) -> Int {
        var lo = 1, hi = max(1, count(sura))
        // هامش صغير: بعد القفز إلى أول آية قد يرجع المشغّل كسراً قبلها
        let t = seconds + 0.06
        while lo < hi {
            let mid = (lo + hi + 1) / 2
            if start(sura, mid) <= t { lo = mid } else { hi = mid - 1 }
        }
        return lo
    }
}

/// تنزيل السور للاستماع بلا إنترنت. الجلسة في الخلفية: السورة الطويلة تكمل والجوال مقفل.
@Observable
final class QuranAudio: NSObject {
    static let shared = QuranAudio()

    struct Item: Hashable {
        let reciter: Reciter
        let sura: Int
        var key: String { "\(reciter.rawValue)/\(sura)" }

        init(_ reciter: Reciter, _ sura: Int) { self.reciter = reciter; self.sura = sura }

        init?(key: String) {
            let p = key.split(separator: "/")
            guard p.count == 2, let r = Reciter(rawValue: String(p[0])), let s = Int(p[1]) else { return nil }
            self.init(r, s)
        }
    }

    private(set) var downloaded: Set<Item> = []
    /// من 0 إلى 1
    private(set) var progress: [Item: Double] = [:]
    var failed: Item?
    /// iOS أيقظ التطبيق لتنزيل اكتمل وينتظر الرد
    @ObservationIgnored var backgroundDone: (() -> Void)?

    @ObservationIgnored private var tasks: [Item: URLSessionDownloadTask] = [:]
    @ObservationIgnored private lazy var session: URLSession = {
        let c = URLSessionConfiguration.background(withIdentifier: "com.myprayer.app.quran")
        c.isDiscretionary = false
        return URLSession(configuration: c, delegate: self, delegateQueue: .main)
    }()

    private static var folder: URL {
        URL.applicationSupportDirectory.appendingPathComponent("Quran", isDirectory: true)
    }

    static func file(_ i: Item) -> URL {
        folder.appendingPathComponent(i.reciter.rawValue, isDirectory: true).appendingPathComponent(Reciter.fileName(i.sura))
    }

    private override init() {
        super.init()
        for r in Reciter.allCases {
            for s in 1...114 where FileManager.default.fileExists(atPath: Self.file(Item(r, s)).path) { downloaded.insert(Item(r, s)) }
        }
        // تنزيلات بدأت قبل إغلاق التطبيق
        session.getAllTasks { all in
            DispatchQueue.main.async {
                for t in all {
                    guard let t = t as? URLSessionDownloadTask, let i = t.taskDescription.flatMap(Item.init(key:)) else { continue }
                    self.tasks[i] = t
                    if self.progress[i] == nil { self.progress[i] = 0 }
                }
            }
        }
    }

    func localURL(_ i: Item) -> URL? { downloaded.contains(i) ? Self.file(i) : nil }

    func download(_ i: Item) {
        guard i.reciter.has(i.sura), !downloaded.contains(i), progress[i] == nil else { return }
        failed = nil
        progress[i] = 0
        let t = session.downloadTask(with: i.reciter.remoteURL(i.sura))
        t.taskDescription = i.key
        tasks[i] = t
        t.resume()
    }

    func cancel(_ i: Item) {
        tasks[i]?.cancel()
        tasks[i] = nil
        progress[i] = nil
    }

    func delete(_ i: Item) {
        try? FileManager.default.removeItem(at: Self.file(i))
        downloaded.remove(i)
    }

    func deleteAll() {
        tasks.keys.forEach(cancel)
        try? FileManager.default.removeItem(at: Self.folder)
        downloaded = []
    }

    /// حجم ما نُزّل
    var totalBytes: Int64 { downloaded.reduce(0) { $0 + $1.reciter.bytes($1.sura) } }

    fileprivate func finish(_ i: Item, moved: Bool) {
        tasks[i] = nil
        progress[i] = nil
        if moved { downloaded.insert(i) } else { failed = i }
    }
}

extension QuranAudio: URLSessionDownloadDelegate {
    func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
        backgroundDone?()
        backgroundDone = nil
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
                    totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        guard let i = downloadTask.taskDescription.flatMap(Item.init(key:)), totalBytesExpectedToWrite > 0 else { return }
        let p = Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)
        // تحديث الشاشة كل ١٪ فقط
        if p - (progress[i] ?? 0) >= 0.01 { progress[i] = p }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        guard let i = downloadTask.taskDescription.flatMap(Item.init(key:)) else { return }
        guard (downloadTask.response as? HTTPURLResponse)?.statusCode == 200 else { return finish(i, moved: false) }
        // الملف المؤقت يُحذف فور الرجوع من هنا
        let target = Self.file(i)
        let fm = FileManager.default
        do {
            try fm.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? fm.removeItem(at: target)
            try fm.moveItem(at: location, to: target)
            var folder = Self.folder
            var v = URLResourceValues()
            v.isExcludedFromBackup = true
            try? folder.setResourceValues(v)
            finish(i, moved: true)
        } catch {
            SharedStore.shared.recordError("Quran download: \(error)")
            finish(i, moved: false)
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let error, let i = task.taskDescription.flatMap(Item.init(key:)) else { return }
        guard (error as? URLError)?.code != .cancelled else { return }
        finish(i, moved: false)
    }
}
