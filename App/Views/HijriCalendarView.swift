import SwiftUI

/// تقويم هجري شهري (أم القرى + تعديل المستخدم) مع المناسبات
struct HijriCalendarView: View {
    @Environment(AppModel.self) private var model
    @State private var monthStart: Date?

    private var adjust: Int { model.settings.hijriAdjust }

    private var hijri: Calendar {
        var c = Calendar(identifier: .islamicUmmAlQura)
        c.firstWeekday = Calendar.current.firstWeekday
        c.locale = Format.locale
        return c
    }

    /// التاريخ الميلادي → التاريخ "الهجري المعدَّل" (نزيح اليوم بمقدار التعديل)
    private func shifted(_ d: Date) -> Date {
        DayKey.calendar.date(byAdding: .day, value: adjust, to: d) ?? d
    }

    private func unshifted(_ d: Date) -> Date {
        DayKey.calendar.date(byAdding: .day, value: -adjust, to: d) ?? d
    }

    private var currentMonth: Date {
        monthStart ?? hijri.dateInterval(of: .month, for: shifted(Date()))?.start ?? Date()
    }

    struct Cell: Identifiable {
        let id: Int
        let hijriDay: Int?
        let gregorian: Date?
        let event: HijriEvent?
    }

    private var cells: [Cell] {
        let m = currentMonth
        guard let range = hijri.range(of: .day, in: .month, for: m) else { return [] }
        let first = hijri.component(.weekday, from: m)
        let lead = (first - hijri.firstWeekday + 7) % 7
        let month = hijri.component(.month, from: m)
        var out = (0..<lead).map { Cell(id: -$0 - 1, hijriDay: nil, gregorian: nil, event: nil) }
        for day in range {
            let hd = hijri.date(byAdding: .day, value: day - 1, to: m) ?? m
            out.append(Cell(id: day, hijriDay: day, gregorian: unshifted(hd),
                            event: HijriEvent.all.first { $0.month == month && $0.day == day }))
        }
        return out
    }

    private var weekdaySymbols: [String] {
        let s = hijri.veryShortStandaloneWeekdaySymbols
        let i = hijri.firstWeekday - 1
        return Array(s[i...] + s[..<i])
    }

    private func title(_ d: Date) -> String {
        let f = DateFormatter()
        f.calendar = hijri
        f.locale = Format.locale
        f.setLocalizedDateFormatFromTemplate("MMMM y")
        return f.string(from: d)
    }

