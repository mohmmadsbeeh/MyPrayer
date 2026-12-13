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
