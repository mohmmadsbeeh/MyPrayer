import SwiftUI

/// منبّه الفجر: وقته ونغمته وإيقافه بتصوير السجادة
struct FajrAlarmView: View {
    @Environment(AppModel.self) private var model
    @State private var scan: RugScanView.Mode?
    @State private var registered = Rug.isRegistered
    @State private var asking = false

    private static let options = [0, 5, 10, 15, 20, 30, 45, 60]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                VStack(spacing: 0) {
                    master
                    Group {
                        line
                        time
                        line
                        tone
                        if FajrAlarm.isSupported {
                            line
                            scanning
                        }
                    }
                    .opacity(model.settings.fajrAlarm ? 1 : 0.45)
                    .disabled(!model.settings.fajrAlarm)
                }
                .padding(16)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.cardCorner))
                footer
            }
            .padding(16)
        }
        .foregroundStyle(Theme.paper)
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle("منبّه الفجر")
        .navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(item: $scan) { mode in
            RugScanView(mode: mode) { ok in
                if mode == .register, ok {
                    registered = true
                    model.update { $0.fajrAlarmScan = true }
                    FajrAlarm.resync()
                }
                scan = nil
            }
        }
    }

    private var line: some View { Rectangle().fill(Theme.hairline).frame(height: 1).padding(.vertical, 14) }

    private var master: some View {
        Toggle(isOn: Binding(get: { model.settings.fajrAlarm }, set: { setOn($0) })) {
            HStack(spacing: 14) {
                Image(systemName: "alarm.fill")
                    .font(.system(size: 18))
                    .foregroundStyle(Theme.mint)
                    .frame(width: 46, height: 46)
                    .background(Theme.mintSoft, in: RoundedRectangle(cornerRadius: 14))
                VStack(alignment: .leading, spacing: 2) {
                    Text("منبّه الفجر").font(.app(size: 19, .bold))
                    Text(FajrAlarm.isSupported ? "منبّه عالي بشاشة كاملة، حتى لو الجوال صامت"
                                               : "إشعارات تتكرر حتى تسجّل الصلاة")
                        .font(.app(.footnote)).foregroundStyle(Theme.paperMute)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .tint(Theme.brandDark)
        .disabled(asking)
    }

    private var time: some View {
        Menu {
            Picker("وقت المنبّه", selection: model.binding(\.fajrAlarmBefore)) {
                ForEach(Self.options, id: \.self) { Text(before($0)).tag($0) }
            }
        } label: { row("وقت المنبّه", before(model.settings.fajrAlarmBefore)) }
    }

    private func before(_ minutes: Int) -> String {
        minutes == 0 ? String(localized: "وقت الأذان") : String(localized: "قبل الفجر بـ\(minutes) د")
    }

    private var tone: some View {
        NavigationLink { AlarmToneView() } label: {
            row("نغمة المنبّه", AdhanLibrary.voice(model.settings.fajrAlarmSound)?.name ?? String(localized: "النغمة الافتراضية"))
        }
    }

    private func row(_ title: LocalizedStringKey, _ value: String) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.app(size: 17, .semibold)).foregroundStyle(Theme.paper)
                Text(value).font(.app(.callout)).foregroundStyle(Theme.mint)
            }
            Spacer()
            Image(systemName: "chevron.forward").font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.paperMute)
        }
        .contentShape(Rectangle())
    }

    private var scanning: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle(isOn: Binding(get: { model.settings.fajrAlarmScan && registered }, set: { on in
                if on, !registered { scan = .register } else { model.update { $0.fajrAlarmScan = on } }
            })) { Text("صوّر لتوقفه").font(.app(size: 17, .semibold)) }
                .tint(Theme.brandDark)
            Text("المنبّه ما بيوقف إلا لما تصوّر سجادة صلاتك. إذا تركته بلا تصوير، يرجع يرنّ.")
                .font(.app(.footnote)).foregroundStyle(Theme.paperMute)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 12) {
                RugPicture(photo: registered ? Rug.image : nil)
                VStack(alignment: .leading, spacing: 2) {
                    Text("سجادة الصلاة").font(.app(size: 16, .semibold))
                    Text("حطّها مكان ما تصلي الفجر").font(.app(.caption)).foregroundStyle(Theme.paperMute)
                }
                Spacer(minLength: 4)
                Button { scan = registered ? .tryOut : .register } label: {
                    Label(registered ? "جرّب" : "صوّرها", systemImage: "camera")
                        .font(.app(.callout, .semibold))
                        .foregroundStyle(Theme.mint)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 44)
                        .background(Theme.card, in: Capsule())
                        .overlay(Capsule().stroke(Theme.outline, lineWidth: 1))
                }
                .buttonStyle(PressableStyle())
            }
            .padding(12)
            .background(Theme.cardAlt, in: RoundedRectangle(cornerRadius: 18))
            if registered {
                Button("صوّر سجادة ثانية بدلها") { scan = .register }
                    .font(.app(.footnote, .medium))
                    .foregroundStyle(Theme.mint)
                    .frame(minHeight: 36)
            }
        }
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 8) {
            if FajrAlarm.isDenied {
                Label("المنبّهات غير مسموحة لصلاتي في إعدادات الجهاز، فستصلك إشعارات بدلها.", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(Theme.alarm)
                Button("فتح إعدادات الجهاز") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                }
                .foregroundStyle(Theme.mint)
            }
            if model.settings.fajrAlarm, let next = nextRing {
                Text("المنبّه القادم: \(Format.shortDate(next))، \(Format.time(next))")
            }
            Text(model.settings.fajrAlarmScan && registered
                 ? "يرنّ كل ٥ دقائق حتى تصوّر السجادة أو تسجّل «صلّيت» أو تشرق الشمس."
                 : "يرنّ كل ١٠ دقائق حتى تسجّل «صلّيت» أو تشرق الشمس.")
        }
        .font(.app(.footnote))
        .foregroundStyle(Theme.paperMute)
        .padding(.horizontal, 6)
    }

    private var nextRing: Date? {
        FajrAlarm.rings(now: Date(), settings: model.settings, log: model.log, done: FajrAlarm.done, scan: false).first?.date
    }

    private func setOn(_ on: Bool) {
        guard on else { model.update { $0.fajrAlarm = false }; return }
        asking = true
        Task {
            let ok = await FajrAlarm.requestAuthorization()
            model.update { $0.fajrAlarm = true; $0.fajrAlarmSystem = ok }
            asking = false
        }
    }
}

