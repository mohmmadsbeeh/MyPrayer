import CoreGraphics
import Foundation
import UIKit
import Vision

/// يقرأ جدول أوقات المسجد من صورة (لقطة شاشة من تطبيق Mawaqit أو صفحة المسجد أو ملصق)
/// كل المعالجة على الجهاز عبر Vision.
enum TimetableImporter {
    struct Token {
        let text: String
        /// إحداثيات Vision المطبّعة (0…1، المحور y للأعلى)
        let box: CGRect
    }

    struct Row: Equatable {
        /// دقائق منذ منتصف الليل
        var adhan: Int?
        var iqama: Int?
        var iqamaOffset: Int?
    }

    struct Result {
        var rows: [Salah: Row]
        var lines: [String]
    }

    // MARK: OCR

    static func read(_ image: UIImage, expected: DayTimes?) async throws -> Result {
        guard let cg = image.cgImage else { return Result(rows: [:], lines: []) }
        let orientation = CGImagePropertyOrientation(image.imageOrientation)
        let tokens = try await Task.detached(priority: .userInitiated) {
            try recognize(cg, orientation: orientation)
        }.value
        return Result(rows: parse(tokens, expected: expected), lines: tokens.map(\.text))
    }

    private static func recognize(_ cg: CGImage, orientation: CGImagePropertyOrientation) throws -> [Token] {
        // تمريرتان: لاتينية (أرقام وأسماء إنجليزية/فرنسية/تركية) وعربية إن كانت مدعومة
        var passes: [[String]] = [["en-US", "fr-FR", "de-DE", "tr-TR"]]
        let probe = VNRecognizeTextRequest()
        probe.recognitionLevel = .accurate
        let supported = (try? probe.supportedRecognitionLanguages()) ?? []
        if let ar = supported.first(where: { $0.hasPrefix("ar") }) { passes.append([ar]) }

        var tokens: [Token] = []
        for langs in passes {
            let req = VNRecognizeTextRequest()
            req.recognitionLevel = .accurate
            req.usesLanguageCorrection = false
            let usable = langs.filter { supported.isEmpty || supported.contains($0) }
            if !usable.isEmpty { req.recognitionLanguages = usable }
            try VNImageRequestHandler(cgImage: cg, orientation: orientation).perform([req])
            for obs in req.results ?? [] {
                if let s = obs.topCandidates(1).first?.string {
                    tokens.append(Token(text: normalizeDigits(s), box: obs.boundingBox))
                }
            }
        }
        return tokens
    }

    // MARK: Parsing

    static func normalizeDigits(_ s: String) -> String {
        var out = ""
        for ch in s {
            if let v = ch.unicodeScalars.first?.value {
                if (0x0660...0x0669).contains(v) { out.append(String(v - 0x0660)); continue }
                if (0x06F0...0x06F9).contains(v) { out.append(String(v - 0x06F0)); continue }
            }
            out.append(ch == "٫" || ch == "：" ? ":" : ch)
        }
        return out
    }

    private enum LabelKind: Hashable { case salah(Salah), other }

    private static let keywords: [(LabelKind, [String])] = [
        (.salah(.fajr), ["fajr", "fadjr", "fajer", "sobh", "subh", "sabah", "الفجر", "الصبح", "فجر"]),
        (.salah(.dhuhr), ["dhuhr", "duhr", "zuhr", "dohr", "zohr", "thuhr", "ogle", "öğle", "الظهر", "ظهر"]),
        (.salah(.asr), ["asr", "ikindi", "العصر", "عصر"]),
        (.salah(.maghrib), ["maghrib", "maghreb", "magrib", "aksam", "akşam", "المغرب", "مغرب"]),
        (.salah(.isha), ["isha", "icha", "ishaa", "yatsi", "yatsı", "العشاء", "العشا", "عشاء"]),
        (.other, ["shuruq", "chorouk", "chourouk", "sunrise", "gunes", "güneş", "الشروق", "شروق",
                  "jumua", "joumou", "jumu", "cuma", "الجمعة", "جمعة", "imsak", "إمساك"]),
    ]

    /// الكلمات اللاتينية تُطابق من بداية الكلمة فقط ("isha" لا تطابق "Aisha"، و"asr" لا تطابق "Nasr")،
    /// والعربية تُطابق كجزء من النص (لأن "ال" والحروف المتصلة تسبقها).
    static func labelMatches(_ text: String, keyword: String) -> Bool {
        let t = text.lowercased()
        let isLatin = keyword.unicodeScalars.allSatisfy { $0.value < 0x0600 }
        guard isLatin else { return t.contains(keyword) }
        let words = t.split(whereSeparator: { !$0.isLetter }).map(String.init)
        return words.contains { $0.hasPrefix(keyword) }
    }

    private static func label(of text: String) -> LabelKind? {
        for (kind, words) in keywords where words.contains(where: { labelMatches(text, keyword: $0) }) {
            return kind
        }
        return nil
    }

