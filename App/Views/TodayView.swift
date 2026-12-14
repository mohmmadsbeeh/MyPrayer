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
                    VStack(spacing: 18) {
                        topBar
                        if model.screenTimeRevoked { ScreenTimeRevokedBanner() }
                        streakHeader(now)
                        if let lock = model.activeLock {
                            ActiveLockBanner(lock: lock)
                        }
                        quickTiles
                        DayPrayersCard(dayOffset: $dayOffset, now: now)
                    }
                    .padding(.horizontal, 18)
                    .padding(.bottom, 24)
                }
                .background(Theme.background.ignoresSafeArea())
            }
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showLocation) { CitySearchView() }
        }
    }

    // MARK: Top bar: الاسم + زر الموقع

    private var topBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "moon.stars.fill")
                .font(.title2)
                .foregroundStyle(Theme.brand)
                .accessibilityHidden(true)
            Text("صلاتي").font(.title2.bold()).foregroundStyle(.white)
            Spacer()
            Button { showLocation = true } label: {
                HStack(spacing: 6) {
                    Image(systemName: model.settings.manualLocation ? "mappin.circle.fill" : "location.fill")
                        .foregroundStyle(Theme.brand)
                    Text(model.settings.placeName.isEmpty ? String(localized: "الموقع") : model.settings.placeName)
                        .lineLimit(1)
                        .foregroundStyle(.white)
                    Image(systemName: "chevron.forward").font(.caption.bold()).foregroundStyle(.white.opacity(0.7))
                }
                .font(.subheadline)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(Theme.card, in: Capsule())
            }
            .accessibilityLabel(Text("تغيير الموقع"))
        }
        .padding(.top, 8)
    }

    // MARK: السلسلة + الصلاة القادمة

    private func streakHeader(_ now: Date) -> some View {
        let streak = model.prayerStreak(now: now)
        let missedToday = Salah.allCases.contains { s in
            guard let day = model.times(on: now) else { return false }
            let next = model.times(on: DayKey.calendar.date(byAdding: .day, value: 1, to: now) ?? now)
            return model.prayed(s, day: DayKey.of(now)) == nil
                && now >= PrayerTimesService.endTime(s, day: day, settings: model.settings, nextDay: next)
        }
        return VStack(alignment: .leading, spacing: 6) {
            Text(missedToday ? "صلِّ الصلوات الخمس في وقتها" : "لم تفوّت أي صلاة")
                .font(.title3)
                .foregroundStyle(.white.opacity(0.75))
            HStack(alignment: .center, spacing: 8) {
                Text(Format.number(streak))
                    .font(.system(size: 56, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.brand)
                    .monospacedDigit()
                Image(systemName: "flame.fill")
                    .font(.system(size: 44))
                    .foregroundStyle(LinearGradient(colors: [Theme.gold, Theme.flame], startPoint: .bottom, endPoint: .top))
                Spacer()
            }
            Text("سلسلة!").font(.headline.bold()).foregroundStyle(Theme.brand)

            if let next = PrayerTimesService.next(after: now, settings: model.settings) {
                HStack(spacing: 6) {
                    Image(systemName: next.salah.symbol).foregroundStyle(Theme.gold)
                    Text("القادمة: \(next.salah.name(on: next.time))")
                    Spacer()
                    Text(timerInterval: now...max(now, next.time), countsDown: true)
                        .monospacedDigit()
                        .bold()
                }
                .font(.subheadline)
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .padding(.top, 8)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .topTrailing) {
            Image(systemName: "moon.stars")
                .font(.system(size: 110, weight: .ultraLight))
                .foregroundStyle(Theme.brand.opacity(0.18))
                .offset(x: 6, y: -6)
                .accessibilityHidden(true)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Qibla + Hijri tiles

    private var quickTiles: some View {
        HStack(spacing: 12) {
            NavigationLink { QiblaView() } label: {
                tile(caption: "أرني", title: "القبلة", icon: "safari.fill")
            }
            NavigationLink { HijriCalendarView() } label: {
                tile(caption: "التقويم", title: "الهجري", icon: "calendar")
            }
        }
        .buttonStyle(.plain)
    }

    private func tile(caption: LocalizedStringKey, title: LocalizedStringKey, icon: String) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(caption).font(.subheadline).foregroundStyle(.white.opacity(0.6))
                Text(title).font(.title3).foregroundStyle(.white)
            }
            Spacer(minLength: 4)
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(.white)
                .frame(width: 50, height: 50)
                .background(Theme.rowButton, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .padding(16)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

/// صلوات يوم واحد مع التنقل بين الأيام (لتسجيل صلوات فائتة/قضاء)
struct DayPrayersCard: View {
    @Environment(AppModel.self) private var model
    @Binding var dayOffset: Int
    let now: Date
    @State private var target: MarkTarget?

    private var date: Date { DayKey.calendar.date(byAdding: .day, value: dayOffset, to: now) ?? now }

    var body: some View {
        let key = DayKey.of(date)
        let day = model.times(on: date)
        let nextDay = model.times(on: DayKey.calendar.date(byAdding: .day, value: 1, to: date) ?? date)
        let current = dayOffset == 0 ? PrayerTimesService.current(at: now, settings: model.settings) : nil

        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(Format.gregorian(date)).font(.title3.bold()).foregroundStyle(.white)
                    Text(Format.hijri(date, adjust: model.settings.hijriAdjust))
                        .font(.subheadline).foregroundStyle(.white.opacity(0.8))
                }
                Spacer()
                Button { dayOffset -= 1 } label: { Image(systemName: "chevron.backward") }
                    .disabled(dayOffset <= -30)
                    .accessibilityLabel(Text("اليوم السابق"))
                    .padding(.horizontal, 10)
                Button { dayOffset += 1 } label: { Image(systemName: "chevron.forward") }
                    .disabled(dayOffset >= 0)
                    .accessibilityLabel(Text("اليوم التالي"))
            }
            .font(.title3)
            .tint(.white)
            .padding(.horizontal, 4)

            if let day {
                ForEach(Salah.allCases) { s in
                    row(s, day: day, nextDay: nextDay, key: key, isCurrent: current == s)
                }
                if let m = model.mosque, dayOffset == 0 {
                    Text("الوقت الصغير تحت كل صلاة هو موعد الإقامة في \(m.name)")
                        .font(.caption2).foregroundStyle(.white.opacity(0.6))
                }
                if dayOffset != 0 {
                    Button("العودة إلى اليوم") { dayOffset = 0 }
                        .font(.footnote)
                        .tint(Theme.brand)
                        .frame(maxWidth: .infinity)
                }
            } else {
                Label("حدّد موقعك من الإعدادات لعرض أوقات الصلاة", systemImage: "location.slash")
                    .foregroundStyle(.white)
            }
        }
        .padding(18)
        .background(Theme.cardAlt, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .markPrayerDialog($target, model: model)
    }

    private func row(_ s: Salah, day: DayTimes, nextDay: DayTimes?, key: String, isCurrent: Bool) -> some View {
        let t = day.time(s)
        let done = model.prayed(s, day: key)
        let started = t <= now
        let missed = done == nil && now >= PrayerTimesService.endTime(s, day: day, settings: model.settings, nextDay: nextDay)
        let iqama = dayOffset == 0 ? PrayerTimesService.iqama(s, adhan: t, mosque: model.mosque) : nil
        let notifying = model.settings.notificationsEnabled && model.settings.adhanNotify.contains(s)
        let customSound = model.settings.adhanSound[s.rawValue].map { !$0.isEmpty } ?? false

        return HStack(spacing: 14) {
            // دائرة التسجيل
            Button {
                if done != nil {
                    model.unmark(s, day: key)
                } else {
                    target = model.markTarget(s, day: key, now: now)
                }
            } label: {
                ZStack {
                    if let done {
                        Circle().fill(done == .late ? Theme.late : Theme.brandDark)
                        Image(systemName: "checkmark").font(.footnote.bold()).foregroundStyle(.white)
                    } else {
                        Circle().stroke(missed ? Theme.danger : Color.white.opacity(0.85), lineWidth: 2.5)
                    }
                }
                .frame(width: 30, height: 30)
            }
            .disabled(!started && done == nil)
            .opacity(!started && done == nil ? 0.45 : 1)
            .accessibilityLabel(done == nil ? Text("سجّل صلاة \(s.name)") : Text("إلغاء تسجيل صلاة \(s.name)"))

            VStack(alignment: .leading, spacing: 2) {
                Text(s.name(on: date)).font(.title3).foregroundStyle(.white)
                if let done {
                    Text(done.name).font(.caption).foregroundStyle(.white.opacity(0.7))
                } else if missed {
                    Text("فاتت — اضغط لتسجيلها قضاءً").font(.caption).foregroundStyle(Theme.danger)
                }
            }

            Spacer(minLength: 4)

            VStack(alignment: .trailing, spacing: 3) {
                Text(Format.time(t)).font(.title3.bold()).monospacedDigit().foregroundStyle(.white)
                if s == .fajr {
                    Label { Text("الشروق \(Format.time(day.sunrise))") } icon: {
                        Image(systemName: "sunrise.fill").foregroundStyle(Theme.gold)
                    }
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.85))
                } else if let iqama {
                    Text("الإقامة \(Format.time(iqama))").font(.caption).foregroundStyle(.white.opacity(0.75))
                }
            }

            // زر التنبيه لهذه الصلاة
            Button {
                model.update { st in
                    if st.adhanNotify.contains(s) { st.adhanNotify.remove(s) } else { st.adhanNotify.insert(s) }
                    if !st.notificationsEnabled { st.notificationsEnabled = true; st.adhanNotify.insert(s) }
                }
            } label: {
                Image(systemName: !notifying ? "bell.slash.fill" : customSound ? "speaker.wave.2.fill" : "bell.fill")
                    .font(.title3)
                    .foregroundStyle(notifying ? (isCurrent ? .white : Theme.brand) : .white.opacity(0.4))
                    .frame(width: 52, height: 52)
                    .background(isCurrent ? Theme.background.opacity(0.45) : Theme.rowButton,
                                in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .accessibilityLabel(Text(notifying ? "إيقاف تنبيه \(s.name)" : "تشغيل تنبيه \(s.name)"))
        }
        .padding(.leading, 16)
        .padding(.trailing, 10)
        .padding(.vertical, 10)
        .background {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(isCurrent ? AnyShapeStyle(Theme.activeRow) : AnyShapeStyle(Theme.row))
        }
    }
}
