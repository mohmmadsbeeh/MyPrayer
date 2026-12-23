import Charts
import SwiftUI
import UIKit

struct StatsView: View {
    @Environment(AppModel.self) private var model
    @State private var editStreak = false
    @State private var streakText = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                        Button {
                            streakText = String(model.currentStreak)
                            editStreak = true
                        } label: {
                            stat(Format.number(model.currentStreak), "السلسلة الحالية", "flame.fill", Theme.flameTop)
                                .overlay(alignment: .topTrailing) {
                                    Image(systemName: "pencil").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.paperMute).padding(12)
                                }
                        }
                        .buttonStyle(PressableStyle())
                        .accessibilityHint(Text("يعدّل رقم السلسلة"))
                        .alert("رقم السلسلة", isPresented: $editStreak) {
                            TextField("السلسلة الحالية", text: $streakText).keyboardType(.numberPad)
                            Button("حفظ") {
                                if let n = Quran.number(streakText), n <= 100_000 { model.setStreak(n) }
                            }
                            Button("إلغاء", role: .cancel) {}
                        } message: {
                            Text("اكتب رقمك من تطبيقك القديم، والعدّ يكمل منه مع كل صلاة في وقتها.")
                        }
                        stat(Format.number(model.bestStreak), "أفضل سلسلة", "trophy.fill", Theme.gold)
                        stat(Format.number(model.count(.mosque, days: 30)), "في المسجد (٣٠ يوم)", "building.columns.fill", Theme.brand)
                        stat(Format.number(model.count(.late, days: 30)), "قضاء (٣٠ يوم)", "clock.badge.checkmark.fill", Theme.late)
                    }

                    Card {
                        Text("آخر ٧ أيام").font(.app(.headline))
                        Chart(model.lastDays(7), id: \.self) { d in
                            BarMark(x: .value("اليوم", d, unit: .day),
                                    y: .value("الصلوات", model.count(on: d)))
                                .foregroundStyle(model.count(on: d) == 5 ? Theme.brand : Theme.gold)
                                .cornerRadius(6)
                        }
                        .chartYScale(domain: 0...5)
                        .chartXAxis {
                            AxisMarks(values: .stride(by: .day)) { _ in
                                AxisValueLabel(format: .dateTime.weekday(.abbreviated))
                            }
                        }
                        .frame(height: 180)
                    }

                    MonthGrid()

                    Card {
                        Text("الصلاة في وقتها (٣٠ يوماً)").font(.app(.headline))
                        ForEach(Salah.allCases) { s in
                            let r = model.rate(of: s, days: 30)
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Label(s.name, systemImage: s.symbol)
                                    Spacer()
                                    Text("\(Int(r * 100))٪").monospacedDigit().foregroundStyle(.secondary)
                                }
                                ProgressView(value: r).tint(Theme.brand)
                            }
                        }
                    }

                    Card {
                        Text("الفك الطارئ").font(.app(.headline))
                        HStack {
                            Label("آخر ٧ أيام", systemImage: "lock.open.trianglebadge.exclamationmark")
                            Spacer()
                            Text(Format.number(model.emergencyCount(days: 7))).monospacedDigit()
                        }
                        HStack {
                            Label("آخر ٣٠ يوماً", systemImage: "calendar")
                            Spacer()
                            Text(Format.number(model.emergencyCount(days: 30))).monospacedDigit()
                        }
                    }

                    Card {
                        Text("المحطات").font(.app(.headline))
                        Text("كل صلاة في وقتها تزيد السلسلة، و«فاتتني» تعيدها إلى الصفر.").font(.app(.caption)).foregroundStyle(.secondary)
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 12) {
                            ForEach(Milestone.all) { m in
                                let reached = model.bestStreak >= m.rawValue
                                VStack(spacing: 4) {
                                    Image(systemName: reached ? "star.circle.fill" : "star.circle")
                                        .font(.app(.title2))
                                        .foregroundStyle(reached ? Theme.gold : Color.secondary)
                                    Text(Format.number(m.rawValue)).font(.app(.headline)).monospacedDigit()
                                    Text("صلاة").font(.app(.caption2)).foregroundStyle(.secondary)
                                }
                                .accessibilityElement(children: .combine)
                            }
                        }
                    }
                }
                .padding(16)
            }
            .background(Theme.background)
            .rootTitle("الإحصائيات")
        }
    }

    private func stat(_ value: String, _ title: LocalizedStringKey, _ icon: String, _ color: Color) -> some View {
        VStack(spacing: 6) {
            Image(systemName: icon).foregroundStyle(color)
            Text(value).font(.app(.title, .bold)).monospacedDigit()
            Text(title).font(.app(.caption2)).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .background(Theme.card)
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .accessibilityElement(children: .combine)
    }
}

