import SwiftUI

/// ورقة السنن: قوس اليوم وعليه أوقات التذكير، ثم المربعات، ثم سجل اليوم
struct SunnahSheet: View {
    @Environment(AppModel.self) private var model
    @State private var selected: Sunnah = .witr
    /// أثناء السحب: نحفظ عند رفع الإصبع فقط
    @State private var draft: [Sunnah: Int] = [:]
    @State private var editing: Sunnah?

    var body: some View {
        TimelineView(.everyMinute) { ctx in
            let now = ctx.date
            let date = Sunnah.activeDate(now: now, settings: model.settings)
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    SheetHeader(title: "السنن", detail: "تذكير لكل صلاة سنّة.", isOn: reminders)
                    if let today = model.times(on: now), let day = model.times(on: date), let nextFajr = nextFajr(after: date) {
                        Group {
                            dial(today)
                            tiles(today)
                        }
                        .opacity(model.settings.sunnahReminders ? 1 : 0.45)
                        .disabled(!model.settings.sunnahReminders)
                        if model.settings.sunnahReminders, model.notificationStatus == .denied || !model.settings.notificationsEnabled {
                            Label("التنبيهات متوقفة، فلن يصلك التذكير.", systemImage: "bell.slash.fill")
                                .font(.app(.footnote)).foregroundStyle(Theme.alarm)
                        }

                        Text("سجل اليوم").font(.app(size: 19, .semibold)).padding(.top, 10)
                        SunnahWeek(date: date)
                        let all = Sunnah.all(on: date)
                        group("الرواتب", all.filter(\.isRatibah), day, nextFajr, now)
                        group("الضحى وصلاة الليل", all.filter { !$0.isRatibah }, day, nextFajr, now)
                        note(Sunnah.lastThird(day: day, nextFajr: nextFajr))
                    } else {
                        Label("حدّد موقعك لعرض أوقات الصلاة", systemImage: "location.slash")
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 26)
                .padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
        }
        .foregroundStyle(Theme.paper)
        .presentationDetents([.height(520), .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Theme.background)
        .presentationCornerRadius(28)
        .sheet(item: $editing) { s in
            if let day = model.times(on: Date()) { SunnahTimePicker(sunnah: s, day: day) }
        }
    }

    private var reminders: Binding<Bool> {
        Binding(get: { model.settings.sunnahReminders }, set: { on in
            model.update { $0.sunnahReminders = on }
            if on, model.notificationStatus == .notDetermined { Task { await model.requestNotifications() } }
        })
    }

    // MARK: القوس

    private func minute(_ s: Sunnah, _ day: DayTimes) -> Int {
        draft[s] ?? s.reminderMinute(settings: model.settings, day: day)
    }

    private func isOn(_ s: Sunnah) -> Bool { !model.settings.sunnahOff.contains(s.rawValue) }

    private func dial(_ day: DayTimes) -> some View {
        func f(_ d: Date) -> Double { Double(DayKey.minute(of: d)) / 1440 }
        let light = Theme.gold, dark = Color.white.opacity(0.24)
        let fajr = f(day.time(.fajr)), maghrib = f(day.time(.maghrib))
        let shown = Sunnah.timed.filter(isOn)
        let current = shown.contains(selected) ? selected : shown.last
        return ArcDial(
            knobs: shown.map { s in
                .init(id: s.rawValue, at: Double(minute(s, day)) / 1440, icon: s.icon, label: s.name(on: day.date),
                      value: Format.clock(minutes: minute(s, day)), selected: s == current)
            },
            marks: Salah.allCases.map { .init(at: f(day.time($0)), big: true) },
            captions: captions(day, f),
            startLabel: Format.clock(minutes: 0), endLabel: Format.clock(minutes: 0),
            stops: [.init(color: dark, location: 0), .init(color: dark, location: max(0, fajr - 0.02)),
                    .init(color: light, location: fajr + 0.03), .init(color: light, location: max(fajr + 0.04, maghrib - 0.03)),
                    .init(color: dark, location: min(1, maghrib + 0.02)), .init(color: dark, location: 1)],
            onDrag: { id, at in
                guard let s = Sunnah(rawValue: id) else { return }
                selected = s
                let r = s.reminderRange(day: day)
                // خطوات من ٥ دقائق
                draft[s] = min(max(Int((at * 1440 / 5).rounded()) * 5, r.lowerBound), r.upperBound)
            },
            onEnd: { id in
                guard let s = Sunnah(rawValue: id), let m = draft[s] else { return }
                if m != s.reminderMinute(settings: model.settings, day: day) { model.update { $0.sunnahTimes[id] = m } }
                draft[s] = nil
            }
        ) {
            if let current {
                VStack(spacing: 0) {
                    Text(current.name(on: day.date)).font(.app(.callout)).foregroundStyle(.white.opacity(0.85))
                    Text(Format.clock(minutes: minute(current, day)))
                        .font(.app(size: 30, .bold)).monospacedDigit().foregroundStyle(.white)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            }
        }
    }

    /// أسماء الصلوات فوق القوس؛ المتقاربة تُكتب معاً
    private func captions(_ day: DayTimes, _ f: (Date) -> Double) -> [ArcCaption] {
        func name(_ s: Salah) -> String { s.name(on: day.date) }
        func pair(_ a: Salah, _ b: Salah, gap: Double) -> [ArcCaption] {
            let x = f(day.time(a)), y = f(day.time(b))
            if abs(y - x) >= gap { return [.init(at: x, text: name(a)), .init(at: y, text: name(b))] }
            return [.init(at: (x + y) / 2, text: "\(name(a)) · \(name(b))")]
        }
        return [.init(at: f(day.time(.fajr)), text: name(.fajr))]
            + pair(.dhuhr, .asr, gap: 0.12) + pair(.maghrib, .isha, gap: 0.12)
    }

    // MARK: المربعات

    private func tiles(_ day: DayTimes) -> some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())], spacing: 10) {
            ForEach(Sunnah.timed) { s in
                SheetTile(icon: s.icon, title: s.name(on: day.date), on: isOn(s), tap: { toggle(s.rawValue); selected = s }) {
                    Button { editing = s } label: { ValuePill(text: Format.clock(minutes: minute(s, day))) }
                        .buttonStyle(PressableStyle())
                }
            }
            SheetTile(icon: "square.stack.3d.up.fill", title: String(localized: "الرواتب"),
                      on: !model.settings.sunnahOff.contains(Sunnah.rawatibKey), tap: { toggle(Sunnah.rawatibKey) }) {
                Text("مع كل صلاة").font(.app(.footnote)).foregroundStyle(Theme.mint)
            }
        }
    }

    private func toggle(_ key: String) {
        model.update { s in
            if s.sunnahOff.remove(key) == nil { s.sunnahOff.insert(key) }
        }
    }

    // MARK: السجل

    private func nextFajr(after date: Date) -> Date? {
        DayKey.calendar.date(byAdding: .day, value: 1, to: date).flatMap { model.times(on: $0)?.time(.fajr) }
    }

    private func group(_ title: LocalizedStringKey, _ items: [Sunnah], _ day: DayTimes, _ nextFajr: Date, _ now: Date) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).font(.app(.headline)).padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 8)
            ForEach(items) { s in
                SunnahLine(sunnah: s, day: day, window: s.window(day: day, nextFajr: nextFajr), now: now)
            }
        }
        .padding(.bottom, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.cardCorner))
    }

    private func note(_ lastThird: Date) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("الثلث الأخير من الليل يبدأ \(Format.time(lastThird))").font(.app(.subheadline, .medium))
            Text("السنن اختيارية: لا تؤثر على سلسلتك ولا تقفل التطبيقات.")
            Text(verbatim: "مسلم ٧٢٠ · ٧٢٨ · ٨٨١ · البخاري ٩٩٨ · ١١٤٥")
        }
        .font(.app(.footnote))
        .foregroundStyle(Theme.paperMute)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
    }
}

