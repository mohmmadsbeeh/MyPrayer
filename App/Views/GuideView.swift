import SwiftUI

/// دليل مرقّم: خطوات مع ما يُقال فيها
struct Guide: Identifiable {
    struct Step {
        let title: Article.Text3
        let detail: Article.Text3
        /// ما يُقال، بالعربية دائماً
        var say: String?
    }

    let id: String
    let symbol: String
    let title: Article.Text3
    let steps: [Step]
    let source: Article.Text3
}

struct GuideDetail: View {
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
                                    .font(.naskh(size: 22))
                                    .lineSpacing(4)
                                    .foregroundStyle(Theme.flameLight)
                                    .environment(\.layoutDirection, .rightToLeft)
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
    static let all: [Guide] = [wudu, prayer]

    static let wudu = Guide(
        id: "wudu", symbol: "drop.fill",
        title: t("الوضوء", "Wudu", "Abdest"),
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

    static let prayer = Guide(
        id: "prayer", symbol: "figure.stand",
        title: t("الصلاة", "The prayer", "Namaz"),
        steps: [
            .init(title: t("عدد الركعات", "Number of rak'ahs", "Rekât sayısı"),
                  detail: t("الفجر ركعتان، الظهر أربع، العصر أربع، المغرب ثلاث، العشاء أربع.",
                            "Fajr 2, Dhuhr 4, Asr 4, Maghrib 3, Isha 4.", "Sabah 2, öğle 4, ikindi 4, akşam 3, yatsı 4.")),
            .init(title: t("القيام والتكبير", "Stand and begin", "Kıyam ve tekbir"),
                  detail: t("قف مستقبل القبلة، وانوِ الصلاة بقلبك، وارفع يديك مكبّراً.",
                            "Face the qiblah, intend the prayer in your heart and raise your hands with the takbir.",
                            "Kıbleye dön, kalbinle niyet et ve ellerini kaldırarak tekbir al."),
                  say: "اللهُ أَكْبَرُ"),
            .init(title: t("القراءة", "Recitation", "Kıraat"),
                  detail: t("اقرأ الفاتحة في كل ركعة، ومعها ما تيسّر من القرآن في الركعتين الأوليين.",
                            "Recite Al-Fatihah in every rak'ah, and some more Qur'an in the first two.",
                            "Her rekâtta Fâtiha'yı, ilk iki rekâtta ayrıca Kur'an'dan bir bölüm oku.")),
            .init(title: t("الركوع", "Bowing", "Rükû"),
                  detail: t("كبّر واركع حتى تطمئن، ويداك على ركبتيك.", "Say the takbir and bow calmly, hands on your knees.",
                            "Tekbir alıp ellerin dizlerinde, sükûnetle rükû et."),
                  say: "سُبْحَانَ رَبِّيَ الْعَظِيمِ"),
            .init(title: t("الرفع من الركوع", "Rising", "Doğrulma"),
                  detail: t("ارفع حتى تعتدل قائماً.", "Rise until you stand straight.", "Dimdik doğrul."),
                  say: "سَمِعَ اللهُ لِمَنْ حَمِدَهُ، رَبَّنَا وَلَكَ الْحَمْدُ"),
            .init(title: t("السجود", "Prostration", "Secde"),
                  detail: t("كبّر واسجد على الجبهة والأنف والكفّين والركبتين وأطراف القدمين.",
                            "Say the takbir and prostrate on forehead and nose, palms, knees and toes.",
                            "Tekbir alıp alın ve burun, avuçlar, dizler ve ayak parmakları üzerine secde et."),
                  say: "سُبْحَانَ رَبِّيَ الْأَعْلَى"),
            .init(title: t("الجلوس بين السجدتين", "Sitting between", "İki secde arası"),
                  detail: t("كبّر واجلس حتى تطمئن، ثم اسجد الثانية مثل الأولى.",
                            "Say the takbir, sit calmly, then prostrate a second time.",
                            "Tekbir alıp sükûnetle otur, sonra ikinci secdeyi yap."),
                  say: "رَبِّ اغْفِرْ لِي"),
            .init(title: t("باقي الركعات", "The next rak'ahs", "Diğer rekâtlar"),
                  detail: t("قم وصلِّ الركعة الثانية مثل الأولى، ثم اجلس للتشهّد. وما زاد على ركعتين فتقوم له بعد التشهّد.",
                            "Stand for the second rak'ah the same way, then sit for the tashahhud. For longer prayers, stand again after it.",
                            "İkinci rekâtı aynı şekilde kıl, sonra teşehhüde otur. Daha uzun namazlarda bundan sonra kalk.")),
            .init(title: t("التشهّد", "Tashahhud", "Teşehhüd"),
                  detail: t("تقوله في كل جلسة تشهّد.", "Said in every tashahhud sitting.", "Her oturuşta okunur."),
                  say: "التَّحِيَّاتُ لِلَّهِ وَالصَّلَوَاتُ وَالطَّيِّبَاتُ، السَّلَامُ عَلَيْكَ أَيُّهَا النَّبِيُّ وَرَحْمَةُ اللهِ وَبَرَكَاتُهُ، السَّلَامُ عَلَيْنَا وَعَلَى عِبَادِ اللهِ الصَّالِحِينَ، أَشْهَدُ أَنْ لَا إِلَهَ إِلَّا اللهُ، وَأَشْهَدُ أَنَّ مُحَمَّدًا عَبْدُهُ وَرَسُولُهُ"),
            .init(title: t("الصلاة الإبراهيمية", "Salawat", "Salli–Bârik"),
                  detail: t("تزيدها بعد التشهّد في الجلسة الأخيرة.", "Added after the tashahhud in the last sitting.",
                            "Son oturuşta teşehhüdden sonra okunur."),
                  say: "اللَّهُمَّ صَلِّ عَلَى مُحَمَّدٍ وَعَلَى آلِ مُحَمَّدٍ، كَمَا صَلَّيْتَ عَلَى إِبْرَاهِيمَ وَعَلَى آلِ إِبْرَاهِيمَ، إِنَّكَ حَمِيدٌ مَجِيدٌ، اللَّهُمَّ بَارِكْ عَلَى مُحَمَّدٍ وَعَلَى آلِ مُحَمَّدٍ، كَمَا بَارَكْتَ عَلَى إِبْرَاهِيمَ وَعَلَى آلِ إِبْرَاهِيمَ، إِنَّكَ حَمِيدٌ مَجِيدٌ"),
            .init(title: t("التسليم", "Salam", "Selam"),
                  detail: t("التفت يميناً ثم يساراً، وقل في كل مرة:", "Turn right, then left, saying each time:",
                            "Önce sağa, sonra sola dönerek söyle:"),
                  say: "السَّلَامُ عَلَيْكُمْ وَرَحْمَةُ اللهِ"),
        ],
        source: t("البخاري ٧٥٦ و٧٥٧ و٧٨٩ و٨١٢ و٨٣١ و٣٣٧٠ · مسلم ٧٧٢ · أبو داود ٨٧٤. بعض التفاصيل تختلف بين المذاهب.",
                  "Bukhari 756, 757, 789, 812, 831, 3370 · Muslim 772 · Abu Dawud 874. Some details differ between schools.",
                  "Buhârî 756, 757, 789, 812, 831, 3370 · Müslim 772 · Ebû Dâvûd 874. Bazı ayrıntılar mezheplere göre değişir."))
}
