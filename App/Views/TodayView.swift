import SwiftUI
import UIKit

/// شاشة اليوم بالشكل A «جدول مسجد مطبوع»: بلا بطاقات، أسطر بخط رفيع،
/// والصلاة الحالية عليها خط أخضر جانبي.
struct TodayView: View {
    @Environment(AppModel.self) private var model
    @State private var dayOffset = 0
    @State private var showLocation = false
    @State private var target: MarkTarget?

    /// ارتفاع الأرض تحت نص الرأس
    private static let skyGround: CGFloat = 26

    var body: some View {
        NavigationStack {
            // تحديث كل دقيقة يكفي: العدّ التنازلي يحدّث نفسه
            GeometryReader { geo in
                TimelineView(.everyMinute) { ctx in
                    let now = ctx.date
                    ScrollView {
                        VStack(alignment: .leading, spacing: 0) {
                            // الرأس فوق سماء الوقت الحالي، تمتد تحت شريط الحالة
                            VStack(alignment: .leading, spacing: 0) {
                                topBar
                                TodayHeader(now: now)
                            }
                            .padding(.horizontal, 20)
                            .padding(.top, geo.safeAreaInsets.top)
                            .padding(.bottom, Self.skyGround)
                            .foregroundStyle(.white)
                            .shadow(color: .black.opacity(0.35), radius: 8, y: 1)
                            .background {
                                SkyView(ground: Self.skyGround, mirrored: true, mosqueScale: 0.62)
                            }

                            VStack(alignment: .leading, spacing: 0) {
                                if model.screenTimeRevoked { ScreenTimeRevokedBanner().padding(.top, 12) }
                                DayPrayers(dayOffset: $dayOffset, now: now, target: $target)
                                links
                            }
                            .padding(.horizontal, 20)
                        }
                        .padding(.bottom, 24)
                    }
                    .scrollIndicators(.hidden)
                    .ignoresSafeArea(edges: .top)
                    .background(Theme.background.ignoresSafeArea())
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showLocation) { CitySearchView() }
            .sheet(item: $target) { t in CheckInSheet(target: t) }
        }
        .foregroundStyle(Theme.paper)
    }

    // MARK: الاسم + الموقع

    private var topBar: some View {
        HStack(spacing: 10) {
            Text("صلاتي").font(.app(.headline, .bold))
            Spacer()
            Button { showLocation = true } label: {
                HStack(spacing: 5) {
                    Image(systemName: model.settings.manualLocation ? "mappin" : "location")
                    Text(model.settings.placeName.isEmpty ? String(localized: "الموقع") : model.settings.placeName)
                        .lineLimit(1)
                    Image(systemName: "chevron.down").font(.caption2)
                }
                .font(.app(.footnote))
                .opacity(0.85)
                .frame(minHeight: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("تغيير الموقع"))
        }
        .padding(.top, 4)
    }

    // MARK: القبلة + الهجري

    private var links: some View {
        HStack(spacing: 10) {
            NavigationLink { QiblaView() } label: { link("القبلة", "location.north.line") }
            NavigationLink { HijriCalendarView() } label: { link("التقويم الهجري", "calendar") }
        }
        .buttonStyle(.plain)
        .padding(.top, 24)
    }

    private func link(_ title: LocalizedStringKey, _ icon: String) -> some View {
        Label(title, systemImage: icon)
            .font(.app(.subheadline, .medium))
            .frame(maxWidth: .infinity, minHeight: 46)
            .overlay(RoundedRectangle(cornerRadius: Theme.corner).stroke(Theme.outline, lineWidth: 1))
            .contentShape(Rectangle())
    }
}

/// زر بلا حركة نطّاطة: يخفت قليلاً عند الضغط
struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.7 : 1)
    }
}

// MARK: - الرأس: التاريخ، السلسلة، الصلاة الحالية

private struct TodayHeader: View {
    @Environment(AppModel.self) private var model
    let now: Date

