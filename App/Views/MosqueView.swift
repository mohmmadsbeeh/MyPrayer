import MapKit
import SwiftUI
import UIKit

struct MosqueView: View {
    @Environment(AppModel.self) private var model
    @State private var finder = MosqueFinder()
    @State private var position: MapCameraPosition = .userLocation(fallback: .automatic)
    @State private var selected: MosqueResult?
    @State private var showImport = false

    var body: some View {
        Group {
            List {
            Group {
                if let mosque = model.mosque {
                    homeMosqueSection(mosque)
                } else {
                    Section {
                        Button { showImport = true } label: {
                            Label("استيراد أوقات مسجدي من صورة (Mawaqit…)", systemImage: "text.viewfinder")
                        }
                    } footer: {
                        Text("أو اختر مسجدك من القائمة بالأسفل.")
                    }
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
                                    Text(Format.distance(r.distance)).font(.app(.caption)).foregroundStyle(.secondary)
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
            .themedRows()
}
            .themedList()
            .navigationTitle("مسجدي")
        .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                Button { Task { await search() } } label: { Image(systemName: "arrow.clockwise") }
                    .accessibilityLabel(Text("تحديث المساجد القريبة"))
            }
            .task { if finder.results.isEmpty { await search() } }
            .sheet(isPresented: $showImport) {
                ImportTimetableView()
            }
            .confirmationDialog(selected?.name ?? "", isPresented: Binding(get: { selected != nil }, set: { if !$0 { selected = nil } }),
                                titleVisibility: .visible) {
                if let r = selected {
                    Button("اجعله مسجدي") {
                        model.chooseMosque(name: r.name, latitude: r.coordinate.latitude,
                                           longitude: r.coordinate.longitude, phone: r.phone)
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
            finder.errorMessage = String(localized: "حدّد موقعك أولاً من الإعدادات.")
            return
        }
        await finder.search(near: loc)
    }

    @ViewBuilder
    private func homeMosqueSection(_ m: Mosque) -> some View {
        Section {
            VStack(alignment: .leading, spacing: 6) {
                Label(m.name, systemImage: "star.fill").font(.app(.headline))
                if let me = model.userLocation, let ml = model.mosqueLocation {
                    Text("يبعد \(Format.distance(me.distance(from: ml)))").font(.app(.footnote)).foregroundStyle(.secondary)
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
            Button { showImport = true } label: {
                Label("استيراد الأوقات من صورة (Mawaqit…)", systemImage: "text.viewfinder")
            }
            ForEach(Salah.allCases) { s in
                IqamaRow(salah: s, mosque: m)
            }
            Stepper("تذكير قبل الإقامة بـ \(model.settings.iqamaReminderMinutes) دقيقة",
                    value: model.binding(\.iqamaReminderMinutes), in: 0...30, step: 5)
        } header: {
            Text("أوقات الإقامة")
        } footer: {
            Text("انسخها من جدول مسجدك (أو من تطبيق المسجد): إما دقائق بعد الأذان، أو وقت ثابت. يمكنك جعل القفل يبدأ عند الإقامة من تبويب «القفل».")
        }
    }
}

/// إقامة صلاة واحدة: دقائق بعد الأذان أو وقت ثابت
private struct IqamaRow: View {
    @Environment(AppModel.self) private var model
    let salah: Salah
    let mosque: Mosque

    var body: some View {
        let fixed = mosque.fixedMinutes(for: salah)
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(salah.name, systemImage: salah.symbol)
                Spacer()
                if let iq = model.iqama(salah, on: Date()) {
                    Text(Format.time(iq)).foregroundStyle(Theme.brand).monospacedDigit().bold()
                }
            }
            Picker("النوع", selection: Binding(
                get: { fixed != nil },
                set: { isFixed in
                    if isFixed {
                        let iq = model.iqama(salah, on: Date()) ?? Date()
                        let c = Calendar.current.dateComponents([.hour, .minute], from: iq)
                        model.setIqamaFixed(salah, minutes: (c.hour ?? 0) * 60 + (c.minute ?? 0))
                    } else {
                        model.setIqamaFixed(salah, minutes: nil)
                    }
                }
            )) {
                Text("بعد الأذان").tag(false)
                Text("وقت ثابت").tag(true)
            }
            .pickerStyle(.segmented)

            if let fixed {
                DatePicker("وقت الإقامة", selection: Binding(
                    get: { Calendar.current.startOfDay(for: Date()).addingTimeInterval(TimeInterval(fixed * 60)) },
                    set: { d in
                        let c = Calendar.current.dateComponents([.hour, .minute], from: d)
                        model.setIqamaFixed(salah, minutes: (c.hour ?? 0) * 60 + (c.minute ?? 0))
                    }
                ), displayedComponents: .hourAndMinute)
            } else {
                Stepper("بعد الأذان بـ \(mosque.offset(for: salah)) دقيقة",
                        value: Binding(get: { mosque.offset(for: salah) },
                                       set: { model.setIqamaOffset(salah, minutes: $0) }),
                        in: 0...90)
            }
        }
        .padding(.vertical, 4)
    }
}
