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
    var onPicked: (() -> Void)?

    var body: some View {
        NavigationStack {
            List {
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
                                Text(country).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .navigationTitle("اختيار المدينة")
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
