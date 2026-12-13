import FamilyControls
import SwiftUI

struct OnboardingView: View {
    @Environment(AppModel.self) private var model
    @Environment(LocationProvider.self) private var location
    @State private var step = 0
    @State private var showPicker = false
    @State private var pickerSelection = FamilyActivitySelection()

    var body: some View {
        ZStack {
            Theme.headerGradient.ignoresSafeArea()
            VStack(spacing: 24) {
                Spacer()
                content
                Spacer()
                HStack(spacing: 8) {
                    ForEach(0..<5) { i in
                        Capsule().fill(i == step ? Theme.gold : .white.opacity(0.3))
                            .frame(width: i == step ? 22 : 8, height: 8)
                    }
                }
            }
            .padding(24)
            .foregroundStyle(.white)
            .animation(.easeInOut, value: step)
        }
        .familyActivityPicker(isPresented: $showPicker, selection: $pickerSelection)
        .onChange(of: pickerSelection) { _, new in model.setSelection(new) }
    }

    @ViewBuilder
    private var content: some View {
        switch step {
        case 0:
            page(icon: "moon.stars.fill",
                 title: "صلاتي",
                 text: "صلِّ في وقتك. عند الأذان تُقفل التطبيقات التي تشغلك، ولا تُفتح حتى تصلي.") {
                primary("ابدأ") { step = 1 }
            }
        case 1:
            page(icon: "location.fill",
                 title: "موقعك",
                 text: model.settings.hasLocation
                    ? "تم تحديد موقعك: \(model.settings.placeName)"
                    : "نحتاج موقعك لحساب أوقات الصلاة بدقة وإيجاد أقرب مسجد إليك.") {
                if model.settings.hasLocation {
                    primary("التالي") { step = 2 }
                } else {
                    primary(location.isLocating ? "جارٍ التحديد…" : "السماح بالموقع") { location.request() }
                    if location.isDenied {
                        Text("الموقع مرفوض. فعّله من الإعدادات > الخصوصية > خدمات الموقع.")
                            .font(.footnote).multilineTextAlignment(.center)
                    }
                }
            }
        case 2:
            page(icon: "bell.badge.fill",
                 title: "التنبيهات",
                 text: "تنبيه عند كل أذان، وتذكير قبل إقامة مسجدك.") {
                primary("السماح بالتنبيهات") {
                    Task {
                        _ = await NotificationScheduler.requestPermission()
                        model.refresh()
                        step = 3
                    }
                }
                secondary("تخطَّ") { step = 3 }
            }
        case 3:
            page(icon: "lock.shield.fill",
                 title: "قفل التطبيقات",
                 text: "اسمح لصلاتي باستخدام «مدة استخدام الجهاز» ثم اختر التطبيقات التي تُقفل وقت الصلاة.") {
                if model.screenTimeStatus != .approved {
                    primary("السماح بمدة استخدام الجهاز") { Task { await model.requestScreenTime() } }
                } else {
                    Text(model.selectionSummary).font(.headline)
                    primary(model.hasSelection ? "تعديل التطبيقات" : "اختيار التطبيقات") {
                        pickerSelection = model.selection
                        showPicker = true
                    }
                    if model.hasSelection {
                        secondary("التالي") {
                            model.update { $0.lockEnabled = true }
                            step = 4
                        }
                    }
                }
                secondary("لاحقاً") { step = 4 }
            }
        default:
            page(icon: "checkmark.seal.fill",
                 title: "جاهز",
                 text: "يمكنك اختيار مسجدك من تبويب «مسجدي» لمعرفة أوقات الإقامة.") {
                primary("ابدأ") { model.update { $0.onboarded = true } }
            }
        }
    }

    private func page<Actions: View>(icon: String, title: String, text: String,
                                     @ViewBuilder actions: () -> Actions) -> some View {
        VStack(spacing: 20) {
            Image(systemName: icon)
                .font(.system(size: 72))
                .foregroundStyle(Theme.gold)
            Text(title).font(.largeTitle.bold())
            Text(text)
                .font(.body)
                .multilineTextAlignment(.center)
                .foregroundStyle(.white.opacity(0.85))
            VStack(spacing: 12) { actions() }.padding(.top, 12)
        }
    }

    private func primary(_ title: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.headline)
                .frame(maxWidth: .infinity).padding(.vertical, 14)
                .background(Theme.gold).foregroundStyle(.black)
                .clipShape(Capsule())
        }
    }

    private func secondary(_ title: String, _ action: @escaping () -> Void) -> some View {
        Button(title, action: action).foregroundStyle(.white.opacity(0.9))
    }
}
