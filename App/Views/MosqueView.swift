import MapKit
import SwiftUI
import UIKit

struct MosqueView: View {
    @Environment(AppModel.self) private var model
    @State private var finder = MosqueFinder()
    @State private var position: MapCameraPosition = .userLocation(fallback: .automatic)
    @State private var selected: MosqueResult?

    var body: some View {
        NavigationStack {
            List {
                if let mosque = model.mosque {
                    homeMosqueSection(mosque)
                }

                Section {
                    Map(position: $position) {
                        UserAnnotation()
                        ForEach(finder.results) { r in
                            Marker(r.name, systemImage: "building.columns.fill", coordinate: r.coordinate)
                                .tint(Theme.brand)
                        }
                        if let m = model.mosque {
                            Marker(m.name, systemImage: "star.fill",
                                   coordinate: CLLocationCoordinate2D(latitude: m.latitude, longitude: m.longitude))
                                .tint(Theme.gold)
                        }
                    }
                    .frame(height: 240)
                    .listRowInsets(EdgeInsets())
                }

                Section {
                    if finder.isLoading {
                        HStack { ProgressView(); Text("جارٍ البحث عن المساجد…") }
                    } else if let err = finder.errorMessage {
                        Text(err).foregroundStyle(.secondary)
                    }
                    ForEach(finder.results) { r in
                        Button { selected = r } label: {
                            HStack {
                                Image(systemName: "building.columns").foregroundStyle(Theme.brand)
                                VStack(alignment: .leading) {
                                    Text(r.name).foregroundStyle(.primary)
                                    Text(Format.distance(r.distance)).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if model.mosque?.name == r.name {
                                    Image(systemName: "star.fill").foregroundStyle(Theme.gold)
                                }
                            }
                        }
                    }
                } header: {
                    Text("المساجد القريبة")
                }
            }
            .navigationTitle("مسجدي")
            .toolbar {
                Button { Task { await search() } } label: { Image(systemName: "arrow.clockwise") }
            }
            .task { if finder.results.isEmpty { await search() } }
            .confirmationDialog(selected?.name ?? "", isPresented: Binding(get: { selected != nil }, set: { if !$0 { selected = nil } }),
                                titleVisibility: .visible) {
                if let r = selected {
                    Button("اجعله مسجدي") {
                        model.setMosque(Mosque(name: r.name, latitude: r.coordinate.latitude,
                                               longitude: r.coordinate.longitude, phone: r.phone))
                    }
                    Button("الاتجاهات") {
                        r.mapItem.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeWalking])
                    }
                }
                Button("إلغاء", role: .cancel) {}
            }
        }
    }

    private func search() async {
        guard let loc = model.userLocation else {
            finder.errorMessage = "حدّد موقعك أولاً من الإعدادات."
            return
        }
        await finder.search(near: loc)
    }

    @ViewBuilder
    private func homeMosqueSection(_ m: Mosque) -> some View {
        Section {
            VStack(alignment: .leading, spacing: 6) {
                Label(m.name, systemImage: "star.fill").font(.headline)
                if let me = model.userLocation, let ml = model.mosqueLocation {
                    Text("يبعد \(Format.distance(me.distance(from: ml)))").font(.footnote).foregroundStyle(.secondary)
                }
            }
            HStack {
                Button {
                    let item = MKMapItem(placemark: MKPlacemark(coordinate: CLLocationCoordinate2D(latitude: m.latitude, longitude: m.longitude)))
                    item.name = m.name
                    item.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeWalking])
                } label: { Label("الاتجاهات", systemImage: "figure.walk") }
                .buttonStyle(.bordered)

                if let phone = m.phone, let url = URL(string: "tel:\(phone.filter { $0.isNumber || $0 == "+" })") {
                    Link(destination: url) { Label("اتصال", systemImage: "phone.fill") }
                        .buttonStyle(.bordered)
                }
                Spacer()
                Button("إزالة", role: .destructive) { model.setMosque(nil) }
                    .buttonStyle(.borderless)
            }
        } header: {
            Text("مسجدي")
        }

        Section {
            ForEach(Salah.allCases) { s in
                let offset = m.offset(for: s)
                Stepper(value: Binding(get: { offset }, set: { model.setIqamaOffset(s, minutes: $0) }), in: 0...60) {
                    HStack {
                        Text(s.name)
                        Spacer()
                        if let iq = model.iqama(s, on: Date()) {
                            Text(Format.time(iq)).foregroundStyle(Theme.brand).monospacedDigit()
                        }
                        Text("+\(offset) د").foregroundStyle(.secondary).font(.footnote)
                    }
                }
            }
            Stepper("تذكير قبل الإقامة بـ \(model.settings.iqamaReminderMinutes) دقيقة",
                    value: model.binding(\.iqamaReminderMinutes), in: 0...30, step: 5)
        } header: {
            Text("أوقات الإقامة (دقائق بعد الأذان)")
        } footer: {
            Text("اضبطها حسب جدول مسجدك. يمكنك جعل القفل يبدأ عند الإقامة من تبويب «القفل».")
        }
    }
}