    var body: some View {
        let settings = model.settings
        let current = PrayerTimesService.current(at: now, settings: settings)
        let next = PrayerTimesService.next(after: now, settings: settings)

        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(Format.gregorian(now))
                Spacer()
                Text("سلسلة \(Format.number(model.streakRun.current))").monospacedDigit()
                    .accessibilityLabel(Text("السلسلة: \(model.streakRun.current) صلاة في وقتها"))
            }
            .font(.app(.footnote))
            .opacity(0.85)
            Text(Format.hijri(now, adjust: settings.hijriAdjust))
                .font(.app(.footnote))
                .opacity(0.85)

            if let shown = current ?? next?.salah {
                Text(current != nil ? "الصلاة الحالية" : "الصلاة القادمة")
                    .font(.app(.footnote))
                    .opacity(0.85)
                    .padding(.top, 18)
                Text(shown.name(on: now))
                    .font(.app(size: 40, .bold))
                if let next {
                    HStack(spacing: 6) {
                        if let current, let t = model.times(on: now)?.time(current) {
                            Text(Format.time(t)).monospacedDigit()
                            Text("·")
                        }
                        Text("باقي")
                        Text(timerInterval: now...max(now, next.time), countsDown: true).monospacedDigit()
                        Text("حتى \(next.salah.name(on: next.time))")
                    }
                    .font(.app(.subheadline))
                    .opacity(0.92)
                }
            }
        }
        .padding(.vertical, 18)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - صلوات اليوم

/// صلوات يوم واحد مع التنقل بين الأيام (لتسجيل صلاة فاتت تسجيلها)
private struct DayPrayers: View {
    @Environment(AppModel.self) private var model
    @Binding var dayOffset: Int
    let now: Date
    @Binding var target: MarkTarget?

    private var date: Date { DayKey.calendar.date(byAdding: .day, value: dayOffset, to: now) ?? now }

    var body: some View {
        let key = DayKey.of(date)
        let day = model.times(on: date)
        let nextDay = model.times(on: DayKey.calendar.date(byAdding: .day, value: 1, to: date) ?? date)
        let current = dayOffset == 0 ? PrayerTimesService.current(at: now, settings: model.settings) : nil

        VStack(spacing: 0) {
            HStack {
                Button { dayOffset -= 1 } label: { Image(systemName: "chevron.backward").frame(width: 44, height: 44) }
                    .disabled(dayOffset <= -30)
                    .accessibilityLabel(Text("اليوم السابق"))
                Spacer()
                Text(dayOffset == 0 ? String(localized: "اليوم") : Format.gregorian(date))
                    .font(.app(.subheadline, .semibold))
                Spacer()
                Button { dayOffset += 1 } label: { Image(systemName: "chevron.forward").frame(width: 44, height: 44) }
                    .disabled(dayOffset >= 0)
                    .accessibilityLabel(Text("اليوم التالي"))
            }
            .buttonStyle(.plain)
            .foregroundStyle(Theme.paper)
            .overlay(alignment: .top) { Rectangle().fill(Theme.hairline).frame(height: 1) }
            .overlay(alignment: .bottom) { Rectangle().fill(Theme.hairline).frame(height: 1) }

            if let day {
                ForEach(Salah.allCases) { s in
                    PrayerLine(salah: s, date: date, day: day, nextDay: nextDay, key: key, now: now,
                               isCurrent: current == s, showIqama: dayOffset == 0, target: $target)
                }
            } else {
                Label("حدّد موقعك لعرض أوقات الصلاة", systemImage: "location.slash")
                    .padding(.vertical, 20)
            }
        }
    }
}

/// حالة دائرة الصلاة
enum PrayerMark: Equatable {
    /// صُلّيت في وقتها: ممتلئة غامقة
    case onTime
    /// قضاء: نفس اللون فاتحاً
    case qada
    /// فاتتني: منقّطة فارغة بداخلها شرطة
    case missed
    /// دخل وقتها ولم تُسجَّل: حلقة كاملة
    case open
    /// خرج وقتها ولم تُسجَّل
    case overdue
    /// لم يدخل وقتها
    case future
}

struct PrayerCircle: View {
    let mark: PrayerMark

