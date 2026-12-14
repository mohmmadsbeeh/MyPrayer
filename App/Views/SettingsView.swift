import SwiftUI
import UIKit

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(LocationProvider.self) private var location

    var body: some View {
        NavigationStack {
            Form {
                Section("الموقع") {
                    HStack {
                        Label(model.settings.placeName.isEmpty ? "غير محدد" : model.settings.placeName,
                              systemImage: "location.fill")
                        Spacer()
                        if location.isLocating { ProgressView() }
                    }
                    Button("تحديث الموقع") { location.request() }
                    if location.isDenied {
                        Button("فتح إعدادات الجهاز") {
                            if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                        }
                    }
                }

                Section("طريقة الحساب") {
                    Picker("الطريقة", selection: model.binding(\.method)) {
                        ForEach(CalcMethod.allCases) { m in Text(m.name).tag(m) }
                    }
                    .pickerStyle(.navigationLink)
                    Toggle("العصر على المذهب الحنفي", isOn: model.binding(\.hanafiAsr))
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
                                Text(a == 0 ? "بدون" : "\(a > 0 ? "+" : "")\(a) د")
                                    .foregroundStyle(.secondary).monospacedDigit()
                            }
                        }
                    }
                } header: {
                    Text("تعديل أوقات الأذان (دقائق)")
                } footer: {
                    Text("لمطابقة جدول مسجدك. يُضبط تلقائياً عند الاستيراد من صورة.")
                }

                Section("التنبيهات") {
                    Toggle("تنبيه عند الأذان", isOn: model.binding(\.notificationsEnabled))
                    Button("السماح بالتنبيهات") {
                        Task { _ = await NotificationScheduler.requestPermission(); model.refresh() }
                    }
                }

                Section {
                    LabeledContent("الإصدار", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")
                } footer: {
                    Text("صلاتي — تطبيق شخصي. كل بياناتك محفوظة على جهازك فقط.")
                }
            }
            .navigationTitle("الإعدادات")
        }
    }
}
