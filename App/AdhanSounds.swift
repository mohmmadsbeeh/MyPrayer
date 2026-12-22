import AVFoundation
import Foundation
import Observation

/// «أضف أذانك الخاص»: ملف من «الملفات» يُحفظ كاملاً (m4a أحادي) للتشغيل داخل التطبيق،
/// ويُقتطع منه مقطع للإشعار (<30 ث، IMA4 أحادي) ينتهي عند وقفة نفَس مع تلاشٍ في آخر ثانيتين.
enum AdhanImporter {
    static let maxClipSeconds: Double = 29
    static let fadeSeconds: Double = 2

    enum ImportError: LocalizedError {
        case noFolder, unreadable
        var errorDescription: String? {
            switch self {
            case .noFolder: return String(localized: "تعذّر الوصول إلى مجلد الأصوات.")
            case .unreadable: return String(localized: "تعذّر قراءة الملف الصوتي.")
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
        let access = src.startAccessingSecurityScopedResource()
        defer { if access { src.stopAccessingSecurityScopedResource() } }
        guard let sounds = AppGroup.soundsFolder, let fulls = AdhanLibrary.fullFolder else { throw ImportError.noFolder }

        let id = "adhan-" + UUID().uuidString.prefix(8).lowercased()
        let input = try AVAudioFile(forReading: src)
        let rate = input.processingFormat.sampleRate
        guard let mono = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: rate, channels: 1, interleaved: false)
        else { throw ImportError.unreadable }

        // 1) الأذان الكامل + أول 29 ث في الذاكرة لاختيار نقطة القص
        let fullURL = fulls.appendingPathComponent("\(id).m4a")
        let aac: [String: Any] = [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: rate,
            AVNumberOfChannelsKey: 1,
            AVEncoderBitRateKey: 64_000,
        ]
        var head: [Float] = []
        let headLimit = Int(maxClipSeconds * rate)
        do {
            let full = try AVAudioFile(forWriting: fullURL, settings: aac, commonFormat: .pcmFormatFloat32, interleaved: false)
            try forEachMonoChunk(input, mono: mono) { buf in
                try full.write(from: buf)
                if head.count < headLimit, let d = buf.floatChannelData?[0] {
                    let n = min(Int(buf.frameLength), headLimit - head.count)
                    head.append(contentsOf: UnsafeBufferPointer(start: d, count: n))
                }
            }
        } catch {
            try? FileManager.default.removeItem(at: fullURL)
            throw error
        }
        guard !head.isEmpty else { throw ImportError.unreadable }

        // 2) مقطع الإشعار
        let (start, end) = clipRange(head, rate: rate)
        var clip = Array(head[start..<end])
        let fade = min(clip.count, Int(fadeSeconds * rate))
        for i in 0..<fade {
            clip[clip.count - fade + i] *= Float(fade - i) / Float(fade)
        }
        let clipURL = sounds.appendingPathComponent("\(id).caf")
        try writeClip(clip, rate: rate, mono: mono, to: clipURL)

        AdhanLibrary.setName(name.trimmingCharacters(in: .whitespacesAndNewlines), for: id)
        return AdhanVoice(id: id, name: name, isBuiltin: false)
    }

    private static func forEachMonoChunk(_ input: AVAudioFile, mono: AVAudioFormat,
                                         _ body: (AVAudioPCMBuffer) throws -> Void) throws {
        let format = input.processingFormat
        let channels = Int(format.channelCount)
        let chunk: AVAudioFrameCount = 16_384
        while input.framePosition < input.length {
            guard let buf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: chunk) else { break }
            let want = AVAudioFrameCount(min(Int64(chunk), input.length - input.framePosition))
            try input.read(into: buf, frameCount: want)
            let n = Int(buf.frameLength)
            if n == 0 { break }
            guard let out = AVAudioPCMBuffer(pcmFormat: mono, frameCapacity: AVAudioFrameCount(n)),
                  let dst = out.floatChannelData?[0], let srcData = buf.floatChannelData else { break }
            out.frameLength = AVAudioFrameCount(n)
            for i in 0..<n {
                var sum: Float = 0
                for c in 0..<channels { sum += srcData[c][i] }
                dst[i] = sum / Float(channels)
            }
            try body(out)
        }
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

    private static func writeClip(_ samples: [Float], rate: Double, mono: AVAudioFormat, to url: URL) throws {
        guard let buf = AVAudioPCMBuffer(pcmFormat: mono, frameCapacity: AVAudioFrameCount(samples.count)),
              let d = buf.floatChannelData?[0] else { throw ImportError.unreadable }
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
