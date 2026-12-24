import SwiftUI

/// رسومات صفحة «تعلّم الصلاة»: وضعيات الصلاة وأيقونات الطهارة. مرسومة لهذا التطبيق.
struct Artwork: View {
    let drawing: Drawing

    var body: some View {
        Canvas { ctx, area in
            let size = drawing.size
            let k = min(area.width / size.width, area.height / size.height)
            ctx.translateBy(x: (area.width - size.width * k) / 2, y: (area.height - size.height * k) / 2)
            ctx.scaleBy(x: k, y: k)
            for s in drawing.shapes {
                let color = SkyRGB(s.fill).color()
                if s.line { ctx.stroke(s.path, with: .color(color), style: StrokeStyle(lineWidth: 3, lineCap: .round)) }
                else { ctx.fill(s.path, with: .color(color)) }
            }
        }
        .aspectRatio(drawing.size.width / drawing.size.height, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

/// رسمة من مسارات ملوّنة
struct Drawing {
    let size: CGSize
    let shapes: [(fill: UInt32, line: Bool, path: Path)]

    /// لكل شكل لونه، وهل هو خط بلا تعبئة، ومساره
    init(_ width: Double, _ height: Double, _ shapes: [(UInt32, Bool, String)]) {
        size = CGSize(width: width, height: height)
        self.shapes = shapes.map { ($0.0, $0.1, Self.path($0.2)) }
    }

    /// أوامر M وL وC وZ بإحداثيات مطلقة
    static func path(_ d: String) -> Path {
        var p = Path()
        let parts = d.split(separator: " ")
        var i = 0
        while i < parts.count {
            func point(_ n: Int) -> CGPoint {
                let x = n == 0 ? parts[i].dropFirst() : parts[i + n * 2]
                return CGPoint(x: Double(x) ?? 0, y: Double(parts[i + n * 2 + 1]) ?? 0)
            }
            switch parts[i].first {
            case "M": p.move(to: point(0)); i += 2
            case "L": p.addLine(to: point(0)); i += 2
            case "C": p.addCurve(to: point(2), control1: point(0), control2: point(1)); i += 6
            default: p.closeSubpath(); i += 1
            }
        }
        return p
    }
}

/// وضعية في الصلاة
enum Pose: CaseIterable {
    /// `stand` ويداه على صدره، `upright` ويداه بجانبه
    case stand, upright, takbir, bow, sit, sujud, salam

    var art: Drawing {
        switch self {
        case .stand: return Self.standArt
        case .upright: return Self.uprightArt
        case .takbir: return Self.takbirArt
        case .bow: return Self.bowArt
        case .sit: return Self.sitArt
        case .sujud: return Self.sujudArt
        case .salam: return Self.salamArt
        }
    }

    private static let standArt = Drawing(200, 160, [
        (0x24705C, false, "M22 140 L178 140 L186 150 L14 150 Z"),
        (0xD9B26A, false, "M34 143 L166 143 L169 147 L31 147 Z"),
        (0xDCEBE6, false, "M84 58 C84 48 92 44 101 44 C111 44 118 49 118 59 L122 138 C122 141 120 142 117 142 L85 142 C82 142 80 141 80 138 Z"),
        (0xB9D3CC, false, "M100 90 C106 90 118 90 120 92 L122 138 C122 141 120 142 117 142 L104 142 C107 125 106 105 100 90 Z"),
        (0xE9BE97, false, "M94 34 L108 34 L108 46 C104 50 98 50 94 46 Z"),
        (0xE9BE97, false, "M101 12 C110 12 115 18 115 26 C115 35 109 40 101 40 C93 40 88 34 88 26 C88 18 93 12 101 12 Z"),
        (0x84D8BE, false, "M88 23 C87 13 94 8 102 8 C110 8 116 13 115 23 C107 19 96 19 88 23 Z"),
        (0xDCEBE6, false, "M82 60 C78 66 77 76 80 84 C82 88 88 90 94 89 L112 86 L111 78 L93 78 C91 72 92 66 92 62 Z"),
        (0xDCEBE6, false, "M120 60 C125 67 126 77 122 85 C119 89 112 90 106 88 L100 79 L110 76 C112 72 111 66 111 62 Z"),
        (0xE9BE97, false, "M92 78 L108 76 C112 76 113 81 109 83 L94 87 C90 87 89 80 92 78 Z"),
    ])

    private static let uprightArt = Drawing(200, 160, [
        (0x24705C, false, "M22 140 L178 140 L186 150 L14 150 Z"),
        (0xD9B26A, false, "M34 143 L166 143 L169 147 L31 147 Z"),
        (0xDCEBE6, false, "M84 58 C84 48 92 44 101 44 C111 44 118 49 118 59 L122 138 C122 141 120 142 117 142 L85 142 C82 142 80 141 80 138 Z"),
        (0xB9D3CC, false, "M100 90 C106 90 118 90 120 92 L122 138 C122 141 120 142 117 142 L104 142 C107 125 106 105 100 90 Z"),
        (0xE9BE97, false, "M94 34 L108 34 L108 46 C104 50 98 50 94 46 Z"),
        (0xE9BE97, false, "M101 12 C110 12 115 18 115 26 C115 35 109 40 101 40 C93 40 88 34 88 26 C88 18 93 12 101 12 Z"),
        (0x84D8BE, false, "M88 23 C87 13 94 8 102 8 C110 8 116 13 115 23 C107 19 96 19 88 23 Z"),
        (0xE9BE97, false, "M75 97 L83 98 C84 104 83 110 80 111 C76 111 74 104 75 97 Z"),
        (0xE9BE97, false, "M119 98 L127 97 C128 104 126 111 122 111 C119 110 118 104 119 98 Z"),
        (0xDCEBE6, false, "M88 50 C80 53 77 62 75 78 L73 98 C76 100 82 100 85 99 L90 74 Z"),
        (0xB9D3CC, false, "M114 50 C122 53 125 62 127 78 L129 98 C126 100 120 100 117 99 L112 74 Z"),
    ])

    private static let takbirArt = Drawing(200, 160, [
        (0x24705C, false, "M22 140 L178 140 L186 150 L14 150 Z"),
        (0xD9B26A, false, "M34 143 L166 143 L169 147 L31 147 Z"),
        (0xDCEBE6, false, "M84 58 C84 48 92 44 101 44 C111 44 118 49 118 59 L122 138 C122 141 120 142 117 142 L85 142 C82 142 80 141 80 138 Z"),
        (0xB9D3CC, false, "M100 90 C106 90 118 90 120 92 L122 138 C122 141 120 142 117 142 L104 142 C107 125 106 105 100 90 Z"),
        (0xE9BE97, false, "M94 34 L108 34 L108 46 C104 50 98 50 94 46 Z"),
        (0xE9BE97, false, "M101 12 C110 12 115 18 115 26 C115 35 109 40 101 40 C93 40 88 34 88 26 C88 18 93 12 101 12 Z"),
        (0x84D8BE, false, "M88 23 C87 13 94 8 102 8 C110 8 116 13 115 23 C107 19 96 19 88 23 Z"),
        (0xDCEBE6, false, "M86 56 C76 58 68 56 66 46 L64 34 L73 32 L77 44 C80 48 86 47 90 48 Z"),
        (0xDCEBE6, false, "M116 56 C126 58 134 56 136 46 L138 34 L129 32 L125 44 C122 48 116 47 112 48 Z"),
        (0xE9BE97, false, "M63 35 L62 22 C62 18 67 17 69 20 L73 32 Z"),
        (0xE9BE97, false, "M139 35 L140 22 C140 18 135 17 133 20 L129 32 Z"),
    ])

    private static let bowArt = Drawing(200, 160, [
        (0x24705C, false, "M22 140 L178 140 L186 150 L14 150 Z"),
        (0xD9B26A, false, "M34 143 L166 143 L169 147 L31 147 Z"),
        (0xDCEBE6, false, "M116 60 C126 58 134 64 134 74 L136 138 C136 141 134 142 131 142 L111 142 C108 142 107 141 107 138 L110 78 Z"),
        (0xB9D3CC, false, "M122 84 C128 84 134 82 134.5 82 L136 138 C136 141 134 142 131 142 L122 142 C124 122 124 100 122 84 Z"),
        (0xDCEBE6, false, "M58 58 C56 52 62 48 70 49 L118 55 C130 57 134 66 130 78 C124 84 114 84 108 80 L66 70 C61 68 59 64 58 58 Z"),
        (0xE9BE97, false, "M50 52 L66 51 L68 64 L54 64 Z"),
        (0xE9BE97, false, "M44 46 C53 46 58 52 58 59 C58 67 52 72 44 72 C36 72 31 66 31 59 C31 51 36 46 44 46 Z"),
        (0x84D8BE, false, "M57 53 C56 45 47 41 40 44 C32 47 28 54 30 62 C38 60 50 57 57 53 Z"),
        (0xDCEBE6, false, "M70 60 L82 64 C84 80 92 92 106 98 L103 106 C84 102 72 84 70 60 Z"),
        (0xE9BE97, false, "M102 98 L112 99 C116 101 115 107 111 107 L101 106 Z"),
    ])

    private static let sitArt = Drawing(200, 160, [
        (0x24705C, false, "M22 140 L178 140 L186 150 L14 150 Z"),
        (0xD9B26A, false, "M34 143 L166 143 L169 147 L31 147 Z"),
        (0xDCEBE6, false, "M88 78 C88 68 96 64 104 64 C114 64 121 69 121 79 L124 118 L90 120 Z"),
        (0xDCEBE6, false, "M62 122 C62 114 70 112 80 112 L122 108 C132 110 138 120 138 132 C138 138 134 141 128 141 L72 141 C64 141 60 136 60 131 Z"),
        (0xB9D3CC, false, "M80 128 C96 124 116 126 137 130 C138 138 134 141 128 141 L72 141 C70 136 74 130 80 128 Z"),
        (0xE9BE97, false, "M97 54 L111 54 L111 66 C107 70 101 70 97 66 Z"),
        (0xE9BE97, false, "M103 32 C112 32 117 38 117 46 C117 55 111 60 103 60 C95 60 90 54 90 46 C90 38 95 32 103 32 Z"),
        (0x84D8BE, false, "M90 43 C89 33 96 28 104 28 C112 28 118 33 117 43 C109 39 98 39 90 43 Z"),
        (0xDCEBE6, false, "M94 78 C88 86 82 96 78 106 L87 112 C96 104 104 94 106 84 Z"),
        (0xE9BE97, false, "M77 105 L87 111 C85 116 78 118 72 117 C69 116 69 112 72 110 Z"),
    ])

    private static let sujudArt = Drawing(200, 160, [
        (0x24705C, false, "M22 140 L178 140 L186 150 L14 150 Z"),
        (0xD9B26A, false, "M34 143 L166 143 L169 147 L31 147 Z"),
        (0xDCEBE6, false, "M148 92 C160 96 162 112 160 128 C160 136 156 141 148 141 L112 141 C108 141 107 138 109 135 L132 104 Z"),
        (0xB9D3CC, false, "M128 128 C140 122 152 122 161 122 L160 128 C160 136 156 141 148 141 L112 141 C108 141 118 132 128 128 Z"),
        (0xDCEBE6, false, "M62 118 C60 110 66 106 72 104 L132 86 C146 84 156 90 154 102 C152 112 142 118 130 118 L76 130 C68 131 64 126 62 118 Z"),
        (0xE9BE97, false, "M50 114 C58 111 66 114 69 121 C72 129 68 137 60 139.5 C52 142 44 138 41.5 131 C39 123 43 116 50 114 Z"),
        (0x84D8BE, false, "M44 118 C48 111 58 109 65 113 C70 116 72 122 71 128 C64 120 54 117 44 118 Z"),
        (0xDCEBE6, false, "M84 116 L96 114 C94 124 88 132 78 137 L70 131 C78 128 82 124 84 116 Z"),
        (0xE9BE97, false, "M70 131 L79 136 C76 141 66 142 58 141 C55 140 55 137 58 136 Z"),
    ])

    private static let salamArt = Drawing(200, 160, [
        (0x24705C, false, "M22 140 L178 140 L186 150 L14 150 Z"),
        (0xD9B26A, false, "M34 143 L166 143 L169 147 L31 147 Z"),
        (0xDCEBE6, false, "M88 78 C88 68 96 64 104 64 C114 64 121 69 121 79 L124 118 L90 120 Z"),
        (0xDCEBE6, false, "M62 122 C62 114 70 112 80 112 L122 108 C132 110 138 120 138 132 C138 138 134 141 128 141 L72 141 C64 141 60 136 60 131 Z"),
        (0xB9D3CC, false, "M80 128 C96 124 116 126 137 130 C138 138 134 141 128 141 L72 141 C70 136 74 130 80 128 Z"),
        (0xE9BE97, false, "M97 54 L111 54 L111 66 C107 70 101 70 97 66 Z"),
        (0xE9BE97, false, "M103 32 C112 32 117 38 117 46 C117 55 111 60 103 60 C95 60 90 54 90 46 C90 38 95 32 103 32 Z"),
        (0x84D8BE, false, "M90 43 C89 33 96 28 104 28 C112 28 118 33 117 43 C109 39 98 39 90 43 Z"),
        (0xDCEBE6, false, "M94 78 C88 86 82 96 78 106 L87 112 C96 104 104 94 106 84 Z"),
        (0xE9BE97, false, "M77 105 L87 111 C85 116 78 118 72 117 C69 116 69 112 72 110 Z"),
        (0x84D8BE, true, "M70 52 C64 46 64 38 70 32"),
        (0x84D8BE, true, "M60 56 C51 47 51 36 60 27"),
        (0x84D8BE, true, "M137 52 C143 46 143 38 137 32"),
        (0x84D8BE, true, "M147 56 C156 47 156 36 147 27"),
    ])
}

extension Drawing {
    static let tap = Drawing(100, 70, [
        (0x23413F, false, "M18 62 C18 58 82 58 82 62 C82 66 18 66 18 62 Z"),
        (0x7FD3DC, false, "M50 61 C50 59 74 59 74 61 C74 63.5 50 63.5 50 61 Z"),
        (0xA9DDCD, false, "M14 18 C14 15 22 15 22 18 L22 44 C22 47 14 47 14 44 Z"),
        (0xA9DDCD, false, "M22 23 L54 23 C68 23 76 30 76 42 L62 42 C62 38 59 36 54 36 L22 36 Z"),
        (0x7CBFAE, false, "M22 31 L54 31 C62 31 67 35 68 42 L62 42 C62 38 59 36 54 36 L22 36 Z"),
        (0xF2BE86, false, "M59 42 L79 42 C80 46 78 47 76 47 L62 47 C60 47 58 46 59 42 Z"),
        (0xC98F55, false, "M38 14 L42 14 L42 23 L38 23 Z"),
        (0xF2BE86, false, "M26 8 C26 5 54 5 54 8 L54 11 C54 14 26 14 26 11 Z"),
        (0xC98F55, false, "M40 3 C46 3 47 7 47 10 C47 13 44 16 40 16 C36 16 33 13 33 10 C33 7 34 3 40 3 Z"),
        (0x7FD3DC, false, "M69 49 C72 53 73 55 73 57 C73 59.5 71 61 69 61 C67 61 65 59.5 65 57 C65 55 66 53 69 49 Z"),
    ])

    static let jug = Drawing(100, 70, [
        (0x23413F, false, "M18 63 C18 59 84 59 84 63 C84 67 18 67 18 63 Z"),
        (0x3E7F94, false, "M30 16 C18 14 12 22 14 32 C16 42 26 48 34 46 L34 40 C28 41 22 36 21 30 C20 24 24 21 32 23 Z"),
        (0x6FB3C4, false, "M30 10 L66 10 L62 24 C72 30 74 42 66 54 C63 59 60 61 56 61 L40 61 C36 61 33 59 30 54 C22 42 24 30 34 24 Z"),
        (0xA8DCE4, false, "M36 28 C30 34 29 44 34 52 L41 52 C36 44 37 34 42 27 Z"),
        (0xF2BE86, false, "M27 41 C38 47 58 47 69 41 L69 45 C58 51 38 51 27 45 Z"),
        (0xF2BE86, false, "M28 6 C28 4 68 4 68 6 L68 9 C68 11 28 11 28 9 Z"),
        (0x7FD3DC, false, "M66 14 C76 12 80 18 80 30 L75 30 C75 22 73 19 65 20 Z"),
        (0x7FD3DC, false, "M77.5 38 C80 42 81 44 81 46 C81 48.5 79.5 50 77.5 50 C75.5 50 74 48.5 74 46 C74 44 75 42 77.5 38 Z"),
    ])

    static let soil = Drawing(100, 70, [
        (0x23413F, false, "M10 62 C10 58 92 58 92 62 C92 66 10 66 10 62 Z"),
        (0xF2BE86, false, "M14 61 C22 46 32 32 44 32 C56 32 64 44 74 61 Z"),
        (0xFFE0A8, false, "M40 61 C42 48 50 40 56 42 C62 45 68 52 74 61 Z"),
        (0xC98F55, false, "M58 61 C62 52 70 46 76 48 C82 50 86 56 88 61 Z"),
        (0x35A284, false, "M55 48 C55 36 60 26 68 20 L70 22 C64 28 59 37 58 48 Z"),
        (0x84D8BE, false, "M59 34 C50 32 47 24 48 16 C57 17 62 24 61 33 Z"),
        (0x84D8BE, false, "M64 28 C64 16 73 8 84 8 C85 20 77 28 65 29 Z"),
        (0xC98F55, false, "M29 18 C32 18 34 20 34 23 C34 26 32 28 29 28 C26 28 24 26 24 23 C24 20 26 18 29 18 Z"),
        (0xFFE0A8, false, "M39 8 C41 8 42 9.5 42 11 C42 13 41 14 39 14 C37 14 36 13 36 11 C36 9.5 37 8 39 8 Z"),
    ])
}
