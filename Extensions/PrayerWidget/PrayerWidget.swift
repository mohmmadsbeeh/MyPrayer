import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

// MARK: - Data

struct PrayerEntry: TimelineEntry {
    let date: Date
    let day: DayTimes?
    let nextSalah: Salah?
    let nextTime: Date?
    let current: Salah?
    let prayed: [Salah: PrayedWhere]
    let place: String
    let isLocked: Bool
    let hijriAdjust: Int
    /// الصلاة الحالية التي لم تُسجَّل بعد (لزر «صلّيت»)
    let pending: (salah: Salah, day: String)?
}

struct PrayerProvider: TimelineProvider {
    func placeholder(in context: Context) -> PrayerEntry { entry(at: Date()) }

    func getSnapshot(in context: Context, completion: @escaping (PrayerEntry) -> Void) {
        completion(entry(at: Date()))
    }

    /// مدخل عند كل أذان وشروق ومنتصف ليل خلال الـ 24 ساعة القادمة
    func getTimeline(in context: Context, completion: @escaping (Timeline<PrayerEntry>) -> Void) {
        let now = Date()
        let settings = SharedStore.shared.settings
        let cal = Calendar.current
        var dates: [Date] = [now]
        for offset in 0...1 {
            guard let d = cal.date(byAdding: .day, value: offset, to: now),
                  let day = PrayerTimesService.times(on: d, settings: settings) else { continue }
            dates += Salah.allCases.map { day.time($0) } + [day.sunrise]
        }
        if let midnight = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: now)) { dates.append(midnight) }
        let limit = now.addingTimeInterval(24 * 3600)
        let entries = Array(Set(dates)).filter { $0 >= now && $0 <= limit }.sorted().map(entry(at:))
        completion(Timeline(entries: entries, policy: .atEnd))
    }

    private func entry(at date: Date) -> PrayerEntry {
        let st = SharedStore.shared
        let settings = st.settings
        let next = PrayerTimesService.next(after: date, settings: settings)
        var prayed: [Salah: PrayedWhere] = [:]
        for (k, v) in st.log.days[DayKey.of(date)] ?? [:] {
            if let s = Salah(rawValue: k) { prayed[s] = v }
        }
        let today = PrayerTimesService.times(on: date, settings: settings)
        var pending: (Salah, String)?
        if let cur = PrayerTimesService.current(at: date, settings: settings) {
            let key = DayKey.of(date)
            if st.log.prayed(cur, day: key) == nil, !st.log.isMissed(cur, day: key) { pending = (cur, key) }
        }
        return PrayerEntry(date: date,
                           day: today,
                           nextSalah: next?.salah,
                           nextTime: next?.time,
                           current: PrayerTimesService.current(at: date, settings: settings),
                           prayed: prayed,
                           place: settings.placeName,
                           isLocked: st.activeLock != nil,
                           hijriAdjust: settings.hijriAdjust,
                           pending: pending)
    }
}

// MARK: - Style

private enum WTheme {
    static let brand = Theme.brand
    static let gold = Theme.gold
    static var gradient: LinearGradient { Theme.headerGradient }
    static func short(_ d: Date) -> String { Format.shortTime(d) }
}

// MARK: - Views

