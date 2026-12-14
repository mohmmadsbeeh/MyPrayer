import SwiftUI
import UIKit

struct TodayView: View {
    @Environment(AppModel.self) private var model
    @State private var dayOffset = 0

    var body: some View {
        NavigationStack {
            // تحديث كل دقيقة يكفي: العدّ التنازلي يحدّث نفسه
            TimelineView(.everyMinute) { ctx in
                let now = ctx.date
                ScrollView {
                    VStack(spacing: 16) {
                        if model.screenTimeRevoked { ScreenTimeRevokedBanner() }
                        header(now)
                        if let lock = model.activeLock {
                            ActiveLockBanner(lock: lock)
                        }
                        DayPrayersCard(dayOffset: $dayOffset, now: now)
                    }
                    .padding()
                }
                .background(Color(.systemGroupedBackground))
            }
            .navigationTitle("صلاتي")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private func header(_ now: Date) -> some View {
        let streak = model.currentStreak
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(Format.gregorian(now)).font(.subheadline)
                    Text(Format.hijri(now, adjust: model.settings.hijriAdjust)).font(.footnote).foregroundStyle(.white.opacity(0.7))
                }
                Spacer()
                if streak > 0 {
                    Label("\(streak) يوم", systemImage: "flame.fill")
                        .font(.subheadline.bold())
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .background(.white.opacity(0.15)).clipShape(Capsule())
                        .foregroundStyle(Theme.gold)
                        .accessibilityLabel(Text("سلسلة \(streak) يوم"))
                }
            }
            if let next = PrayerTimesService.next(after: now, settings: model.settings) {
                Text("الصلاة القادمة: \(next.salah.name(on: next.time))")
                    .font(.headline)
                Text(timerInterval: now...max(now, next.time), countsDown: true)
                    .font(.system(.largeTitle, design: .rounded).weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(Theme.gold)
                    .minimumScaleFactor(0.6)
                Text("الأذان \(Format.time(next.time))").font(.footnote).foregroundStyle(.white.opacity(0.7))
            }
            if !model.settings.placeName.isEmpty {
                Label(model.settings.placeName, systemImage: model.settings.manualLocation ? "mappin" : "location.fill")
                    .font(.caption).foregroundStyle(.white.opacity(0.7))
            }
        }
        .foregroundStyle(.white)
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.headerGradient)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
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
        Card {
            HStack {
                Button { dayOffset -= 1 } label: { Image(systemName: "chevron.backward") }
                    .disabled(dayOffset <= -30)
                    .accessibilityLabel(Text("اليوم السابق"))
                Spacer()
                VStack(spacing: 2) {
                    Text(dayOffset == 0 ? String(localized: "صلوات اليوم")
                         : dayOffset == -1 ? String(localized: "صلوات الأمس") : Format.gregorian(date))
                        .font(.headline)
                    Text("\(model.log.count(day: key)) / ٥").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button { dayOffset += 1 } label: { Image(systemName: "chevron.forward") }
                    .disabled(dayOffset >= 0)
                    .accessibilityLabel(Text("اليوم التالي"))
            }

            if let day {
                ForEach(Salah.allCases) { s in
                    row(s, day: day, nextDay: nextDay, key: key, isCurrent: current == s)
                    if s == .fajr {
                        HStack {
                            Image(systemName: "sunrise.fill").frame(width: 28).foregroundStyle(.orange).accessibilityHidden(true)
                            Text("الشروق").foregroundStyle(.secondary)
                            Spacer()
                            Text(Format.time(day.sunrise)).foregroundStyle(.secondary)
                        }
                        .font(.subheadline)
                        .padding(.vertical, 4)
                        .accessibilityElement(children: .combine)
                    }
                }
                if let m = model.mosque, dayOffset == 0 {
                    Text("الوقت الصغير تحت كل صلاة هو موعد الإقامة في \(m.name)")
                        .font(.caption2).foregroundStyle(.secondary)
                }
                if dayOffset != 0 {
                    Button("العودة إلى اليوم") { dayOffset = 0 }.font(.footnote)
                }
            } else {
                Label("حدّد موقعك من الإعدادات لعرض أوقات الصلاة", systemImage: "location.slash")
            }
        }
        .markPrayerDialog($target, model: model)
    }

    private func row(_ s: Salah, day: DayTimes, nextDay: DayTimes?, key: String, isCurrent: Bool) -> some View {
        let t = day.time(s)
        let done = model.prayed(s, day: key)
        let started = t <= now
        let missed = done == nil && now >= PrayerTimesService.endTime(s, day: day, settings: model.settings, nextDay: nextDay)
        let iqama = dayOffset == 0 ? PrayerTimesService.iqama(s, adhan: t, mosque: model.mosque) : nil
        return HStack(spacing: 12) {
            Image(systemName: s.symbol)
                .frame(width: 28)
                .foregroundStyle(isCurrent ? Theme.gold : Theme.brand)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(s.name(on: date)).font(.body.weight(isCurrent ? .bold : .regular))
                if let done {
                    Text(done.name).font(.caption).foregroundStyle(done == .late ? Theme.late : .secondary)
                } else if missed {
                    Text("فاتت — اضغط لتسجيلها قضاءً").font(.caption).foregroundStyle(.red)
                } else if let iqama {
                    Text("الإقامة \(Format.time(iqama))").font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            Text(Format.time(t)).monospacedDigit()
            Button {
                if done != nil {
                    model.unmark(s, day: key)
                } else {
                    target = model.markTarget(s, day: key, now: now)
                }
            } label: {
                Image(systemName: done?.symbol ?? (missed ? "exclamationmark.circle" : "circle"))
                    .font(.title2)
                    .foregroundStyle(done == .late ? Theme.late : done != nil ? Theme.brand : missed ? Color.red : Color.secondary)
            }
            .disabled(!started && done == nil)
            .opacity(!started && done == nil ? 0.3 : 1)
            .accessibilityLabel(done == nil ? Text("سجّل صلاة \(s.name)") : Text("إلغاء تسجيل صلاة \(s.name)"))
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 8)
        .background(isCurrent ? Theme.gold.opacity(0.12) : .clear)
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }
}
