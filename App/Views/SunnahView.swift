import SwiftUI

/// السنن: الرواتب والضحى وصلاة الليل، بأوقاتها وتسجيل بضغطة (والضغطة الثانية تلغيه)
struct SunnahView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        TimelineView(.everyMinute) { ctx in
            let now = ctx.date
            let date = Sunnah.activeDate(now: now, settings: model.settings)
            ScrollView {
                VStack(spacing: 14) {
                    SunnahWeek(date: date)
                    if let day = model.times(on: date), let nextFajr = nextFajr(after: date) {
                        let all = Sunnah.all(on: date)
                        group("الرواتب", all.filter(\.isRatibah), day, nextFajr, now)
                        group("الضحى وصلاة الليل", all.filter { !$0.isRatibah }, day, nextFajr, now)
                        note(Sunnah.lastThird(day: day, nextFajr: nextFajr))
                    } else {
                        Card { Label("حدّد موقعك لعرض أوقات الصلاة", systemImage: "location.slash") }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
        }
        .background(Theme.background.ignoresSafeArea())
        .foregroundStyle(Theme.paper)
        .navigationTitle("السنن")
        .navigationBarTitleDisplayMode(.inline)
    }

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