struct PrayerWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: PrayerEntry

    var body: some View {
        Group {
            switch family {
            case .systemSmall: small
            case .systemMedium: medium
            case .systemLarge: large
            case .accessoryInline: inline
            case .accessoryCircular: circular
            default: rectangular
            }
        }
    }

    // MARK: Home screen

    private var small: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Image(systemName: entry.nextSalah?.symbol ?? "moon.stars.fill").foregroundStyle(WTheme.gold)
                Spacer()
                if entry.isLocked { Image(systemName: "lock.fill").foregroundStyle(WTheme.gold) }
            }
            Spacer(minLength: 0)
            if let s = entry.nextSalah, let t = entry.nextTime {
                Text(s.name(on: t)).font(.headline)
                Text(Format.time(t)).font(.title2.bold()).minimumScaleFactor(0.7)
                Text(t, style: .timer)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(WTheme.gold)
            } else {
                Text("افتح صلاتي لتحديد موقعك").font(.caption)
            }
            Spacer(minLength: 0)
            dots
        }
        .foregroundStyle(.white)
        .containerBackground(for: .widget) { WTheme.gradient }
    }

    private var medium: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("القادمة").font(.caption).foregroundStyle(.white.opacity(0.7))
                if let s = entry.nextSalah, let t = entry.nextTime {
                    Text(s.name(on: t)).font(.title3.bold())
                    Text(t, style: .timer)
                        .font(.title3.monospacedDigit().bold())
                        .foregroundStyle(WTheme.gold)
                }
                Spacer(minLength: 0)
                prayedButton
                if !entry.place.isEmpty && entry.pending == nil {
                    Label(entry.place, systemImage: "location.fill")
                        .font(.caption2).lineLimit(1).foregroundStyle(.white.opacity(0.7))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            list(compact: true)
                .frame(maxWidth: .infinity)
        }
        .foregroundStyle(.white)
        .containerBackground(for: .widget) { WTheme.gradient }
    }

    private var large: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading) {
                    Text(Format.gregorian(entry.date)).font(.subheadline)
                    Text(Format.hijri(entry.date, adjust: entry.hijriAdjust)).font(.caption).foregroundStyle(.white.opacity(0.7))
                }
                Spacer()
                if entry.isLocked { Label("مقفل", systemImage: "lock.fill").font(.caption).foregroundStyle(WTheme.gold) }
            }
            if let s = entry.nextSalah, let t = entry.nextTime {
                HStack(alignment: .firstTextBaseline) {
                    Text("القادمة: \(s.name(on: t))").font(.headline)
                    Spacer()
                    Text(t, style: .timer).font(.title2.monospacedDigit().bold()).foregroundStyle(WTheme.gold)
                }
            }
            Divider().overlay(.white.opacity(0.3))
            list(compact: false)
            Spacer(minLength: 0)
            prayedButton
        }
        .foregroundStyle(.white)
        .containerBackground(for: .widget) { WTheme.gradient }
    }

    private func list(compact: Bool) -> some View {
        VStack(spacing: compact ? 3 : 8) {
            if let day = entry.day {
                ForEach(Salah.allCases) { s in
                    let isNext = s == entry.nextSalah && Calendar.current.isDate(entry.nextTime ?? .distantPast, inSameDayAs: entry.date)
                    HStack(spacing: 6) {
                        Image(systemName: entry.prayed[s].map { $0 == .late ? "clock.badge.checkmark.fill" : "checkmark.circle.fill" } ?? "circle")
                            .font(.caption2)
                            .foregroundStyle(entry.prayed[s] == nil ? Color.white.opacity(0.4) : WTheme.gold)
                        Text(s.name(on: entry.date))
                        Spacer(minLength: 4)
                        Text(compact ? WTheme.short(day.time(s)) : Format.time(day.time(s))).monospacedDigit()
                    }
                    .font(compact ? .caption : .body)
                    .fontWeight(isNext ? .bold : .regular)
                    .padding(.horizontal, 6)
                    .padding(.vertical, compact ? 1 : 4)
                    .background(isNext ? WTheme.gold.opacity(0.25) : .clear)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                }
                if !compact {
                    HStack {
                        Image(systemName: "sunrise.fill").font(.caption2).foregroundStyle(.orange)
                        Text("الشروق")
                        Spacer()
                        Text(Format.time(day.sunrise))
                    }
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.7))
                    .padding(.horizontal, 6)
                }
            }
        }
    }

    /// «صلّيت»: يفتح صلاتي على نافذة التسجيل
    @ViewBuilder
    private var prayedButton: some View {
        if let p = entry.pending,
           let url = URL(string: "myprayer://checkin?salah=\(p.salah.rawValue)&day=\(p.day)") {
            Link(destination: url) {
                Label("صلّيت \(p.salah.name)", systemImage: "checkmark.circle.fill")
                    .font(.caption.bold())
                    .frame(maxWidth: .infinity)
            }
            .padding(.vertical, 6)
            .background(WTheme.gold.opacity(0.9), in: Capsule())
            .foregroundStyle(Theme.deep)
        }
    }

    private var dots: some View {
        HStack(spacing: 4) {
            ForEach(Salah.allCases) { s in
                Circle()
                    .fill(entry.prayed[s] == nil ? Color.white.opacity(0.25) : WTheme.gold)
                    .frame(width: 7, height: 7)
            }
        }
    }

    // MARK: Lock screen

    private var rectangular: some View {
        VStack(alignment: .leading, spacing: 1) {
            if let s = entry.nextSalah, let t = entry.nextTime {
                HStack {
                    Image(systemName: s.symbol)
                    Text("\(s.name(on: t)) \(WTheme.short(t))").font(.headline)
                }
                Text(t, style: .timer).monospacedDigit()
                if let day = entry.day {
                    Text(Salah.allCases.map { WTheme.short(day.time($0)) }.joined(separator: " · "))
                        .font(.caption2)
                        .minimumScaleFactor(0.6)
                        .lineLimit(1)
                }
            } else {
                Text("صلاتي")
            }
        }
        .containerBackground(for: .widget) { Color.clear }
    }

    private var inline: some View {
        Group {
            if let s = entry.nextSalah, let t = entry.nextTime {
                Label("\(s.name(on: t)) \(WTheme.short(t))", systemImage: s.symbol)
            } else {
                Text("صلاتي")
            }
        }
        .containerBackground(for: .widget) { Color.clear }
    }

    private var circular: some View {
        ZStack {
            AccessoryWidgetBackground()
            VStack(spacing: 0) {
                Image(systemName: entry.nextSalah?.symbol ?? "moon.stars.fill").font(.caption)
                if let t = entry.nextTime {
                    Text(WTheme.short(t)).font(.caption2.bold()).minimumScaleFactor(0.6)
                }
            }
        }
        .containerBackground(for: .widget) { Color.clear }
    }
}

