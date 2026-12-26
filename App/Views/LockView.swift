import FamilyControls
import SwiftUI
import UIKit

struct LockView: View {
    @Environment(AppModel.self) private var model
    @State private var showPicker = false
    @State private var pickerSelection = FamilyActivitySelection()

    var body: some View {
        NavigationStack {
            Form {
            Group {
                if model.screenTimeRevoked {
                    Section { ScreenTimeRevokedBanner().listRowInsets(EdgeInsets()) }
                }

                if model.screenTimeStatus != .approved {
                    Section {
                        Label("يحتاج القفل إذن «مدة استخدام الجهاز»", systemImage: "exclamationmark.shield")
                        Button("السماح الآن") { Task { await model.requestScreenTime() } }
                    }
                } else {
                    Section {
                        Toggle("قفل التطبيقات وقت الصلاة", isOn: model.binding(\.lockEnabled))
                            .disabled(!model.hasSelection)
                    } footer: {
                        Text(model.hasSelection ? "عند دخول وقت الصلاة تُقفل التطبيقات المختارة حتى تضغط «صلّيت»."
                                                : "اختر التطبيقات أولاً.")
                    }

                    Section("التطبيقات المقفلة") {
                        Button {
                            pickerSelection = model.selection
                            showPicker = true
                        } label: {
                            HStack {
                                Label("اختيار التطبيقات والمواقع", systemImage: "apps.iphone")
                                Spacer()
                                Text(model.selectionSummary).foregroundStyle(.secondary).font(.app(.footnote))
                            }
                        }
                        ForEach(Array(model.selection.applicationTokens.prefix(8)), id: \.self) { token in
                            Label(token)
                        }
                        ForEach(Array(model.selection.categoryTokens.prefix(5)), id: \.self) { token in
                            Label(token)
                        }
                    }

                    Section {
                        Picker("البداية", selection: model.binding(\.lockTrigger)) {
                            ForEach(LockTrigger.allCases) { t in
                                Text(t.name).tag(t)
                            }
                        }
                        .disabled(model.mosque == nil)
                        Stepper("بعد \(model.settings.lockDelayMinutes) دقيقة",
                                value: model.binding(\.lockDelayMinutes), in: 0...30, step: 5)
                    } header: {
                        Text("متى يبدأ القفل؟")
                    } footer: {
                        Text("يبقى القفل حتى تسجّل صلاتك أو يخرج وقتها: الفجر حتى الشروق، والعشاء حتى الفجر.")
                    }

                    Section {
                        Picker("ذكّرني لاحقاً بعد", selection: model.binding(\.snoozeMinutes)) {
                            ForEach([5, 10, 15], id: \.self) { m in Text("\(m) دقائق").tag(m) }
                        }
                    } footer: {
                        Text("«ذكّرني لاحقاً» يفتح التطبيقات لهذه المدة ثم يعود القفل إن لم تسجّل صلاتك.")
                    }

                    Section("الصلوات التي تُقفل عندها") {
                        ForEach(Salah.allCases) { s in
                            Toggle(isOn: Binding(
                                get: { model.settings.lockedPrayers.contains(s) },
                                set: { on in model.update { if on { $0.lockedPrayers.insert(s) } else { $0.lockedPrayers.remove(s) } } }
                            )) {
                                Label(s.name, systemImage: s.symbol)
                            }
                        }
                    }

                    if !model.upcomingLocks.isEmpty {
                        Section("الأقفال القادمة") {
                            ForEach(model.upcomingLocks) { w in
                                HStack {
                                    Text(w.salah.name(on: w.start))
                                    Spacer()
                                    Text("\(Format.time(w.start)) ← \(Format.time(w.end))")
                                        .foregroundStyle(.secondary)
                                        .font(.app(.footnote))
                                }
                            }
                        }
                    }

                    Section {
                        Picker("حد الفك الطارئ يومياً", selection: model.binding(\.emergencyDailyLimit)) {
                            ForEach([1, 2, 3, 5], id: \.self) { n in Text("\(n) مرات").tag(n) }
                            Text("بلا حد").tag(0)
                        }
                    } header: {
                        Text("الفك الطارئ")
                    } footer: {
                        Text("آخر ٧ أيام: \(model.emergencyCount(days: 7)) — اليوم: \(model.emergencyCount(days: 1))")
                    }

                    Section {
                        Button("جرّب القفل الآن") { model.testLock() }
                            .disabled(!model.hasSelection || model.activeLock != nil)
                    } footer: {
                        Text("يقفل التطبيقات الآن للتجربة؛ اضغط «صلّيت» داخل صلاتي لإنهائه. لا يُحسب من الفك الطارئ.")
                    }

                    ShortcutLockSection()
                    LockCheckSection()
                }
            }
            .themedRows()
}
            .themedList()
            .rootTitle("قفل التطبيقات")
            .familyActivityPicker(isPresented: $showPicker, selection: $pickerSelection)
            .onChange(of: pickerSelection) { _, new in model.setSelection(new) }
        }
    }
}

