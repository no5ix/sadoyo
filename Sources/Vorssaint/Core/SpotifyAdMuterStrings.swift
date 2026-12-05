// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// Copy for the Spotify advertisement muter section.
struct SpotifyAdMuterStrings {
    let section: String
    let enable: String
    let footer: String
    let thaiRule: String
    let thaiRuleCaption: String
    let learnCaption: String
    let automationPrompt: String
    let notPlaying: String
    let learned: String
    let alreadyKnown: String
}

extension FeatureStrings {
    static func spotifyAdMuter(_ language: AppLanguage) -> SpotifyAdMuterStrings {
        switch language {
        case .enUS: return .enUS
        case .ptBR: return .ptBR
        case .tr: return .tr
        case .ru: return .ru
        case .es: return .es
        case .sk: return .sk
        case .de: return .de
        case .fr: return .fr
        case .it: return .it
        case .ja: return .ja
        case .ko: return .ko
        case .uk: return .uk
        case .zhHans: return .zhHans
        case .zhTW: return .zhTW
        case .zhHK: return .zhHK
        }
    }
}

extension SpotifyAdMuterStrings {
    static let enUS = SpotifyAdMuterStrings(
        section: "Spotify Ad Muter",
        enable: "Mute Spotify advertisements",
        footer: "A track whose name, artist or album carries Thai text, or one you have taught it, is faded to silence and faded back when the music resumes. Spotify's own volume is moved, and it is never launched just to be asked a question.",
        thaiRule: "Mute tracks with Thai text",
        thaiRuleCaption: "The original's one language rule: any track whose name, artist or album contains a Thai character is muted. On by default.",
        learnCaption: "Teach shortcut: press it while an advertisement plays to remember and mute it.",
        automationPrompt: "Spotify needs permission to change its own volume. Grant it so advertisements can be muted.",
        notPlaying: "Spotify is not playing.",
        learned: "Advertisement learned.",
        alreadyKnown: "Advertisement already known."
    )

    static let ptBR = SpotifyAdMuterStrings(
        section: "Silenciador de anúncios do Spotify",
        enable: "Silenciar anúncios do Spotify",
        footer: "Uma faixa cujo nome, artista ou álbum traz texto em tailandês, ou uma que você ensinou, é levada ao silêncio e trazida de volta quando a música volta. O volume do próprio Spotify é movido, e ele nunca é aberto só para lhe fazer uma pergunta.",
        thaiRule: "Silenciar faixas com texto em tailandês",
        thaiRuleCaption: "A única regra de idioma do original: qualquer faixa cujo nome, artista ou álbum contenha um caractere tailandês é silenciada. Ligada por padrão.",
        learnCaption: "Atalho de aprendizado: pressione-o enquanto um anúncio toca para lembrar e silenciá-lo.",
        automationPrompt: "O Spotify precisa de permissão para mudar o próprio volume. Conceda-a para que os anúncios possam ser silenciados.",
        notPlaying: "O Spotify não está tocando.",
        learned: "Anúncio aprendido.",
        alreadyKnown: "Anúncio já conhecido."
    )

    static let tr = SpotifyAdMuterStrings(
        section: "Spotify Reklam Sessize Alma",
        enable: "Spotify reklamlarını sessize al",
        footer: "Adı, sanatçısı veya albümü Tayca metin taşıyan, ya da öğrettiğiniz bir parça sessizliğe getirilir ve müzik devam edince geri gelir. Spotify'nin kendi sesi değiştirilir ve ona soru sormak için asla yalnızca açılmaz.",
        thaiRule: "Tayca metin içeren parçaları sessize al",
        thaiRuleCaption: "Orijinalin tek dil kuralı: adı, sanatçısı veya albümü Tayca karakter içeren her parça sessize alınır.Varsayılan olarak açık.",
        learnCaption: "Öğretme kısayolu: bir reklam çalarken basın ki onu hatırlasın ve sessize alsın.",
        automationPrompt: "Spotify'nin kendi sesini değiştirmesi için izin gerekir. Reklamların sessize alınabilmesi için izin verin.",
        notPlaying: "Spotify çalmıyor.",
        learned: "Reklam öğrenildi.",
        alreadyKnown: "Reklam zaten biliniyor."
    )

