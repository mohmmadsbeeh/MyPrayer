import SwiftUI
import UIKit

/// شاشة اليوم: مشهد الوقت الحالي وفوقه السلسلة، بطاقة الصلاة الحالية،
/// اختصارات، ثم بطاقة صلوات اليوم.
struct TodayView: View {
    @Environment(AppModel.self) private var model
    @State private var dayOffset = 0
    @State private var showLocation = false
    @State private var target: MarkTarget?

    /// المسافة من الأفق إلى أسفل المشهد: بطاقة الصلاة الحالية تقف على المرج
    private static let ground: Double = 104

    var body: some View {
        NavigationStack {
            // تحديث كل دقيقة يكفي: العدّ التنازلي يحدّث نفسه
            GeometryReader { geo in
                TimelineView(.everyMinute) { ctx in
                    let now = ctx.date
                    ScrollView {
                        VStack(spacing: 0) {
                            VStack(alignment: .leading, spacing: 0) {
                                topBar
                                StreakHero(count: model.streakRun.current)
                                    .padding(.top, 10)
                                    .foregroundStyle(.white)
                                    .shadow(color: .black.opacity(0.35), radius: 8, y: 1)
                                Spacer().frame(height: 52)
                                NowCard(now: now, target: $target)
                            }
                            .padding(.horizontal, 16)
                            .padding(.top, geo.safeAreaInsets.top)
                            .padding(.bottom, 14)
                            .background { SkyView(ground: Self.ground, tree: 0.9, text: .side, shade: 0.5) }

                            VStack(spacing: 12) {
                                if model.screenTimeRevoked { ScreenTimeRevokedBanner() }
                                tiles
                                DayPrayers(dayOffset: $dayOffset, now: now, target: $target)
                            }
                            .padding(.horizontal, 16)
                        }
                        .padding(.bottom, 20)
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
        HStack(spacing: 8) {
            Image(systemName: "moon.stars.fill").font(.system(size: 18)).foregroundStyle(Theme.mint)
            Text("صلاتي").font(.app(size: 20, .bold)).foregroundStyle(.white)
            Spacer()
            Button { showLocation = true } label: {
                HStack(spacing: 6) {
                    Image(systemName: model.settings.manualLocation ? "mappin" : "location.fill").foregroundStyle(Theme.mint)
                    Text(model.settings.placeName.isEmpty ? String(localized: "الموقع") : model.settings.placeName)
                        .lineLimit(1)
                    Image(systemName: "chevron.down").font(.caption2)
                }
                .font(.app(.footnote, .medium))
                .padding(.horizontal, 14)
                .frame(height: 36)
                .background(Theme.background.opacity(0.6), in: RoundedRectangle(cornerRadius: Theme.corner))
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel(Text("تغيير الموقع"))
        }
        .padding(.top, 4)
    }

    // MARK: المربعات المثبّتة (من صفحة «المزيد»)

    @ViewBuilder
    private var tiles: some View {
        let pinned = model.pinned
        if !pinned.isEmpty {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: min(3, pinned.count)), spacing: 10) {
                ForEach(pinned) { i in HubLink(item: i) { tile(i) } }
            }
            .buttonStyle(PressableStyle())
        }
    }

    private func tile(_ item: HubItem) -> some View {
        HStack(spacing: 4) {
            Text(item.title)
                .font(.app(.callout, .medium))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Spacer(minLength: 0)
            Image(systemName: item.icon)
                .font(.system(size: 15))
                .foregroundStyle(item.group.tint)
                .frame(width: 34, height: 34)
                .background(item.group.soft, in: RoundedRectangle(cornerRadius: 11))
        }
        .padding(.leading, 13)
        .padding(.trailing, 10)
        .frame(maxWidth: .infinity, minHeight: 58)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Theme.outline, lineWidth: 1))
        .contentShape(Rectangle())
    }
}

/// زر بلا حركة نطّاطة: يخفت قليلاً عند الضغط
struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.7 : 1)
    }
}

// MARK: - بطاقة الصلاة الحالية

/// الصلاة الحالية مع زر التسجيل، أو القادمة إن سُجّلت
private struct NowCard: View {
    @Environment(AppModel.self) private var model
    let now: Date
    @Binding var target: MarkTarget?