extension Sunnah {
    var icon: String {
        switch self {
        case .qiyam: return "moon.fill"
        case .duha: return "sun.max.fill"
        case .witr: return "sparkles"
        default: return "square.stack.3d.up.fill"
        }
    }
}

/// عجلة اختيار وقت التذكير، ضمن وقت السنّة
private struct SunnahTimePicker: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let sunnah: Sunnah
    let day: DayTimes

    var body: some View {
        let r = sunnah.reminderRange(day: day)
        let from = DayKey.date(day.date, minute: r.lowerBound) ?? day.date
        let to = max(from, DayKey.date(day.date, minute: r.upperBound) ?? day.date)
        VStack(spacing: 8) {
            Text(sunnah.name(on: day.date)).font(.app(.title3, .bold))
            DatePicker("", selection: Binding(
                get: { DayKey.date(day.date, minute: sunnah.reminderMinute(settings: model.settings, day: day)) ?? from },
                set: { d in model.update { $0.sunnahTimes[sunnah.rawValue] = DayKey.minute(of: d) } }
            ), in: from...to, displayedComponents: .hourAndMinute)
            .datePickerStyle(.wheel)
            .labelsHidden()
            Button { dismiss() } label: { Text("تمّ").frame(maxWidth: .infinity) }
                .buttonStyle(FlatButtonStyle(kind: .primary))
        }
        .padding(20)
        .foregroundStyle(Theme.paper)
        .presentationDetents([.height(340)])
        .presentationBackground(Theme.card)
        .presentationCornerRadius(28)
    }
}