    static let ru = SpotifyAdMuterStrings(
        section: "Заглушение рекламы Spotify",
        enable: " заглушать рекламу в Spotify",
        footer: "Дорожка, в названии, у исполнителя или в альбоме которой есть тайский текст, или та, что вы научили, заглушается и снова оживает, когда музыка продолжается. Громкость самого Spotify меняется, и его никогда не открывают лишь ради вопроса.",
        thaiRule: "Заглушать дорожки с тайским текстом",
        thaiRuleCaption: "Единственное языковое правило оригинала: любая дорожка, в названии, у исполнителя или в альбоме которой есть тайский символ, заглушается. Включено по умолчанию.",
        learnCaption: "Сочетание для обучения: нажмите его во время рекламы, чтобы запомнить и заглушить её.",
        automationPrompt: "Spotify нужно разрешение менять свою громкость. Дайте его, чтобы рекламу можно было заглушать.",
        notPlaying: "Spotify сейчас не воспроизводит.",
        learned: "Реклама запомнена.",
        alreadyKnown: "Реклама уже известна."
    )

    static let es = SpotifyAdMuterStrings(
        section: "Silenciador de anuncios de Spotify",
        enable: "Silenciar los anuncios de Spotify",
        footer: "Una pista cuyo nombre, artista o álbum lleva texto en tailandés, o una que le hayas enseñado, se lleva al silencio y vuelve cuando la música resumes. Se mueve el volumen del propio Spotify, y nunca se abre solo para hacerle una pregunta.",
        thaiRule: "Silenciar pistas con texto en tailandés",
        thaiRuleCaption: "La única regla de idioma del original: cualquier pista cuyo nombre, artista o álbum contenga un carácter tailandés se silencia. Activada de fábrica.",
        learnCaption: "Atajo de aprendizaje: púlsalo mientras suena un anuncio para recordarlo y silenciarlo.",
        automationPrompt: "Spotify necesita permiso para cambiar su propio volumen. Concédelo para que los anuncios puedan silenciarse.",
        notPlaying: "Spotify no está sonando.",
        learned: "Anuncio aprendido.",
        alreadyKnown: "Anuncio ya conocido."
    )

    static let sk = SpotifyAdMuterStrings(
        section: "Stlmenie reklám v Spotify",
        enable: "Stlmiť reklamy v Spotify",
        footer: "Skladba, ktorej názov, interpret alebo album nesie thajský text, alebo tá, ktorú ste ho naučili, sa stlmí a znovu ozve, keď hudba pokračuje. Mení sa hlasnosť samotného Spotify, a nikdy sa neotvára len preto, aby ste sa ho niečo spýtali.",
        thaiRule: "Stlmiť skladby s thajským textom",
        thaiRuleCaption: "Jediný jazykový rule pravého originálu: každá skladba, ktorej názov, interpret alebo album obsahuje thajský znak, sa stlmí. Zapnuté predvolene.",
        learnCaption: "Skratka na naučenie: stlačte ju počas reklamy, aby si ju zapamätal a stlmil.",
        automationPrompt: "Spotify potrebuje povolenie meniť svoju hlasnosť. Udeľte ho, aby sa reklamy dali stlmiť.",
        notPlaying: "Spotify práve nehraje.",
        learned: "Reklama naučená.",
        alreadyKnown: "Reklama je už známa."
    )

    static let de = SpotifyAdMuterStrings(
        section: "Stummschaltung von Spotify-Werbung",
        enable: "Spotify-Werbung stummschalten",
        footer: "Ein Titel, dessen Name, Interpret oder Album thailändischen Text trägt, oder einer, den Sie ihr beigebracht haben, wird stummgeschaltet und ertönt erneut, wenn die Musik weitergeht. Die Lautstärke von Spotify selbst wird bewegt, und es wird nie nur geöffnet, um es zu fragen.",
        thaiRule: "Titel mit thailändischem Text stummschalten",
        thaiRuleCaption: "Die einzige Sprachregel des Originals: Jeder Titel, dessen Name, Interpret oder Album ein thailändisches Zeichen enthält, wird stummgeschaltet. Standardmäßig aktiv.",
        learnCaption: "Lern-Tastenkürzel: Drücken Sie es, während eine Werbung läuft, um sie zu merken und stummzuschalten.",
        automationPrompt: "Spotify braucht die Erlaubnis, seine eigene Lautstärke zu ändern. Geben Sie sie, damit Werbung stummgeschaltet werden kann.",
        notPlaying: "Spotify gibt gerade nichts wieder.",
        learned: "Werbung gelernt.",
        alreadyKnown: "Werbung bereits bekannt."
    )

