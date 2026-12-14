import SwiftUI
import UIKit

/// مصدر واحد للألوان: التطبيق والأدوات وشاشة القفل (مظهر داكن بلون أخضر مزرق)
enum Theme {
    private static func rgb(_ hex: UInt32) -> (Double, Double, Double) {
        (Double((hex >> 16) & 0xFF) / 255, Double((hex >> 8) & 0xFF) / 255, Double(hex & 0xFF) / 255)
    }
    private static func color(_ hex: UInt32) -> Color { let c = rgb(hex); return Color(red: c.0, green: c.1, blue: c.2) }
    private static func ui(_ hex: UInt32) -> UIColor { let c = rgb(hex); return UIColor(red: c.0, green: c.1, blue: c.2, alpha: 1) }

    // الخلفيات
    static let background = color(0x121316)
    static let card = color(0x1E2024)
    static let cardAlt = color(0x1B1D21)

    // الأخضر المزرق
    static let brand = color(0x289693)
    static let brandDark = color(0x136866)
    static let brandMid = color(0x1A7674)
    static let row = color(0x183733)
    static let rowButton = color(0x1E4541)
    static let tabSelected = color(0x144A49)

    // التمييز
    static let flame = color(0xF28C28)
    static let gold = color(0xFDBF2D)
    static let warningBg = color(0x362E15)
    static let warningBorder = color(0x735704)
    static let warningButton = color(0x5B3B28)
    static let danger = color(0xF14438)
    static let late = Color.purple
    static let deep = background

    // شاشة القفل
    static let uiShield = ui(0x27282A)
    static let uiShieldButton = ui(0x4A918F)
    static let uiShieldText = ui(0xA9A9AB)

    static let uiBackground = ui(0x121316)
    static let uiCard = ui(0x1E2024)
    static let uiBrand = ui(0x289693)
    static let uiGold = ui(0xFDBF2D)
    static let uiDeep = uiBackground

    /// صف الصلاة الحالية
    static var activeRow: LinearGradient {
        LinearGradient(colors: [color(0x16716C), color(0x23948D)], startPoint: .leading, endPoint: .trailing)
    }

    static var headerGradient: LinearGradient {
        LinearGradient(colors: [cardAlt, brandDark], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}
