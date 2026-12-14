import PhotosUI
import SwiftUI
import UIKit

/// استيراد أوقات الأذان والإقامة من صورة جدول المسجد
struct ImportTimetableView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    struct Draft {
        var include = true
        var adhan: Int?
        var hasIqama = false
        var useFixed = false
        var fixed = 0
        var offset = 10
    }

    @State private var item: PhotosPickerItem?
    @State private var isReading = false
    @State private var errorMessage: String?
    @State private var drafts: [Salah: Draft] = [:]
    @State private var lines: [String] = []
    @State private var matchAdhan = true
    @State private var mosqueName = ""

    /// الأوقات المحسوبة بدون أي تعديل يدوي (للمقارنة)
    private var baseTimes: DayTimes? {
        var s = model.settings
        s.adhanAdjust = [:]
        return PrayerTimesService.times(on: Date(), settings: s)
    }

    var body: some View {
        NavigationStack {
            Form {
            Group {
                Section {
                    PhotosPicker(selection: $item, matching: .images) {
                        Label(drafts.isEmpty ? "اختر صورة الجدول" : "اختر صورة أخرى", systemImage: "photo.on.rectangle.angled")
                    }
                    if isReading {
                        HStack { ProgressView(); Text("جارٍ قراءة الأوقات…") }
                    }
                    if let errorMessage {
                        Label(errorMessage, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
                    }
                } footer: {
                    Text("خذ لقطة شاشة لأوقات **اليوم** من تطبيق Mawaqit أو صفحة مسجدك، ثم اخترها هنا. القراءة تتم على جهازك فقط.")
                }

                if model.mosque == nil {
                    Section {
                        TextField("اسم المسجد", text: $mosqueName)
                    } header: {
                        Text("مسجدك")
                    } footer: {
                        Text(model.settings.hasLocation
                             ? "لم تختر مسجداً بعد؛ سيُحفظ بهذا الاسم في موقعك الحالي. يمكنك اختياره من الخريطة لاحقاً."
                             : "حدّد موقعك أولاً من الإعدادات، أو اختر مسجدك من القائمة، قبل الحفظ.")
                    }
                }

                if !drafts.isEmpty {
                    Section("ما قرأناه من الصورة") {
                        ForEach(Salah.allCases) { s in
                            if drafts[s] != nil {
                                draftRow(s)
                            }
                        }
                    }

                    Section {
                        Toggle("اضبط أوقات الأذان لتطابق المسجد", isOn: $matchAdhan)
                    } footer: {
                        Text(adjustSummary)
                    }

                    Section {
                        Button {
                            save()
                        } label: {
                            Text("حفظ").font(.app(.headline)).frame(maxWidth: .infinity)
                        }
                        .disabled(model.mosque == nil && !model.settings.hasLocation)
                    }

                    Section {
                        DisclosureGroup("النص المقروء من الصورة") {
                            Text(lines.joined(separator: "\n")).font(.caption.monospaced())
                        }
                    }
                }
            }
            .themedRows()
}
            .themedList()
            .navigationTitle("استيراد من صورة")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إلغاء") { dismiss() } }
            }
            .onChange(of: item) { _, new in
                guard let new else { return }
                Task { await load(new) }
            }
        }
    }

    // MARK: Row

    private func binding(_ s: Salah) -> Binding<Draft> {
        Binding(get: { drafts[s] ?? Draft() }, set: { drafts[s] = $0 })
    }

    @ViewBuilder
    private func draftRow(_ s: Salah) -> some View {
        let d = binding(s)
        VStack(alignment: .leading, spacing: 8) {
            Toggle(isOn: d.include) {
                VStack(alignment: .leading, spacing: 2) {
                    Label(s.name, systemImage: s.symbol).font(.app(.headline))
                    if let a = d.wrappedValue.adhan {
                        let calc = baseTimes.map { TimetableImporter.format(TimetableImporter.minutes(of: $0.time(s))) } ?? "—"
                        Text("الأذان في الصورة \(TimetableImporter.format(a)) · المحسوب \(calc)")
                            .font(.app(.caption)).foregroundStyle(.secondary)
                    }
                }
            }
            if d.wrappedValue.include && d.wrappedValue.hasIqama {
                Picker("الإقامة", selection: d.useFixed) {
                    Text("بعد الأذان").tag(false)
                    Text("وقت ثابت").tag(true)
                }
                .pickerStyle(.segmented)
                if d.wrappedValue.useFixed {
                    DatePicker("الإقامة", selection: Binding(
                        get: { Calendar.current.startOfDay(for: Date()).addingTimeInterval(TimeInterval(d.wrappedValue.fixed * 60)) },
                        set: { d.wrappedValue.fixed = TimetableImporter.minutes(of: $0) }
                    ), displayedComponents: .hourAndMinute)
                } else {
                    Stepper("الإقامة بعد \(d.wrappedValue.offset) دقيقة", value: d.offset, in: 0...90)
                }
            } else if d.wrappedValue.include {
                Text("لم نجد وقت إقامة لهذه الصلاة").font(.app(.caption)).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }

    private var adjustments: [Salah: Int] {
        guard let base = baseTimes else { return [:] }
        var out: [Salah: Int] = [:]
        for (s, d) in drafts where d.include {
            guard let a = d.adhan else { continue }
            let diff = a - TimetableImporter.minutes(of: base.time(s))
            if abs(diff) <= 30 { out[s] = diff }
        }
        return out
    }

    private var adjustSummary: String {
        let a = adjustments.filter { $0.value != 0 }
        if a.isEmpty { return String(localized: "أوقات الأذان في الصورة مطابقة للحساب.") }
        let parts = Salah.allCases.compactMap { s in a[s].map { "\(s.name) \($0 > 0 ? "+" : "")\($0)" } }
        return String(localized: "سيُعدَّل الأذان بالدقائق: ") + parts.joined(separator: "، ")
    }

    // MARK: Actions

    private func load(_ item: PhotosPickerItem) async {
        isReading = true
        errorMessage = nil
        defer { isReading = false }
        guard let data = try? await item.loadTransferable(type: Data.self),
              let image = UIImage(data: data) else {
            errorMessage = String(localized: "تعذّر فتح الصورة.")
            return
        }
        do {
            let base = baseTimes
            let result = try await TimetableImporter.read(image, expected: base)
            lines = result.lines
            var new: [Salah: Draft] = [:]
            for (s, row) in result.rows {
                var d = Draft()
                d.adhan = row.adhan
                let adhanMin = row.adhan ?? base.map { TimetableImporter.minutes(of: $0.time(s)) }
                if row.iqama == nil, let off = row.iqamaOffset {
                    // الجدول يكتب "+10" فقط بدون وقت
                    d.hasIqama = true
                    d.offset = off
                } else if let iq = row.iqama {
                    d.hasIqama = true
                    d.fixed = iq
                    if let off = row.iqamaOffset {
                        d.offset = off
                    } else if let a = adhanMin, iq - a >= 0, iq - a <= 90 {
                        d.offset = iq - a
                        // الإقامة البعيدة عن الأذان غالباً وقت ثابت (مثل فجر الشتاء)
                        d.useFixed = iq - a > 30
                    } else {
                        d.useFixed = true
                    }
                }
                new[s] = d
            }
            drafts = new
            if new.isEmpty {
                errorMessage = String(localized: "لم نتمكن من قراءة أوقات الصلاة. جرّب صورة أوضح تظهر فيها أسماء الصلوات والأوقات.")
            } else if new.count < 5 {
                errorMessage = String(localized: "قرأنا \(new.count) من ٥ صلوات فقط. راجع النتائج قبل الحفظ.")
            }
        } catch {
            errorMessage = String(localized: "فشلت القراءة: \(error.localizedDescription)")
        }
    }

    private func save() {
        if model.mosque == nil {
            guard let lat = model.settings.latitude, let lon = model.settings.longitude else { return }
            let name = mosqueName.trimmingCharacters(in: .whitespaces)
            model.setMosque(Mosque(name: name.isEmpty ? String(localized: "مسجدي") : name,
                                   latitude: lat, longitude: lon))
        }
        for (s, d) in drafts where d.include && d.hasIqama {
            if d.useFixed {
                model.setIqamaFixed(s, minutes: d.fixed)
            } else {
                model.setIqamaFixed(s, minutes: nil)
                model.setIqamaOffset(s, minutes: d.offset)
            }
        }
        if matchAdhan {
            let adj = adjustments
            model.update { settings in
                for (s, v) in adj { settings.adhanAdjust[s.rawValue] = v == 0 ? nil : v }
            }
        }
        dismiss()
    }
}
