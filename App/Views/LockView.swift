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
                    LockSettings {
                        pickerSelection = model.selection
                        showPicker = true
                    }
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

/// أقسام القفل بعد السماح بـ«مدة استخدام الجهاز»
struct LockSettings: View {
    @Environment(AppModel.self) private var model
    let chooseApps: () -> Void

    var body: some View {
        Section {
            Toggle(model.hasSelection ? "اقفل التطبيقات حتى أصلّي" : "اختر التطبيقات أولاً لتشغيل القفل",
                   isOn: model.binding(\.lockEnabled))
                .disabled(!model.hasSelection)
        }

        Section("التطبيقات المقفلة") {
            Button(action: chooseApps) {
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
            Picker("يبدأ القفل", selection: model.binding(\.lockTrigger)) {
                ForEach(LockTrigger.allCases) { t in
                    Text(t.name).tag(t)
                }
            }
            .disabled(model.mosque == nil)
            Stepper("تأخير بداية القفل: \(model.settings.lockDelayMinutes) د",
                    value: model.binding(\.lockDelayMinutes), in: 0...30, step: 5)
        }

        Section("فتح التطبيقات قبل الصلاة") {
            Picker("«ذكّرني لاحقاً» يفتحها", selection: model.binding(\.snoozeMinutes)) {
                ForEach([5, 10, 15], id: \.self) { m in Text("\(m) د").tag(m) }
            }
            Picker("التخطي الطارئ في اليوم", selection: model.binding(\.emergencyDailyLimit)) {
                Text("مرة").tag(1)
                Text("مرتان").tag(2)
                ForEach([3, 5], id: \.self) { n in Text("\(n) مرات").tag(n) }
                Text("بلا حد").tag(0)
            }
            LabeledContent("تخطّيت آخر ٧ أيام", value: Format.number(model.emergencyCount(days: 7)))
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
            Button("جرّب القفل الآن («صلّيت» تنهيه)") { model.testLock() }
                .disabled(!model.hasSelection || model.activeLock != nil)
        }
    }
}
