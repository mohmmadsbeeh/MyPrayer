import SwiftUI
import UIKit

/// مصدر واحد للألوان: التطبيق والأدوات وشاشة القفل (ليل أزرق مخضرّ، بطاقات ناعمة، ونعناعي للتمييز)
enum Theme {
    private static func rgb(_ hex: UInt32) -> (Double, Double, Double) {
        (Double((hex >> 16) & 0xFF) / 255, Double((hex >> 8) & 0xFF) / 255, Double(hex & 0xFF) / 255)
    }
    private static func color(_ hex: UInt32) -> Color { let c = rgb(hex); return Color(red: c.0, green: c.1, blue: c.2) }
    private static func ui(_ hex: UInt32) -> UIColor { let c = rgb(hex); return UIColor(red: c.0, green: c.1, blue: c.2, alpha: 1) }

    // الخلفيات
    static let background = color(0x0C1419)
    static let card = color(0x17232B)
    static let cardAlt = color(0x203039)

    // اللون المميز: ممتلئ للأزرار والدوائر، ونعناعي للنص والرموز
    static let brand = color(0x35A284)
    static let mint = color(0x84D8BE)
    /// خلفية الرموز والتبويب المختار
    static let mintSoft = color(0x23413F)
    /// ألوان مجموعات صفحة «المزيد»: القرآن والذكر، والتقدّم والمسجد
    static let azure = color(0x9DC1FF)
    static let azureSoft = color(0x22334F)
    static let sand = color(0xF2BE86)
    static let sandSoft = color(0x453429)
    static let brandDark = color(0x24705C)
    static let brandMid = color(0x2C8970)
    static let row = color(0x17232B)
    static let rowButton = color(0x203039)
    static let tabSelected = color(0x23413F)

    // التمييز
    static let flame = color(0xE5562B)
    static let flameTop = color(0xF6A04A)
    static let flameLight = color(0xFFE08A)
    static let gold = color(0xD9B26A)
    static let warningBg = color(0x2A2216)
    static let warningBorder = color(0x6B5530)
    static let warningButton = color(0x5B4528)
    static let danger = color(0xC8402F)
    /// القضاء: نفس لون «في الوقت» فاتحاً
    static let late = color(0xA9DDCD)
    static let deep = background

    // شاشة القفل
    static let uiShield = ui(0x27282A)
    static let uiShieldButton = ui(0x4A918F)
    static let uiShieldText = ui(0xA9A9AB)

    static let uiBackground = ui(0x0C1419)
    static let uiCard = ui(0x17232B)
    static let uiBrand = ui(0x35A284)
    static let uiGold = ui(0xD9B26A)
    static let uiDeep = uiBackground

    // النصوص والخطوط
    static let charcoal = color(0x0C1419)
    static let paper = color(0xEEF3F2)
    static let paperMute = color(0x93A3A8)
    static let hairline = color(0x26353D)
    static let outline = color(0x33464F)
    /// حلقة صلاة لم تُسجَّل
    static let ring = color(0x7D8E94)
    static let mosqueGreen = color(0x35A284)
    static let mosqueGreenLight = color(0xA9DDCD)
    static let alarm = color(0xF0705A)
    /// زوايا الأزرار والشارات
    static let corner: CGFloat = 14
    /// زوايا البطاقات
    static let cardCorner: CGFloat = 22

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

    static let uiPaper = ui(0xEEF3F2)
    static let uiCharcoal = ui(0x0C1419)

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
