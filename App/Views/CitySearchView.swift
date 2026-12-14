import CoreLocation
import MapKit
import SwiftUI

/// اختيار المدينة يدوياً (عند رفض الموقع أو للسفر)
struct CitySearchView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var results: [MKMapItem] = []
    @State private var isSearching = false
    @State private var message: String?
    @State private var manualName = ""
    @State private var latText = ""
    @State private var lonText = ""
    @Environment(LocationProvider.self) private var location
    var onPicked: (() -> Void)?

    private var manualCoordinate: CLLocationCoordinate2D? {
        func num(_ s: String) -> Double? {
            Double(TimetableImporter.normalizeDigits(s).replacingOccurrences(of: ",", with: ".")
                .trimmingCharacters(in: .whitespaces))
        }
        guard let lat = num(latText), let lon = num(lonText),
              (-90...90).contains(lat), (-180...180).contains(lon) else { return nil }
        return CLLocationCoordinate2D(latitude: lat, longitude: lon)
    }

    var body: some View {
        NavigationStack {
            List {
            Group {
                Section {
                    HStack {
                        Label(model.settings.placeName.isEmpty ? String(localized: "غير محدد") : model.settings.placeName,
                              systemImage: model.settings.manualLocation ? "mappin.circle.fill" : "location.fill")
                            .foregroundStyle(Theme.brand)
                        Spacer()
                        if location.isLocating { ProgressView() }
                    }
                    Button {
                        model.useGPS()
                        location.request()
                        onPicked?()
                        dismiss()
                    } label: {
                        Label("استخدام موقعي الحالي (GPS)", systemImage: "location.circle")
                    }
                } header: {
                    Text("الموقع الحالي")
                }

                Section {
                    HStack {
                        TextField("اسم المدينة", text: $query)
                            .textInputAutocapitalization(.words)
                            .submitLabel(.search)
                            .onSubmit { Task { await search() } }
                        if isSearching { ProgressView() }
                    }
                } footer: {
                    if let message { Text(message) }
                }
                ForEach(results, id: \.self) { item in
                    Button {
                        let c = item.placemark.coordinate
                        model.setManualLocation(name: title(item), coordinate: c)
                        onPicked?()
                        dismiss()
                    } label: {
                        VStack(alignment: .leading) {
                            Text(title(item)).foregroundStyle(.primary)
                            if let country = item.placemark.country {
                                Text(country).font(.app(.caption)).foregroundStyle(.secondary)
                            }
                        }
                    }
                }

                Section {
                    TextField("الاسم (مثلاً: البيت)", text: $manualName)
                    TextField("خط العرض (مثال 48.3705)", text: $latText)
                        .keyboardType(.numbersAndPunctuation)
                    TextField("خط الطول (مثال 10.8978)", text: $lonText)
                        .keyboardType(.numbersAndPunctuation)
                    Button("حفظ الإحداثيات") {
                        guard let c = manualCoordinate else { return }
                        let name = manualName.trimmingCharacters(in: .whitespaces)
                        model.setManualLocation(name: name.isEmpty ? String(format: "%.4f, %.4f", c.latitude, c.longitude) : name,
                                                coordinate: c)
                        onPicked?()
                        dismiss()
                    }
                    .disabled(manualCoordinate == nil)
                } header: {
                    Text("إحداثيات يدوية")
                } footer: {
                    Text("انسخها من خرائط Apple أو Google: اضغط مطوّلاً على المكان لتظهر الإحداثيات.")
                }
            }
            .themedRows()
}
            .themedList()
            .navigationTitle("الموقع")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إلغاء") { dismiss() } }
            }
        }
    }

    private func title(_ item: MKMapItem) -> String {
        let p = item.placemark
        return [p.locality ?? item.name, p.country].compactMap { $0 }.joined(separator: "، ")
    }

    private func search() async {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return }
        isSearching = true
        defer { isSearching = false }
        let req = MKLocalSearch.Request()
        req.naturalLanguageQuery = q
        req.resultTypes = .address
        do {
            results = try await MKLocalSearch(request: req).start().mapItems
            message = results.isEmpty ? String(localized: "لا نتائج. جرّب اسماً آخر.") : nil
        } catch {
            results = []
            message = String(localized: "تعذّر البحث. تأكد من الاتصال بالإنترنت.")
        }
    }
}
