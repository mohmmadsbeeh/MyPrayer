import SwiftUI
import UniformTypeIdentifiers

/// ورقة تنبيه صلاة واحدة: أذان (مع اختيار الصوت ومعاينته) / نغمة / صامت
struct AlertSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let salah: Salah

    @State private var voices: [AdhanVoice] = AdhanLibrary.all()
    @State private var showImporter = false
    @State private var renaming: AdhanVoice?
    @State private var newName = ""
    @State private var importing = false
    @State private var message: String?
    @State private var confirmDelete: AdhanVoice?
    private var player: AdhanPlayer { AdhanPlayer.shared }

    private var alert: SalahAlert { model.settings.alert(for: salah) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("تنبيه صلاة \(salah.name)")
                    .font(.app(.title2, .bold))
                    .padding(.bottom, 4)
                if !model.settings.notificationsEnabled {
                    Text("التنبيهات متوقفة من الإعدادات.")
                        .font(.app(.footnote))
                        .foregroundStyle(Theme.alarm)
                }

                // النوع
                HStack(spacing: 0) {
                    ForEach(AlertKind.allCases) { k in
                        Button { set(kind: k) } label: {
                            Label(k.title, systemImage: k.symbol)
                                .font(.app(.callout, alert.kind == k ? .semibold : .regular))
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .foregroundStyle(alert.kind == k ? Theme.charcoal : Theme.paper)
                                .background(alert.kind == k ? Theme.mint : .clear)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(alert.kind == k ? .isSelected : [])
                    }
                }
                .overlay(RoundedRectangle(cornerRadius: Theme.corner).stroke(Theme.outline, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: Theme.corner))
                .padding(.vertical, 16)

                switch alert.kind {
                case .adhan: voiceList
                case .tone:
                    note("نغمة التنبيه الافتراضية في iOS.")
                case .silent:
                    note("إشعار بلا صوت. القفل والنشاط الحي يعملان كالعادة.")
                }
            }
            .padding(20)
        }
        .scrollIndicators(.hidden)
        .foregroundStyle(Theme.paper)
        .presentationDetents([.medium, .large])
        .presentationBackground(Theme.card)
        .presentationCornerRadius(28)
        .onDisappear { if player.isPreview { player.stop() } }
        // كل ملف قابل للاختيار: بعض التطبيقات لا تعرّف ملفات mp3 كصوت فتظهر رمادية؛ نفحص المحتوى بعدها
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.audio, .audiovisualContent, .data]) { result in
            switch result {
            case .success(let url): add(url)
            case .failure(let error): message = error.localizedDescription
            }
        }
        .alert("اسم الأذان", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } }),
               presenting: renaming) { v in
            TextField("مثلاً: أذان مسجدي", text: $newName)
            Button("حفظ") { rename(v) }
            Button("إلغاء", role: .cancel) {}
        }
        .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("حسناً") {}
        }
        .confirmationDialog("حذف هذا الأذان؟", isPresented: Binding(get: { confirmDelete != nil },
                                                                 set: { if !$0 { confirmDelete = nil } }),
                            titleVisibility: .visible, presenting: confirmDelete) { v in
            Button("حذف", role: .destructive) { delete(v) }
        }
    }

    // MARK: قائمة الأصوات

    private var voiceList: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(voices) { v in voiceRow(v) }

            Button { showImporter = true } label: {
                HStack {
                    if importing {
                        ProgressView().tint(Theme.paper)
                        Text("جارٍ التحويل…")
                    } else {
                        Label("أضف أذانك الخاص", systemImage: "plus")
                    }
                    Spacer()
                }
                .font(.app(.body, .medium))
                .frame(minHeight: 52)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(importing)
            .overlay(alignment: .top) { Rectangle().fill(Theme.hairline).frame(height: 1) }

            note("الإشعار يُسمع مقطعاً أقل من ٣٠ ثانية (حد iOS). افتح الإشعار، أو اترك التطبيق مفتوحاً وقت الأذان، ليُشغَّل الأذان كاملاً.")
        }
    }

    private func voiceRow(_ v: AdhanVoice) -> some View {
        let selected = alert.voice == v.id
        let playing = player.isPlaying(v)
        return HStack(spacing: 10) {
            Button { set(voice: v) } label: {
                HStack(spacing: 10) {
                    Image(systemName: "checkmark")
                        .opacity(selected ? 1 : 0)
                        .frame(width: 18)
                        .foregroundStyle(Theme.mosqueGreenLight)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(v.name).font(.app(.body, selected ? .semibold : .regular))
                        if v.fajr {
                            Text("فيه «الصلاة خير من النوم»").font(.app(.caption)).foregroundStyle(Theme.paperMute)
                        } else if !v.isBuiltin {
                            Text("أذانك الخاص").font(.app(.caption)).foregroundStyle(Theme.paperMute)
                        }
                    }
                    Spacer(minLength: 4)
                }
                .frame(minHeight: 52)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(selected ? .isSelected : [])

            Button {
                if playing { player.stop() } else { player.play(v, preview: true) }
            } label: {
                Image(systemName: playing ? "stop.fill" : "play.fill")
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(playing ? "إيقاف" : "معاينة \(v.name)"))

            if !v.isBuiltin {
                Menu {
                    Button { newName = v.name; renaming = v } label: { Label("إعادة تسمية", systemImage: "pencil") }
                    Button(role: .destructive) { confirmDelete = v } label: { Label("حذف", systemImage: "trash") }
                } label: {
                    Image(systemName: "ellipsis").foregroundStyle(Theme.paperMute).frame(width: 36, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(Text("خيارات \(v.name)"))
            }
        }
        .overlay(alignment: .top) { Rectangle().fill(Theme.hairline).frame(height: 1) }
    }

    private func note(_ text: LocalizedStringKey) -> some View {
        Text(text)
            .font(.app(.footnote))
            .foregroundStyle(Theme.paperMute)
            .padding(.top, 12)
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: أفعال

    private func set(kind: AlertKind) {
        var a = alert
        a.kind = kind
        model.update { $0.setAlert(a, for: salah) }
        if kind != .adhan, player.isPreview { player.stop() }
    }

    private func set(voice v: AdhanVoice) {
        model.update { $0.setAlert(SalahAlert(kind: .adhan, voice: v.id), for: salah) }
    }

    private func add(_ url: URL) {
        importing = true
        Task {
            do {
                let v = try await AdhanImporter.importFile(url, name: url.deletingPathExtension().lastPathComponent)
                voices = AdhanLibrary.all()
                set(voice: v)
            } catch {
                SharedStore.shared.recordError("Adhan import (\(url.pathExtension)): \(error)")
                message = String(localized: "تعذّر استيراد الصوت: \(error.localizedDescription)")
            }
            importing = false
        }
    }

    private func rename(_ v: AdhanVoice) {
        let name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        AdhanLibrary.setName(name, for: v.id)
        voices = AdhanLibrary.all()
    }

    private func delete(_ v: AdhanVoice) {
        if player.isPlaying(v) { player.stop() }
        AdhanLibrary.delete(v.id)
        // أي صلاة كانت عليه ترجع لصوتها الافتراضي
        model.update { st in
            for s in Salah.allCases where st.alert(for: s).voice == v.id {
                var a = st.alert(for: s)
                a.voice = AdhanVoice.defaultID(for: s)
                st.setAlert(a, for: s)
            }
        }
        voices = AdhanLibrary.all()
    }
}

/// «الأذان · إيقاف»: يظهر أثناء تشغيل الأذان كاملاً
struct AdhanBar: View {
    private var player: AdhanPlayer { AdhanPlayer.shared }

    var body: some View {
        if let v = player.current, !player.isPreview {
            HStack(spacing: 14) {
                Image(systemName: "speaker.wave.2.fill").foregroundStyle(Theme.mosqueGreenLight)
                VStack(alignment: .leading, spacing: 0) {
                    Text("الأذان").font(.app(.callout, .semibold))
                    Text(v.name).font(.app(.caption)).foregroundStyle(Theme.paperMute)
                }
                Spacer(minLength: 8)
                Button("إيقاف") { player.stop() }
                    .font(.app(.callout, .semibold))
                    .frame(minWidth: 44, minHeight: 44)
            }
            .padding(.horizontal, 16)
            .background(Theme.cardAlt, in: RoundedRectangle(cornerRadius: Theme.corner))
            .overlay(RoundedRectangle(cornerRadius: Theme.corner).stroke(Theme.outline, lineWidth: 1))
            .foregroundStyle(Theme.paper)
            .padding(.horizontal, 16)
            .transition(.opacity)
        }
    }
}

/// حقوق الأصوات المضمّنة (شرط رخصة CC BY لأذان مالمو)
struct SoundCreditsView: View {
    var body: some View {
        List {
            ForEach(AdhanVoice.builtins) { v in
                VStack(alignment: .leading, spacing: 4) {
                    Text(v.name).font(.app(.body, .semibold))
                    if let c = v.credit {
                        Text(c).font(.caption).foregroundStyle(Theme.paperMute)
                            .environment(\.layoutDirection, .leftToRight)
                    }
                }
                .padding(.vertical, 4)
            }
            Section {
                Link("CC BY 3.0", destination: URL(string: "https://creativecommons.org/licenses/by/3.0/")!)
                Link("CC0 1.0", destination: URL(string: "https://creativecommons.org/publicdomain/zero/1.0/")!)
            } footer: {
                Text("قُصّت الأصوات وحُوّلت لتناسب الإشعارات. الأصوات التي تضيفها بنفسك تبقى على جهازك فقط.")
            }
        }
        .themedList()
        .navigationTitle("حقوق الأصوات")
        .navigationBarTitleDisplayMode(.inline)
    }
}