    static let fr = SpotifyAdMuterStrings(
        section: "Silencieux des pubs Spotify",
        enable: "Couper le son des pubs Spotify",
        footer: "Un morceau dont le nom, l'artiste ou l'album porte du texte thaï, ou que vous lui avez appris, est mis en sourdine puis revient quand la musique reprend. Le volume de Spotify lui-même est bougé, et il n'est jamais ouvert rien que pour lui poser une question.",
        thaiRule: "Couper le son des morceaux avec du texte thaï",
        thaiRuleCaption: "L'unique règle de langue de l'original : tout morceau dont le nom, l'artiste ou l'album contient un caractère thaï est mis en sourdine. Activé par défaut.",
        learnCaption: "Raccourci d'apprentissage : appuyez dessus pendant qu'une pub passe pour la retenir et la couper.",
        automationPrompt: "Spotify a besoin de la permission de changer son propre volume. Accordez-la pour que les pubs puissent être coupées.",
        notPlaying: "Spotify ne lit rien.",
        learned: "Pub apprise.",
        alreadyKnown: "Pub déjà connue."
    )

    static let it = SpotifyAdMuterStrings(
        section: "Silenzia pubblicità di Spotify",
        enable: "Silenzia gli annunci di Spotify",
        footer: "Un brano il cui nome, artista o album porta testo in tailandese, o uno che gli hai insegnato, viene portato al silenzio e torna quando la musica riprende. Si muove il volume di Spotify stesso, e non viene mai aperto solo per fargli una domanda.",
        thaiRule: "Silenzia i brani con testo in tailandese",
        thaiRuleCaption: "L'unica regola di lingua dell'originale: ogni brano il cui nome, artista o album contiene un carattere tailandese viene silenziato. Attivata per impostazione predefinita.",
        learnCaption: "Scorciatoia di apprendimento: premila mentre passa un annuncio per ricorderlo e silenziarlo.",
        automationPrompt: "Spotify ha bisogno del permesso per cambiare il proprio volume. Concedilo così gli annunci possono essere silenziati.",
        notPlaying: "Spotify non sta riproducendo nulla.",
        learned: "Annuncio imparato.",
        alreadyKnown: "Annuncio già noto."
    )

    static let ja = SpotifyAdMuterStrings(
        section: "Spotify 広告ミュート",
        enable: "Spotify の広告をミュートする",
        footer: "名前・アーティスト・アルバムにタイ語のテキストを含む曲、または教えた曲は無音になり、音楽が続くと戻ります。Spotify 自身の音量だけ动き、ただ質問するために起動されることはありません。",
        thaiRule: "タイ語のテキストを含む曲をミュートする",
        thaiRuleCaption: "オリジナルの唯一の言語ルール：名前・アーティスト・アルバムにタイ文字を含む曲はすべてミュートされます。既定でオン。",
        learnCaption: "学習ショートカット：広告の再生中に押すと、覚えてミュートします。",
        automationPrompt: "Spotify は自分の音量を変える許可を必要とします。許可すると広告をミュートできます。",
        notPlaying: "Spotify は再生されていません。",
        learned: "広告を学習しました。",
        alreadyKnown: "広告はすでに已知です。"
    )

    static let ko = SpotifyAdMuterStrings(
        section: "Spotify 광고 음소거",
        enable: "Spotify 광고를 음소거합니다",
        footer: "이름, 아티스트, 앨범에 태국어 텍스트가 있는 곡이나 가르쳐 준 곡은 소리가 사라지고 음악이 이어지면 다시 돌아옵니다. Spotify 자신의 볼륨만 움직이며, 그냥 물어보기 위해 열리지 않습니다.",
        thaiRule: "태국어 텍스트가 있는 곡을 음소거합니다",
        thaiRuleCaption: "원본의 유일한 언어 규칙: 이름, 아티스트, 앨범에 태국어 글자가 있는 곡은 모두 음소거됩니다. 기본으로 켜집니다.",
        learnCaption: "학습 단축키: 광고가 재생되는 동안 누르면 기억하고 음소거합니다.",
        automationPrompt: "Spotify가 자신의 볼륨을 바꾸려면 권한이 필요합니다. 권한을 주면 광고를 음소거할 수 있습니다.",
        notPlaying: "Spotify가 재생하지 않습니다.",
        learned: "광고를 학습했습니다.",
        alreadyKnown: "광고가 이미 알고 있습니다."
    )

