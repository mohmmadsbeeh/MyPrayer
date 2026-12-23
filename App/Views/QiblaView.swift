import CoreLocation
import SwiftUI
import UIKit

/// يقرأ اتجاه البوصلة من الجهاز
@Observable
final class HeadingProvider: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    var heading: Double?
    var accuracy: Double = -1
    var available = CLLocationManager.headingAvailable()

    override init() {
        super.init()
        manager.delegate = self
        manager.headingFilter = 1
    }

    func start() { if available { manager.startUpdatingHeading() } }
    func stop() { manager.stopUpdatingHeading() }

    func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {
        heading = newHeading.trueHeading >= 0 ? newHeading.trueHeading : newHeading.magneticHeading
        accuracy = newHeading.headingAccuracy
    }

    func locationManagerShouldDisplayHeadingCalibration(_ manager: CLLocationManager) -> Bool { true }
}

struct QiblaView: View {
    @Environment(AppModel.self) private var model
    @State private var compass = HeadingProvider()
    @State private var wasAligned = false

    private var qibla: Double? {
        guard let lat = model.settings.latitude, let lon = model.settings.longitude else { return nil }
        return PrayerTimesService.qiblaDirection(latitude: lat, longitude: lon)
    }

    /// زاوية السهم بالنسبة لأعلى الهاتف
    private var relative: Double? {
        guard let q = qibla, let h = compass.heading else { return nil }
        return (q - h + 360).truncatingRemainder(dividingBy: 360)
    }

    private var isAligned: Bool {
        guard let r = relative else { return false }
        return r < 5 || r > 355
    }

    var body: some View {
        VStack(spacing: 24) {
            if let q = qibla {
                Spacer()
                ZStack {
                    Circle()
                        .stroke(isAligned ? Theme.gold : Theme.brand.opacity(0.3), lineWidth: isAligned ? 6 : 3)
                        .frame(width: 260, height: 260)
                    // علامة الشمال تدور مع الجهاز
                    if let h = compass.heading {
                        Text("N")
                            .font(.app(.caption, .bold))
                            .foregroundStyle(.red)
                            .offset(y: -142)
                            .rotationEffect(.degrees(-h))
                    }
                    Image(systemName: "location.north.fill")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 70, height: 110)
                        .foregroundStyle(isAligned ? Theme.gold : Theme.brand)
                        .rotationEffect(.degrees(relative ?? q))
                        .animation(.easeOut(duration: 0.2), value: relative)
                    Image(systemName: "building.columns.fill")
                        .font(.app(.title2))
                        .foregroundStyle(Theme.gold)
                        .offset(y: -100)
                        .rotationEffect(.degrees(relative ?? q))
                }
                // في الواجهة العربية يعكس SwiftUI اتجاه الدوران، فيشير السهم إلى الجهة المقابلة
                .environment(\.layoutDirection, .leftToRight)
                .accessibilityElement()
                .accessibilityLabel(Text(isAligned ? "أنت متجه إلى القبلة" : "اتجاه القبلة"))

                VStack(spacing: 6) {
                    Text(isAligned ? "أنت متجه إلى القبلة" : "أدر الهاتف حتى يشير السهم للأعلى")
                        .font(.app(.headline))
                    Text("القبلة \(Format.number(Int(q.rounded())))° من الشمال")
                        .foregroundStyle(.secondary)
                    if !compass.available {
                        Text("البوصلة غير متوفرة في هذا الجهاز؛ استخدم الزاوية أعلاه.")
                            .font(.app(.footnote)).foregroundStyle(.orange)
                    } else if compass.accuracy < 0 || compass.accuracy > 20 {
                        Text("حرّك الهاتف على شكل ٨ لمعايرة البوصلة، وابتعد عن المعادن.")
                            .font(.app(.footnote)).foregroundStyle(.orange)
                    }
                }
                .multilineTextAlignment(.center)
                Spacer()
            } else {
                ContentUnavailableView("حدّد موقعك أولاً", systemImage: "location.slash",
                                       description: Text("نحتاج موقعك لحساب اتجاه القبلة."))
            }
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.background)
        .navigationTitle("القبلة")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { compass.start() }
        .onDisappear { compass.stop() }
        .onChange(of: isAligned) { _, now in
            if now && !wasAligned { UIImpactFeedbackGenerator(style: .medium).impactOccurred() }
            wasAligned = now
        }
    }
}
