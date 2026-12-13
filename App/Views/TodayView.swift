import SwiftUI
import UIKit

struct TodayView: View {
    @Environment(AppModel.self) private var model
    @State private var markTarget: Salah?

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
                        if let day = model.times(on: now) {
                            prayerList(day, now: now)
                        } else {
                            Card {
                                Label("حدّد موقعك من الإعدادات لعرض أوقات الصلاة", systemImage: "location.slash")
                            }
                        }
                    }
                    .padding()
                }
                .background(Color(.systemGroupedBackground))
            }
            .navigationTitle("صلاتي")
            .navigationBarTitleDisplayMode(.inline)
            .confirmationDialog("أين صلّيت؟", isPresented: Binding(get: { markTarget != nil }, set: { if !$0 { markTarget = nil } }),
                                titleVisibility: .visible) {
                if let s = markTarget {
                    Button("في المسجد") { model.markPrayed(s, day: DayKey.of(Date()), at: .mosque) }
                    Button("في البيت / العمل") { model.markPrayed(s, day: DayKey.of(Date()), at: .home) }
                }
                Button("إلغاء", role: .cancel) {}
            }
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

    private func prayerList(_ day: DayTimes, now: Date) -> some View {
        let key = DayKey.of(now)
        return Card {
            HStack {
                Text("صلوات اليوم").font(.headline)
                Spacer()
                Text("\(model.log.count(day: key)) / ٥").font(.subheadline).foregroundStyle(.secondary)
            }
            ForEach(Salah.allCases) { s in
                row(s, day: day, key: key, now: now)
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
            if model.mosque != nil {
                Text("الوقت الصغير تحت كل صلاة هو موعد الإقامة في \(model.mosque!.name)")
                    .font(.caption2).foregroundStyle(.secondary)
            }
        }
    }

    private func row(_ s: Salah, day: DayTimes, key: String, now: Date) -> some View {
        let t = day.time(s)
        let done = model.prayed(s, day: key)
        let started = t <= now
        let isCurrent = PrayerTimesService.current(at: now, settings: model.settings) == s
        return HStack(spacing: 12) {
            Image(systemName: s.symbol)
                .frame(width: 28)
                .foregroundStyle(isCurrent ? Theme.gold : Theme.brand)
            VStack(alignment: .leading, spacing: 2) {
                Text(s.name(on: now)).font(.body.weight(isCurrent ? .bold : .regular))
                if let iq = model.iqama(s, on: now) {
                    Text("الإقامة \(Format.time(iq))").font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            Text(Format.time(t)).monospacedDigit()
            Button {
                if done != nil {
                    model.unmark(s, day: key)
                } else {
                    markTarget = s
                }
            } label: {
                Image(systemName: done == nil ? "circle" : (done == .mosque ? "building.columns.circle.fill" : "checkmark.circle.fill"))
                    .font(.title2)
                    .foregroundStyle(done == nil ? Color.secondary : Theme.brand)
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
