import Foundation

/// درس صلاة من الخمس: خطواتها بالترتيب، ركعة ركعة
struct PrayerLesson: Identifiable, Equatable {
    struct Step: Equatable {
        let title: String
        let detail: String
        let pose: Pose
        /// 0 لما قبل الركعات وما بعدها
        var rakah = 0
        var say: [DhikrItem.Part] = []
    }

    let salah: Salah
    let steps: [Step]

    var id: String { salah.rawValue }
    /// مفتاح التقدّم في `AdhkarState.lessons`
    var key: String { Self.key(salah) }
    static func key(_ s: Salah) -> String { "prayer.\(s.rawValue)" }

    static func rakahs(_ s: Salah) -> Int {
        switch s {
        case .fajr: return 2
        case .maghrib: return 3
        case .dhuhr, .asr, .isha: return 4
        }
    }

    static func rakahsText(_ s: Salah) -> String {
        let n = rakahs(s)
        return n == 2 ? String(localized: "ركعتان") : String(localized: "\(Format.number(n)) ركعات")
    }

    static let source = "البخاري 631 و735 و744 و756 و759 و765 و812 و828 و831 و3370 · مسلم 451 و579 و588 · أبو داود 870 و874 و996"

    private static let cache = Dictionary(uniqueKeysWithValues: Salah.allCases.map { ($0, PrayerLesson($0)) })
    static func of(_ s: Salah) -> PrayerLesson { cache[s] ?? PrayerLesson(s) }

    private init(_ salah: Salah) {
        self.salah = salah
        let count = Self.rakahs(salah)
        /// نص من مكتبة الأذكار
        func dhikr(_ id: String) -> [DhikrItem.Part] { AdhkarLibrary.shared.items[id]?.parts ?? [] }
        let takbir = DhikrItem.Part.text("اللَّهُ أَكْبَرُ")
        let fatiha = DhikrItem.Part.quran(sura: 1, ayahs: 1...7)

        var out: [Step] = [
            Step(title: "قبل أن تبدأ",
                 detail: "توضّأ، والبس ما يستر عورتك، وقف في مكان طاهر مستقبلاً القبلة. ثم انوِ بقلبك صلاة \(salah.name).", pose: .upright),
            Step(title: "تكبيرة الإحرام", detail: "ارفع يديك إلى كتفيك أو أذنيك، وقل:", pose: .takbir, rakah: 1, say: [takbir]),
            Step(title: "دعاء الاستفتاح", detail: "ضع يدك اليمنى على اليسرى، وانظر إلى موضع سجودك، وقل سرّاً:", pose: .stand, rakah: 1, say: dhikr("h45")),
        ]

        for r in 1...count {
            let loud = r <= 2 && [.fajr, .maghrib, .isha].contains(salah)
            let voice = loud ? "جهراً" : "سرّاً"
            out.append(Step(title: "الفاتحة",
                            detail: r == 1 ? "قل سرّاً: «أعوذ بالله من الشيطان الرجيم». ثم اقرأ الفاتحة \(voice)، وقل بعدها «آمين»."
                                           : "اقرأ الفاتحة \(voice)، وقل بعدها «آمين».",
                            pose: .stand, rakah: r, say: [fatiha]))
            if r <= 2 {
                // سورتان قصيرتان مثالاً؛ يقرأ ما يحفظ
                let sura = r == 1 ? DhikrItem.Part.quran(sura: 108, ayahs: 1...3) : .quran(sura: 112, ayahs: 1...4)
                out.append(Step(title: "سورة بعد الفاتحة", detail: "اقرأ \(voice) ما تحفظ من القرآن. مثلاً:", pose: .stand, rakah: r, say: [sura]))
            }
            out += [
                Step(title: "الركوع", detail: "قل «الله أكبر» واركع حتى يستوي ظهرك، ويداك على ركبتيك. ثم قل ثلاث مرات:", pose: .bow, rakah: r, say: dhikr("h50")),
                Step(title: "الرفع من الركوع", detail: "ارفع حتى تعتدل قائماً، وقل وأنت ترفع «سمع الله لمن حمده»، ثم:", pose: .upright, rakah: r,
                     say: [.text("رَبَّنَا وَلَكَ الْحَمْدُ")]),
                Step(title: "السجود الأول", detail: "قل «الله أكبر» واسجد على الجبهة والأنف، والكفّين، والركبتين، وأطراف القدمين. ثم قل ثلاث مرات:", pose: .sujud, rakah: r, say: dhikr("h58")),
                Step(title: "الجلوس بين السجدتين", detail: "قل «الله أكبر» واجلس حتى تطمئن، وقل:", pose: .sit, rakah: r, say: dhikr("h65")),
                Step(title: "السجود الثاني",
                     detail: r == count || r == 2 ? "قل «الله أكبر» واسجد مثل الأولى، ثم ارفع واجلس. قل في سجودك ثلاث مرات:"
                                                  : "قل «الله أكبر» واسجد مثل الأولى، ثم كبّر وقم للركعة التالية. قل في سجودك ثلاث مرات:",
                     pose: .sujud, rakah: r, say: dhikr("h58")),
            ]
            if r == 2, count > 2 {
                out.append(Step(title: "التشهّد الأول", detail: "اقرأ التشهّد وأنت جالس، ثم كبّر وقم للركعة الثالثة.", pose: .sit, rakah: r, say: dhikr("h69")))
            }
        }

        out += [
            Step(title: count > 2 ? "التشهّد الأخير" : "التشهّد", detail: "اقرأ التشهّد وأنت جالس:", pose: .sit, say: dhikr("h69")),
            Step(title: "الصلاة على النبي ﷺ", detail: "بعد التشهّد مباشرة:", pose: .sit, say: dhikr("h70")),
            Step(title: "الدعاء قبل السلام", detail: "تعوّذ بالله من أربع، ثم ادعُ بما تحب:", pose: .sit, say: dhikr("h72")),
            Step(title: "التسليم", detail: "التفت إلى يمينك ثم إلى يسارك، وقل في كل مرة:", pose: .salam, say: [.text("السَّلَامُ عَلَيْكُمْ وَرَحْمَةُ اللَّهِ")]),
        ]
        steps = out
    }
}
