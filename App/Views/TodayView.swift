import SwiftUI
import UIKit

struct TodayView: View {
    @Environment(AppModel.self) private var model
    @State private var dayOffset = 0

    var body: some View {
        NavigationStack {
            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                let now = ctx.date
                ScrollView {
                    VStack(spacing: 16) {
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
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(Format.gregorian(now)).font(.subheadline)
                    Text(Format.hijri(now)).font(.footnote).foregroundStyle(.white.opacity(0.7))
                }
                Spacer()
                if model.currentStreak > 0 {
                    Label("\(model.currentStreak) يوم", systemImage: "flame.fill")
                        .font(.subheadline.bold())
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .background(.white.opacity(0.15)).clipShape(Capsule())
                        .foregroundStyle(Theme.gold)
                }
            }
            if let next = PrayerTimesService.next(after: now, settings: model.settings) {
                Text("الصلاة القادمة: \(next.salah.name(on: next.time))")
                    .font(.headline)
                Text(timerInterval: now...max(now, next.time), countsDown: true)
                    .font(.system(size: 44, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Theme.gold)
                Text("الأذان \(Format.time(next.time))").font(.footnote).foregroundStyle(.white.opacity(0.7))
            }
            if !model.settings.placeName.isEmpty {
                Label(model.settings.placeName, systemImage: "location.fill")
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

    private var date: Date { Calendar.current.date(byAdding: .day, value: dayOffset, to: now) ?? now }

    var body: some View {
        let key = DayKey.of(date)
        Card {
            HStack {
                Button { dayOffset -= 1 } label: { Image(systemName: "chevron.right") }
                    .disabled(dayOffset <= -30)
                Spacer()
                VStack(spacing: 2) {
                    Text(dayOffset == 0 ? "صلوات اليوم" : dayOffset == -1 ? "صلوات الأمس" : Format.gregorian(date))
                        .font(.headline)
                    Text("\(model.log.count(day: key)) / ٥").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button { dayOffset += 1 } label: { Image(systemName: "chevron.left") }
                    .disabled(dayOffset >= 0)
            }

            if let day = model.times(on: date) {
                ForEach(Salah.allCases) { s in
                    row(s, day: day, key: key)
                    if s == .fajr {
                        HStack {
                            Image(systemName: "sunrise.fill").frame(width: 28).foregroundStyle(.orange)
                            Text("الشروق").foregroundStyle(.secondary)
                            Spacer()
                            Text(Format.time(day.sunrise)).foregroundStyle(.secondary)
                        }
                        .font(.subheadline)
                        .padding(.vertical, 4)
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

    private func row(_ s: Salah, day: DayTimes, key: String) -> some View {
        let t = day.time(s)
        let done = model.prayed(s, day: key)
        let started = t <= now
        let isCurrent = dayOffset == 0 && PrayerTimesService.current(at: now, settings: model.settings) == s
        let missed = done == nil && now >= PrayerTimesService.endTime(s, day: day, settings: model.settings)
        return HStack(spacing: 12) {
            Image(systemName: s.symbol)
                .frame(width: 28)
                .foregroundStyle(isCurrent ? Theme.gold : Theme.brand)
            VStack(alignment: .leading, spacing: 2) {
                Text(s.name(on: date)).font(.body.weight(isCurrent ? .bold : .regular))
                if let done {
                    Text(done.name).font(.caption).foregroundStyle(done == .late ? .purple : .secondary)
                } else if missed {
                    Text("فاتت — اضغط لتسجيلها قضاءً").font(.caption).foregroundStyle(.red)
                } else if dayOffset == 0, let iq = model.iqama(s, on: date) {
                    Text("الإقامة \(Format.time(iq))").font(.caption).foregroundStyle(.secondary)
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
                    .foregroundStyle(done == .late ? Color.purple : done != nil ? Theme.brand : missed ? Color.red : Color.secondary)
            }
            .disabled(!started && done == nil)
            .opacity(!started && done == nil ? 0.3 : 1)
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 8)
        .background(isCurrent ? Theme.gold.opacity(0.12) : .clear)
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }
}
