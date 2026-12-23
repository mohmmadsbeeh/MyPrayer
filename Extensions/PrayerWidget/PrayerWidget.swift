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
    let missed: Set<Salah>
    let isLocked: Bool
    let hijriAdjust: Int
    /// سماء لحظة المدخل (تتغيّر مع كل صلاة)
    let sky: SkyState
    /// الصلاة الحالية التي لم تُسجَّل بعد (يفتح الضغط نافذة التسجيل)
    let pending: (salah: Salah, day: String)?

    /// الصلاة المعروضة في الشريط: الحالية، أو القادمة قبل الفجر
    var shown: Salah? { current ?? nextSalah }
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
        SharedStore.shared.recordWidgetPing(hasLocation: settings.hasLocation)
        let cal = Calendar.current
        var dates: [Date] = [now]
        for offset in 0...1 {
            guard let d = cal.date(byAdding: .day, value: offset, to: now),
                  let day = PrayerTimesService.times(on: d, settings: settings) else { continue }
            dates += Salah.allCases.map { day.time($0) } + [day.sunrise]
        }
        if let midnight = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: now)) { dates.append(midnight) }
        let limit = now.addingTimeInterval(24 * 3600)
        let clock = SkyClock()
        let entries = Array(Set(dates)).filter { $0 >= now && $0 <= limit }.sorted().map { entry(at: $0, clock: clock) }
        completion(Timeline(entries: entries, policy: .atEnd))
    }

    private func entry(at date: Date, clock: SkyClock = SkyClock()) -> PrayerEntry {
        let st = SharedStore.shared
        let settings = st.settings
        let key = DayKey.of(date)
        let next = PrayerTimesService.next(after: date, settings: settings)
        var prayed: [Salah: PrayedWhere] = [:]
        var missed: Set<Salah> = []
        for s in Salah.allCases {
            if let p = st.log.prayed(s, day: key) { prayed[s] = p }
            if st.log.isMissed(s, day: key) { missed.insert(s) }
        }
        let current = PrayerTimesService.current(at: date, settings: settings)
        var pending: (Salah, String)?
        if let cur = current, prayed[cur] == nil, !missed.contains(cur) { pending = (cur, key) }
        return PrayerEntry(date: date,
                           day: PrayerTimesService.times(on: date, settings: settings),
                           nextSalah: next?.salah,
                           nextTime: next?.time,
                           current: current,
                           prayed: prayed,
                           missed: missed,
                           isLocked: st.activeLock != nil,
                           hijriAdjust: settings.hijriAdjust,
                           sky: clock.state(at: date, settings: settings),
                           pending: pending)
    }
}

// MARK: - Pieces

/// شريط سماء ثابت بمسجد ظلي في الوسط
private struct SkyBand: View {
    let state: SkyState
    var horizon = 0.9

    var body: some View {
        Canvas { ctx, size in
            let w = Double(size.width), h = Double(size.height)
            SkyPainter.draw(&ctx, size: size, state: state, horizonY: h * horizon, time: 0,
                            mosqueScale: min(1, h * 2.2 / max(w, 1)), mosqueX: w * 0.5)
        }
        // Canvas لا يقصّ وحده: بدونه تنزل الغيوم ووهج الشمس تحت الشريط
        .clipped()
    }
}

/// دائرة الصلاة بنفس معنى دوائر التطبيق
private struct Mark: View {
    let prayed: PrayedWhere?
    let missed: Bool

    var body: some View {
        ZStack {
            if let prayed {
                Circle().fill(prayed == .late ? Theme.mosqueGreenLight : Theme.mosqueGreen)
            } else if missed {
                Circle().stroke(Theme.paperMute, style: StrokeStyle(lineWidth: 1.2, dash: [2, 2]))
            } else {
                Circle().stroke(Theme.outline, lineWidth: 1.2)
            }
        }
        .frame(width: 12, height: 12)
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
        .widgetURL(checkInURL)
    }

    /// الضغط مع صلاة حالية غير مسجّلة يفتح نافذة التسجيل
    private var checkInURL: URL? {
        guard let p = entry.pending else { return nil }
        return URL(string: "myprayer://checkin?salah=\(p.salah.rawValue)&day=\(p.day)")
    }

    private func name(_ s: Salah) -> String { s.name(on: entry.date) }

    /// «باقي 2:51:03 حتى المغرب»
    @ViewBuilder
    private func remaining(prefix: Bool) -> some View {
        if let s = entry.nextSalah, let t = entry.nextTime {
            if prefix {
                Text("باقي \(Text(t, style: .timer)) حتى \(s.name(on: t))")
            } else {
                Text("\(Text(t, style: .timer)) حتى \(s.name(on: t))")
            }
        }
    }

