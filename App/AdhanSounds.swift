import AVFoundation
import Foundation

/// أصوات الأذان: يختار المستخدم ملفاً صوتياً (أذانه المفضّل)، فنحوّله إلى .caf
/// بطول 29 ثانية كحد أقصى (شرط iOS لأصوات الإشعارات) ونحفظه في مجلد الأصوات المشترك.
enum AdhanSounds {
    struct Sound: Identifiable, Hashable {
        let file: String
        var id: String { file }
        var title: String {
            (file as NSString).deletingPathExtension.replacingOccurrences(of: "adhan-", with: "")
        }
    }

    static let maxSeconds: Double = 29

    static func all() -> [Sound] {
        guard let folder = AppGroup.soundsFolder,
              let files = try? FileManager.default.contentsOfDirectory(atPath: folder.path) else { return [] }
        return files.filter { $0.hasSuffix(".caf") }.sorted().map(Sound.init)
    }

    enum ImportError: LocalizedError {
        case noFolder
        var errorDescription: String? { String(localized: "تعذّر الوصول إلى مجلد الأصوات.") }
    }

    /// يحوّل الملف ويعيد اسم الصوت الجديد
    static func importFile(_ src: URL, name: String) throws -> Sound {
        let access = src.startAccessingSecurityScopedResource()
        defer { if access { src.stopAccessingSecurityScopedResource() } }
        guard let folder = AppGroup.soundsFolder else { throw ImportError.noFolder }

        let safe = name.components(separatedBy: CharacterSet.alphanumerics.inverted).joined(separator: "-")
        let file = "adhan-\(safe.isEmpty ? UUID().uuidString.prefix(6).description : safe).caf"
        let dst = folder.appendingPathComponent(file)
        try? FileManager.default.removeItem(at: dst)

        let input = try AVAudioFile(forReading: src)
        let format = input.processingFormat
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: format.sampleRate,
            AVNumberOfChannelsKey: format.channelCount,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false,
        ]
        let output = try AVAudioFile(forWriting: dst, settings: settings,
                                     commonFormat: format.commonFormat, interleaved: format.isInterleaved)

        var remaining = AVAudioFramePosition(maxSeconds * format.sampleRate)
        let chunk: AVAudioFrameCount = 16_384
        while remaining > 0 {
            let want = AVAudioFrameCount(min(Int64(chunk), remaining))
            guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: want) else { break }
            try input.read(into: buffer, frameCount: want)
            if buffer.frameLength == 0 { break }
            try output.write(from: buffer)
            remaining -= AVAudioFramePosition(buffer.frameLength)
        }
        return Sound(file: file)
    }

    static func delete(_ sound: Sound) {
        guard let folder = AppGroup.soundsFolder else { return }
        try? FileManager.default.removeItem(at: folder.appendingPathComponent(sound.file))
    }

    static func url(_ sound: Sound) -> URL? { AppGroup.soundsFolder?.appendingPathComponent(sound.file) }
}
