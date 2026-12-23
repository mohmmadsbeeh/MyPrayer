import AVFoundation
import UIKit
import Vision

/// سجادة الصلاة المسجّلة: بصمات صورها (على الجهاز فقط) وصورة مصغّرة
enum Rug {
    private static let folder: URL = {
        let url = URL.applicationSupportDirectory.appendingPathComponent("Rug", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }()
    private static var printsURL: URL { folder.appendingPathComponent("prints.data") }
    private static var imageURL: URL { folder.appendingPathComponent("rug.jpg") }

    static var isRegistered: Bool { FileManager.default.fileExists(atPath: printsURL.path) }
    static var image: UIImage? { UIImage(contentsOfFile: imageURL.path) }

    static func save(_ prints: [VNFeaturePrintObservation], image: UIImage?) throws {
        let data = try NSKeyedArchiver.archivedData(withRootObject: prints, requiringSecureCoding: true)
        try data.write(to: printsURL, options: .atomic)
        if let jpeg = image?.jpegData(compressionQuality: 0.7) { try? jpeg.write(to: imageURL, options: .atomic) }
    }

    static func load() -> [VNFeaturePrintObservation] {
        guard let data = try? Data(contentsOf: printsURL) else { return [] }
        return (try? NSKeyedUnarchiver.unarchivedArrayOfObjects(ofClass: VNFeaturePrintObservation.self, from: data)) ?? []
    }

    static func erase() {
        for url in [printsURL, imageURL] { try? FileManager.default.removeItem(at: url) }
    }

    static func featurePrint(_ handler: VNImageRequestHandler) throws -> VNFeaturePrintObservation? {
        let request = VNGenerateImageFeaturePrintRequest()
        request.imageCropAndScaleOption = .centerCrop
        try handler.perform([request])
        return request.results?.first
    }

    static func distance(_ a: VNFeaturePrintObservation, _ b: VNFeaturePrintObservation) -> Float? {
        var d: Float = 0
        do { try a.computeDistance(&d, to: b) } catch { return nil }
        return d
    }
}

/// يقارن صورة الكاميرا بالسجادة المسجّلة
struct RugMatcher {
    let prints: [VNFeaturePrintObservation]
    let threshold: Float

    init(prints: [VNFeaturePrintObservation]) {
        self.prints = prints
        var spread: Float = 0
        for (i, a) in prints.enumerated() {
            for b in prints.dropFirst(i + 1) { spread = max(spread, Rug.distance(a, b) ?? 0) }
        }
        threshold = Self.threshold(spread: spread)
    }

    /// الحد يتبع اختلاف صور السجادة نفسها، ضمن مجال معقول
    static func threshold(spread: Float) -> Float { min(0.7, max(0.45, spread * 1.6)) }

    /// من 0 (مختلفة) إلى 1 (مطابقة)
    func score(_ p: VNFeaturePrintObservation) -> Double {
        guard let best = prints.compactMap({ Rug.distance($0, p) }).min() else { return 0 }
        return Self.score(distance: best, threshold: threshold)
    }

    static func score(distance: Float, threshold: Float) -> Double {
        // عند الحد = 1، وعند ضعفه = 0
        Double(min(1, max(0, (2 * threshold - distance) / threshold)))
    }
}

/// كاميرا خلفية تعطي بصمة صورة كل ثلث ثانية تقريباً
final class RugCamera: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "rug.camera")
    private let context = CIContext()
    private var last = Date.distantPast
    private var wantsImage = false
    private var configured = false
    /// تصل على الخيط الرئيسي: البصمة، وصورة إن طُلبت
    var onPrint: ((VNFeaturePrintObservation, UIImage?) -> Void)?

    func start() {
        queue.async { [self] in
            if !configured { configure() }
            if configured, !session.isRunning { session.startRunning() }
        }
    }

    func stop() {
        queue.async { [self] in if session.isRunning { session.stopRunning() } }
    }

    func requestImage() { queue.async { self.wantsImage = true } }

    private func configure() {
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
              let input = try? AVCaptureDeviceInput(device: device) else { return }
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        session.sessionPreset = .hd1280x720
        let output = AVCaptureVideoDataOutput()
        output.alwaysDiscardsLateVideoFrames = true
        guard session.canAddInput(input), session.canAddOutput(output) else { return }
        session.addInput(input)
        output.setSampleBufferDelegate(self, queue: queue)
        session.addOutput(output)
        configured = true
    }

    /// الغرفة مظلمة عند الفجر: نشعل الضوء
    func setTorch(_ on: Bool) {
        queue.async {
            guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
                  device.hasTorch, (try? device.lockForConfiguration()) != nil else { return }
            device.torchMode = on ? .on : .off
            device.unlockForConfiguration()
        }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard Date().timeIntervalSince(last) > 0.3, let buffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        last = Date()
        guard let p = try? Rug.featurePrint(VNImageRequestHandler(cvPixelBuffer: buffer, orientation: .right)) else { return }
        var image: UIImage?
        if wantsImage {
            wantsImage = false
            let ci = CIImage(cvPixelBuffer: buffer).oriented(.right)
            if let cg = context.createCGImage(ci, from: ci.extent) { image = UIImage(cgImage: cg) }
        }
        DispatchQueue.main.async { self.onPrint?(p, image) }
    }
}