    // MARK: Home screen

    private var small: some View {
        VStack(alignment: .leading, spacing: 0) {
            SkyBand(state: entry.sky)
                .frame(height: 78)
            if let s = entry.shown {
                VStack(alignment: .leading, spacing: 1) {
                    HStack {
                        Text(name(s)).font(.app(size: 19, .bold))
                        Spacer()
                        if entry.isLocked { Image(systemName: "lock.fill").font(.caption2).foregroundStyle(Theme.paperMute) }
                    }
                    remaining(prefix: false)
                        .font(.app(.footnote))
                        .foregroundStyle(Theme.paperMute)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .padding(.horizontal, 14)
                .padding(.top, 8)
            } else {
                Text("افتح صلاتي لتحديد موقعك").font(.app(.caption)).padding(14)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(Theme.paper)
        .containerBackground(for: .widget) { Theme.charcoal }
    }

    private var medium: some View {
        VStack(spacing: 0) {
            ZStack {
                SkyBand(state: entry.sky)
                HStack {
                    if let s = entry.shown { Text(name(s)).font(.app(size: 19, .bold)) }
                    Spacer(minLength: 8)
                    remaining(prefix: true)
                        .font(.app(.footnote))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 6)
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.35), radius: 6, y: 1)
            }
            .frame(height: 64)

            if let day = entry.day {
                HStack(spacing: 0) {
                    ForEach(Salah.allCases) { s in
                        let cur = s == entry.current
                        VStack(spacing: 2) {
                            Text(name(s)).font(.app(.footnote, cur ? .semibold : .regular))
                            Text(Format.shortTime(day.time(s)))
                                .font(.app(.footnote))
                                .monospacedDigit()
                                .foregroundStyle(cur ? Theme.paper : Theme.paperMute)
                            Mark(prayed: entry.prayed[s], missed: entry.missed.contains(s))
                                .padding(.top, 2)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .overlay(alignment: .bottom) {
                            if cur { Rectangle().fill(Theme.mosqueGreen).frame(height: 2) }
                        }
                    }
                }
                .padding(.horizontal, 6)
                .frame(maxHeight: .infinity)
            } else {
                Text("افتح صلاتي لتحديد موقعك").font(.app(.caption)).frame(maxHeight: .infinity)
            }
        }
        .foregroundStyle(Theme.paper)
        .containerBackground(for: .widget) { Theme.charcoal }
    }

    private var large: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .bottomLeading) {
                SkyBand(state: entry.sky, horizon: 0.92)
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Text(Format.gregorian(entry.date))
                        Spacer()
                        Text(Format.hijri(entry.date, adjust: entry.hijriAdjust))
                    }
                    .font(.app(.caption))
                    .opacity(0.9)
                    Spacer(minLength: 0)
                    if let s = entry.shown { Text(name(s)).font(.app(size: 26, .bold)) }
                    remaining(prefix: true).font(.app(.footnote))
                }
                .padding(.horizontal, 16)
                .padding(.top, 14)
                .padding(.bottom, 16)
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.35), radius: 6, y: 1)
            }
            .frame(height: 130)

            if let day = entry.day {
                VStack(spacing: 0) {
                    ForEach(Salah.allCases) { s in
                        let cur = s == entry.current
                        HStack(spacing: 10) {
                            Mark(prayed: entry.prayed[s], missed: entry.missed.contains(s))
                            Text(name(s)).font(.app(.body, cur ? .semibold : .regular))
                            Spacer()
                            Text(Format.time(day.time(s)))
                                .font(.app(.body, .medium))
                                .monospacedDigit()
                                .foregroundStyle(cur ? Theme.paper : Theme.paperMute)
                        }
                        .frame(maxHeight: .infinity)
                        .padding(.leading, 8)
                        .overlay(alignment: .leading) {
                            if cur { Rectangle().fill(Theme.mosqueGreen).frame(width: 2) }
                        }
                        .overlay(alignment: .bottom) { Rectangle().fill(Theme.hairline).frame(height: 1) }
                    }
                    HStack {
                        Text("الشروق")
                        Spacer()
                        Text(Format.time(day.sunrise)).monospacedDigit()
                    }
                    .font(.app(.footnote))
                    .foregroundStyle(Theme.paperMute)
                    .padding(.leading, 30)
                    .frame(maxHeight: .infinity)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
            }
        }
        .foregroundStyle(Theme.paper)
        .containerBackground(for: .widget) { Theme.charcoal }
    }

    // MARK: Lock screen

    private var rectangular: some View {
        VStack(alignment: .leading, spacing: 1) {
            if let s = entry.nextSalah, let t = entry.nextTime {
                HStack {
                    Image(systemName: s.symbol)
                    Text("\(s.name(on: t)) \(Format.shortTime(t))").font(.headline)
                }
                Text(t, style: .timer).monospacedDigit()
                if let day = entry.day {
                    Text(Salah.allCases.map { Format.shortTime(day.time($0)) }.joined(separator: " · "))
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
                Label("\(s.name(on: t)) \(Format.shortTime(t))", systemImage: s.symbol)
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
                    Text(Format.shortTime(t)).font(.caption2.bold()).minimumScaleFactor(0.6)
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
        .description("سماء الصلاة الحالية وكل أوقات اليوم.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge,
                            .accessoryRectangular, .accessoryInline, .accessoryCircular])
        // السماء من حافة إلى حافة؛ المحتوى يضع هوامشه بنفسه
        .contentMarginsDisabled()
    }
}

// MARK: - Live Activity

/// خط رفيع بلون سماء الصلاة (من الأفق إلى الأعلى)
private struct SkyStrip: View {
    let salah: Salah
    var body: some View {
        LinearGradient(colors: Theme.sky(salah).reversed(), startPoint: .leading, endPoint: .trailing)
            .frame(height: 4)
    }
}

private struct CheckInLink: View {
    let url: URL?
    var body: some View {
        if let url {
            Link(destination: url) {
                Text("صلّيت")
                    .font(.app(.callout, .bold))
                    .foregroundStyle(Theme.charcoal)
                    .frame(maxWidth: .infinity, minHeight: 40)
                    .background(Theme.paper, in: RoundedRectangle(cornerRadius: Theme.corner))
            }
        }
    }
}

struct PrayerLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: PrayerActivityAttributes.self) { context in
            let st = context.state
            VStack(spacing: 0) {
                SkyStrip(salah: st.salah)
                VStack(spacing: 2) {
                    HStack(alignment: .lastTextBaseline) {
                        Text(st.salah.name).font(.app(size: 21, .bold))
                        if st.locked { Image(systemName: "lock.fill").font(.caption).foregroundStyle(Theme.paperMute) }
                        Spacer(minLength: 8)
                        Text(timerInterval: Date()...max(Date(), st.target), countsDown: true)
                            .font(.app(size: 26, .semibold))
                            .monospacedDigit()
                            .multilineTextAlignment(.trailing)
                            .frame(maxWidth: 130, alignment: .trailing)
                    }
                    HStack {
                        Text(st.headline)
                        Spacer()
                        Text(st.targetLabel)
                    }
                    .font(.app(.footnote))
                    .foregroundStyle(Theme.paperMute)
                    if st.canCheckIn {
                        CheckInLink(url: st.checkInURL).padding(.top, 10)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 14)
            }
            .foregroundStyle(Theme.paper)
            .activityBackgroundTint(Theme.charcoal.opacity(0.94))
            .activitySystemActionForegroundColor(Theme.paper)
        } dynamicIsland: { context in
            let st = context.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(st.headline).font(.app(.caption)).foregroundStyle(.secondary)
                        Text(st.salah.name).font(.app(size: 20, .bold))
                    }
                    .padding(.leading, 6)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .trailing, spacing: 0) {
                        Text(timerInterval: Date()...max(Date(), st.target), countsDown: true)
                            .font(.app(size: 22, .semibold))
                            .monospacedDigit()
                            .multilineTextAlignment(.trailing)
                            .foregroundStyle(Theme.mosqueGreenLight)
                        Text(st.targetLabel).font(.app(.caption)).foregroundStyle(.secondary)
                    }
                    .padding(.trailing, 6)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    if st.canCheckIn { CheckInLink(url: st.checkInURL).padding(.top, 6) }
                }
            } compactLeading: {
                HStack(spacing: 5) {
                    Circle().fill(Theme.accent(st.salah)).frame(width: 9, height: 9)
                    Text(st.salah.name).font(.app(.caption, .semibold))
                }
            } compactTrailing: {
                Text(timerInterval: Date()...max(Date(), st.target), countsDown: true)
                    .font(.app(.caption, .semibold))
                    .monospacedDigit()
                    .foregroundStyle(Theme.mosqueGreenLight)
                    .frame(maxWidth: 56)
            } minimal: {
                Circle().fill(Theme.accent(st.salah)).frame(width: 10, height: 10)
            }
            .widgetURL(st.canCheckIn ? st.checkInURL : nil)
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
