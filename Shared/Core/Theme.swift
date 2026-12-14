import SwiftUI
import UIKit

/// مصدر واحد للألوان: التطبيق والأدوات وشاشة القفل
enum Theme {
    static let brandRGB = (0.05, 0.42, 0.33)
    static let deepRGB = (0.02, 0.18, 0.14)
    static let goldRGB = (0.85, 0.69, 0.33)

    static let brand = Color(red: brandRGB.0, green: brandRGB.1, blue: brandRGB.2)
    static let deep = Color(red: deepRGB.0, green: deepRGB.1, blue: deepRGB.2)
    static let gold = Color(red: goldRGB.0, green: goldRGB.1, blue: goldRGB.2)
    static let late = Color.purple

    static let uiGold = UIColor(red: goldRGB.0, green: goldRGB.1, blue: goldRGB.2, alpha: 1)
    static let uiDeep = UIColor(red: deepRGB.0, green: deepRGB.1, blue: deepRGB.2, alpha: 1)

    static var headerGradient: LinearGradient {
        LinearGradient(colors: [deep, brand], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}