    var body: some View {
        let settings = model.settings
        let key = DayKey.of(now)
        let current = PrayerTimesService.current(at: now, settings: settings)
        let next = PrayerTimesService.next(after: now, settings: settings)
        let pending = current.flatMap { settings.checkInTarget($0, day: key, log: model.log) }.flatMap { model.prayed($0, day: key) == nil && !model.isMissed($0, day: key) ? $0 : nil }

        HStack(spacing: 12) {
            if let s = pending, let day = model.times(on: now) {
                let end = PrayerTimesService.endTime(s, day: day, settings: settings)
                let ended = now >= end
                text(ended ? "سجّل صلاة \(settings.checkInName(s, day: key))" : "\(settings.checkInName(s, day: key)) الآن") {
                    if ended {
                        Text("خرج وقتها ولم تُسجَّل")
                    } else {
                        Text("باقي")
                        Text(timerInterval: now...end, countsDown: true).monospacedDigit()
                        Text("حتى خروج الوقت")
                    }
                }
                Button { target = model.markTarget(s, day: key, now: now) } label: {
                    Text(ended ? "سجّل" : "صلّيت")
                        .font(.app(.body, .bold))
                        .foregroundStyle(Theme.charcoal)
                        .padding(.horizontal, 20)
                        .frame(minHeight: 46)
                        .background(Theme.mint, in: RoundedRectangle(cornerRadius: Theme.corner))
                }
                .buttonStyle(PressableStyle())
            } else if let next {
                text("القادمة: \(next.salah.name(on: next.time))") {
                    Text("باقي")
                    Text(timerInterval: now...max(now, next.time), countsDown: true).monospacedDigit()
                }
                Text(Format.time(next.time))
                    .font(.app(size: 22, .bold))
                    .monospacedDigit()
                    .foregroundStyle(Theme.mint)
            } else {
                text("أوقات الصلاة") { Text("حدّد موقعك لعرض أوقات الصلاة") }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(minHeight: 78)
        .background(Theme.background.opacity(0.84), in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Theme.mint.opacity(0.35), lineWidth: 1))
    }

    private func text<D: View>(_ title: LocalizedStringKey, @ViewBuilder _ detail: () -> D) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.app(size: 19, .bold))
            HStack(spacing: 5) { detail() }
                .font(.app(.footnote))
                .foregroundStyle(Theme.paper.opacity(0.8))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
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
        let next = dayOffset == 0 ? PrayerTimesService.next(after: now, settings: model.settings) : nil