/// تقويم شهري يبدأ من أول يوم في الأسبوع حسب إعدادات الجهاز، مع التنقل بين الأشهر
private struct MonthGrid: View {
    @Environment(AppModel.self) private var model
    @State private var month = DayKey.calendar.dateInterval(of: .month, for: Date())?.start ?? Date()

    private var cal: Calendar {
        var c = DayKey.calendar
        c.locale = Format.locale
        c.firstWeekday = Calendar.current.firstWeekday
        return c
    }

    /// خانات الشهر: nil = خانة فارغة قبل أول يوم
    private var cells: [Date?] {
        guard let range = cal.range(of: .day, in: .month, for: month) else { return [] }
        let first = cal.component(.weekday, from: month)
        let lead = (first - cal.firstWeekday + 7) % 7
        let days = range.compactMap { cal.date(byAdding: .day, value: $0 - 1, to: month) }
        return Array(repeating: nil, count: lead) + days.map { Optional($0) }
    }

    private var weekdaySymbols: [String] {
        let s = cal.veryShortStandaloneWeekdaySymbols
        let i = cal.firstWeekday - 1
        return Array(s[i...] + s[..<i])
    }

    private var isCurrentMonth: Bool { cal.isDate(month, equalTo: Date(), toGranularity: .month) }

    var body: some View {
        Card {
            HStack {
                Button { shift(-1) } label: { Image(systemName: "chevron.backward") }
                    .accessibilityLabel(Text("الشهر السابق"))
                Spacer()
                Text(Format.monthYear(month)).font(.app(.headline))
                Spacer()
                Button { shift(1) } label: { Image(systemName: "chevron.forward") }
                    .disabled(isCurrentMonth)
                    .accessibilityLabel(Text("الشهر التالي"))
            }
            Text("النقطة البنفسجية: يوم فيه صلاة قضاء").font(.app(.caption2)).foregroundStyle(.secondary)
            let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 7)
            LazyVGrid(columns: columns, spacing: 6) {
                ForEach(Array(weekdaySymbols.enumerated()), id: \.offset) { _, w in
                    Text(w).font(.app(.caption2, .bold)).foregroundStyle(.secondary)
                }
                ForEach(Array(cells.enumerated()), id: \.offset) { _, d in
                    if let d { cell(d) } else { Color.clear.aspectRatio(1, contentMode: .fit) }
                }
            }
        }
    }

    private func cell(_ d: Date) -> some View {
        let c = model.count(on: d)
        let future = d > Date()
        return RoundedRectangle(cornerRadius: 9)
            .fill(c == 0 ? Color(.tertiarySystemFill) : Theme.brand.opacity(0.2 + Double(c) * 0.16))
            .opacity(future ? 0.4 : 1)
            .overlay(alignment: .topTrailing) {
                if model.onTimeCount(on: d) < c {
                    Circle().fill(.purple).frame(width: 6, height: 6).padding(3)
                }
            }
            .aspectRatio(1, contentMode: .fit)
            .overlay(Text(Format.number(cal.component(.day, from: d)))
                .font(.app(.caption2))
                .foregroundStyle(c >= 3 ? .white : .secondary))
            .accessibilityElement()
            .accessibilityLabel(Text("\(Format.gregorian(d)): \(c) من ٥"))
    }

    private func shift(_ n: Int) {
        if let m = cal.date(byAdding: .month, value: n, to: month) { month = m }
    }
}
