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
        return PrayerEntry(date: date,
                           day: PrayerTimesService.times(on: date, settings: settings),
                           nextSalah: next?.salah,
                           nextTime: next?.time,
                           current: PrayerTimesService.current(at: date, settings: settings),
                           prayed: prayed,
                           place: settings.placeName,
                           isLocked: st.activeLock != nil)
    }
}

// MARK: - Style

private enum WTheme {
    static let brand = Color(red: 0.05, green: 0.42, blue: 0.33)
    static let deep = Color(red: 0.02, green: 0.18, blue: 0.14)
    static let gold = Color(red: 0.85, green: 0.69, blue: 0.33)
    static var gradient: LinearGradient {
        LinearGradient(colors: [deep, brand], startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    static func short(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Format.arabic
        f.dateFormat = "h:mm"
        return f.string(from: d)
    }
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
        .environment(\.layoutDirection, .rightToLeft)
        .environment(\.locale, Format.arabic)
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
                if !entry.place.isEmpty {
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
                    Text(Format.hijri(entry.date)).font(.caption).foregroundStyle(.white.opacity(0.7))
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

@main
struct PrayerWidgetBundle: WidgetBundle {
    var body: some Widget {
        PrayerTimesWidget()
    }
}