// MARK: - Widget

struct PrayerTimesWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "PrayerTimes", provider: PrayerProvider()) { entry in
            PrayerWidgetView(entry: entry)
        }
        .configurationDisplayName("أوقات الصلاة")
        .description("كل أوقات اليوم والصلاة القادمة مع العد التنازلي.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge,
                            .accessoryRectangular, .accessoryInline, .accessoryCircular])
    }
}

// MARK: - Live Activity

struct PrayerLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: PrayerActivityAttributes.self) { context in
            let st = context.state
            HStack(spacing: 12) {
                Image(systemName: st.locked ? "lock.fill" : (Salah(rawValue: st.salahRaw)?.symbol ?? "moon.stars.fill"))
                    .font(.title2)
                    .foregroundStyle(Theme.gold)
                VStack(alignment: .leading, spacing: 2) {
                    Text(st.title).font(.headline)
                    Text(Format.time(st.time)).font(.caption).foregroundStyle(.white.opacity(0.7))
                }
                Spacer()
                if st.locked {
                    Text("صلِّ لفك القفل").font(.caption.bold())
                } else {
                    Text(st.time, style: .timer).font(.title2.monospacedDigit().bold())
                        .multilineTextAlignment(.trailing)
                }
            }
            .padding()
            .foregroundStyle(.white)
            .activityBackgroundTint(Theme.deep)
            .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            let st = context.state
            let icon = st.locked ? "lock.fill" : (Salah(rawValue: st.salahRaw)?.symbol ?? "moon.stars.fill")
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label(st.title, systemImage: icon).foregroundStyle(Theme.gold)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    if st.locked {
                        Text(Format.time(st.time))
                    } else {
                        Text(st.time, style: .timer).monospacedDigit().multilineTextAlignment(.trailing)
                    }
                }
            } compactLeading: {
                Image(systemName: icon).foregroundStyle(Theme.gold)
            } compactTrailing: {
                if st.locked {
                    Image(systemName: "lock.fill")
                } else {
                    Text(st.time, style: .timer).monospacedDigit().frame(maxWidth: 52)
                }
            } minimal: {
                Image(systemName: icon).foregroundStyle(Theme.gold)
            }
        }
    }
}

@main
struct PrayerWidgetBundle: WidgetBundle {
    var body: some Widget {
        PrayerTimesWidget()
        PrayerLiveActivity()
    }
}
