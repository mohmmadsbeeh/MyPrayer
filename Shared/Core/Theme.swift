import SwiftUI
import UIKit

/// مصدر واحد للألوان: التطبيق والأدوات وشاشة القفل (مظهر داكن بلون أخضر مزرق)
enum Theme {
    private static func rgb(_ hex: UInt32) -> (Double, Double, Double) {
        (Double((hex >> 16) & 0xFF) / 255, Double((hex >> 8) & 0xFF) / 255, Double(hex & 0xFF) / 255)
    }
    private static func color(_ hex: UInt32) -> Color { let c = rgb(hex); return Color(red: c.0, green: c.1, blue: c.2) }
    private static func ui(_ hex: UInt32) -> UIColor { let c = rgb(hex); return UIColor(red: c.0, green: c.1, blue: c.2, alpha: 1) }

    // الخلفيات (الشكل A: فحمي بلا بطاقات)
    static let background = color(0x141312)
    static let card = color(0x1B1A18)
    static let cardAlt = color(0x141312)

    // أخضر المسجد (لون مميز واحد)
    static let brand = color(0x3F9A6E)
    static let brandDark = color(0x2C6E4F)
    static let brandMid = color(0x357F5D)
    static let row = color(0x141312)
    static let rowButton = color(0x1F1E1B)
    static let tabSelected = color(0x1F1E1B)

    // التمييز
    static let flame = color(0xC8402F)
    static let gold = color(0xD9B26A)
    static let warningBg = color(0x2A2216)
    static let warningBorder = color(0x6B5530)
    static let warningButton = color(0x5B4528)
    static let danger = color(0xC8402F)
    /// القضاء: نفس لون «في الوقت» فاتحاً
    static let late = color(0xA8D5BC)
    static let deep = background

    // شاشة القفل
    static let uiShield = ui(0x27282A)
    static let uiShieldButton = ui(0x4A918F)
    static let uiShieldText = ui(0xA9A9AB)

    static let uiBackground = ui(0x141312)
    static let uiCard = ui(0x1B1A18)
    static let uiBrand = ui(0x3F9A6E)
    static let uiGold = ui(0xD9B26A)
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

    /// خلفية شاشة الحجب: لون واحد من سماء الصلاة
    static func uiShield(_ s: Salah) -> UIColor {
        switch s {
        case .fajr: return ui(0x3E4C8A)
        case .dhuhr: return ui(0x4F8FBF)
        case .asr: return ui(0xB8892F)
        case .maghrib: return ui(0xB9532E)
        case .isha: return ui(0x1D2747)
        }
    }

    static let uiPaper = ui(0xECE6DA)
    static let uiCharcoal = ui(0x141312)

    /// لون الصلاة على خلفية سوداء (نقطة الجزيرة الديناميكية وخط النشاط الحي)
    static func accent(_ s: Salah) -> Color {
        switch s {
        case .fajr: return color(0xE58E62)
        case .dhuhr: return color(0x6FB2E8)
        case .asr: return color(0xEFD8A8)
        case .maghrib: return color(0xF07A45)
        case .isha: return color(0x8D9AD6)
        }
    }

    /// صف الصلاة الحالية (بلا تدرّج)
    static var activeRow: LinearGradient {
        LinearGradient(colors: [row, row], startPoint: .leading, endPoint: .trailing)
    }

    static var headerGradient: LinearGradient {
        LinearGradient(colors: [background, background], startPoint: .top, endPoint: .bottom)
    }
}
