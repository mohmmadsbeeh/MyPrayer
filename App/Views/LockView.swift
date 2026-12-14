import FamilyControls
import SwiftUI
import UIKit

struct LockView: View {
    @Environment(AppModel.self) private var model
    @State private var showPicker = false
    @State private var pickerSelection = FamilyActivitySelection()

    private let unlockOptions = [15, 30, 45, 60, 90, 120, 0]

    var body: some View {
        NavigationStack {
            Form {
            Group {
                if let lock = model.activeLock {
                    Section {
                        ActiveLockBanner(lock: lock)
                            .listRowInsets(EdgeInsets())
                    }
                }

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

                    Section("متى يبدأ القفل؟") {
                        Picker("البداية", selection: model.binding(\.lockTrigger)) {
                            ForEach(LockTrigger.allCases) { t in
                                Text(t.name).tag(t)
                            }
                        }
                        .disabled(model.mosque == nil)
                        Stepper("بعد \(model.settings.lockDelayMinutes) دقيقة",
                                value: model.binding(\.lockDelayMinutes), in: 0...30, step: 5)
                        Picker("يُفك تلقائياً بعد", selection: model.binding(\.autoUnlockMinutes)) {
                            ForEach(unlockOptions, id: \.self) { m in
                                Text(m == 0 ? "لا يُفك حتى أصلي" : "\(m) دقيقة").tag(m)
                            }
                        }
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
                                    Text("\(Format.time(w.start)) ← \(model.settings.autoUnlockMinutes == 0 ? "حتى تصلي" : Format.time(w.end))")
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
                        Text("يقفل التطبيقات الآن للتجربة؛ اضغط «صلّيت» لإنهائه. لا يُحسب من الفك الطارئ.")
                    }
                }
            }
            .themedRows()
}
            .themedList()
            .navigationTitle("قفل التطبيقات")
            .familyActivityPicker(isPresented: $showPicker, selection: $pickerSelection)
            .onChange(of: pickerSelection) { _, new in model.setSelection(new) }
        }
    }
}
