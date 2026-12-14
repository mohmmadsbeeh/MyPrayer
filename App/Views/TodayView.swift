import SwiftUI
import UIKit

struct TodayView: View {
    @Environment(AppModel.self) private var model
    @State private var dayOffset = 0
    @State private var showLocation = false

    var body: some View {
        NavigationStack {
            // تحديث كل دقيقة يكفي: العدّ التنازلي يحدّث نفسه
            TimelineView(.everyMinute) { ctx in
                let now = ctx.date
                ScrollView {
                    VStack(spacing: 16) {
                        topBar
                        if model.screenTimeRevoked { ScreenTimeRevokedBanner() }
                        StreakHeader(now: now)
                        StreakRescueBanner(now: now)
                        if let lock = model.activeLock {
                            ActiveLockBanner(lock: lock)
                                .transition(.move(edge: .top).combined(with: .opacity))
                        }
                        quickTiles
                        DayPrayersCard(dayOffset: $dayOffset, now: now)
                    }
                    .padding(.horizontal, 18)
                    .padding(.bottom, 24)
                    .animation(.spring(response: 0.4, dampingFraction: 0.86), value: model.activeLock)
                }
                .scrollIndicators(.hidden)
                .background(Theme.background.ignoresSafeArea())
            }
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showLocation) { CitySearchView() }
        }
    }

    // MARK: الشعار + زر الموقع

    private var topBar: some View {
        HStack(spacing: 10) {
            Image("Logo")
                .resizable()
                .frame(width: 30, height: 30)
                .accessibilityHidden(true)
            Text("صلاتي").font(.app(.title2, .bold)).foregroundStyle(.white)
            Spacer()
            Button { showLocation = true } label: {
                HStack(spacing: 6) {
                    Image(systemName: model.settings.manualLocation ? "mappin.circle.fill" : "location.fill")
                        .foregroundStyle(Theme.brand)
                    Text(model.settings.placeName.isEmpty ? String(localized: "الموقع") : model.settings.placeName)
                        .lineLimit(1)
                        .foregroundStyle(.white)
                    Image(systemName: "chevron.forward").font(.caption.bold()).foregroundStyle(.white.opacity(0.6))
                }
                .font(.app(.subheadline, .medium))
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(Theme.card, in: Capsule())
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel(Text("تغيير الموقع"))
        }
        .padding(.top, 6)
    }

    // MARK: القبلة + الهجري

    private var quickTiles: some View {
        HStack(spacing: 12) {
            NavigationLink { QiblaView() } label: {
                tile(caption: "أرني", title: "القبلة", icon: "safari.fill")
            }
            NavigationLink { HijriCalendarView() } label: {
                tile(caption: "التقويم", title: "الهجري", icon: "calendar")
            }
        }
        .buttonStyle(PressableStyle())
    }

    private func tile(caption: LocalizedStringKey, title: LocalizedStringKey, icon: String) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 0) {
                Text(caption).font(.app(.footnote)).foregroundStyle(.white.opacity(0.55))
                Text(title).font(.app(.title3, .medium)).foregroundStyle(.white)
            }
            Spacer(minLength: 4)
            Image(systemName: icon)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(Theme.brand)
                .frame(width: 46, height: 46)
                .background(Theme.rowButton, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .padding(.leading, 16)
        .padding(.trailing, 12)
        .padding(.vertical, 12)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

/// زر يصغر قليلاً عند الضغط
struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

// MARK: - السلسلة

private struct StreakHeader: View {
    @Environment(AppModel.self) private var model
    let now: Date

    var body: some View {
        let streak = model.streakRun.current
        VStack(alignment: .leading, spacing: 0) {
            Text(streak > 0 ? "لم تفوّت أي صلاة" : "ابدأ سلسلتك بالصلاة القادمة")
                .font(.app(.body))
                .foregroundStyle(.white.opacity(0.7))
            HStack(alignment: .center, spacing: 6) {
                Text(Format.number(streak))
                    .font(.app(size: 58, .bold))
                    .foregroundStyle(Theme.brand)
                    .monospacedDigit()
                    .contentTransition(.numericText(value: Double(streak)))
                Image(systemName: "flame.fill")
                    .font(.system(size: 40))
                    .foregroundStyle(LinearGradient(colors: [Theme.gold, Theme.flame], startPoint: .bottom, endPoint: .top))
                    .symbolEffect(.bounce, value: streak)
            }
            Text("صلاة في وقتها على التوالي")
                .font(.app(.subheadline, .medium))
                .foregroundStyle(.white.opacity(0.85))

            if let next = PrayerTimesService.next(after: now, settings: model.settings) {
                HStack(spacing: 6) {
                    Text("\(next.salah.name(on: next.time)) بعد")
                        .foregroundStyle(.white.opacity(0.7))
                    Text(timerInterval: now...max(now, next.time), countsDown: true)
                        .monospacedDigit()
                        .foregroundStyle(.white)
                }
                .font(.app(.subheadline, .medium))
                .padding(.top, 10)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 4)
        .animation(.spring(response: 0.45, dampingFraction: 0.8), value: streak)
        .accessibilityElement(children: .combine)
    }
}

/// «فاتتك صلاة»: صلِّها قضاءً لتعود سلسلتك
private struct StreakRescueBanner: View {
    @Environment(AppModel.self) private var model
    let now: Date
    @State private var confirm = false

    var body: some View {
        let run = model.streakRun
        let yesterday = DayKey.of(DayKey.calendar.date(byAdding: .day, value: -1, to: now) ?? now)
        if let k = run.brokenBy, run.previous > 0, k.day >= yesterday {
            let name = k.salah.name(on: DayKey.date(k.day) ?? now)
            HStack(spacing: 12) {
                Image(systemName: "flame.fill")
                    .font(.system(size: 30))
                    .foregroundStyle(LinearGradient(colors: [Theme.gold, Theme.flame], startPoint: .bottom, endPoint: .top))
                    .accessibilityHidden(true)
                Text("فاتتك صلاة \(name). صلِّها قضاءً لتعود سلسلتك إلى \(run.previous + run.current).")
                    .font(.app(.subheadline, .medium))
                    .foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                Button("استعادة") { confirm = true }
                    .font(.app(.subheadline, .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 11)
                    .background(Theme.warningButton, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .buttonStyle(PressableStyle())
            }
            .padding(14)
            .background(Theme.warningBg, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Theme.warningBorder, lineWidth: 1))
            .transition(.move(edge: .top).combined(with: .opacity))
            .confirmationDialog("هل صلّيت \(name) قضاءً؟", isPresented: $confirm, titleVisibility: .visible) {
                Button("نعم، صلّيتها") {
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) {
                        model.markPrayed(k.salah, day: k.day, at: .late)
                    }
                }
                Button("ليس بعد", role: .cancel) {}
            }
        }
    }
}

// MARK: - صلوات اليوم

/// صلوات يوم واحد مع التنقل بين الأيام (لتسجيل صلوات فائتة/قضاء)
struct DayPrayersCard: View {
    @Environment(AppModel.self) private var model
    @Binding var dayOffset: Int
    let now: Date
    @State private var target: MarkTarget?
    @State private var expanded: Salah?

    private var date: Date { DayKey.calendar.date(byAdding: .day, value: dayOffset, to: now) ?? now }

    var body: some View {
        let key = DayKey.of(date)
        let day = model.times(on: date)
        let nextDay = model.times(on: DayKey.calendar.date(byAdding: .day, value: 1, to: date) ?? date)
        let current = dayOffset == 0 ? PrayerTimesService.current(at: now, settings: model.settings) : nil

        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(Format.gregorian(date)).font(.app(.title3, .semibold)).foregroundStyle(.white)
                    Text(Format.hijri(date, adjust: model.settings.hijriAdjust))
                        .font(.app(.subheadline)).foregroundStyle(.white.opacity(0.7))
                }
                .contentTransition(.opacity)
                Spacer()
                Button { go(-1) } label: { Image(systemName: "chevron.backward") }
                    .disabled(dayOffset <= -30)
                    .accessibilityLabel(Text("اليوم السابق"))
                    .padding(.horizontal, 12)
                Button { go(1) } label: { Image(systemName: "chevron.forward") }
                    .disabled(dayOffset >= 0)
                    .accessibilityLabel(Text("اليوم التالي"))
            }
            .font(.system(size: 17, weight: .semibold))
            .tint(.white)
            .padding(.horizontal, 4)
            .padding(.bottom, 2)

            if let day {
                VStack(spacing: 10) {
                    ForEach(Salah.allCases) { s in
                        PrayerRow(salah: s, date: date, day: day, nextDay: nextDay, key: key, now: now,
                                  isCurrent: current == s, showIqama: dayOffset == 0,
                                  expanded: $expanded, target: $target)
                    }
                }
                .id(key)
                .transition(.opacity)

                if dayOffset != 0 {
                    Button("العودة إلى اليوم") { go(-dayOffset) }
                        .font(.app(.footnote, .medium))
                        .tint(Theme.brand)
                        .frame(maxWidth: .infinity)
                }
            } else {
                Label("حدّد موقعك لعرض أوقات الصلاة", systemImage: "location.slash")
                    .foregroundStyle(.white)
            }
        }
        .padding(16)
        .background(Theme.cardAlt, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .markPrayerDialog($target, model: model)
    }

    private func go(_ n: Int) {
        withAnimation(.easeInOut(duration: 0.25)) {
            expanded = nil
            dayOffset += n
        }
    }
}

