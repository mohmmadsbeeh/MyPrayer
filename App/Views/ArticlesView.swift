import SwiftUI

/// مقالات قصيرة عن الصلاة. النصوص الشرعية مأخوذة من مصادرها مع ذكر المرجع،
/// والترجمات الإنجليزية والتركية ترجمة للمعنى.
struct Article: Identifiable {
    struct Text3 { let ar: String; let en: String; let tr: String }

    let id: String
    let symbol: String
    let title: Text3
    let body: Text3
    let source: Text3

    static func pick(_ t: Text3) -> String {
        switch Bundle.main.preferredLocalizations.first?.prefix(2) {
        case "en": return t.en
        case "tr": return t.tr
        default: return t.ar
        }
    }
}

/// «تعلّم»: الوضوء والصلاة خطوة بخطوة، ثم المقالات
struct LearnView: View {
    var body: some View {
        List {
            Section("خطوة بخطوة") {
                ForEach(Guide.all) { g in
                    NavigationLink { GuideDetail(guide: g) } label: {
                        Label(Article.pick(g.title), systemImage: g.symbol)
                    }
                }
            }
            .themedRows()
            Section("مقالات") {
                ForEach(Article.all) { a in
                    NavigationLink { ArticleDetail(article: a) } label: {
                        Label(Article.pick(a.title), systemImage: a.symbol)
                    }
                }
            }
            .themedRows()
        }
        .themedList()
        .navigationTitle("تعلّم")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct ArticleDetail: View {
    let article: Article

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Image(systemName: article.symbol)
                    .font(.app(.largeTitle))
                    .foregroundStyle(Theme.gold)
                Text(Article.pick(article.title)).font(.app(.title2, .bold))
                Text(Article.pick(article.body))
                    .font(.app(.body))
                    .lineSpacing(6)
                Divider()
                Label(Article.pick(article.source), systemImage: "book.closed")
                    .font(.app(.footnote))
                    .foregroundStyle(.secondary)
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
            .textSelection(.enabled)
        }
        .background(Theme.background)
        .navigationBarTitleDisplayMode(.inline)
    }
}

