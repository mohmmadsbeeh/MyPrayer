import AVFoundation
import SwiftUI
import UIKit
import Vision

/// كاميرا السجادة: تسجيلها أول مرة، أو تجربة التعرّف، أو إيقاف منبّه الفجر
struct RugScanView: View {
    enum Mode { case register, tryOut, wake }
    let mode: Mode
    /// true = سُجّلت أو تعرّفنا عليها
    let done: (Bool) -> Void

    private static let samplesNeeded = 8

    @Environment(\.scenePhase) private var scenePhase
    @State private var camera = RugCamera()
    @State private var allowed: Bool?
    @State private var torch = false
    @State private var score = 0.0
    @State private var hits = 0
    @State private var matched = false
    @State private var capturing = false
    @State private var samples: [VNFeaturePrintObservation] = []
    @State private var photo: UIImage?
    @State private var matcher: RugMatcher?
    @State private var showFallback = false
    @State private var failed = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if allowed == true { CameraPreview(session: camera.session).ignoresSafeArea() }
            LinearGradient(colors: [.black.opacity(0.75), .clear, .clear, .black.opacity(0.85)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
            VStack(spacing: 0) {
                top
                Spacer()
                if allowed == false { denied } else { frame }
                Spacer()
                bottom
            }
            .padding(20)
        }
        .foregroundStyle(.white)
        .preferredColorScheme(.dark)
        .task { await begin() }
        .task {
            guard mode == .wake else { return }
            try? await Task.sleep(for: .seconds(30))
            showFallback = true
        }
        .onDisappear {
            camera.setTorch(false)
            camera.stop()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active, allowed == true {
                camera.start()
                if torch { camera.setTorch(true) }
            }
        }
        .sensoryFeedback(.success, trigger: matched)
    }

    private var top: some View {
        HStack(alignment: .top) {
            if mode != .wake {
                circle("xmark", label: "إغلاق") { done(false) }
            }
            Spacer()
            VStack(spacing: 2) {
                if mode == .wake {
                    Text("الصلاة خير من النوم").font(.naskh(size: 32))
                    Text("صوّر سجادتك لتوقف المنبّه").font(.app(.callout)).opacity(0.85)
                } else {
                    Text(mode == .register ? "صوّر سجادتك" : "جرّب التعرّف").font(.app(.title3, .bold))
                    Text(mode == .register ? "افرشها مكان ما تصلي الفجر، وخلّيها تملأ الإطار"
                                           : "وجّه الكاميرا على السجادة").font(.app(.footnote)).opacity(0.85)
                }
            }
            .multilineTextAlignment(.center)
            Spacer()
            circle(torch ? "bolt.fill" : "bolt.slash.fill", label: "الضوء") {
                torch.toggle()
                camera.setTorch(torch)
            }
        }
    }

    private var frame: some View {
        RoundedRectangle(cornerRadius: 28)
            .stroke(.white.opacity(0.35), lineWidth: 3)
            .overlay {
                RoundedRectangle(cornerRadius: 28)
                    .trim(from: 0, to: progress)
                    .stroke(Theme.mint, style: StrokeStyle(lineWidth: 5, lineCap: .round))
            }
            .overlay {
                if matched {
                    Image(systemName: "checkmark.circle.fill").font(.system(size: 80)).foregroundStyle(Theme.mint)
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .aspectRatio(0.72, contentMode: .fit)
            .frame(maxWidth: 290)
            .animation(.easeOut(duration: 0.25), value: progress)
            .animation(.easeOut(duration: 0.25), value: matched)
    }

    private var progress: Double {
        if matched { return 1 }
        return mode == .register ? Double(samples.count) / Double(Self.samplesNeeded) : score * 0.95
    }

    @ViewBuilder
    private var bottom: some View {
        VStack(spacing: 12) {
            if failed {
                Text("ما زبطت الصورة. قرّب من السجادة وجرّب مرة ثانية.").font(.app(.footnote)).foregroundStyle(Theme.alarm)
            }
            switch mode {
            case .register:
                Button(action: capture) {
                    Text(capturing ? "حرّك الجوال شوي شوي فوق السجادة…" : "التقط").frame(maxWidth: .infinity)
                }
                .buttonStyle(FlatButtonStyle(kind: .primary))
                .disabled(capturing || allowed != true)
            case .tryOut:
                Text(matched ? "تمام، بيتعرّف عليها" : "التطابق \(Int(score * 100))٪").font(.app(.headline)).monospacedDigit()
                if matched {
                    Button { done(true) } label: { Text("تمّ").frame(maxWidth: .infinity) }
                        .buttonStyle(FlatButtonStyle(kind: .primary))
                }
            case .wake:
                // حتى لا تعلق مع كاميرا معطّلة أو سجادة غير موجودة
                if showFallback || allowed == false {
                    HoldButton(title: "إيقاف بلا تصوير: اضغط مطوّلاً ٥ ثوانٍ", seconds: 5, color: .white) { done(true) }
                } else {
                    Text("إذا تركت التطبيق بلا تصوير، يرجع يرنّ.").font(.app(.footnote)).opacity(0.8)
                }
            }
        }
        .frame(minHeight: 90, alignment: .bottom)
    }

    private var denied: some View {
        VStack(spacing: 12) {
            Text("الكاميرا غير مسموحة لصلاتي.").font(.app(.headline))
            Button("فتح إعدادات الجهاز") {
                if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
            }
            .font(.app(.body, .semibold))
            .foregroundStyle(Theme.mint)
        }
    }

    private func circle(_ icon: String, label: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 17, weight: .semibold))
                .frame(width: 44, height: 44)
                .background(.black.opacity(0.4), in: Circle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(Text(label))
    }

    // MARK: المنطق

    private func begin() async {
        if mode != .register { matcher = RugMatcher(prints: Rug.load()) }
        allowed = await AVCaptureDevice.requestAccess(for: .video)
        guard allowed == true else { return }
        camera.onPrint = receive
        camera.start()
        if mode == .wake {
            torch = true
            camera.setTorch(true)
        }
    }

    private func capture() {
        failed = false
        samples = []
        photo = nil
        capturing = true
        camera.requestImage()
    }

    private func receive(_ p: VNFeaturePrintObservation, _ image: UIImage?) {
        guard !matched else { return }
        if mode == .register {
            guard capturing else { return }
            samples.append(p)
            if let image { photo = image }
            guard samples.count >= Self.samplesNeeded else { return }
            capturing = false
            do {
                try Rug.save(samples, image: photo)
                finish()
            } catch {
                SharedStore.shared.recordError("Rug: \(error)")
                samples = []
                failed = true
            }
            return
        }
        guard let matcher else { return }
        score = matcher.score(p)
        // إطاران متتاليان حتى لا توقفه لقطة عابرة
        hits = score >= 1 ? hits + 1 : 0
        if hits >= 2 { finish() }
    }

    private func finish() {
        matched = true
        guard mode != .tryOut else { return }
        Task {
            try? await Task.sleep(for: .milliseconds(700))
            done(true)
        }
    }
}

private struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession

    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var preview: AVCaptureVideoPreviewLayer? { layer as? AVCaptureVideoPreviewLayer }
    }

    func makeUIView(context: Context) -> PreviewView {
        let v = PreviewView()
        v.preview?.session = session
        v.preview?.videoGravity = .resizeAspectFill
        return v
    }

    func updateUIView(_ view: PreviewView, context: Context) {}
}