/// القفل عن طريق تطبيق الاختصارات: عند فتح تطبيق مختار وقت الصلاة يُقفل فوراً
struct ShortcutLockSection: View {
    @Environment(AppModel.self) private var model
    @State private var expanded: Bool

    init(expanded: Bool = false) { _expanded = State(initialValue: expanded) }

    private let steps = [
        "افتح تطبيق «الاختصارات»، ثم «الأتمتة»، ثم +",
        "اختر «التطبيق»، وحدّد التطبيقات التي تريد قفلها، واختر «عند الفتح»",
        "اختر «التشغيل فوراً»، وأطفئ «الإشعار عند التشغيل»",
        "ابحث عن «صلاتي»، واختر «اقفل إن كان وقت الصلاة»",
    ]

    var body: some View {
        Section {
            LabeledContent("آخر تشغيل", value: model.lastShortcutRun.map {
                "\(DayKey.of($0).suffix(5)) \(Format.time($0))"
            } ?? "لم يُضف بعد")
            DisclosureGroup("طريقة الإضافة", isExpanded: $expanded) {
                ForEach(Array(steps.enumerated()), id: \.offset) { i, step in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(Format.number(i + 1)).foregroundStyle(.secondary)
                        Text(step)
                    }
                    .font(.app(.footnote))
                }
            }
            Link("افتح الاختصارات", destination: URL(string: "shortcuts://")!)
        } header: {
            Text("القفل بالاختصارات")
        } footer: {
            Text("إن لم تُقفل التطبيقات وحدها: يُقفل التطبيق لحظة فتحه في وقت الصلاة. تضيفه مرة واحدة فقط.")
        }
    }
}

/// يبيّن إن كان iOS يوقظ القفل في وقته، وما حدث عند كل صلاة
struct LockCheckSection: View {
    @Environment(AppModel.self) private var model
    @State private var expanded: Bool
    @State private var results: [ProbeResult]
    @State private var running = false
    @State private var failure: String?

    init(expanded: Bool = false, results: [ProbeResult] = []) {
        _expanded = State(initialValue: expanded)
        _results = State(initialValue: results)
    }

    struct ProbeResult: Identifiable {
        let probe: LockScheduler.Probe
        /// بعد كم ثانية أيقظ iOS الإضافة. nil = لم يوقظها
        let seconds: Int?
        var id: String { probe.rawValue }
    }

    var body: some View {
        let trace = model.lockTrace
        Section {
            LabeledContent("أقفال مجدولة عند iOS", value: Format.number(LockScheduler.registeredCount))
            LabeledContent("آخر مرة شغّل iOS القفل", value: model.lastMonitorWake.map(stamp) ?? String(localized: "لم يحدث بعد"))
            LabeledContent("توقيع جزء القفل", value: signing)
            Button { Task { await runProbes() } } label: {
                HStack {
                    Text(running ? "لحظات، لا تغلق التطبيق" : "افحص القفل التلقائي")
                    Spacer()
                    if running { ProgressView() }
                }
            }
            .disabled(running)
            if let failure { Text("رفض iOS الفحص: \(failure)").font(.app(.footnote)) }
            ForEach(results) { r in
                LabeledContent("التشغيل \(r.probe.label)", value: r.seconds.map { "يعمل (\(Format.number($0)) ث)" } ?? "لا يعمل")
            }
            if !trace.isEmpty {
                DisclosureGroup("ما حدث عند أوقات الصلاة", isExpanded: $expanded) {
                    ForEach(Array(trace.prefix(15).enumerated()), id: \.offset) { _, t in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(t.text)
                            Text(stamp(t.date)).foregroundStyle(.secondary)
                        }
                        .font(.app(.footnote))
                    }
                }
            }
        } header: {
            Text("فحص القفل")
        } footer: {
            Text("«افحص القفل التلقائي» يتأكد خلال نصف دقيقة أن iOS يشغّل القفل وحده، دون انتظار الصلاة.")
        }
    }

    private var signing: String {
        guard let p = MonitorSigning.problems() else { return "غير معروف" }
        return p.isEmpty ? "سليم" : p.joined(separator: "، ")
    }

    private func runProbes() async {
        running = true
        results = []
        let start = Date()
        failure = LockScheduler.startProbes(now: start)
        var found: [LockScheduler.Probe: Int] = [:]
        if failure == nil {
            for _ in 0..<30 where found.count < LockScheduler.Probe.allCases.count {
                try? await Task.sleep(for: .seconds(1))
                let wakes = SharedStore.shared.wakes
                for p in LockScheduler.Probe.allCases where found[p] == nil {
                    if let d = wakes[p.name.rawValue], d >= start { found[p] = Int(d.timeIntervalSince(start).rounded(.up)) }
                }
            }
            results = LockScheduler.Probe.allCases.map { ProbeResult(probe: $0, seconds: found[$0]) }
        }
        LockScheduler.stopProbes()
        running = false
    }

    private func stamp(_ d: Date) -> String { "\(DayKey.of(d).suffix(5)) \(Format.time(d))" }
}