    var body: some View {
        ZStack {
            switch mark {
            case .onTime: Circle().fill(Theme.mosqueGreen)
            case .qada: Circle().fill(Theme.mosqueGreenLight)
            case .missed:
                Circle().stroke(Theme.paperMute, style: StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
                Rectangle().fill(Theme.paperMute).frame(width: 10, height: 1.5)
            case .open: Circle().stroke(Theme.paper, lineWidth: 1.5)
            case .overdue: Circle().stroke(Theme.alarm, lineWidth: 1.5)
            case .future: Circle().stroke(Theme.outline, lineWidth: 1.5)
            }
        }
        .frame(width: 22, height: 22)
    }
}

private struct PrayerLine: View {
    @Environment(AppModel.self) private var model
    let salah: Salah
    let date: Date
    let day: DayTimes
    let nextDay: DayTimes?
    let key: String
    let now: Date
    let isCurrent: Bool
    let showIqama: Bool
    @Binding var target: MarkTarget?

    var body: some View {
        let t = day.time(salah)
        let done = model.prayed(salah, day: key)
        let missed = model.isMissed(salah, day: key)
        let started = t <= now
        let ended = now >= PrayerTimesService.endTime(salah, day: day, settings: model.settings, nextDay: nextDay)
        let mark = computeMark(done: done, missed: missed, started: started, ended: ended)

        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 0) {
                Text(salah.name(on: date))
                    .font(.app(.body, .semibold))
                    .foregroundStyle(mark == .future ? Theme.paperMute : Theme.paper)
                if let sub = subtitle(done: done, mark: mark) {
                    Text(sub).font(.app(.caption)).foregroundStyle(mark == .overdue ? Theme.alarm : Theme.paperMute)
                }
            }
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 0) {
                Text(Format.time(t))
                    .font(.app(size: 18, .medium))
                    .monospacedDigit()
                    .foregroundStyle(mark == .future ? Theme.paperMute : Theme.paper)
                if salah == .fajr {
                    Text("الشروق \(Format.time(day.sunrise))").font(.app(.caption)).foregroundStyle(Theme.paperMute)
                } else if showIqama, let iq = PrayerTimesService.iqama(salah, adhan: t, mosque: model.mosque) {
                    Text("الإقامة \(Format.time(iq))").font(.app(.caption)).foregroundStyle(Theme.paperMute)
                }
            }
            alertButton
            Button {
                if mark == .open || mark == .overdue { target = model.markTarget(salah, day: key, now: now) }
            } label: {
                PrayerCircle(mark: mark).frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!(mark == .open || mark == .overdue))
            .accessibilityLabel(Text(accessibility(mark)))
        }
        .frame(minHeight: 60)
        .padding(.leading, 10)
        .overlay(alignment: .leading) {
            if isCurrent { Rectangle().fill(Theme.mosqueGreen).frame(width: 2) }
        }
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.hairline).frame(height: 1) }
        .sensoryFeedback(.success, trigger: done)
    }

    private func computeMark(done: PrayedWhere?, missed: Bool, started: Bool, ended: Bool) -> PrayerMark {
        if let done { return done == .late ? .qada : .onTime }
        if missed { return .missed }
        if !started { return .future }
        return ended ? .overdue : .open
    }

    private func subtitle(done: PrayedWhere?, mark: PrayerMark) -> String? {
        switch mark {
        case .onTime, .qada: return done?.shortName
        case .missed: return String(localized: "فاتتني")
        case .overdue: return String(localized: "خرج وقتها")
        case .open, .future: return nil
        }
    }

    private func accessibility(_ mark: PrayerMark) -> String {
        let name = salah.name(on: date)
        switch mark {
        case .open, .overdue: return String(localized: "سجّل صلاة \(name)")
        case .onTime: return String(localized: "\(name): في وقتها")
        case .qada: return String(localized: "\(name): قضاء")
        case .missed: return String(localized: "\(name): فاتتني")
        case .future: return String(localized: "\(name): لم يدخل وقتها")
        }
    }

    // زر تنبيه الأذان لهذه الصلاة
    private var alertButton: some View {
        let notifying = model.settings.notificationsEnabled && model.settings.adhanNotify.contains(salah)
        return Button(action: toggleAlert) {
            Image(systemName: notifying ? "speaker.wave.2" : "speaker.slash")
                .font(.system(size: 15))
                .foregroundStyle(notifying ? Theme.paper : Theme.paperMute)
                .frame(width: 40, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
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