private struct SunnahLine: View {
    @Environment(AppModel.self) private var model
    let sunnah: Sunnah
    let day: DayTimes
    let window: DateInterval
    let now: Date

    var body: some View {
        let key = DayKey.of(day.date)
        let done = model.didSunnah(sunnah, day: key)
        let started = window.start <= now
        let live = started && now < window.end
        Button { model.toggleSunnah(sunnah, day: key) } label: {
            HStack(spacing: 8) {
                PrayerCircle(mark: done ? .onTime : (live ? .open : .future)).frame(width: 44, height: 44)
                VStack(alignment: .leading, spacing: 0) {
                    Text(sunnah.name(on: day.date))
                        .font(.app(size: 17, live ? .semibold : .regular))
                        .foregroundStyle(live ? Theme.mint : Theme.paper)
                    Text(sunnah.rakaat(on: day.date)).font(.app(.caption)).foregroundStyle(Theme.paperMute)
                }
                Spacer(minLength: 4)
                // نصوص منفصلة: البداية أولاً باتجاه القراءة في كل لغة
                HStack(spacing: 5) {
                    Text(Format.shortTime(window.start))
                    Text(verbatim: "–")
                    Text(Format.shortTime(window.end))
                }
                .font(.app(.callout))
                .monospacedDigit()
                .foregroundStyle(Theme.paperMute)
            }
            .frame(minHeight: 60)
            .padding(.leading, 6)
            .padding(.trailing, 16)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .disabled(!started && !done)
        .overlay(alignment: .top) { Rectangle().fill(Theme.hairline).frame(height: 1).padding(.horizontal, 16) }
        .sensoryFeedback(.success, trigger: done) { _, new in new }
        .accessibilityAddTraits(done ? .isSelected : [])
    }
}

/// رواتب اليوم، وآخر سبعة أيام
private struct SunnahWeek: View {
    @Environment(AppModel.self) private var model
    let date: Date

    private func progress(_ d: Date) -> (done: Int, total: Int) {
        let items = Sunnah.all(on: d).filter(\.isRatibah)
        let key = DayKey.of(d)
        return (items.filter { model.didSunnah($0, day: key) }.count, items.count)
    }

    var body: some View {
        let today = progress(date)
        Card {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("رواتب اليوم").font(.app(.headline))
                Spacer()
                Text("\(today.done)").font(.app(size: 30, .bold)).foregroundStyle(Theme.mint)
                    .contentTransition(.numericText(value: Double(today.done)))
                Text("/ \(today.total)").font(.app(.callout)).foregroundStyle(Theme.paperMute)
            }
            HStack(spacing: 0) {
                ForEach((0..<7).reversed(), id: \.self) { back in
                    let d = DayKey.calendar.date(byAdding: .day, value: -back, to: date) ?? date
                    let p = progress(d)
                    VStack(spacing: 6) {
                        ZStack {
                            Circle().stroke(Theme.outline, lineWidth: 4)
                            Circle().trim(from: 0, to: Double(p.done) / Double(max(1, p.total)))
                                .stroke(Theme.brand, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                                .rotationEffect(.degrees(-90))
                        }
                        .frame(width: 28, height: 28)
                        .environment(\.layoutDirection, .leftToRight)
                        Text(d.formatted(.dateTime.weekday(.abbreviated).locale(Format.locale)))
                            .font(.app(.caption2, back == 0 ? .bold : .regular))
                            .foregroundStyle(back == 0 ? Theme.paper : Theme.paperMute)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text("\(Format.gregorian(d)): \(p.done) / \(p.total)"))
                }
            }
        }
        .animation(.easeOut(duration: 0.2), value: today.done)
    }
}
