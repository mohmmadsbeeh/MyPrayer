import Charts
import SwiftUI
import UIKit

struct StatsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    HStack(spacing: 12) {
                        stat("\(model.currentStreak)", "أيام متتالية", "flame.fill", .orange)
                        stat("\(model.bestStreak)", "أفضل سلسلة", "trophy.fill", Theme.gold)
                        stat("\(model.mosqueCount(days: 30))", "في المسجد (٣٠ يوم)", "building.columns.fill", Theme.brand)
                    }

                    Card {
                        Text("آخر ٧ أيام").font(.headline)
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

                    Card {
                        Text("آخر ٣٥ يوماً").font(.headline)
                        let days = model.lastDays(35)
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7), spacing: 6) {
                            ForEach(days, id: \.self) { d in
                                let c = model.count(on: d)
                                RoundedRectangle(cornerRadius: 5)
                                    .fill(c == 0 ? Color(.tertiarySystemFill) : Theme.brand.opacity(0.2 + Double(c) * 0.16))
                                    .aspectRatio(1, contentMode: .fit)
                                    .overlay(Text("\(Calendar.current.component(.day, from: d))")
                                        .font(.caption2)
                                        .foregroundStyle(c >= 3 ? .white : .secondary))
                            }
                        }
                    }

                    Card {
                        Text("الالتزام بكل صلاة (٣٠ يوماً)").font(.headline)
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
                }
                .padding()
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("الإحصائيات")
        }
    }

    private func stat(_ value: String, _ title: String, _ icon: String, _ color: Color) -> some View {
        VStack(spacing: 6) {
            Image(systemName: icon).foregroundStyle(color)
            Text(value).font(.title.bold()).monospacedDigit()
            Text(title).font(.caption2).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }
}