    static let uk = SpotifyAdMuterStrings(
        section: "Вимкнення реклами Spotify",
        enable: "Вимикати рекламу в Spotify",
        footer: "Доріжка, в назві, у виконавці або в альбомі якої є тайський текст, або та, що ви навчили, заглушається й знову грає, коли музика продовжується. Змінюється гучність самого Spotify, і його ніколи не відкривають лише заради питання.",
        thaiRule: "Заглушати доріжки з тайським текстом",
        thaiRuleCaption: "Єдине мовне правило оригіналу: будь-яка доріжка, в назві, у виконавці або в альбомі якої є тайський символ, заглушається. Увімкнено за замовчуванням.",
        learnCaption: "Сполучення для навчання: натисніть його під час реклами, щоб запам'ятати й заглушити її.",
        automationPrompt: "Spotify потрібен дозвіл змінювати власну гучність. Давайте його, щоб рекламу можна було заглушати.",
        notPlaying: "Spotify зараз не відтворює.",
        learned: "Рекламу запам'ятано.",
        alreadyKnown: "Реклама вже відома."
    )

    static let zhHans = SpotifyAdMuterStrings(
        section: "Spotify 广告静音",
        enable: "让 Spotify 广告静音",
        footer: "名称、艺术家或专辑带有泰文的曲目，或你教过的曲目，会被淡出到静音，并在音乐恢复时淡回。只会移动 Spotify 自身的音量，绝不会仅仅为了提问而启动它。",
        thaiRule: "让带有泰文的曲目静音",
        thaiRuleCaption: "原版的唯一语言规则：名称、艺术家或专辑中含有泰文字的曲目都会被静音。默认开启。",
        learnCaption: "学习快捷键：在广告播放时按下，即可记住并静音它。",
        automationPrompt: "Spotify 需要权限才能更改自己的音量。授予权限后就能让广告静音。",
        notPlaying: "Spotify 未在播放。",
        learned: "已学习该广告。",
        alreadyKnown: "该广告已是已知。"
    )

    static let zhTW = SpotifyAdMuterStrings(
        section: "Spotify 廣告靜音",
        enable: "讓 Spotify 廣告靜音",
        footer: "名稱、藝術家和專輯帶有泰文的曲目，或你教過的曲目，會被淡出到靜音，並在音樂恢復時淡回。只會移動 Spotify 自身的音量，絕不會僅僅為了提問而啟動它。",
        thaiRule: "讓帶有泰文的曲目靜音",
        thaiRuleCaption: "原版的唯一語言規則：名稱、藝術家和專輯中含有泰文字的曲目都會被靜音。預設開啟。",
        learnCaption: "學習快捷鍵：在廣告播放時按下，即可記住並靜音它。",
        automationPrompt: "Spotify 需要權限才能更改自己的音量。授予權限後就能讓廣告靜音。",
        notPlaying: "Spotify 未播放。",
        learned: "已學習該廣告。",
        alreadyKnown: "該廣告已為已知。"
    )

    static let zhHK = SpotifyAdMuterStrings(
        section: "Spotify 廣告靜音",
        enable: "讓 Spotify 廣告靜音",
        footer: "名稱、藝術家或者專輯帶住泰文嘅曲目，或者你教過嘅曲目，會淡出到靜音，並且喺音樂恢復時淡返。只會移動 Spotify 自身嘅音量，絕對不會僅僅為咗提問而啟動佢。",
        thaiRule: "讓帶有泰文嘅曲目靜音",
        thaiRuleCaption: "原版嘅唯一語言規則：名稱、藝術家和專輯中含有泰文字嘅曲目都會被靜音。預設開啟。",
        learnCaption: "學習快捷鍵：喺廣告播放嗰陣撳，就識得記住同靜音佢。",
        automationPrompt: "Spotify 需要權限先可以更改自己嘅音量。授予權限之後就可以令廣告靜音。",
        notPlaying: "Spotify 冇播放緊。",
        learned: "已經學習呢個廣告。",
        alreadyKnown: "呢個廣告已經係已知。"
    )
}