extension Article {
    static let all: [Article] = [
        Article(
            id: "on-time",
            symbol: "clock.fill",
            title: Text3(ar: "الصلاة في وقتها",
                         en: "Prayer on time",
                         tr: "Vaktinde namaz"),
            body: Text3(
                ar: """
                قال الله تعالى: ﴿إِنَّ الصَّلَاةَ كَانَتْ عَلَى الْمُؤْمِنِينَ كِتَابًا مَّوْقُوتًا﴾.

                لكل صلاة وقت يبدأ وينتهي، والمحافظة عليها في وقتها من أعظم الأعمال. سأل عبد الله بن مسعود رضي الله عنه النبي ﷺ: أي العمل أحب إلى الله؟ قال: «الصلاة على وقتها». قال: ثم أي؟ قال: «ثم بر الوالدين». قال: ثم أي؟ قال: «الجهاد في سبيل الله».

                لهذا صُمّم «صلاتي»: يقفل ما يشغلك عند دخول الوقت، لتبدأ بالأهم.
                """,
                en: """
                Allah says: "Indeed, prayer has been decreed upon the believers at fixed times." (meaning)

                Every prayer has a time that begins and ends, and guarding it within its time is among the greatest deeds. Abdullah ibn Mas'ud asked the Prophet ﷺ which deed is most beloved to Allah. He said: "Prayer at its time." He asked: then what? He said: "Kindness to parents." He asked: then what? He said: "Striving in the path of Allah."

                That is why this app exists: it locks what distracts you when the time comes, so you start with what matters most.
                """,
                tr: """
                Allah buyuruyor: "Şüphesiz namaz, müminlere belirli vakitlerde farz kılınmıştır." (meal)

                Her namazın başlayan ve biten bir vakti vardır; onu vaktinde kılmak en büyük amellerdendir. Abdullah b. Mes'ud, Peygamber ﷺ'e Allah'ın en çok sevdiği ameli sordu. "Vaktinde kılınan namaz" buyurdu. Sonra hangisi? "Anne babaya iyilik." Sonra hangisi? "Allah yolunda cihad."

                Bu uygulama bunun için var: vakit girince seni meşgul edenleri kilitler, böylece en önemlisiyle başlarsın.
                """),
            source: Text3(ar: "النساء ١٠٣ · البخاري ٥٢٧ · مسلم ٨٥", en: "Qur'an 4:103 · Bukhari 527 · Muslim 85", tr: "Nisâ 103 · Buhârî 527 · Müslim 85")),

        Article(
            id: "khushu",
            symbol: "heart.fill",
            title: Text3(ar: "الخشوع في الصلاة",
                         en: "Presence of heart in prayer",
                         tr: "Namazda huşu"),
            body: Text3(
                ar: """
                قال الله تعالى: ﴿قَدْ أَفْلَحَ الْمُؤْمِنُونَ ۝ الَّذِينَ هُمْ فِي صَلَاتِهِمْ خَاشِعُونَ﴾.

                الخشوع حضور القلب وسكون الجوارح. مما يعين عليه:
                • أن تترك الهاتف قبل الصلاة (وهذا ما يفعله القفل).
                • أن تتوضأ بتمهّل وتأتي الصلاة مبكراً.
                • أن تفهم معاني ما تقرأ وتذكر.
                • أن تتذكر أنك تقف بين يدي الله.
                """,
                en: """
                Allah says: "Successful indeed are the believers, those who are humble in their prayer." (meaning)

                Khushu' is presence of the heart and stillness of the body. Things that help:
                • Put the phone away before praying (that is what the lock does).
                • Make wudu calmly and come to prayer early.
                • Understand the meaning of what you recite.
                • Remember that you are standing before Allah.
                """,
                tr: """
                Allah buyuruyor: "Müminler gerçekten kurtuluşa ermiştir; onlar ki namazlarında huşu içindedirler." (meal)

                Huşu, kalbin hazır bulunması ve bedenin sükûnetidir. Yardımcı olanlar:
                • Namazdan önce telefonu bırak (kilit bunu yapar).
                • Abdesti sakin al ve namaza erken gel.
                • Okuduklarının anlamını bil.
                • Allah'ın huzurunda durduğunu hatırla.
                """),
            source: Text3(ar: "المؤمنون ١–٢", en: "Qur'an 23:1–2", tr: "Mü'minûn 1–2")),

        Article(
            id: "jamaah",
            symbol: "building.columns.fill",
            title: Text3(ar: "صلاة الجماعة",
                         en: "Praying in congregation",
                         tr: "Cemaatle namaz"),
            body: Text3(
                ar: """
                قال رسول الله ﷺ: «صلاة الجماعة تفضل صلاة الفذ بسبع وعشرين درجة».

                اختر مسجدك من صفحة «مسجدي» وأدخل أوقات الإقامة، ثم اجعل القفل يبدأ عند الإقامة، وسجّل صلاتك «في المسجد» لترى تقدّمك في الإحصائيات.
                """,
                en: """
                The Messenger of Allah ﷺ said: "Prayer in congregation is twenty-seven degrees superior to prayer alone."

                Pick your mosque on the "My Mosque" page, enter its iqama times, set the lock to start at iqama, and log your prayer "at the mosque" to see your progress in Stats.
                """,
                tr: """
                Allah Resulü ﷺ buyurdu: "Cemaatle kılınan namaz, tek başına kılınan namazdan yirmi yedi derece daha üstündür."

                "Camim" sayfasından camini seç, kamet vakitlerini gir, kilidi kamette başlat ve namazını "camide" olarak kaydet; ilerlemeni istatistiklerde gör.
                """),
            source: Text3(ar: "البخاري ٦٤٥ · مسلم ٦٥٠", en: "Bukhari 645 · Muslim 650", tr: "Buhârî 645 · Müslim 650")),

        Article(
            id: "qada",
            symbol: "clock.badge.checkmark.fill",
            title: Text3(ar: "إذا فاتتك الصلاة",
                         en: "If you missed a prayer",
                         tr: "Namazı kaçırırsan"),
            body: Text3(
                ar: """
                قال رسول الله ﷺ: «من نسي صلاة فليصل إذا ذكرها، لا كفارة لها إلا ذلك».

                إن فاتتك صلاة بنوم أو نسيان فصلّها حين تذكر. في «صلاتي» سجّلها «قضاء» لتبقى صادقاً مع نفسك؛ القضاء يُحفظ في سجلك لكنه لا يُحسب في سلسلة الأيام، لأن السلسلة للصلاة في وقتها.
                """,
                en: """
                The Messenger of Allah ﷺ said: "Whoever forgets a prayer, let him pray it when he remembers it; there is no expiation for it except that."

                If you miss a prayer through sleep or forgetfulness, pray it when you remember. In the app, log it as "late (qada)" to stay honest with yourself; it is kept in your log but does not count toward your streak, which is for on-time prayers.
                """,
                tr: """
                Allah Resulü ﷺ buyurdu: "Kim bir namazı unutursa, hatırladığında kılsın; bunun bundan başka keffareti yoktur."

                Uyku veya unutkanlıkla bir namazı kaçırırsan, hatırlayınca kıl. Uygulamada "kaza" olarak kaydet; kaydında kalır ama vaktinde kılınan namazlar için olan seriye sayılmaz.
                """),
            source: Text3(ar: "البخاري ٥٩٧ · مسلم ٦٨٤", en: "Bukhari 597 · Muslim 684", tr: "Buhârî 597 · Müslim 684")),

        Article(
            id: "sunnah",
            symbol: "star.fill",
            title: Text3(ar: "السنن الرواتب",
                         en: "The regular sunnah prayers",
                         tr: "Revatib sünnetler"),
            body: Text3(
                ar: """
                قال رسول الله ﷺ: «من صلى اثنتي عشرة ركعة في يوم وليلة بُني له بهن بيت في الجنة».

                هي في المشهور: ركعتان قبل الفجر، وأربع قبل الظهر وركعتان بعده، وركعتان بعد المغرب، وركعتان بعد العشاء.
                """,
                en: """
                The Messenger of Allah ﷺ said: "Whoever prays twelve rak'ahs in a day and night, a house will be built for him in Paradise because of them."

                They are commonly: two before Fajr, four before Dhuhr and two after it, two after Maghrib, and two after Isha.
                """,
                tr: """
                Allah Resulü ﷺ buyurdu: "Kim bir gün ve gecede on iki rekât kılarsa, bunlar sebebiyle ona cennette bir ev yapılır."

                Bilinen şekliyle: sabahtan önce iki, öğleden önce dört ve sonra iki, akşamdan sonra iki, yatsıdan sonra iki rekât.
                """),
            source: Text3(ar: "مسلم ٧٢٨", en: "Muslim 728", tr: "Müslim 728")),

        Article(
            id: "adhkar",
            symbol: "hands.sparkles.fill",
            title: Text3(ar: "الذكر بعد الصلاة",
                         en: "Remembrance after prayer",
                         tr: "Namazdan sonra zikir"),
            body: Text3(
                ar: """
                قال رسول الله ﷺ: «من سبّح الله في دبر كل صلاة ثلاثاً وثلاثين، وحمد الله ثلاثاً وثلاثين، وكبّر الله ثلاثاً وثلاثين، فتلك تسعة وتسعون، وقال تمام المائة: لا إله إلا الله وحده لا شريك له، له الملك وله الحمد وهو على كل شيء قدير، غُفرت خطاياه وإن كانت مثل زبد البحر».

                لا تفتح التطبيقات مباشرة بعد السلام؛ دقيقتان للذكر قبل الضغط على «صلّيت».
                """,
                en: """
                The Messenger of Allah ﷺ said: "Whoever glorifies Allah (SubhanAllah) after every prayer thirty-three times, praises Him (Alhamdulillah) thirty-three times, and magnifies Him (Allahu Akbar) thirty-three times — that is ninety-nine — and completes the hundred with: La ilaha illallah wahdahu la sharika lah, lahul-mulku wa lahul-hamdu wa huwa 'ala kulli shay'in qadir, his sins will be forgiven even if they are like the foam of the sea."

                Don't open your apps right after the salam; take two minutes of dhikr before tapping "I prayed".
                """,
                tr: """
                Allah Resulü ﷺ buyurdu: "Kim her namazın ardından otuz üç kere Sübhanallah, otuz üç kere Elhamdülillah, otuz üç kere Allahu ekber der — bu doksan dokuz eder — ve yüzü 'Lâ ilâhe illallahu vahdehû lâ şerîke leh, lehü'l-mülkü ve lehü'l-hamdü ve hüve alâ külli şey'in kadîr' diyerek tamamlarsa, deniz köpüğü kadar olsa bile günahları bağışlanır."

                Selamdan hemen sonra uygulamaları açma; "Kıldım"a basmadan önce iki dakika zikir yap.
                """),
            source: Text3(ar: "مسلم ٥٩٧", en: "Muslim 597", tr: "Müslim 597")),
    ]
}