        VStack(spacing: 0) {
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(Format.gregorian(date)).font(.app(size: 17, .medium))
                    Text(Format.hijri(date, adjust: model.settings.hijriAdjust))
                        .font(.app(.footnote))
                        .foregroundStyle(Theme.paperMute)
                    if model.settings.isTraveling(key) {
                        Label("وضع السفر", systemImage: "airplane").font(.app(.caption, .medium)).foregroundStyle(Theme.mint)
                    }
                }
                Spacer(minLength: 4)
                if dayOffset != 0 {
                    Button("اليوم") { dayOffset = 0 }
                        .font(.app(.footnote, .semibold))
                        .foregroundStyle(Theme.mint)
                        .frame(minWidth: 44, minHeight: 44)
                }
                Button { dayOffset -= 1 } label: { chevron("chevron.backward") }
                    .disabled(dayOffset <= -30)
                    .accessibilityLabel(Text("اليوم السابق"))
                Button { dayOffset += 1 } label: { chevron("chevron.forward") }
                    .disabled(dayOffset >= 0)
                    .accessibilityLabel(Text("اليوم التالي"))
            }
            .buttonStyle(PressableStyle())
            .padding(.leading, 16)
            .padding(.trailing, 6)
            .padding(.vertical, 8)

            if let day {
                ForEach(Salah.allCases) { s in
                    PrayerLine(salah: s, date: date, day: day, nextDay: nextDay, key: key, now: now,
                               isCurrent: current == s,
                               isNext: next.map { $0.salah == s && $0.time == day.time(s) } ?? false,
                               showIqama: dayOffset == 0, target: $target)
                }
            } else {
                Label("حدّد موقعك لعرض أوقات الصلاة", systemImage: "location.slash")
                    .padding(.vertical, 24)
            }
        }
        .padding(.bottom, 4)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.cardCorner))
    }

    private func chevron(_ name: String) -> some View {
        Image(systemName: name)
            .font(.system(size: 16, weight: .semibold))
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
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
            case .onTime:
                Circle().fill(Theme.mosqueGreen)
                check
            case .qada:
                Circle().fill(Theme.mosqueGreenLight)
                check
            case .missed:
                Circle().stroke(Theme.paperMute, style: StrokeStyle(lineWidth: 1.8, dash: [3, 3]))
                Capsule().fill(Theme.paperMute).frame(width: 10, height: 2)
            case .open: Circle().stroke(Theme.mint, lineWidth: 2)
            case .overdue: Circle().stroke(Theme.alarm, lineWidth: 2)
            case .future: Circle().stroke(Theme.ring, lineWidth: 1.8)
            }
        }
        .frame(width: 25, height: 25)
    }

    private var check: some View {
        Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundStyle(Theme.charcoal)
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
    let isNext: Bool
    let showIqama: Bool
    @Binding var target: MarkTarget?
    @State private var showAlert = false

    var body: some View {
        let t = day.time(salah)
        let done = model.prayed(salah, day: key)
        let missed = model.isMissed(salah, day: key)
        let started = PrayerTimesService.startTime(salah, day: day, settings: model.settings) <= now
        let ended = now >= PrayerTimesService.endTime(salah, day: day, settings: model.settings, nextDay: nextDay)
        let mark = computeMark(done: done, missed: missed, started: started, ended: ended)

        let canLog = mark == .open || mark == .overdue
        // الفجر يبقى «الصلاة الحالية» حتى الظهر في الحساب، لكن وقته ينتهي بالشروق
        let live = isCurrent && !ended

        HStack(spacing: 8) {
            Button { log(mark) } label: {
                HStack(spacing: 8) {
                    PrayerCircle(mark: mark).frame(width: 44, height: 44)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(salah.name(on: date))
                            .font(.app(size: 18, live ? .semibold : .regular))
                            .foregroundStyle(live ? Theme.mint : Theme.paper)
                        if let sub = subtitle(done: done, mark: mark, time: t) {
                            Text(sub).font(.app(.caption)).foregroundStyle(mark == .overdue ? Theme.alarm : Theme.paperMute)
                        }
                    }
                    Spacer(minLength: 4)
                    VStack(alignment: .trailing, spacing: 0) {
                        Text(Format.time(t))
                            .font(.app(size: 18, .semibold))
                            .monospacedDigit()
                            .foregroundStyle(live ? Theme.mint : Theme.paper)
                        if salah == .fajr {
                            Text("الشروق \(Format.time(day.sunrise))").font(.app(.caption)).foregroundStyle(Theme.paperMute)
                        } else if showIqama, let iq = PrayerTimesService.iqama(salah, adhan: t, mosque: model.mosque) {
                            Text("الإقامة \(Format.time(iq))").font(.app(.caption)).foregroundStyle(Theme.paperMute)
                        }
                    }
                }
                .frame(minHeight: 64)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressableStyle())
            .allowsHitTesting(canLog)
            .accessibilityLabel(Text("\(accessibility(mark))، \(Format.time(t))"))
            .accessibilityRemoveTraits(canLog ? [] : .isButton)
            alertButton
        }
        .padding(.leading, 6)
        .padding(.trailing, 8)
        .overlay(alignment: .top) { Rectangle().fill(Theme.hairline).frame(height: 1).padding(.horizontal, 16) }
        .sensoryFeedback(.success, trigger: done)
    }

    private func log(_ mark: PrayerMark) {
        guard mark == .open || mark == .overdue else { return }
        target = model.markTarget(salah, day: key, now: now)
    }

    private func computeMark(done: PrayedWhere?, missed: Bool, started: Bool, ended: Bool) -> PrayerMark {
        if let done { return done == .late ? .qada : .onTime }
        if missed { return .missed }
        if !started { return .future }
        return ended ? .overdue : .open
    }

    private func subtitle(done: PrayedWhere?, mark: PrayerMark, time: Date) -> String? {
        switch mark {
        case .onTime, .qada: return done?.shortName
        case .missed: return String(localized: "فاتتني")
        case .overdue: return String(localized: "خرج وقتها")
        case .open: return isCurrent ? String(localized: "الصلاة الحالية") : travelNote
        case .future: return isNext ? String(localized: "بعد \(Format.remaining(time.timeIntervalSince(now)))") : travelNote
        }
    }

    /// في السفر: القصر والجمع
    private var travelNote: String? {
        let s = model.settings
        if s.isJoinedElsewhere(salah, day: key), let j = s.jam(salah, day: key) {
            let other = salah == j.first ? j.second : j.first
            return String(localized: "تُجمع مع \(other.name(on: date))")
        }
        return s.isShortened(salah, day: key) ? String(localized: "قصر: ركعتان") : nil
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

    // زر السماعة: ورقة تنبيه هذه الصلاة (أذان / نغمة / صامت)
    private var alertButton: some View {
        let kind = model.settings.notificationsEnabled ? model.settings.alert(for: salah).kind : .silent
        return Button { showAlert = true } label: {
            Image(systemName: kind.symbol)
                .font(.system(size: 17))
                .foregroundStyle(kind == .adhan ? Theme.mint : Theme.paperMute)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("تنبيه \(salah.name): \(kind.title)"))
        .sheet(isPresented: $showAlert) { AlertSheet(salah: salah) }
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
