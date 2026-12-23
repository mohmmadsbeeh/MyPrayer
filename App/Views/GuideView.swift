import SwiftUI

/// دليل مرقّم: خطوات مع ما يُقال فيها
struct Guide: Identifiable {
    struct Step {
        let title: Article.Text3
        let detail: Article.Text3
        /// ما يُقال، بالعربية دائماً
        var say: String?
        /// أرقام أدعية من مكتبة الأذكار
        var dhikr: [String] = []
    }

    let id: String
    let symbol: String
    let title: Article.Text3
    var subtitle = ""
    let steps: [Step]
    let source: Article.Text3
}

struct GuideDetail: View {
    @Environment(AppModel.self) private var model
    let guide: Guide

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(Array(guide.steps.enumerated()), id: \.offset) { i, step in
                    HStack(alignment: .top, spacing: 14) {
                        Text("\(i + 1)")
                            .font(.app(.body, .bold))
                            .foregroundStyle(Theme.mint)
                            .frame(width: 34, height: 34)
                            .background(Theme.mintSoft, in: Circle())
                        VStack(alignment: .leading, spacing: 6) {
                            Text(Article.pick(step.title)).font(.app(.headline))
                            Text(Article.pick(step.detail))
                                .font(.app(.callout))
                                .foregroundStyle(Theme.paper.opacity(0.85))
                                .lineSpacing(4)
                            if let say = step.say {
                                Text(say)
                                    .font(.naskh(size: model.adhkar.fontSize))
                                    .lineSpacing(6)
                                    .foregroundStyle(Theme.flameLight)
                                    .environment(\.layoutDirection, .rightToLeft)
                                    .padding(.top, 2)
                            }
                            ForEach(step.dhikr.compactMap { AdhkarLibrary.shared.items[$0] }) { d in
                                DhikrText(parts: d.parts, size: model.adhkar.fontSize)
                                    .foregroundStyle(Theme.flameLight)
                                    .padding(.top, 2)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(14)
                    .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.cardCorner))
                    .accessibilityElement(children: .combine)
                }
                Label(Article.pick(guide.source), systemImage: "book.closed")
                    .font(.app(.footnote))
                    .foregroundStyle(Theme.paperMute)
                    .padding(.horizontal, 4)
            }
            .padding(16)
        }
        .foregroundStyle(Theme.paper)
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle(Article.pick(guide.title))
        .navigationBarTitleDisplayMode(.inline)
    }
}

private func t(_ ar: String, _ en: String, _ tr: String) -> Article.Text3 { .init(ar: ar, en: en, tr: tr) }

extension Guide {
    static let wudu = Guide(
        id: "wudu", symbol: "drop.fill",
        title: t("الوضوء", "Wudu", "Abdest"), subtitle: "قبل الصلاة",
        steps: [
            .init(title: t("النية والتسمية", "Intention", "Niyet"),
                  detail: t("انوِ الوضوء بقلبك، ثم سمِّ الله.", "Intend wudu in your heart, then say Bismillah.",
                            "Kalbinle abdeste niyet et ve besmele çek."),
                  say: "بِسْمِ اللهِ"),
            .init(title: t("غسل الكفّين", "Wash the hands", "Elleri yıka"),
                  detail: t("ثلاث مرات إلى الرسغين.", "Three times, up to the wrists.", "Bileklere kadar üç kez.")),
            .init(title: t("المضمضة والاستنشاق", "Rinse mouth and nose", "Ağız ve burun"),
                  detail: t("ثلاث مرات، ثم أخرج الماء من أنفك.", "Three times, then blow the water out of the nose.",
                            "Üç kez; sonra burnundaki suyu çıkar.")),
            .init(title: t("غسل الوجه", "Wash the face", "Yüzü yıka"),
                  detail: t("ثلاث مرات، من منابت الشعر إلى أسفل الذقن، ومن الأذن إلى الأذن.",
                            "Three times, from the hairline to below the chin and from ear to ear.",
                            "Üç kez; saç bitiminden çene altına, kulaktan kulağa.")),
            .init(title: t("غسل اليدين إلى المرفقين", "Wash the arms", "Kolları yıka"),
                  detail: t("ثلاث مرات مع المرفقين، اليمنى ثم اليسرى.", "Three times including the elbows, right then left.",
                            "Dirseklerle birlikte üç kez; önce sağ, sonra sol.")),
            .init(title: t("مسح الرأس والأذنين", "Wipe head and ears", "Başı ve kulakları mesh et"),
                  detail: t("مرة واحدة بيدين مبلولتين، ثم الأذنين.", "Once with wet hands, then the ears.",
                            "Islak ellerle bir kez, sonra kulaklar.")),
            .init(title: t("غسل الرجلين إلى الكعبين", "Wash the feet", "Ayakları yıka"),
                  detail: t("ثلاث مرات مع الكعبين وبين الأصابع، اليمنى ثم اليسرى.",
                            "Three times including the ankles and between the toes, right then left.",
                            "Topuklar ve parmak araları dahil üç kez; önce sağ, sonra sol.")),
            .init(title: t("الدعاء بعد الوضوء", "Closing words", "Abdest duası"),
                  detail: t("قل بعد أن تنتهي:", "Say when you finish:", "Bitirince söyle:"),
                  say: "أَشْهَدُ أَنْ لَا إِلَهَ إِلَّا اللهُ وَحْدَهُ لَا شَرِيكَ لَهُ، وَأَشْهَدُ أَنَّ مُحَمَّدًا عَبْدُهُ وَرَسُولُهُ"),
        ],
        source: t("المائدة ٦ · البخاري ١٥٩ · مسلم ٢٢٦ و٢٣٤ · أبو داود ١٠٨",
                  "Qur'an 5:6 · Bukhari 159 · Muslim 226, 234 · Abu Dawud 108",
                  "Mâide 6 · Buhârî 159 · Müslim 226, 234 · Ebû Dâvûd 108"))
}
