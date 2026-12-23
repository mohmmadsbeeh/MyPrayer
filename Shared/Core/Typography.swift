import SwiftUI
import UIKit

/// خط التطبيق: IBM Plex Sans Arabic (يدعم العربية واللاتينية والتركية)
enum AppFont {
    static func name(_ weight: Font.Weight) -> String {
        switch weight {
        case .bold, .heavy, .black: return "IBMPlexSansArabic-Bold"
        case .semibold: return "IBMPlexSansArabic-SemiBold"
        case .medium: return "IBMPlexSansArabic-Medium"
        default: return "IBMPlexSansArabic-Regular"
        }
    }

    static func size(_ style: Font.TextStyle) -> CGFloat {
        switch style {
        case .largeTitle: return 32
        case .title: return 26
        case .title2: return 22
        case .title3: return 19
        case .headline: return 16
        case .body: return 16
        case .callout: return 15
        case .subheadline: return 14
        case .footnote: return 13
        case .caption: return 12
        case .caption2: return 11
        @unknown default: return 16
        }
    }

    static func ui(_ weight: Font.Weight, _ size: CGFloat) -> UIFont {
        UIFont(name: name(weight), size: size) ?? .systemFont(ofSize: size)
    }
}

extension Font {
    /// خط التطبيق بحجم يتبع إعداد «حجم النص» في الجهاز
    static func app(_ style: Font.TextStyle = .body, _ weight: Font.Weight? = nil) -> Font {
        let w = weight ?? (style == .headline ? .semibold : .regular)
        return .custom(AppFont.name(w), size: AppFont.size(style), relativeTo: style)
    }

    /// خط النسخ «أميري» للأذكار (في التطبيق فقط، لا في الإضافات)
    static func naskh(size: CGFloat) -> Font { .custom("Amiri-Regular", size: size) }

    static func app(size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .custom(AppFont.name(weight), size: size)
    }
}
