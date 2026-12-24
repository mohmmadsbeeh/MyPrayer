import AVFoundation
import MediaPlayer
import Observation

/// تشغيل التلاوة آية آية من ملف السورة (المنزَّل أو من الإنترنت)
@Observable
final class QuranPlayer {
    static let shared = QuranPlayer()

    /// الآية المقروءة الآن (رقمها في المصحف كله)، وفارغة إن كانت التلاوة موقوفة تماماً
    private(set) var ayah: Int?
    private(set) var isPlaying = false
    /// ينتظر البيانات من الإنترنت
    private(set) var isLoading = false
    private(set) var reciter: Reciter = .luhaidan
    var repeats = false
    var error: String?
    /// آية طُلبت من قارئ لم يسجّل سورتها
    var missing: Int?

    @ObservationIgnored private let player = AVPlayer()
    @ObservationIgnored private var sura: Surah?
    /// تلاوة سورة واحدة للحفظ: تقف عند آخرها
    @ObservationIgnored private var single = false
    @ObservationIgnored private var seeking = false
    @ObservationIgnored private var observers: [NSKeyValueObservation] = []
    @ObservationIgnored private var statusObserver: NSKeyValueObservation?
    @ObservationIgnored private var remoteReady = false

    /// الثانية الحالية داخل ملف السورة
    var position: Double { player.currentTime().seconds }

    private var timings: AyahTimings { AyahTimings.of(reciter) }

