import SwiftUI
import XCTest
@testable import MyPrayer

/// صور للشاشات لمراجعة الشكل (لا يوجد Mac عندنا): تُحفظ في /tmp/snapshots وتُرفع من CI.
/// تعمل وحدها مع ‎-testLanguage ar‎ ولا تفحص شيئاً غير أن الشاشات تُرسم.
@MainActor
final class SnapshotTests: XCTestCase {
    private let folder = URL(fileURLWithPath: "/tmp/snapshots", isDirectory: true)

    override func setUp() async throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let store = SharedStore.shared
        var s = PrayerTimesTests.settings()
        s.onboarded = true
        s.manualLocation = true
        s.placeName = "القاهرة"
        store.settings = s
        var log = PrayerLog()
        let today = DayKey.calendar.startOfDay(for: Date())
        for back in 1...9 {
            guard let d = DayKey.calendar.date(byAdding: .day, value: -back, to: today) else { continue }
            for p in Salah.allCases { log.mark(p, day: DayKey.of(d), at: back % 3 == 0 ? .mosque : .home) }
        }
        log.mark(.fajr, day: DayKey.of(today), at: .home)
        store.log = log
        store.sunnah = Dictionary(uniqueKeysWithValues: (0...6).compactMap { back in
            DayKey.calendar.date(byAdding: .day, value: -back, to: today).map {
                (DayKey.of($0), Set(Sunnah.allCases.prefix(1 + back).map(\.rawValue)))
            }
        })
    }

    override func tearDown() async throws { SharedStore.shared.eraseAll() }

    private func save(_ image: UIImage?, _ name: String) throws {
        try XCTUnwrap(image?.pngData()).write(to: folder.appendingPathComponent("\(name).png"))
    }

    private func shoot<V: View>(_ view: V, _ name: String, wait: Double = 2.5) async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.overrideUserInterfaceStyle = .dark
        window.rootViewController = UIHostingController(
            rootView: view
                .environment(AppModel())
                .environment(LocationProvider())
                .environment(\.layoutDirection, .rightToLeft)
                .environment(\.locale, Locale(identifier: "ar"))
                .preferredColorScheme(.dark)
                .font(.app())
                .tint(Theme.brand))
        window.makeKeyAndVisible()
        try await Task.sleep(for: .seconds(wait))
        // CI يلتقط الشاشة الحقيقية (drawHierarchy لا يرسم شريط التنقل)؛ وإلا نرسمها هنا
        let want = folder.appendingPathComponent("\(name).want")
        try Data().write(to: want)
        for _ in 0..<160 where FileManager.default.fileExists(atPath: want.path) { try await Task.sleep(for: .milliseconds(250)) }
        if !FileManager.default.fileExists(atPath: want.path) { window.isHidden = true; return }
        try? FileManager.default.removeItem(at: want)
        let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        window.isHidden = true
        try save(image, name)
    }

    func testScreens() async throws {
        // أول لقطة في المحاكي بطيئة وقد تتأخر عن شاشتها
        try await shoot(Color.black, "0-warmup")
        try await shoot(MainTabs(), "1-today")
        try await shoot(StatsView(), "2-stats")
        try await shoot(LockView(), "3-lock")
        // القسم يظهر داخل صفحة القفل بعد إذن «مدة استخدام الجهاز»، والمحاكي بلا إذن
        SharedStore.shared.trace("بداية الظهر: \(LockScheduler.LockOutcome.locked.text)")
        SharedStore.shared.trace("بداية العصر: \(LockScheduler.LockOutcome.logged.text)")
        try await shoot(Pushed { Form { ShortcutLockSection(expanded: true).themedRows() }.themedList() }, "3c-lock-shortcut")
        try await shoot(Pushed { Form { LockCheckSection(expanded: true, results: [.init(probe: .clock, seconds: 2), .init(probe: .dated, seconds: nil)]).themedRows() }.themedList() }, "3b-lock-check")
        try await shoot(HubView(), "4-hub")
        let store = SharedStore.shared
        store.settings.sunnahReminders = true
        store.settings.sunnahOff = []
        store.settings.fajrAlarm = true
        try await shoot(SunnahSheet().background(Theme.background), "4a-sunnah")
        try await shoot(Pushed { FajrAlarmView() }, "4d-fajr")
        store.settings.travel = Travel(on: true, start: DayKey.of(Date()),
                                       until: DayKey.calendar.date(byAdding: .day, value: 5, to: Date()).map(DayKey.of),
                                       dhuhrAsr: .early, maghribIsha: .late)
        try await shoot(TravelSheet().background(Theme.background), "4f-travel")
        try await shoot(MainTabs(), "4g-today-travel")
        store.settings.travel = Travel()
        try await shootLearn()
        try await shoot(PrayerTimeScreen(lock: ActiveLock(salah: .asr, day: DayKey.of(Date()), since: Date(), isTest: false)) {},
                        "5-prayer")
        try await shoot(AlertSheet(salah: .fajr).background(Theme.card), "6-alert")
        try await shoot(CheckInSheet(target: MarkTarget(salah: .asr, day: DayKey.of(Date()), isLate: false))
            .background(Theme.card), "7-checkin")
        try await shoot(Pushed { SettingsView() }, "8-pushed-settings")
        try await shoot(Pushed { QiblaView() }, "9-pushed-qibla")
        try await shootAdhkar()
        try await shootAdhkarHome()
        try await shootQuran()
        // الأخيرة: سؤال إذن الكاميرا يغطي ما بعدها
        try await shoot(RugScanView(mode: .wake) { _ in }, "z-wake")
    }

    /// «تعلّم الصلاة»: الصفحة (وآخرها)، درس، تدريب، ودليل
    private func shootLearn() async throws {
        let store = SharedStore.shared
        store.adhkar.lessons = [PrayerLesson.key(.asr): 20, PrayerLesson.key(.fajr): 99, Training.sura(108).key: 1]
        try await shoot(Pushed { LearnView() }, "l1-learn")
        try await shoot(Pushed { LearnView(showSuras: true).defaultScrollAnchor(.bottom) }, "l2-learn-end")
        let steps = PrayerLesson.of(.maghrib).steps
        for (name, pose) in [("takbir", Pose.takbir), ("stand", .stand), ("upright", .upright), ("bow", .bow), ("sujud", .sujud), ("sit", .sit), ("salam", .salam)] {
            let i = try XCTUnwrap(steps.lastIndex { $0.pose == pose && !$0.say.isEmpty })
            try await shoot(LessonView(target: LessonTarget(salah: .maghrib, step: i)), "l3-lesson-\(name)")
        }
        try await shoot(Pushed { TrainingView(training: .sura(1)) }, "l4-fatiha")
        try await shoot(Pushed { TrainingView(training: .tashahhud, testing: true) }, "l5-tashahhud-test")
        try await shoot(Pushed { GuideDetail(guide: .ghusl) }, "l6-ghusl")
        try await shoot(Pushed { GuideDetail(guide: .istikhara) }, "l7-istikhara")
    }

    /// صفحة «الأذكار» الجديدة ليلاً ونهاراً، الجلسة، والقوائم
    private func shootAdhkarHome() async throws {
        let store = SharedStore.shared
        let today = DayKey.of(Date())
        let night = try XCTUnwrap(DayKey.date(Date(), minute: 23 * 60))
        store.adhkar.done = [today: ["morning"]]
        try await shoot(Pushed { AdhkarHome(now: night) }, "d1-adhkar")
        try await shoot(Pushed { AdhkarHome(now: night).defaultScrollAnchor(.bottom) }, "d2-adhkar-end")
        func session(_ id: AdhkarNow.Session, steps: Int, taps: Int = 0) -> AdhkarSession {
            var run = AdhkarRun(targets: AdhkarLibrary.shared[id.rawValue].items.map(\.count))
            for _ in 0..<steps { run.next() }
            for _ in 0..<taps { _ = run.tap() }
            return AdhkarSession(target: AdhkarTarget(id: id.rawValue, now: AdhkarNow(id, day: today)), run: run)
        }
        try await shoot(session(.morning, steps: 1, taps: 1), "d3-session-suras")
        try await shoot(session(.morning, steps: 4), "d4-session")
        try await shoot(session(.wake, steps: 4), "d5-session-done")
        try await shoot(Pushed { DhikrListView(collection: AdhkarLibrary.shared["tasbih"]) }, "d6-list")
        try await shoot(Pushed { DhikrListView(collection: AdhkarLibrary.shared["ruqyah-quran"]) }, "d7-ruqyah")
        try await shoot(Pushed { MoreAdhkarView() }, "d8-more")
        try await shoot(Pushed { NamesView() }, "d9-names")
        try await shoot(Pushed { DhikrListView(collection: AdhkarLibrary.shared["c96"]) }, "d10-travel")
        store.adhkar.morning = 30
        store.adhkar.sleep = 22 * 60 + 30
        try await shoot(AdhkarReminders().background(Theme.background), "d11-reminders")
        store.adhkar.custom = [.init(text: "اللهم بارك لنا في أوقاتنا", note: "بعد الفجر", count: 3)]
        store.adhkar.favorites = ["h97"]
        try await shoot(Pushed { MyAdhkarView() }, "d12-mine")
    }

    /// صفحة الأذكار: وسط العدّ، البداية (3 حبّات)، الذكر الطويل، والنهاية
    private func shootAdhkar() async throws {
        let today = DayKey.of(Date())
        let old = DayKey.of(try XCTUnwrap(DayKey.calendar.date(byAdding: .day, value: -20, to: Date())))
        func after(_ taps: Int) -> AdhkarCount {
            var t = AdhkarCount()
            for _ in 0..<taps { t.tap() }
            return t
        }
        // صلاة قديمة بلا تسجيل: «خرج وقتها» ومعها الزران
        try await shoot(AdhkarView(salah: .fajr, day: old, adhkar: after(3 + 21)) {}, "a1-adhkar-late")
        try await shoot(AdhkarView(salah: .fajr, day: today, adhkar: after(1)) {}, "a2-adhkar-start")
        var last = after(3 + 99)
        last.advance()
        try await shoot(AdhkarView(salah: .fajr, day: today, adhkar: last) {}, "a3-adhkar-tahlil")
        last.tap()
        last.advance()
        try await shoot(AdhkarView(salah: .fajr, day: today, adhkar: last) {}, "a4-adhkar-done")
    }

    /// الفهرس، صفحات القراءة، وتقليب الصفحة: التالية يجب أن تظهر من اليسار
    private func shootQuran() async throws {
        let store = SharedStore.shared
        try await shoot(Pushed { QuranView() }, "q1-home-new")
        var q = QuranState()
        q.page = 293
        q.wirdPage = 43
        q.read = [DayKey.of(Date()): [41, 42]]
        q.bookmarks = [261, 2140]
        store.quran = q
        try await shoot(Pushed { QuranView() }, "q2-home")
        try await shoot(WirdSheet().background(Theme.background), "q3-wird")
        try await shoot(ReciterSheet(sura: Quran.shared.suras[1]).background(Theme.background), "q4-reciter")
        store.quran.reciter = Reciter.khedr.rawValue
        try await shoot(ReciterSheet(sura: Quran.shared.suras[1]).background(Theme.background), "q4b-reciter-missing")
        store.quran.reciter = Reciter.luhaidan.rawValue
        try await shoot(QuranReader(target: ReaderTarget(page: 1)), "q5-page1")
        try await shoot(QuranReader(target: ReaderTarget(page: 42, ayah: 261)), "q6-page42")
        try await shoot(QuranReader(target: ReaderTarget(page: 604)), "q7-page604")
        // تلاوة من الإنترنت: القفز إلى آية في آخر الملف ثم التقدّم آية آية
        let player = QuranPlayer.shared
        var report: [String] = []
        for r in Reciter.allCases {
            let from = Quran.shared.suras[109].start // النصر: عند القارئين
            player.play(from: from + 1, reciter: r)
            try await shoot(QuranReader(target: ReaderTarget(page: Quran.shared.page(of: from))), "q8-play-\(r.rawValue)", wait: 9)
            report.append("\(r): \(player.ayah.map { $0 - from + 1 } ?? 0) playing \(player.isPlaying) loading \(player.isLoading) \(player.error ?? "")")
            // الواقعة: ليست قرب أول الملف
            let far = Quran.shared.suras[55].start + 80
            player.play(from: far, reciter: r)
            for _ in 0..<5 {
                try await Task.sleep(for: .seconds(3))
                report.append("  far: \(player.ayah.map { $0 - far } ?? 0) loading \(player.isLoading) \(player.position)")
            }
            player.stop()
        }
        try report.joined(separator: "\n").write(to: folder.appendingPathComponent("player.txt"), atomically: true, encoding: .utf8)
    }

    /// الصفحة التالية تدخل من اليسار وواجهة الجهاز عربية
    func testNextPageComesFromTheLeft() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        let state = PagerState()
        window.rootViewController = UIHostingController(rootView: PagerHost(state: state).environment(\.layoutDirection, .rightToLeft))
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        try await Task.sleep(for: .seconds(1))
        XCTAssertEqual(UIApplication.shared.userInterfaceLayoutDirection, .rightToLeft)
        let old = try XCTUnwrap(Self.find(UITextView.self, in: window) { _ in true })
        state.page = 78
        try await Task.sleep(for: .milliseconds(60))
        let new = try XCTUnwrap(Self.find(UITextView.self, in: window) { $0 !== old && $0.text != old.text })
        XCTAssertLessThan(new.convert(CGPoint.zero, to: nil).x, old.convert(CGPoint.zero, to: nil).x)
        try await Task.sleep(for: .seconds(1))
        XCTAssertEqual(state.page, 78)
    }

    private static func find<T: UIView>(_ type: T.Type, in v: UIView, where ok: (T) -> Bool) -> T? {
        if let t = v as? T, ok(t) { return t }
        for s in v.subviews { if let hit = find(type, in: s, where: ok) { return hit } }
        return nil
    }

    /// رأس الشاشة وشريط الأداة وصورة الحجب في كل صلاة
    func testScenes() throws {
        for s in Salah.allCases {
            let header = Canvas { ctx, size in
                SkyPainter.draw(&ctx, size: size, state: .preset(for: s), horizonY: Double(size.height) - 104, time: 3,
                                flip: true, tree: 0.9, text: .side, shade: 0.5)
            }.frame(width: 393, height: 370)
            let band = Canvas { ctx, size in
                SkyPainter.draw(&ctx, size: size, state: .preset(for: s), horizonY: Double(size.height) * 0.84, time: 3,
                                flip: true, shade: 0.35)
            }.frame(width: 360, height: 64).clipped()
            let r = ImageRenderer(content: VStack(spacing: 8) { header; band })
            r.scale = 2
            try save(r.uiImage, "scene-\(s.rawValue)")
            try save(SkyImage.render(.preset(for: s)), "shield-\(s.rawValue)")
        }
    }
}

/// شاشة داخلية كما تظهر بعد الدخول إليها (زر الرجوع والعنوان)
private struct Pushed<Content: View>: View {
    @ViewBuilder var content: Content
    @State private var path = [1]

    var body: some View {
        NavigationStack(path: $path) {
            Theme.background.rootTitle("الإعدادات").navigationDestination(for: Int.self) { _ in content }
        }
    }
}

@Observable
private final class PagerState { var page = 77 }

private struct PagerHost: View {
    @Bindable var state: PagerState
    var body: some View {
        QuranPager(page: $state.page, style: PageStyle()) { _ in }.environment(\.layoutDirection, .leftToRight)
    }
}