extension RugScanView.Mode: Identifiable {
    var id: Self { self }
}

/// صورة السجادة، أو رسم سجادة إن لم تُصوَّر بعد
private struct RugPicture: View {
    let photo: UIImage?

    var body: some View {
        Group {
            if let photo {
                Image(uiImage: photo).resizable().scaledToFill()
            } else {
                Canvas { ctx, size in
                    let r = CGRect(x: size.width * 0.27, y: size.height * 0.16, width: size.width * 0.46, height: size.height * 0.68)
                    for y in [r.minY - 4, r.maxY] {
                        for i in 0...8 {
                            let x = r.minX + r.width * Double(i) / 8
                            ctx.stroke(Path { $0.move(to: CGPoint(x: x, y: y)); $0.addLine(to: CGPoint(x: x, y: y + 4)) },
                                       with: .color(Theme.gold), lineWidth: 1)
                        }
                    }
                    ctx.fill(Path(r), with: .color(Theme.brandDark))
                    ctx.stroke(Path(r.insetBy(dx: 2.5, dy: 2.5)), with: .color(Theme.gold), lineWidth: 1.2)
                    let a = r.insetBy(dx: 6, dy: 7)
                    let arch = Path { p in
                        p.move(to: CGPoint(x: a.minX, y: a.maxY))
                        p.addLine(to: CGPoint(x: a.minX, y: a.minY + a.height * 0.34))
                        p.addQuadCurve(to: CGPoint(x: a.midX, y: a.minY), control: CGPoint(x: a.minX, y: a.minY + 3))
                        p.addQuadCurve(to: CGPoint(x: a.maxX, y: a.minY + a.height * 0.34), control: CGPoint(x: a.maxX, y: a.minY + 3))
                        p.addLine(to: CGPoint(x: a.maxX, y: a.maxY))
                        p.closeSubpath()
                    }
                    ctx.fill(arch, with: .color(Theme.mintSoft))
                    ctx.stroke(arch, with: .color(Theme.mint), lineWidth: 1)
                }
            }
        }
        .frame(width: 58, height: 58)
        .background(Theme.card)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .accessibilityHidden(true)
    }
}

/// نغمة المنبّه: نغمة iOS أو أحد الأذانات
private struct AlarmToneView: View {
    @Environment(AppModel.self) private var model
    private var player: AdhanPlayer { AdhanPlayer.shared }

    var body: some View {
        List {
            Group {
                row(id: "", name: String(localized: "النغمة الافتراضية"), voice: nil)
                ForEach(AdhanLibrary.all()) { row(id: $0.id, name: $0.name, voice: $0) }
            }
            .themedRows()
        }
        .themedList()
        .navigationTitle("نغمة المنبّه")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { if player.isPreview { player.stop() } }
    }

    private func row(id: String, name: String, voice: AdhanVoice?) -> some View {
        let on = model.settings.fajrAlarmSound == id
        return HStack {
            Button { model.update { $0.fajrAlarmSound = id } } label: {
                HStack {
                    Image(systemName: "checkmark").foregroundStyle(Theme.mint).opacity(on ? 1 : 0)
                    Text(name).font(.app(.body, on ? .semibold : .regular))
                    Spacer()
                }
                .contentShape(Rectangle())
            }
            .accessibilityAddTraits(on ? .isSelected : [])
            if let voice {
                let playing = player.isPlaying(voice)
                Button { if playing { player.stop() } else { player.play(voice, preview: true) } } label: {
                    Image(systemName: playing ? "stop.fill" : "play.fill").frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .accessibilityLabel(Text(playing ? "إيقاف" : "معاينة \(voice.name)"))
            }
        }
        .buttonStyle(.plain)
    }
}
