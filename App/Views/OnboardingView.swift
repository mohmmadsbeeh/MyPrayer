import FamilyControls
import SwiftUI

struct OnboardingView: View {
    @Environment(AppModel.self) private var model
    @Environment(LocationProvider.self) private var location
    @State private var step = 0
    @State private var showPicker = false
    @State private var showCity = false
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
                        Rectangle().fill(i == step ? Theme.paper : Theme.hairline)
                            .frame(width: i == step ? 22 : 8, height: 3)
                    }
                }
                .accessibilityElement()
                .accessibilityLabel(Text("الخطوة \(step + 1) من ٥"))
            }
            .padding(24)
            .foregroundStyle(.white)
            .animation(.easeOut(duration: 0.2), value: step)
        }
        .familyActivityPicker(isPresented: $showPicker, selection: $pickerSelection)
        .onChange(of: pickerSelection) { _, new in model.setSelection(new) }
        .sheet(isPresented: $showCity) { CitySearchView() }
    }

    @ViewBuilder
    private var content: some View {
        switch step {
        case 0:
            page(icon: "moon.stars.fill",
                 title: "صلاتي",
                 text: Text("صلِّ في وقتك. عند الأذان تُقفل التطبيقات التي تشغلك، ولا تُفتح حتى تصلي.")) {
                primary("ابدأ") { step = 1 }
            }
        case 1:
            page(icon: "location.fill",
                 title: "موقعك",
                 text: model.settings.hasLocation
                    ? Text("تم تحديد موقعك: \(model.settings.placeName)")
                    : Text("نحتاج موقعك لحساب أوقات الصلاة بدقة وإيجاد أقرب مسجد إليك.")) {
                if model.settings.hasLocation {
                    primary("التالي") { step = 2 }
                } else {
                    if !location.isDenied {
                        primary(location.isLocating ? "جارٍ التحديد…" : "السماح بالموقع") { location.request() }
                    } else {
                        Text("الموقع مرفوض. يمكنك اختيار مدينتك يدوياً، أو تفعيله من الإعدادات.")
                            .font(.app(.footnote)).multilineTextAlignment(.center)
                    }
                    if location.failed {
                        Text("تعذّر تحديد الموقع. جرّب مجدداً أو اختر مدينتك.")
                            .font(.app(.footnote)).multilineTextAlignment(.center)
                    }
                    secondary("اختيار المدينة يدوياً") { showCity = true }
                }
            }
        case 2:
            page(icon: "bell.badge.fill",
                 title: "التنبيهات",
                 text: Text("تنبيه عند كل أذان، وتذكير قبل إقامة مسجدك.")) {
                primary("السماح بالتنبيهات") {
                    Task {
                        await model.requestNotifications()
                        step = 3
                    }
                }
                secondary("تخطَّ") { step = 3 }
            }
        case 3:
            page(icon: "lock.shield.fill",
                 title: "قفل التطبيقات",
                 text: Text("اسمح لصلاتي باستخدام «مدة استخدام الجهاز» ثم اختر التطبيقات التي تُقفل وقت الصلاة.")) {
                if model.screenTimeStatus != .approved {
                    primary("السماح بمدة استخدام الجهاز") { Task { await model.requestScreenTime() } }
                } else {
                    Text(model.selectionSummary).font(.app(.headline))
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
                 text: Text("يمكنك اختيار مسجدك من تبويب «مسجدي» لمعرفة أوقات الإقامة.")) {
                primary("ابدأ") { model.update { $0.onboarded = true } }
            }
        }
    }

    private func page<Actions: View>(icon: String, title: LocalizedStringKey, text: Text,
                                     @ViewBuilder actions: () -> Actions) -> some View {
        VStack(spacing: 20) {
            Image(systemName: icon)
                .font(.system(size: 72))
                .foregroundStyle(Theme.gold)
                .accessibilityHidden(true)
            Text(title).font(.app(.largeTitle, .bold))
            text
                .font(.app(.body))
                .multilineTextAlignment(.center)
                .foregroundStyle(.white.opacity(0.85))
            VStack(spacing: 12) { actions() }.padding(.top, 12)
        }
    }

    private func primary(_ title: LocalizedStringKey, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.app(.headline))
                .frame(maxWidth: .infinity).padding(.vertical, 14)
                .background(Theme.brand).foregroundStyle(.white)
                .clipShape(RoundedRectangle(cornerRadius: Theme.corner))
        }
    }

    private func secondary(_ title: LocalizedStringKey, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Text(title) }.foregroundStyle(.white.opacity(0.9))
    }
}