private struct PrayerRow: View {
    @Environment(AppModel.self) private var model
    let salah: Salah
    let date: Date
    let day: DayTimes
    let nextDay: DayTimes?
    let key: String
    let now: Date
    let isCurrent: Bool
    let showIqama: Bool
    @Binding var expanded: Salah?
    @Binding var target: MarkTarget?

    private var isOpen: Bool { expanded == salah }

    var body: some View {
        let t = day.time(salah)
        let done = model.prayed(salah, day: key)
        let missedLogged = model.isMissed(salah, day: key)
        let started = t <= now
        let overdue = done == nil && !missedLogged
            && now >= PrayerTimesService.endTime(salah, day: day, settings: model.settings, nextDay: nextDay)

        VStack(spacing: 0) {
            HStack(spacing: 14) {
                checkButton(done: done, missed: missedLogged, overdue: overdue, started: started)

                VStack(alignment: .leading, spacing: 0) {
                    Text(salah.name(on: date)).font(.app(.title3, .medium)).foregroundStyle(.white)
                    if let done {
                        Text(done.shortName).font(.app(.caption)).foregroundStyle(.white.opacity(0.65))
                    } else if missedLogged {
                        Text("لم أصلِّها").font(.app(.caption)).foregroundStyle(Theme.danger)
                    } else if overdue {
                        Text("خرج وقتها").font(.app(.caption)).foregroundStyle(Theme.danger)
                    }
                }

                Spacer(minLength: 4)

                VStack(alignment: .trailing, spacing: 0) {
                    Text(Format.time(t)).font(.app(.title3, .semibold)).monospacedDigit().foregroundStyle(.white)
                    if salah == .fajr {
                        Label { Text("الشروق \(Format.time(day.sunrise))") } icon: {
                            Image(systemName: "sunrise.fill").foregroundStyle(Theme.gold)
                        }
                        .font(.app(.caption))
                        .foregroundStyle(.white.opacity(0.8))
                    } else if let iq = iqama(t) {
                        Text("الإقامة \(Format.time(iq))").font(.app(.caption)).foregroundStyle(.white.opacity(0.7))
                    }
                }

                trailing(started: started)
            }
            .padding(.leading, 14)
            .padding(.trailing, 8)
            .padding(.vertical, 8)
            .frame(minHeight: 64)
            .contentShape(Rectangle())
            .onTapGesture { if started { toggle() } }

            if isOpen {
                details(done: done, missed: missedLogged)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .background {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(isCurrent ? AnyShapeStyle(Theme.activeRow) : AnyShapeStyle(Theme.row))
        }
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .sensoryFeedback(.success, trigger: done)
    }

    private func iqama(_ adhan: Date) -> Date? {
        showIqama ? PrayerTimesService.iqama(salah, adhan: adhan, mosque: model.mosque) : nil
    }

    private func toggle() {
        withAnimation(.spring(response: 0.36, dampingFraction: 0.86)) {
            expanded = isOpen ? nil : salah
        }
    }

    // دائرة التسجيل
    private func checkButton(done: PrayedWhere?, missed: Bool, overdue: Bool, started: Bool) -> some View {
        Button {
            if done != nil || missed { toggle() } else { target = model.markTarget(salah, day: key, now: now) }
        } label: {
            ZStack {
                if let done {
                    Circle().fill(done == .late ? Theme.late : Theme.brand)
                    Image(systemName: "checkmark").font(.system(size: 13, weight: .heavy)).foregroundStyle(Theme.background)
                } else if missed {
                    Circle().fill(Theme.danger)
                    Image(systemName: "xmark").font(.system(size: 12, weight: .heavy)).foregroundStyle(.white)
                } else {
                    Circle().stroke(overdue ? Theme.danger : Color.white.opacity(0.8), lineWidth: 2)
                }
            }
            .frame(width: 26, height: 26)
            .animation(.spring(response: 0.3, dampingFraction: 0.6), value: done)
            .animation(.spring(response: 0.3, dampingFraction: 0.6), value: missed)
        }
        .buttonStyle(PressableStyle())
        .disabled(!started && done == nil)
        .opacity(!started && done == nil ? 0.4 : 1)
        .accessibilityLabel(done == nil ? Text("سجّل صلاة \(salah.name)") : Text("تغيير تسجيل صلاة \(salah.name)"))
    }

    @ViewBuilder
    private func trailing(started: Bool) -> some View {
        if started {
            Image(systemName: "chevron.down")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(isCurrent ? .white : Theme.brand)
                .rotationEffect(.degrees(isOpen ? 180 : 0))
                .frame(width: 44, height: 44)
                .accessibilityLabel(Text(isOpen ? "إخفاء التفاصيل" : "عرض التفاصيل"))
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { toggle() }
        } else {
            alertButton
        }
    }

    // زر تنبيه الأذان لهذه الصلاة
    private var alertButton: some View {
        let notifying = model.settings.notificationsEnabled && model.settings.adhanNotify.contains(salah)
        return Button(action: toggleAlert) {
            Image(systemName: notifying ? "speaker.wave.2.fill" : "speaker.slash.fill")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(notifying ? (isCurrent ? .white : Theme.brand) : .white.opacity(0.4))
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 48, height: 48)
                .background(isCurrent ? Theme.background.opacity(0.4) : Theme.rowButton,
                            in: RoundedRectangle(cornerRadius: 15, style: .continuous))
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(Text(notifying ? "إيقاف تنبيه \(salah.name)" : "تشغيل تنبيه \(salah.name)"))
    }

    private func toggleAlert() {
        model.update { st in
            if !st.notificationsEnabled {
                st.notificationsEnabled = true
                st.adhanNotify.insert(salah)
            } else if st.adhanNotify.contains(salah) {
                st.adhanNotify.remove(salah)
            } else {
                st.adhanNotify.insert(salah)
            }
        }
    }

    // MARK: التفاصيل

    private func details(done: PrayedWhere?, missed: Bool) -> some View {
        let notifying = model.settings.notificationsEnabled && model.settings.adhanNotify.contains(salah)
        return VStack(alignment: .leading, spacing: 10) {
            Rectangle().fill(.white.opacity(0.08)).frame(height: 1)
            Text("كيف صلّيتها؟").font(.app(.footnote)).foregroundStyle(.white.opacity(0.6))
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                chip(PrayedWhere.mosque.shortName, selected: done == .mosque) { set(.mosque, done) }
                chip(PrayedWhere.home.shortName, selected: done == .home) { set(.home, done) }
                chip(PrayedWhere.late.shortName, selected: done == .late) { set(.late, done) }
                chip(String(localized: "لم أصلِّ"), selected: missed, danger: true) {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                        if missed { model.unmark(salah, day: key) } else { model.markMissed(salah, day: key) }
                    }
                }
            }
            HStack {
                Text("تنبيه الأذان").font(.app(.subheadline)).foregroundStyle(.white.opacity(0.85))
                Spacer()
                Toggle("تنبيه الأذان", isOn: Binding(get: { notifying }, set: { _ in toggleAlert() }))
                    .labelsHidden()
                    .tint(Theme.brand)
            }
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 14)
    }

    private func set(_ place: PrayedWhere, _ done: PrayedWhere?) {
        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
            if done == place { model.unmark(salah, day: key) } else { model.markPrayed(salah, day: key, at: place) }
        }
    }

    private func chip(_ title: String, selected: Bool, danger: Bool = false, action: @escaping () -> Void) -> some View {
        let accent = danger ? Theme.danger : Theme.brand
        return Button(action: action) {
            Text(title)
                .font(.app(.subheadline, selected ? .semibold : .regular))
                .foregroundStyle(selected ? .white : .white.opacity(0.85))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(selected ? accent.opacity(0.9) : Color.white.opacity(0.06),
                            in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(PressableStyle())
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

extension PrayedWhere {
    /// اسم قصير للأزرار والصفوف
    var shortName: String {
        switch self {
        case .mosque: return String(localized: "في المسجد")
        case .home: return String(localized: "في البيت")
        case .late: return String(localized: "قضاء")
        }
    }
}
