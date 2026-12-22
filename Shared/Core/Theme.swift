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

    // الشكل الجديد: «جدول مسجد مطبوع»
    static let charcoal = color(0x141312)
    static let paper = color(0xECE6DA)
    static let paperMute = color(0x9B958B)
    static let hairline = color(0x2D2A27)
    static let outline = color(0x4A4640)
    static let mosqueGreen = color(0x3F9A6E)
    static let mosqueGreenLight = color(0xA8D5BC)
    static let alarm = color(0xC8402F)
    /// زوايا شبه حادة
    static let corner: CGFloat = 3

    /// لون السماء وقت كل صلاة (من الأعلى إلى الأفق)
    static func sky(_ s: Salah) -> [Color] {
        switch s {
        case .fajr: return [color(0x1C2C5E), color(0x6B5B8E), color(0xE58E62)]
        case .dhuhr: return [color(0x2C7CC8), color(0x6FB2E8), color(0xBFE0F6)]
        case .asr: return [color(0x3A7FBE), color(0x8DBFE2), color(0xEFD8A8)]
        case .maghrib: return [color(0x2A2F66), color(0xA24F6A), color(0xF07A45)]
        case .isha: return [color(0x070C24), color(0x0F1638), color(0x1C2448)]
        }
    }

    /// صف الصلاة الحالية
    static var activeRow: LinearGradient {
        LinearGradient(colors: [color(0x16716C), color(0x23948D)], startPoint: .leading, endPoint: .trailing)
    }

    static var headerGradient: LinearGradient {
        LinearGradient(colors: [cardAlt, brandDark], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}
