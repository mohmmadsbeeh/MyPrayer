import AVFoundation
import Foundation
import Observation

/// «أضف أذانك الخاص»: ملف من «الملفات» يُحفظ كما هو للتشغيل داخل التطبيق،
/// ويُقتطع منه مقطع للإشعار (<30 ث، IMA4 أحادي) ينتهي عند وقفة نفَس مع تلاشٍ في آخر ثانيتين.
enum AdhanImporter {
    static let maxClipSeconds: Double = 29
    static let fadeSeconds: Double = 2

    enum ImportError: LocalizedError {
        case noFolder, notReachable, unsupported
        var errorDescription: String? {
            switch self {
            case .noFolder: return String(localized: "تعذّر الوصول إلى مجلد الأصوات.")
            case .notReachable: return String(localized: "تعذّر فتح الملف. إن كان على iCloud فنزّله أولاً من تطبيق «الملفات».")
            case .unsupported: return String(localized: "صيغة الملف غير مدعومة. جرّب mp3 أو m4a أو wav.")
            }
        }
    }

    /// يعمل في الخلفية؛ يعيد الصوت الجديد
    static func importFile(_ src: URL, name: String) async throws -> AdhanVoice {
        try await Task.detached(priority: .userInitiated) {
            try convert(src, name: name)
        }.value
    }

    private static func convert(_ src: URL, name: String) throws -> AdhanVoice {
        guard let sounds = AppGroup.soundsFolder, let fulls = AdhanLibrary.fullFolder else { throw ImportError.noFolder }
        let id = "adhan-" + UUID().uuidString.prefix(8).lowercased()

        // 1) نسخة عندنا بالامتداد الصحيح: كثير من ملفات «mp3» المنزّلة هي m4a باسم آخر
        let temp = try copyIn(src, id: id)
        defer { try? FileManager.default.removeItem(at: temp) }

        // 2) مقطع الإشعار من أول 29 ث
        let (head, rate) = try readHead(temp)
        let (start, end) = clipRange(head, rate: rate)
        var clip = Array(head[start..<end])
        let fade = min(clip.count, Int(fadeSeconds * rate))
        for i in 0..<fade {
            clip[clip.count - fade + i] *= Float(fade - i) / Float(fade)
        }
        let clipURL = sounds.appendingPathComponent("\(id).caf")
        try writeClip(clip, rate: rate, to: clipURL)

        // 3) الأذان الكامل كما هو
        do {
            try FileManager.default.moveItem(at: temp, to: fulls.appendingPathComponent(temp.lastPathComponent))
        } catch {
            try? FileManager.default.removeItem(at: clipURL)
            throw error
        }

        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        AdhanLibrary.setName(clean, for: id)
        return AdhanVoice(id: id, name: clean, isBuiltin: false)
    }

    /// ينسخ الملف إلى مجلد مؤقت (وينزّله إن كان على iCloud)
    private static func copyIn(_ src: URL, id: String) throws -> URL {
        let access = src.startAccessingSecurityScopedResource()
        defer { if access { src.stopAccessingSecurityScopedResource() } }
        let raw = FileManager.default.temporaryDirectory.appendingPathComponent("\(id).import")
        var coordError: NSError?
        var copyError: Error?
        NSFileCoordinator().coordinate(readingItemAt: src, options: [], error: &coordError) { url in
            do { try FileManager.default.copyItem(at: url, to: raw) } catch { copyError = error }
        }
        guard coordError == nil, copyError == nil else { throw ImportError.notReachable }

        let handle = try? FileHandle(forReadingFrom: raw)
        let bytes = (try? handle?.read(upToCount: 16)) ?? nil
        try? handle?.close()
        let ext = sniffExtension(bytes ?? Data()) ?? src.pathExtension.lowercased()
        let out = raw.deletingPathExtension().appendingPathExtension(ext.isEmpty ? "mp3" : ext)
        try FileManager.default.moveItem(at: raw, to: out)
        return out
    }

    /// الصيغة من أول بايتات الملف
    static func sniffExtension(_ d: Data) -> String? {
        let b = [UInt8](d)
        func text(_ from: Int, _ s: String) -> Bool {
            b.count >= from + s.utf8.count && Array(b[from..<(from + s.utf8.count)]) == Array(s.utf8)
        }
        if text(4, "ftyp") { return "m4a" }
        if text(0, "ID3") { return "mp3" }
        if text(0, "RIFF") { return "wav" }
        if text(0, "caff") { return "caf" }
        if text(0, "FORM") { return "aiff" }
        if text(0, "fLaC") { return "flac" }
        if text(0, "OggS") { return "ogg" }
        if b.count >= 2, b[0] == 0xFF, b[1] & 0xE0 == 0xE0 {
            // طبقة 00 = AAC ‏(ADTS)، وغيرها MPEG audio
            return b[1] & 0x06 == 0 ? "aac" : "mp3"
        }
        return nil
    }