    private static let timeRegex = try! NSRegularExpression(pattern: #"(?<!\d)(\d{1,2})\s?[:.h]\s?(\d{2})(?!\d)"#)
    private static let offsetRegex = try! NSRegularExpression(pattern: #"\+\s?(\d{1,2})(?!\s?[:.]\d)"#)

    private static func matches(_ re: NSRegularExpression, _ s: String) -> [[Int]] {
        let ns = s as NSString
        return re.matches(in: s, range: NSRange(location: 0, length: ns.length)).map { m in
            (1..<m.numberOfRanges).compactMap { Int(ns.substring(with: m.range(at: $0))) }
        }
    }

    private struct Value {
        var times: [(h: Int, m: Int)]
        var offsets: [Int]
        var isEmpty: Bool { times.isEmpty && offsets.isEmpty }
        /// عدد الأوقات المختلفة (قد تتكرر لأننا نقرأ الصورة مرتين)
        var distinctTimes: Int { Set(times.map { $0.h * 60 + $0.m }).count }
        /// وجدنا الأذان والإقامة (وقتان، أو وقت + "+10")
        var isComplete: Bool { distinctTimes >= 2 || (distinctTimes >= 1 && !offsets.isEmpty) }
    }

    private static func values(in s: String) -> Value {
        let times = matches(timeRegex, s).compactMap { g -> (h: Int, m: Int)? in
            guard g.count == 2, g[0] < 24, g[1] < 60 else { return nil }
            return (g[0], g[1])
        }
        let offsets = matches(offsetRegex, s).compactMap { $0.first }.filter { $0 > 0 && $0 <= 60 }
        return Value(times: times, offsets: offsets)
    }

    static func parse(_ tokens: [Token], expected: DayTimes?) -> [Salah: Row] {
        let labels: [(kind: LabelKind, token: Token, index: Int)] = tokens.enumerated().compactMap { i, t in
            label(of: t.text).map { ($0, t, i) }
        }
        var valueTokens: [(index: Int, token: Token, value: Value)] = tokens.enumerated().compactMap { i, t in
            let v = values(in: t.text)
            return v.isEmpty ? nil : (i, t, v)
        }

        // هل الأسماء مرتبة أفقياً (أعمدة) أم عمودياً (صفوف)؟
        let xs = labels.map { $0.token.box.midX }
        let ys = labels.map { $0.token.box.midY }
        let horizontal = labels.count >= 3 && spread(xs) > spread(ys) * 2

        var collected: [LabelKind: Value] = [:]
        var used = Set<Int>()
        let labelIndexes = Set(labels.map { $0.index })

        for l in labels {
            // القيم في نفس السطر مع الاسم
            var v = values(in: l.token.text)
            used.insert(l.index)

            if !v.isComplete {
                let b = l.token.box
                let candidates = valueTokens.filter { c in
                    guard !used.contains(c.index), !labelIndexes.contains(c.index) else { return false }
                    let cb = c.token.box
                    if horizontal {
                        return abs(cb.midX - b.midX) < max(b.width, cb.width, 0.06)
                    } else {
                        return abs(cb.midY - b.midY) < max(b.height, cb.height, 0.015) * 0.9
                    }
                }
                .sorted { a, c in
                    horizontal ? abs(a.token.box.midY - b.midY) < abs(c.token.box.midY - b.midY)
                               : abs(a.token.box.midX - b.midX) < abs(c.token.box.midX - b.midX)
                }
                for c in candidates where !v.isComplete {
                    v.times += c.value.times
                    v.offsets += c.value.offsets
                    used.insert(c.index)
                }
            }
            if collected[l.kind] == nil || l.kind == .other { collected[l.kind] = v }
        }
        valueTokens.removeAll { used.contains($0.index) }

        var rows: [Salah: Row] = [:]
        for s in Salah.allCases {
            guard let v = collected[.salah(s)] else { continue }
            let expectedMin = expected.map { minutes(of: $0.time(s)) }
            var mins = Array(Set(v.times.map { resolve12h($0, near: expectedMin) })).sorted()
            if mins.count > 2 { mins = Array(mins.prefix(2)) }
            var row = Row()
            if let first = mins.first { row.adhan = first }
            if mins.count == 2, mins[1] - mins[0] <= 120 {
                row.iqama = mins[1]
            } else if let off = v.offsets.first {
                row.iqamaOffset = off
                if let a = row.adhan { row.iqama = a + off }
            }
            if row != Row() { rows[s] = row }
        }
        return rows
    }

    private static func spread(_ v: [CGFloat]) -> CGFloat {
        guard let lo = v.min(), let hi = v.max() else { return 0 }
        return hi - lo
    }

    static func minutes(of date: Date) -> Int {
        let c = Calendar.current.dateComponents([.hour, .minute], from: date)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }

    /// "1:15" قد تكون 13:15 — نختار الأقرب للوقت المحسوب
    private static func resolve12h(_ t: (h: Int, m: Int), near expected: Int?) -> Int {
        let a = t.h * 60 + t.m
        guard t.h < 12, let e = expected else { return a }
        let b = a + 12 * 60
        return abs(b - e) < abs(a - e) ? b : a
    }

    static func format(_ minutes: Int) -> String {
        Format.clock(minutes: minutes)
    }
}

extension CGImagePropertyOrientation {
    init(_ o: UIImage.Orientation) {
        switch o {
        case .up: self = .up
        case .down: self = .down
        case .left: self = .left
        case .right: self = .right
        case .upMirrored: self = .upMirrored
        case .downMirrored: self = .downMirrored
        case .leftMirrored: self = .leftMirrored
        case .rightMirrored: self = .rightMirrored
        @unknown default: self = .up
        }
    }
}