    private init() {
        _ = player.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 10), queue: .main) { [weak self] t in
            self?.tick(t.seconds)
        }
        observers.append(player.observe(\.timeControlStatus) { [weak self] p, _ in
            DispatchQueue.main.async {
                self?.isLoading = p.timeControlStatus == .waitingToPlayAtSpecifiedRate
            }
        })
        let nc = NotificationCenter.default
        nc.addObserver(forName: AVPlayerItem.didPlayToEndTimeNotification, object: nil, queue: .main) { [weak self] n in
            guard let self, let item = n.object as? AVPlayerItem, item === self.player.currentItem else { return }
            self.suraEnded()
        }
        nc.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] n in
            self?.interrupted(n)
        }
        // نُزعت السماعات
        nc.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] n in
            let raw = n.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
            if raw == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue { self?.pause() }
        }
    }

    // MARK: Controls

    func play(from index: Int, reciter r: Reciter, single: Bool = false) {
        let quran = Quran.shared
        guard quran.text.indices.contains(index) else { return }
        let s = quran.sura(of: index)
        guard r.has(s.id) else {
            missing = index
            return
        }
        self.single = single
        error = nil
        AdhanPlayer.shared.stop()
        setUpRemote()
        if s.id != sura?.id || r != reciter || player.currentItem == nil || player.currentItem?.status == .failed {
            reciter = r
            sura = s
            load(s)
        }
        ayah = index
        seek(to: timings.start(s.id, index - s.start + 1))
        resume()
    }

    private func load(_ s: Surah) {
        let item: AVPlayerItem
        if let local = QuranAudio.shared.localURL(.init(reciter, s.id)) {
            item = AVPlayerItem(asset: AVURLAsset(url: local, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true]))
        } else {
            item = AVPlayerItem(url: reciter.remoteURL(s.id))
        }
        statusObserver = item.observe(\.status) { [weak self] i, _ in
            guard i.status == .failed else { return }
            DispatchQueue.main.async { self?.failed(i) }
        }
        player.replaceCurrentItem(with: item)
    }

    private func failed(_ item: AVPlayerItem) {
        guard item === player.currentItem else { return }
        SharedStore.shared.recordError("Quran audio: \(item.error.map(String.init(describing:)) ?? "?")")
        pause()
        error = String(localized: "تعذّر تشغيل التلاوة. تأكد من الإنترنت، أو نزّل السورة مسبقاً.")
    }

    private func seek(to seconds: Double) {
        seeking = true
        player.seek(to: CMTime(seconds: seconds, preferredTimescale: 1000), toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] done in
            DispatchQueue.main.async {
                guard let self else { return }
                // قفزة أحدث ألغت هذه: هي التي تنهي الحالة
                if done { self.seeking = false; self.updateNowPlaying() }
            }
        }
    }

    func resume() {
        guard ayah != nil else { return }
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default)
        try? session.setActive(true)
        isPlaying = true
        player.play()
        updateNowPlaying()
    }

    func pause() {
        guard isPlaying else { return }
        isPlaying = false
        player.pause()
        updateNowPlaying()
    }

    func toggle() { isPlaying ? pause() : resume() }

    /// آية إلى الأمام أو الخلف، ولو في سورة أخرى
    func skip(_ by: Int) {
        guard let ayah else { return }
        let next = ayah + by
        if Quran.shared.text.indices.contains(next) { play(from: next, reciter: reciter, single: single) }
    }

    func stop() {
        guard ayah != nil else { return }
        isPlaying = false
        isLoading = false
        repeats = false
        player.pause()
        player.replaceCurrentItem(with: nil)
        statusObserver = nil
        sura = nil
        ayah = nil
        error = nil
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    /// قارئ آخر من نفس الآية
    func change(to r: Reciter) {
        guard r != reciter, let ayah else { return }
        guard r.has(Quran.shared.sura(of: ayah).id) else { return stop() }
        let was = isPlaying
        play(from: ayah, reciter: r, single: single)
        if !was { pause() }
    }

    // MARK: Progress

    private func tick(_ seconds: Double) {
        guard isPlaying, !seeking, let s = sura, let now = ayah, seconds.isFinite else { return }
        // بعض التسجيلات تكمل بسورة أخرى في نفس الملف
        if seconds > timings.end(s.id) + 1 { return suraEnded() }
        let number = timings.ayah(s.id, at: seconds)
        let index = s.start + number - 1
        guard index != now else { return }
        if repeats, index == now + 1 {
            seek(to: timings.start(s.id, now - s.start + 1))
            return
        }
        ayah = index
        updateNowPlaying()
    }

    private func suraEnded() {
        guard let s = sura, let now = ayah else { return }
        if repeats { return play(from: now, reciter: reciter, single: single) }
        guard !single, s.id < 114, reciter.has(s.id + 1) else { return stop() }
        play(from: s.range.upperBound, reciter: reciter)
    }

    private func interrupted(_ n: Notification) {
        guard let raw = n.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
        switch type {
        case .began:
            wasPlaying = isPlaying
            pause()
        case .ended:
            let options = AVAudioSession.InterruptionOptions(rawValue: n.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0)
            if wasPlaying, options.contains(.shouldResume) { resume() }
            wasPlaying = false
        @unknown default: break
        }
    }
    @ObservationIgnored private var wasPlaying = false

    // MARK: Lock screen

    private func setUpRemote() {
        guard !remoteReady else { return }
        remoteReady = true
        let c = MPRemoteCommandCenter.shared()
        func on(_ command: MPRemoteCommand, _ action: @escaping () -> Void) {
            command.addTarget { [weak self] _ in
                guard self?.ayah != nil else { return .noActionableNowPlayingItem }
                action()
                return .success
            }
        }
        on(c.playCommand) { [weak self] in self?.resume() }
        on(c.pauseCommand) { [weak self] in self?.pause() }
        on(c.togglePlayPauseCommand) { [weak self] in self?.toggle() }
        on(c.nextTrackCommand) { [weak self] in self?.skip(1) }
        on(c.previousTrackCommand) { [weak self] in self?.skip(-1) }
    }

    private func updateNowPlaying() {
        guard let s = sura, let ayah else { return }
        let end = timings.end(s.id)
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [
            MPMediaItemPropertyTitle: String(localized: "سورة \(s.name) · الآية \(Quran.digits(ayah - s.start + 1))"),
            MPMediaItemPropertyArtist: reciter.name,
            MPMediaItemPropertyPlaybackDuration: end,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: seeking ? timings.start(s.id, ayah - s.start + 1) : position,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0,
        ]
    }
}
