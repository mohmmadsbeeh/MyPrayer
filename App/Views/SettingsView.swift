import AVFoundation
import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(LocationProvider.self) private var location

    @State private var showCity = false
    @State private var showSoundImporter = false
    @State private var showBackupImporter = false
    @State private var exportURL: URL?
    @State private var confirmErase = false
    @State private var sounds = AdhanSounds.all()
    @State private var player: AVAudioPlayer?
    @State private var message: String?

    var body: some View {
        Form {
            Group {
            locationSection
            calculationSection
            notificationSection
            soundsSection
            displaySection
            dataSection
            aboutSection
        }
            .themedRows()
}
        .themedList()
        .navigationTitle("الإعدادات")
        .sheet(isPresented: $showCity) { CitySearchView() }
        .fileImporter(isPresented: $showSoundImporter, allowedContentTypes: [.audio]) { result in
            if case .success(let url) = result {
                do {
                    _ = try AdhanSounds.importFile(url, name: url.deletingPathExtension().lastPathComponent)
                    sounds = AdhanSounds.all()
                    message = String(localized: "أُضيف الصوت. اختره لأي صلاة بالأسفل.")
                } catch {
                    message = String(localized: "تعذّر استيراد الصوت: \(error.localizedDescription)")
                }
            }
        }
        .fileImporter(isPresented: $showBackupImporter, allowedContentTypes: [.json]) { result in
            if case .success(let url) = result {
                do {
                    try model.importBackup(from: url)
                    message = String(localized: "تمت استعادة النسخة الاحتياطية.")
                } catch {
                    message = String(localized: "الملف غير صالح: \(error.localizedDescription)")
                }
            }
        }
        .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("حسناً") {}
        }
        .confirmationDialog("حذف كل البيانات؟", isPresented: $confirmErase, titleVisibility: .visible) {
            Button("حذف كل شيء", role: .destructive) { model.eraseEverything() }
            Button("إلغاء", role: .cancel) {}
        } message: {
            Text("يُحذف سجل الصلوات والإعدادات والمسجد والأصوات من هذا الجهاز ومن iCloud. لا يمكن التراجع.")
        }
    }

    // MARK: Sections

    private var locationSection: some View {
        Section("الموقع") {
            HStack {
                Label(model.settings.placeName.isEmpty ? String(localized: "غير محدد") : model.settings.placeName,
                      systemImage: model.settings.manualLocation ? "mappin" : "location.fill")
                Spacer()
                if location.isLocating { ProgressView() }
            }
            if model.settings.manualLocation {
                Text("موقع يدوي — لا يتغير تلقائياً عند السفر").font(.app(.caption)).foregroundStyle(.secondary)
                Button("استخدام موقعي الحالي (GPS)") {
                    model.useGPS()
                    location.request()
                }
            } else {
                Button("تحديث الموقع") { location.request() }
            }
            Button("اختيار مدينة يدوياً") { showCity = true }
            if location.isDenied {
                Button("فتح إعدادات الجهاز") { openSettings() }
            }
            if location.failed {
                Text("تعذّر تحديد الموقع.").font(.app(.caption)).foregroundStyle(.red)
            }
        }
    }

    private var calculationSection: some View {
        Group {
            Section("طريقة الحساب") {
                Picker("الطريقة", selection: model.binding(\.method)) {
                    ForEach(CalcMethod.allCases) { m in Text(m.name).tag(m) }
                }
                .pickerStyle(.navigationLink)
                Toggle("العصر على المذهب الحنفي", isOn: model.binding(\.hanafiAsr))
                Picker("خطوط العرض العليا", selection: model.binding(\.highLatRule)) {
                    ForEach(HighLatRule.allCases) { r in Text(r.name).tag(r) }
                }
            }

            Section {
                ForEach(Salah.allCases) { s in
                    Stepper(value: Binding(
                        get: { model.settings.adjustment(for: s) },
                        set: { v in model.update { $0.adhanAdjust[s.rawValue] = v == 0 ? nil : v } }
                    ), in: -30...30) {
                        HStack {
                            Text(s.name)
                            Spacer()
                            let a = model.settings.adjustment(for: s)
                            Text(a == 0 ? String(localized: "بدون") : "\(a > 0 ? "+" : "")\(Format.number(a))")
                                .foregroundStyle(.secondary).monospacedDigit()
                        }
                    }
                }
            } header: {
                Text("تعديل أوقات الأذان (دقائق)")
            } footer: {
                Text("لمطابقة جدول مسجدك. يُضبط تلقائياً عند الاستيراد من صورة.")
            }

            Section {
                Stepper(value: model.binding(\.hijriAdjust), in: -2...2) {
                    HStack {
                        Text("تعديل التاريخ الهجري")
                        Spacer()
                        Text(Format.hijri(Date(), adjust: model.settings.hijriAdjust))
                            .font(.app(.footnote)).foregroundStyle(.secondary)
                    }
                }
            } footer: {
                Text("حسب رؤية الهلال في بلدك.")
            }
        }
    }

    private var notificationSection: some View {
        Section {
            switch model.notificationStatus {
            case .denied:
                Label("التنبيهات مرفوضة في إعدادات الجهاز", systemImage: "bell.slash.fill").foregroundStyle(.red)
                Button("فتح إعدادات الجهاز") { openSettings() }
            case .notDetermined:
                Button("السماح بالتنبيهات") { Task { await model.requestNotifications() } }
            default:
                EmptyView()
            }
            Toggle("التنبيهات", isOn: model.binding(\.notificationsEnabled))
            if model.settings.notificationsEnabled {
                ForEach(Salah.allCases) { s in
                    Toggle(isOn: Binding(
                        get: { model.settings.adhanNotify.contains(s) },
                        set: { on in model.update { if on { $0.adhanNotify.insert(s) } else { $0.adhanNotify.remove(s) } } }
                    )) {
                        Label(String(localized: "أذان \(s.name)"), systemImage: s.symbol)
                    }
                }
                Picker("تذكير قبل الأذان", selection: model.binding(\.preAdhanMinutes)) {
                    Text("بدون").tag(0)
                    ForEach([5, 10, 15, 20, 30], id: \.self) { m in Text("\(m) دقيقة").tag(m) }
                }
                Toggle("تذكير قبل إقامة مسجدي", isOn: model.binding(\.iqamaNotify))
                Toggle("منبّه الفجر المتكرر", isOn: model.binding(\.fajrAlarm))
                if model.settings.fajrAlarm {
                    Stepper("يتكرر \(model.settings.fajrAlarmRepeats) مرات كل ٥ دقائق",
                            value: model.binding(\.fajrAlarmRepeats), in: 1...6)
                }
            }
        } header: {
            Text("التنبيهات")
        } footer: {
            Text("منبّه الفجر يعيد التنبيه حتى تضغط «صلّيت» أو يحين الشروق.")
        }
    }

    private var soundsSection: some View {
        Section {
            Button { showSoundImporter = true } label: {
                Label("إضافة صوت أذان من الملفات", systemImage: "plus.circle")
            }
            ForEach(sounds) { sound in
                HStack {
                    Text(sound.title)
                    Spacer()
                    Button { play(sound) } label: { Image(systemName: "play.circle") }
                        .buttonStyle(.borderless)
                        .accessibilityLabel(Text("تشغيل \(sound.title)"))
                }
                .swipeActions {
                    Button(role: .destructive) {
                        AdhanSounds.delete(sound)
                        model.update { s in
                            for (k, v) in s.adhanSound where v == sound.file { s.adhanSound[k] = nil }
                        }
                        sounds = AdhanSounds.all()
                    } label: { Label("حذف", systemImage: "trash") }
                }
            }
            if !sounds.isEmpty {
                ForEach(Salah.allCases) { s in
                    Picker(s.name, selection: Binding(
                        get: { model.settings.adhanSound[s.rawValue] ?? "" },
                        set: { v in model.update { $0.adhanSound[s.rawValue] = v.isEmpty ? nil : v } }
                    )) {
                        Text("الصوت الافتراضي").tag("")
                        ForEach(sounds) { sound in Text(sound.title).tag(sound.file) }
                    }
                }
            }
        } header: {
            Text("صوت الأذان")
        } footer: {
            Text("يُستخدم أول ٢٩ ثانية من الملف (حد iOS لأصوات التنبيهات).")
        }
    }

    private var displaySection: some View {
        Section {
            Toggle("عدّ تنازلي على شاشة القفل (نشاط حيّ)", isOn: model.binding(\.liveActivity))
            Button("لغة التطبيق") { openSettings() }
        } header: {
            Text("العرض")
        } footer: {
            Text("اللغة: العربية أو English أو Türkçe، من إعدادات الجهاز لهذا التطبيق.")
        }
    }

    private var dataSection: some View {
        Section {
            Toggle("المزامنة عبر iCloud", isOn: model.binding(\.iCloudSync))
            Button {
                exportURL = try? model.exportBackup()
            } label: {
                Label("إنشاء نسخة احتياطية", systemImage: "square.and.arrow.up")
            }
            if let exportURL {
                ShareLink(item: exportURL) { Label("مشاركة الملف", systemImage: "doc") }
            }
            Button { showBackupImporter = true } label: {
                Label("استعادة من نسخة احتياطية", systemImage: "square.and.arrow.down")
            }
            Button("حذف كل البيانات", role: .destructive) { confirmErase = true }
        } header: {
            Text("البيانات والخصوصية")
        } footer: {
            Text("كل بياناتك على جهازك وفي iCloud الخاص بك فقط. لا خوادم ولا تتبّع.")
        }
    }

    private var aboutSection: some View {
        Section {
            LabeledContent("الإصدار", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")
            if !model.diagnostics.isEmpty {
                DisclosureGroup("سجل الأخطاء") {
                    ForEach(model.diagnostics, id: \.self) { Text($0).font(.caption2.monospaced()) }
                }
            }
        } footer: {
            Text("صلاتي — تطبيق شخصي.")
        }
    }

    // MARK: Helpers

    private func openSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
    }

    private func play(_ sound: AdhanSounds.Sound) {
        guard let url = AdhanSounds.url(sound) else { return }
        player = try? AVAudioPlayer(contentsOf: url)
        player?.play()
    }
}