    /// أول 29 ث أحادية القناة
    private static func readHead(_ url: URL) throws -> ([Float], Double) {
        guard let input = try? AVAudioFile(forReading: url) else { throw ImportError.unsupported }
        let format = input.processingFormat
        let rate = format.sampleRate
        let channels = Int(format.channelCount)
        let limit = Int(maxClipSeconds * rate)
        let chunk: AVAudioFrameCount = 16_384
        var head: [Float] = []
        head.reserveCapacity(limit)
        while head.count < limit {
            guard let buf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: chunk) else { break }
            // طول mp3 متغيّر المعدّل تقديري: خطأ القراءة عند النهاية يعني أن الملف انتهى
            do { try input.read(into: buf, frameCount: chunk) } catch { break }
            let n = min(Int(buf.frameLength), limit - head.count)
            guard n > 0, let data = buf.floatChannelData else { break }
            for i in 0..<n {
                var sum: Float = 0
                for c in 0..<channels { sum += data[c][i] }
                head.append(sum / Float(channels))
            }
        }
        guard !head.isEmpty else { throw ImportError.unsupported }
        return (head, rate)
    }

    /// يتخطى الصمت في البداية، وينهي المقطع في منتصف آخر وقفة (≥ 300 م.ث) قبل 29 ث
    static func clipRange(_ s: [Float], rate: Double) -> (Int, Int) {
        let win = max(1, Int(rate * 0.05))
        let count = s.count / win
        guard count > 4 else { return (0, s.count) }
        var rms = [Float](repeating: 0, count: count)
        for w in 0..<count {
            var acc: Float = 0
            for i in (w * win)..<((w + 1) * win) { acc += s[i] * s[i] }
            rms[w] = (acc / Float(win)).squareRoot()
        }
        let peak = rms.max() ?? 0
        guard peak > 0 else { return (0, s.count) }
        let quiet = peak * 0.08   // ≈ −22 dB تحت الذروة

        // بداية الصوت (حتى 3 ث)
        var first = 0
        while first < min(count, Int(3 / 0.05)), rms[first] < quiet { first += 1 }
        let start = max(0, first - 2) * win

        // آخر وقفة بعد 10 ث من البداية
        let minEnd = first + Int(10 / 0.05)
        let need = Int(0.3 / 0.05)
        var run = 0
        var best: Int?
        for w in first..<count {
            if rms[w] < quiet {
                run += 1
                if run >= need, w >= minEnd { best = w - run / 2 }
            } else {
                run = 0
            }
        }
        let end = best.map { min(s.count, ($0 + 1) * win) } ?? s.count
        return (start, max(end, min(s.count, start + win)))
    }

    private static func writeClip(_ samples: [Float], rate: Double, to url: URL) throws {
        guard let mono = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: rate, channels: 1, interleaved: false),
              let buf = AVAudioPCMBuffer(pcmFormat: mono, frameCapacity: AVAudioFrameCount(samples.count)),
              let d = buf.floatChannelData?[0] else { throw ImportError.unsupported }
        buf.frameLength = AVAudioFrameCount(samples.count)
        samples.withUnsafeBufferPointer { d.update(from: $0.baseAddress!, count: samples.count) }

        try? FileManager.default.removeItem(at: url)
        // IMA4 أصغر بـ4 أضعاف؛ وإن رفضه الجهاز نكتب PCM أحادياً (كلاهما مقبول لأصوات الإشعار)
        let ima: [String: Any] = [AVFormatIDKey: kAudioFormatAppleIMA4, AVSampleRateKey: rate, AVNumberOfChannelsKey: 1]
        let pcm: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: rate, AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false,
        ]
        do {
            let f = try AVAudioFile(forWriting: url, settings: ima, commonFormat: .pcmFormatFloat32, interleaved: false)
            try f.write(from: buf)
        } catch {
            try? FileManager.default.removeItem(at: url)
            let f = try AVAudioFile(forWriting: url, settings: pcm, commonFormat: .pcmFormatFloat32, interleaved: false)
            try f.write(from: buf)
        }
    }
}

/// تشغيل الأذان كاملاً داخل التطبيق، ومعاينة الأصوات
@Observable
final class AdhanPlayer {
    static let shared = AdhanPlayer()

    /// الصوت الذي يعمل الآن
    private(set) var current: AdhanVoice?
    /// معاينة من ورقة الصوت (لا يظهر شريط «إيقاف الأذان»)
    private(set) var isPreview = false

    @ObservationIgnored private var player: AVAudioPlayer?
    @ObservationIgnored private let finisher = Finisher()

    private final class Finisher: NSObject, AVAudioPlayerDelegate {
        var onFinish: (() -> Void)?
        func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
            DispatchQueue.main.async { self.onFinish?() }
        }
    }

    private init() {
        finisher.onFinish = { [weak self] in self?.stop() }
    }

    /// - respectSilent: التطبيق مفتوح وقت الأذان: يحترم زر الصامت.
    ///   عند فتح الإشعار أو المعاينة يُشغَّل بكل الأحوال لأن المستخدم طلبه.
    func play(_ voice: AdhanVoice, preview: Bool = false, respectSilent: Bool = false) {
        stop()
        guard let url = preview ? (AdhanLibrary.fullURL(voice) ?? AdhanLibrary.clipURL(voice)) : AdhanLibrary.fullURL(voice)
        else { return }
        // التلاوة تسكت للأذان
        QuranPlayer.shared.pause()
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(respectSilent ? .soloAmbient : .playback, mode: .default)
        try? session.setActive(true)
        guard let p = try? AVAudioPlayer(contentsOf: url) else { return }
        p.delegate = finisher
        p.play()
        player = p
        current = voice
        isPreview = preview
    }

    func stop() {
        player?.stop()
        player = nil
        if current != nil {
            current = nil
            isPreview = false
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }

    func isPlaying(_ voice: AdhanVoice) -> Bool { current?.id == voice.id }
}