    var body: some View {
        List {
            Group {
            Section {
                HStack {
                    Button { move(-1) } label: { Image(systemName: "chevron.backward") }
                        .accessibilityLabel(Text("الشهر السابق"))
                    Spacer()
                    VStack {
                        Text(title(currentMonth)).font(.app(.headline))
                        Text(Format.monthYear(unshifted(currentMonth))).font(.app(.caption)).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button { move(1) } label: { Image(systemName: "chevron.forward") }
                        .accessibilityLabel(Text("الشهر التالي"))
                }
                .buttonStyle(.borderless)

                let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)
                LazyVGrid(columns: columns, spacing: 6) {
                    ForEach(Array(weekdaySymbols.enumerated()), id: \.offset) { _, w in
                        Text(w).font(.app(.caption2, .bold)).foregroundStyle(.secondary)
                    }
                    ForEach(cells) { c in
                        if let hd = c.hijriDay, let g = c.gregorian {
                            dayCell(hd, g, c.event)
                        } else {
                            Color.clear.frame(height: 40)
                        }
                    }
                }
                .padding(.vertical, 4)
            } footer: {
                Text("تقويم أم القرى. يمكنك تعديله ±يوم من الإعدادات حسب رؤية الهلال في بلدك.")
            }

            let events = cells.compactMap { c in c.event.map { ($0, c.gregorian ?? Date()) } }
            if !events.isEmpty {
                Section("مناسبات هذا الشهر") {
                    ForEach(events, id: \.0.id) { e, g in
                        HStack {
                            Image(systemName: e.symbol).foregroundStyle(Theme.gold)
                            Text(e.name)
                            Spacer()
                            Text(Format.gregorian(g)).font(.app(.caption)).foregroundStyle(.secondary)
                        }
                    }
                }
            }

            Section("المناسبات القادمة") {
                ForEach(upcoming(), id: \.0.id) { e, g in
                    HStack {
                        Image(systemName: e.symbol).foregroundStyle(Theme.gold)
                        VStack(alignment: .leading) {
                            Text(e.name)
                            Text(Format.gregorian(g)).font(.app(.caption)).foregroundStyle(.secondary)
                        }
                        Spacer()
                        let days = DayKey.calendar.dateComponents([.day], from: DayKey.calendar.startOfDay(for: Date()), to: g).day ?? 0
                        Text(days == 0 ? String(localized: "اليوم") : String(localized: "بعد \(days) يوماً"))
                            .font(.app(.caption)).foregroundStyle(.secondary)
                    }
                }
            }
        }
            .themedRows()
}
        .themedList()
        .navigationTitle("التقويم الهجري")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func dayCell(_ hd: Int, _ g: Date, _ event: HijriEvent?) -> some View {
        let isToday = DayKey.calendar.isDateInToday(g)
        return VStack(spacing: 1) {
            Text(Format.number(hd)).font(.app(.callout, .bold))
            Text(Format.number(DayKey.calendar.component(.day, from: g))).font(.system(size: 9)).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, minHeight: 40)
        .background(isToday ? Theme.brand.opacity(0.25) : (event != nil ? Theme.gold.opacity(0.2) : .clear),
                    in: RoundedRectangle(cornerRadius: Theme.corner))
        .overlay(alignment: .topTrailing) {
            if event != nil { Circle().fill(Theme.gold).frame(width: 5, height: 5).padding(3) }
        }
        .accessibilityElement()
        .accessibilityLabel(Text("\(Format.number(hd)) — \(Format.gregorian(g))\(event.map { "، " + $0.name } ?? "")"))
    }

    private func move(_ n: Int) {
        monthStart = hijri.date(byAdding: .month, value: n, to: currentMonth)
    }

    /// المناسبات خلال السنة القادمة
    private func upcoming() -> [(HijriEvent, Date)] {
        let today = DayKey.calendar.startOfDay(for: Date())
        let year = hijri.component(.year, from: shifted(today))
        var out: [(HijriEvent, Date)] = []
        for y in [year, year + 1] {
            for e in HijriEvent.all {
                guard let hd = hijri.date(from: DateComponents(year: y, month: e.month, day: e.day)) else { continue }
                let g = unshifted(hd)
                if g >= today { out.append((e, g)) }
            }
        }
        return Array(out.sorted { $0.1 < $1.1 }.prefix(6))
    }
}

struct HijriEvent: Identifiable {
    let month: Int
    let day: Int
    let name: String
    let symbol: String
    var id: String { "\(month)-\(day)" }

    static let all: [HijriEvent] = [
        HijriEvent(month: 1, day: 1, name: String(localized: "رأس السنة الهجرية"), symbol: "sparkles"),
        HijriEvent(month: 1, day: 10, name: String(localized: "يوم عاشوراء"), symbol: "drop.fill"),
        HijriEvent(month: 9, day: 1, name: String(localized: "بداية رمضان"), symbol: "moon.stars.fill"),
        HijriEvent(month: 10, day: 1, name: String(localized: "عيد الفطر"), symbol: "gift.fill"),
        HijriEvent(month: 12, day: 9, name: String(localized: "يوم عرفة"), symbol: "mountain.2.fill"),
        HijriEvent(month: 12, day: 10, name: String(localized: "عيد الأضحى"), symbol: "gift.fill"),
    ]
}
