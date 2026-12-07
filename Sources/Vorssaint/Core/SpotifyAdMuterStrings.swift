// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// The words of the Spotify ad muter page: the page frame, the one language rule
/// the original ships, the list of advertisements the user teaches the app, and
/// the four state lines the page has to be honest about (off, watching, no
/// player, permission).
///
/// The state lines keep the numbers the service actually runs on: 0.6 s out,
/// 0.8 s in. They are stated in the copy because a fade a listener cannot
/// explain is the whole failure mode of a muter.
struct SpotifyAdMuterStrings {
    let title: String
    let subtitle: String
    let footer: String
    let enable: String
    let thaiRuleTitle: String
    let thaiRuleFooter: String
    let knownAdsTitle: String
    let knownAdsFooter: String
    let knownAdsAdd: String
    let knownAdsRemove: String
    let knownAdsEmpty: String
    let knownAdsCount: String
    let notRunningFooter: String
    let runningFooter: String
    let unavailableFooter: String
    let accessibilityFooter: String
    let resetAction: String
    /// The title of the notice that a taught advertisement was stored. The body
    /// is the remembered item’s own metadata, which is never translated.
    let learnedTitle: String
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
        title: "Spotify Ad Muter",
        subtitle: "Fades Spotify out when an advertisement starts, and back in when it ends.",
        footer: "Sadoyo asks Spotify about once a second what is playing, and takes its volume to silence in 0.6 s when an advertisement is recognized and back in 0.8 s when it ends. The volume restored is the one Spotify had, never the device’s, and a reading of zero never replaces it. Nothing is written while the player is not Spotify, and nothing is written while it is paused.",
        enable: "Turn on the Spotify ad muter",
        thaiRuleTitle: "Treat Thai text as an advertisement",
        thaiRuleFooter: "The rule the original ships: any Thai character in the name, the artist or the album of the playing item is taken for an advertisement. Switch it off if you listen to music sung in Thai.",
        knownAdsTitle: "Ads you taught Sadoyo",
        knownAdsFooter: "Press Control Option Command Shift A while an advertisement plays, and Sadoyo remembers that item: the next time it appears it is muted by name. Every field of a remembered item has to match, and a field left empty matches anything.",
        knownAdsAdd: "Remember what is playing",
        knownAdsRemove: "Remove",
        knownAdsEmpty: "Nothing remembered yet. Play an advertisement, press Control Option Command Shift A, and the next one of those is silent before you hear it.",
        knownAdsCount: "Remembered ads: %d",
        notRunningFooter: "Switched off. Spotify keeps the volume you left it at, and the key that remembers an ad is not registered.",
        runningFooter: "Watching Spotify now. A recognized advertisement is gone in 0.6 s, and the volume you had is back in 0.8 s.",
        unavailableFooter: "Spotify is not running, so there is nothing to mute. Sadoyo writes no volume at all, and touches no output device.",
        accessibilityFooter: "The key that remembers an advertisement needs Accessibility permission. The volume is Spotify’s own, set through Apple Events, so macOS asks for Automation permission for Spotify; nothing is written until you allow it.",
        resetAction: "Forget all",
        learnedTitle: "Ad remembered"
    )

    static let ptBR = SpotifyAdMuterStrings(
        title: "Silenciador de Anúncios do Spotify",
        subtitle: "Abaixa o volume do Spotify quando um anúncio começa e o traz de volta quando termina.",
        footer: "O Sadoyo pergunta ao Spotify cerca de uma vez por segundo o que está tocando, e leva o volume ao silêncio em 0,6 s quando reconhece um anúncio e de volta em 0,8 s quando ele termina. O volume restaurado é o que o Spotify tinha, nunca o do dispositivo, e uma leitura de zero nunca o substitui. Nada é escrito enquanto o player não é o Spotify, e nada é escrito enquanto ele está pausado.",
        enable: "Ativar o silenciador de anúncios do Spotify",
        thaiRuleTitle: "Tratar texto tailandês como anúncio",
        thaiRuleFooter: "A regra que o original traz: um caractere tailandês no nome, no artista ou no álbum do item que toca é tomado por anúncio. Desative se você ouve música cantada em tailandês.",
        knownAdsTitle: "Anúncios que você ensinou ao Sadoyo",
        knownAdsFooter: "Aperte Control Option Command Shift A enquanto um anúncio toca e o Sadoyo memoriza aquele item: da próxima vez que ele aparecer, será silenciado pelo nome. Todo campo do item memorizado precisa coincidir, e um campo vazio combina com qualquer coisa.",
        knownAdsAdd: "Memorizar o que está tocando",
        knownAdsRemove: "Remover",
        knownAdsEmpty: "Nada memorizado ainda. Toque um anúncio, aperte Control Option Command Shift A, e o próximo deles fica em silêncio antes de você ouvir.",
        knownAdsCount: "Anúncios memorizados: %d",
        notRunningFooter: "Desligado. O Spotify fica com o volume onde você o deixou, e a tecla de memorizar não está registrada.",
        runningFooter: "Observando o Spotify agora. Um anúncio reconhecido some em 0,6 s e o volume que você tinha volta em 0,8 s.",
        unavailableFooter: "O Spotify não está aberto, então não há nada para silenciar. O Sadoyo não escreve volume nenhum e não toca em nenhum dispositivo de saída.",
        accessibilityFooter: "A tecla que memoriza um anúncio precisa da permissão de Acessibilidade. O volume é o próprio do Spotify, ajustado por Apple Events, então o macOS pede permissão de Automação para o Spotify; nada é escrito até você permitir.",
        resetAction: "Esquecer tudo",
        learnedTitle: "Anúncio memorizado"
    )

    static let tr = SpotifyAdMuterStrings(
        title: "Spotify Reklam Sessizleştirici",
        subtitle: "Reklam başlayınca Spotify’un sesini kısar, bitince geri getirir.",
        footer: "Sadoyo, Spotify’a saniyede yaklaşık bir kez ne çaldığını sorar; bir reklamı tanıyınca sesi 0,6 saniyede sessizliğe indirir ve bitince 0,8 saniyede geri getirir. Geri dönen ses Spotify’un kendi sesidir, cihazın sesi değil; sıfır okuması bu sesi asla değiştirmez. Çalar Spotify değilken ya da duraklatılmışken hiçbir şey yazılmaz.",
        enable: "Spotify reklam sessizleştiriciyi etkinleştir",
        thaiRuleTitle: "Tai yazısını reklam say",
        thaiRuleFooter: "Orijinalin getirdiği kural: çalan öğenin adında, sanatçısında ya da albümünde bir Tai karakteri varsa reklam sayılır. Tai dilinde şarkı dinliyorsanız kapatın.",
        knownAdsTitle: "Sadoyo’ya öğrettiğiniz reklamlar",
        knownAdsFooter: "Bir reklam çalarken Control Option Command Shift A tuşuna basın; Sadoyo o öğeyi hatırlar: bir daha göründüğünde adı üzerinden susturulur. Öğrenilen öğenin her alanının eşleşmesi gerekir; boş bir alan her şeyle eşleşir.",
        knownAdsAdd: "Çalanı hatırla",
        knownAdsRemove: "Kaldır",
        knownAdsEmpty: "Henüz bir şey hatırlanmadı. Bir reklam çalın, Control Option Command Shift A tuşuna basın; bir sonraki duymadan önce susturulur.",
        knownAdsCount: "Hatırlanan reklam: %d",
        notRunningFooter: "Kapalı. Spotify sesi sizin bıraktığınız yerde kalır, hatırlama tuşu kayıt edilmez.",
        runningFooter: "Spotify şimdi izleniyor. Tanınan bir reklam 0,6 saniyede susturulur, sizin sesiniz 0,8 saniyede geri gelir.",
        unavailableFooter: "Spotify açık değil, susturulacak bir şey yok. Sadoyo hiç ses yazmaz, hiçbir çıkış aygıtına dokunmaz.",
        accessibilityFooter: "Reklamı hatırlayan tuş Erişilebilirlik izni ister. Ses Spotify’un kendi sesidir ve Apple Events ile ayarlanır; bu yüzden macOS Spotify için Otomasyon izni ister, siz izin verene kadar hiçbir şey yazılmaz.",
        resetAction: "Hepsini unut",
        learnedTitle: "Reklam hatırlanıldı"
    )

    static let ru = SpotifyAdMuterStrings(
        title: "Отключение рекламы Spotify",
        subtitle: "При начале рекламы делает Spotify тихим, при конце возвращает звук.",
        footer: "Sadoyo спрашивает у Spotify примерно раз в секунду, что играет, и за 0,6 с уводит громкость распознанной рекламы в тишину, а за 0,8 с возвращает, когда она заканчивается. Возвращается громкость самого Spotify, а не устройства, и показание ноль никогда её не заменяет. Пока проигрыватель не Spotify или на паузе, ничего не записывается.",
        enable: "Включить отключение рекламы Spotify",
        thaiRuleTitle: "Считать тайский текст рекламой",
        thaiRuleFooter: "Правило оригинала: любой тайский знак в названии, исполнителе или альбоме считается рекламой. Выключите, если слушаете музыку на тайском.",
        knownAdsTitle: "Реклама, которую вы указали Sadoyo",
        knownAdsFooter: "Нажмите Control Option Command Shift A во время рекламы, и Sadoyo запомнит этот трек: при следующем появлении он будет заглушён по имени. Каждое поле запомненного трека должно совпасть; пустое поле совпадает с чем угодно.",
        knownAdsAdd: "Запомнить текущий трек",
        knownAdsRemove: "Удалить",
        knownAdsEmpty: "Пока ничего не запомнено. Включите рекламу, нажмите Control Option Command Shift A, и следующая такая же исчезнет до первой строки.",
        knownAdsCount: "Запомнено рекламы: %d",
        notRunningFooter: "Выключено. Spotify остаётся с той громкостью, на которой вы его оставили, клавиша запоминания не зарегистрирована.",
        runningFooter: "Следит за Spotify сейчас. Распознанная реклама уходит в тишину за 0,6 с, ваша громкость возвращается за 0,8 с.",
        unavailableFooter: "Spotify не запущен, заглушать нечего. Sadoyo не записывает громкость и не трогает устройство вывода.",
        accessibilityFooter: "Клавише запоминания рекламы нужно разрешение на специальные возможности. Громкость берётся у самого Spotify: она задаётся через Apple Events, поэтому macOS запрашивает разрешение на автоматизацию Spotify; ничего не записывается, пока вы не разрешите.",
        resetAction: "Забыть всё",
        learnedTitle: "Реклама запомнена"
    )

    static let es = SpotifyAdMuterStrings(
        title: "Silenciador de anuncios de Spotify",
        subtitle: "Baja el volumen de Spotify cuando empieza un anuncio y lo devuelve cuando termina.",
        footer: "Sadoyo pregunta a Spotify aproximadamente una vez por segundo qué suena, y lleva su volumen al silencio en 0,6 s cuando reconoce un anuncio y lo devuelve en 0,8 s cuando termina. El volumen que devuelve es el de Spotify, nunca el del dispositivo, y una lectura de cero nunca lo reemplaza. No se escribe nada mientras el reproductor no es Spotify, ni mientras está en pausa.",
        enable: "Activar el silenciador de anuncios de Spotify",
        thaiRuleTitle: "Tomar el texto tailandés por anuncio",
        thaiRuleFooter: "La regla del original: cualquier carácter tailandés en el nombre, el artista o el álbum de lo que suena se toma por anuncio. Desactívalo si escuchas música en tailandés.",
        knownAdsTitle: "Anuncios que le enseñaste a Sadoyo",
        knownAdsFooter: "Pulsa Control Option Command Shift A mientras suena un anuncio y Sadoyo lo recuerda: la próxima vez que aparezca se silenciará por su nombre. Todos los campos del elemento recordado tienen que coincidir, y un campo vacío coincide con todo.",
        knownAdsAdd: "Recordar lo que suena",
        knownAdsRemove: "Quitar",
        knownAdsEmpty: "Aún no hay nada recordado. Pon un anuncio, pulsa Control Option Command Shift A, y el próximo se queda mudo antes de que lo oigas.",
        knownAdsCount: "Anuncios recordados: %d",
        notRunningFooter: "Apagado. Spotify se queda con el volumen en que lo dejaste, y la tecla de recuerdo no está registrada.",
        runningFooter: "Observando Spotify ahora. Un anuncio reconocido desaparece en 0,6 s y tu volumen vuelve en 0,8 s.",
        unavailableFooter: "Spotify no está abierto, así que no hay nada que silenciar. Sadoyo no escribe ningún volumen y no toca ningún dispositivo de salida.",
        accessibilityFooter: "La tecla que recuerda un anuncio necesita permiso de accesibilidad. El volumen es el propio de Spotify y se ajusta con Apple Events, así que macOS pide permiso de Automatización para Spotify; no se escribe nada hasta que lo permita.",
        resetAction: "Olvidar todo",
        learnedTitle: "Anuncio recordado"
    )

    static let sk = SpotifyAdMuterStrings(
        title: "Stíšenie reklám Spotify",
        subtitle: "Keď reklama začne, stiahne hlasitosť Spotify, a keď skončí, vráti ju.",
        footer: "Sadoyo sa Spotify pýta približnė raz za sekundu, čo hrá, a keď reklamu spozná, odvedie jej hlasitosť do ticha za 0,6 s a po skončení ju vráti za 0,8 s. Vracia sa hlasitosť Spotify, nie zariadenia, a nulové meranie ju nikdy nenahradí. Kým prehrávač nie je Spotify a kým je pozastavený, nezapisuje sa nič.",
        enable: "Zapnúť stíšenie reklám Spotify",
        thaiRuleTitle: "Považovať thajský text za reklamu",
        thaiRuleFooter: "Pôvodné pravidlo: akýkoľvek thajský znak v názve, interpretovi alebo albumi práve hrającej položky sa berie za reklamu. Vypnite to, ak počúvate thajskú hudbu.",
        knownAdsTitle: "Reklamy, ktoré ste Sadoyu ukázali",
        knownAdsFooter: "Počas reklamy stlačte Control Option Command Shift A a Sadoyo si položku zapamätá: nabudúce sa stíši podľa názvu. Každé pole zapamätanej položky sa musí zhodovať a prázdne pole zodpovedá čomukoľvek.",
        knownAdsAdd: "Zapamätať si to, čo hrá",
        knownAdsRemove: "Odobrať",
        knownAdsEmpty: "Ešte nič nie je zapamätané. Spustite reklamu, stlačte Control Option Command Shift A, a ďalšia stíchne skôr, ako ju počujete.",
        knownAdsCount: "Zapamätaných reklám: %d",
        notRunningFooter: "Vypnuté. Spotify zostáva s hlasitosťou, na ktorej ste ho nechali, a klávesa na zapamätanie nie je registrovaná.",
        runningFooter: "Teraz sleduje Spotify. Spoznaná reklama stíchne za 0,6 s a vaša hlasitosť sa vráti za 0,8 s.",
        unavailableFooter: "Spotify nebeží, nie je čo stíšiť. Sadoyo nezapisuje žiadnu hlasitosť a nesiahá na žiadne výstupné zariadenie.",
        accessibilityFooter: "Klávesa na zapamätanie reklamy potrebuje povolenie Zjednodochenej pristupnosti. Hlasitosť je vlastná hlasitosť Spotify a nastavuje sa cez Apple Events, preto macOS pýta povolenie na automatizáciu Spotify; nič sa nezapisuje, kým to nepovolíte.",
        resetAction: "Zabudnúť všetko",
        learnedTitle: "Reklama zapamätaná"
    )

    static let de = SpotifyAdMuterStrings(
        title: "Stummschaltung von Spotify-Werbung",
        subtitle: "Beim Start einer Werbung wird Spotify leiser, beim Ende kommt die Musik zurück.",
        footer: "Sadoyo fragt Spotify etwa einmal pro Sekunde, was gerade spielt, und senkt die Lautstärke erkannter Werbung in 0,6 s auf null, nach dem Ende in 0,8 s wieder zurück. Zurückkommt die Lautstärke von Spotify, nie die des Geräts, und ein Messwert von null ersetzt sie nie. Solange der Player nicht Spotify ist oder pausiert, wird nichts geschrieben.",
        enable: "Stummschaltung von Spotify-Werbung aktivieren",
        thaiRuleTitle: "Thailändischen Text als Werbung ansehen",
        thaiRuleFooter: "Die Regel des Originals: jedes thailändische Zeichen in Name, Interpret oder Album des laufenden Titels gilt als Werbung. Schalten Sie das aus, wenn Sie thailändische Musik hören.",
        knownAdsTitle: "Werbung, die Sie Sadoyo gezeigt haben",
        knownAdsFooter: "Drücken Sie Control Option Command Shift A, während eine Werbung läuft, und Sadoyo merkt sich den Titel: Beim nächsten Erscheinen wird er namentlich stummgeschaltet. Jedes Feld des gemerkten Titels muss passen, ein leeres Feld passt zu allem.",
        knownAdsAdd: "Laufenden Titel merken",
        knownAdsRemove: "Entfernen",
        knownAdsEmpty: "Noch ist nichts gemerkt. Starten Sie eine Werbung, drücken Sie Control Option Command Shift A, und die nächste bleibt stumm, bevor Sie eine Zeile hören.",
        knownAdsCount: "Gemerkte Werbetitel: %d",
        notRunningFooter: "Aus. Spotify behält die Lautstärke, die Sie eingestellt hatten, und die Merktaste ist nicht registriert.",
        runningFooter: "Beobachtet Spotify jetzt. Erkannte Werbung verstummt in 0,6 s, Ihre Lautstärke kommt in 0,8 s zurück.",
        unavailableFooter: "Spotify läuft nicht, es gibt nichts zum Stummschalten. Sadoyo schreibt keine Lautstärke und fasst kein Ausgabegerät an.",
        accessibilityFooter: "Die Taste, die eine Werbung merkt, braucht Bedienungshilfen. Die Lautstärke ist Spotifys eigene Lautstärke, gesetzt über Apple Events, deshalb fragt macOS nach Automation für Spotify; geschrieben wird erst, wenn du es erlaubst.",
        resetAction: "Alles vergessen",
        learnedTitle: "Werbung gemerkt"
    )

    static let fr = SpotifyAdMuterStrings(
        title: "Coupe-publicité Spotify",
        subtitle: "Baisse le son de Spotify au début d’une publicité et le rend à la fin.",
        footer: "Sadoyo demande à Spotify environ une fois par seconde ce qui joue, et mène son volume au silence en 0,6 s quand une publicité est reconnue, puis le rend en 0,8 s quand elle finit. Le volume rendu est celui de Spotify, jamais celui de l’appareil, et une lecture à zéro ne le remplace jamais. Rien n’est écrit tant le lecteur n’est pas Spotify, ni tant qu’il est en pause.",
        enable: "Activer le coupe-publicité Spotify",
        thaiRuleTitle: "Prendre le texte thaï pour une publicité",
        thaiRuleFooter: "La règle d’origine : tout caractère thaï dans le titre, l’artiste ou l’album de l’élément en cours est pris pour une publicité. Désactivez-la si vous écoutez de la musique en thaï.",
        knownAdsTitle: "Publicités apprises à Sadoyo",
        knownAdsFooter: "Appuyez sur Control Option Command Shift A pendant une publicité et Sadoyo retient cet élément : à sa prochaine apparition, il sera coupé par son nom. Chaque champ de l’élément retenu doit correspondre, et un champ vide correspond à tout.",
        knownAdsAdd: "Retenir ce qui joue",
        knownAdsRemove: "Retirer",
        knownAdsEmpty: "Rien n’est retenu pour l’instant. Lancez une publicité, appuyez sur Control Option Command Shift A, et la prochaine se taira avant que vous l’entendiez.",
        knownAdsCount: "Publicités retenues : %d",
        notRunningFooter: "Arrêté. Spotify garde le volume où vous l’avez laissé, et la touche d’apprentissage n’est pas enregistrée.",
        runningFooter: "Surveille Spotify maintenant. Une publicité reconnue disparaît en 0,6 s et votre volume revient en 0,8 s.",
        unavailableFooter: "Spotify n’est pas ouvert, il n’y a rien à couper. Sadoyo n’écrit aucun volume et ne touche aucun périphérique de sortie.",
        accessibilityFooter: "La touche qui retient une publicité a besoin de l’accessibilité. Le volume est le volume propre de Spotify, réglé par Apple Events, macOS demande donc l’autorisation d’automatisation pour Spotify ; rien n’est écrit tant que vous ne l’accordez pas.",
        resetAction: "Tout oublier",
        learnedTitle: "Publicité retenue"
    )

    static let it = SpotifyAdMuterStrings(
        title: "Silenziatore annunci Spotify",
        subtitle: "Abbassa il volume di Spotify quando inizia un annuncio e lo riporta quando finisce.",
        footer: "Sadoyo chiede a Spotify circa una volta al secondo cosa sta suonando, e porta il volume al silenzio in 0,6 s quando riconosce un annuncio e lo riporta in 0,8 s quando finisce. Il volume che torna è quello di Spotify, mai quello del dispositivo, e una lettura a zero non lo sostituisce mai. Mentre il player non è Spotify o è in pausa non viene scritto nulla.",
        enable: "Attiva il silenziatore annunci Spotify",
        thaiRuleTitle: "Tratta il testo thai come annuncio",
        thaiRuleFooter: "La regola dell’originale: qualsiasi carattere thai nel titolo, nell’artista o nell’album dell’elemento in riproduzione è preso per annuncio. Disattivala se ascolti musica in thai.",
        knownAdsTitle: "Annunci che hai insegnato a Sadoyo",
        knownAdsFooter: "Premi Control Option Command Shift A mentre un annuncio è in riproduzione e Sadoyo lo ricorda: alla prossima comparsa verrà silenziato per nome. Ogni campo dell’elemento memorizzato deve corrispondere, e un campo vuoto corrisponde a tutto.",
        knownAdsAdd: "Ricorda ciò che suona",
        knownAdsRemove: "Rimuovi",
        knownAdsEmpty: "Non c’è ancora nulla di memorizzato. Avvia un annuncio, premi Control Option Command Shift A, e il prossimo si zittisce prima che tu lo senta.",
        knownAdsCount: "Annunci memorizzati: %d",
        notRunningFooter: "Spento. Spotify resta al volume in cui l’hai lasciato e il tasto di memorizzazione non è registrato.",
        runningFooter: "Ora osserva Spotify. Un annuncio riconosciuto sparisce in 0,6 s e il tuo volume torna in 0,8 s.",
        unavailableFooter: "Spotify non è aperto, non c’è nulla da silenziare. Sadoyo non scrive alcun volume e non tocca nessun dispositivo di uscita.",
        accessibilityFooter: "Il tasto che memorizza un annuncio ha bisogno dell’accessibilità. Il volume è quello proprio di Spotify, impostato tramite Apple Events, quindi macOS chiede l’autorizzazione di Automazione per Spotify; non viene scritto nulla finché non la concedi.",
        resetAction: "Dimentica tutto",
        learnedTitle: "Annuncio memorizzato"
    )

    static let ja = SpotifyAdMuterStrings(
        title: "Spotify 広告ミュート",
        subtitle: "広告が始まると Spotify の音量を下げ、終わると戻します。",
        footer: "Sadoyo はおよそ 1 秒に 1 回 Spotify に何を再生しているかを尋ね、広告と見なすると 0.6 秒で音量を無音に下げ、終わると 0.8 秒で戻します。戻すのは Spotify 自身の音量で、機器の音量ではありません。ゼロの読み取りは保存した音量に置き換わりません。再生アプリが Spotify でないあいだ、一時停止中のあいだは、何も書き込みません。",
        enable: "Spotify 広告ミュートをオンにする",
        thaiRuleTitle: "タイ語の文字を広告と見なす",
        thaiRuleFooter: "原版が持っていたルールです。再生中の項目の曲名、アーティスト、アルバムにタイの文字が一つでもあれば広告と見なします。タイ語の音楽を聴くならオフにしてください。",
        knownAdsTitle: "Sadoyo に教えた広告",
        knownAdsFooter: "広告が流れているあいだに Control Option Command Shift A を押すと、その項目を記憶します。次に出てきたときは、名前をみてミュートします。記憶した項目は三つの情報がすべて一致する必要があり、空欄はすべてに一致します。",
        knownAdsAdd: "再生中のものを記憶",
        knownAdsRemove: "削除",
        knownAdsEmpty: "まだ何も記憶していません。広告を再生して Control Option Command Shift A を押すと、次は聞こえる前にミュートされます。",
        knownAdsCount: "記憶した広告: %d",
        notRunningFooter: "オフです。Spotify はあなたが置いた音量のまま、記憶キーも登録されていません。",
        runningFooter: "いま Spotify を見ています。認識した広告は 0.6 秒で無音になり、あなたの音量は 0.8 秒で戻ります。",
        unavailableFooter: "Spotify が起動していないので、ミュートするものはありません。Sadoyo は音量を一切書き込まず、出力機器にも触れません。",
        accessibilityFooter: "広告を記憶するキーにはアクセシビリティの許可が必要です。音量は Spotify 自身の音量で、Apple Events によって設定されるため、macOS は Spotify に対するオートメーションの許可を尋ねます。許可するあいだは何も書き込みません。",
        resetAction: "すべて忘れる",
        learnedTitle: "広告を記憶しました"
    )

    static let ko = SpotifyAdMuterStrings(
        title: "Spotify 광고 음소거",
        subtitle: "광고가 시작되면 Spotify 음량을 낮추고, 끝나면 도로 올립니다.",
        footer: "Sadoyo 는 약 1초에 한 번 Spotify 에게 무어를 재생하는지 묰고, 광고로 알아보면 0.6초에 음량을 고요로 내리고 끝나면 0.8초에 되돌립니다. 되돌리는 음량은 Spotify 자단의 음량이지 기기 음량이 아닙니다. 0으로 읽은 값은 저장된 음량을 바꾸지 않습니다. 재생 앱이 Spotify 가 아닌 동안, 그리고 일시 정지 중에는 아무것도 쓰지 않습니다.",
        enable: "Spotify 광고 음소거 켜기",
        thaiRuleTitle: "태국어 문자를 광고로 보기",
        thaiRuleFooter: "원본이 가진 규칙입니다. 재생 중인 항목의 제목, 아티스트, 앨범에 태국 문자가 하나라도 있으면 광고로 봅니다. 태국어 음악을 듣는다면 끄십시오.",
        knownAdsTitle: "Sadoyo 에게 가르친 광고",
        knownAdsFooter: "광고가 나오는 도중 Control Option Command Shift A 를 누르면 그 항목을 기억합니다. 다음에 나타날 때 이름으로 음소거합니다. 기억한 항목은 세 정보가 모두 같아야 하고, 비운 칸은 아무와나 같습니다.",
        knownAdsAdd: "지금 재생 중인 것 기억",
        knownAdsRemove: "제거",
        knownAdsEmpty: "아직 기억한 것이 없습니다. 광고를 틀고 Control Option Command Shift A 를 누르면 다음 광고는 듣기 전에 조용해집니다.",
        knownAdsCount: "기억한 광고: %d",
        notRunningFooter: "꺼짐. Spotify 는 당신이 놓은 음량 그대로이고, 기억 키는 등록되어 있지 않습니다.",
        runningFooter: "지금 Spotify 를 살핍니다. 알아본 광고는 0.6초에 조용해지고, 당신 음량은 0.8초에 돌아옵니다.",
        unavailableFooter: "Spotify 가 열려 있지 않아 음소거할 것이 없습니다. Sadoyo 는 음량을 전혀 쓰지 않고 출력 기기에도 손대지 않습니다.",
        accessibilityFooter: "광고를 기억하는 키는 손슙은 사용 권한이 필요합니다. 음량은 Spotify 자단의 음량이며 Apple Events 로 설정하므로, macOS 는 Spotify 에 대한 자동화 권한을 묹니다. 허용할 때까지 아무것도 쓰지 않습니다.",
        resetAction: "모두 잊기",
        learnedTitle: "광고 기억됨"
    )

    static let uk = SpotifyAdMuterStrings(
        title: "Вимкнення реклами Spotify",
        subtitle: "На початку реклами робить Spotify тихим, наприкінці повертає звук.",
        footer: "Sadoyo запитує Spotify приблизно раз на секунду, що грає, і за 0,6 с переводить гучність розпізнаної реклами в тишу, а за 0,8 с повертає, коли вона закінчується. Повертається гучність самого Spotify, а не пристрою, і показник нуль ніколи її не замінює. Поки програвач не Spotify або на паузі, нічого не записується.",
        enable: "Увімкнути вимкнення реклами Spotify",
        thaiRuleTitle: "Вважати тайський текст рекламою",
        thaiRuleFooter: "Правило оригіналу: будь-який тайський знак у назві, виконавці чи альбомі поточного елемента вважається рекламою. Вимкніть, якщо слухаєте музику тайською.",
        knownAdsTitle: "Реклама, яку ви показали Sadoyo",
        knownAdsFooter: "На тлі реклами натисніть Control Option Command Shift A, і Sadoyo запам’ятає цей елемент: наступного разу він буде заглушений за назвою. Кожне поле запам’ятованого елемента має збігтися, а порожнє поле збігається з чим завгодно.",
        knownAdsAdd: "Запам’ятати поточний",
        knownAdsRemove: "Вилучити",
        knownAdsEmpty: "Поки що нічого не запам’ятано. Увімкніть рекламу, натисніть Control Option Command Shift A, і наступна така сама стихне, перш ніж ви її почуєте.",
        knownAdsCount: "Запам’ятовано реклами: %d",
        notRunningFooter: "Вимкнено. Spotify лишається з тією гучністю, на якій ви його залишили, клавіша запам’ятовування не зареєстрована.",
        runningFooter: "Зараз стежить за Spotify. Розпізнана реклама стихає за 0,6 с, ваша гучність повертається за 0,8 с.",
        unavailableFooter: "Spotify не запущено, заглушати нічого. Sadoyo не записує жодної гучності й не чіпає жодного пристрою виведення.",
        accessibilityFooter: "Клавіші запам’ятовування реклами потрібен дозвіл на спеціальні можливості. Гучність бере́ться у самого Spotify: вона задається через Apple Events, тому macOS питає дозвіл на автоматизацію Spotify; нічого не записується, доки ви не дозволите.",
        resetAction: "Забути все",
        learnedTitle: "Рекламу запам’ятовано"
    )

    static let zhHans = SpotifyAdMuterStrings(
        title: "Spotify 广告静音",
        subtitle: "广告开始时降低 Spotify 音量，结束时恢复。",
        footer: "Sadoyo 大约每秒一次询问 Spotify 在播放什么，认定是广告时用 0.6 秒把它的音量降到无声，结束时用 0.8 秒恢复。恢复的是 Spotify 自己的音量，绝不是输出设备的音量，读到的零永远不会顶替已存的音量。播放器不是 Spotify 时、暂停时，什么都不写。",
        enable: "启用 Spotify 广告静音",
        thaiRuleTitle: "把泰文当作广告",
        thaiRuleFooter: "原版自带的规则：正在播放条目的名称、艺术家或专辑中出现任何泰文字符就被当作广告。如果你听泰语音乐，请关掉。",
        knownAdsTitle: "你教给 Sadoyo 的广告",
        knownAdsFooter: "广告播放时按 Control Option Command Shift A，Sadoyo 就记住这个条目：它下次出现时会按名称静音。记住的条目每个字段都要匹配，留空的字段匹配一切。",
        knownAdsAdd: "记住正在播放的",
        knownAdsRemove: "移除",
        knownAdsEmpty: "尚未记住任何条目。播放一条广告，按 Control Option Command Shift A，下一条在你听到之前就已无声。",
        knownAdsCount: "已记住的广告：%d",
        notRunningFooter: "已关闭。Spotify 保持你离开时的音量，记忆按键也未注册。",
        runningFooter: "正在监视 Spotify。认出的广告在 0.6 秒内消失，你的音量在 0.8 秒内回来。",
        unavailableFooter: "Spotify 没有运行，没有可静音的东西。Sadoyo 不写任何音量，也不动任何输出设备。",
        accessibilityFooter: "记住广告的按键需要辅助功能权限。音量是 Spotify 自己的音量，通过 Apple Events 设置，所以 macOS 会请求自动化 Spotify 的权限；在你允许之前什么都不写。",
        resetAction: "全部忘记",
        learnedTitle: "已记住广告"
    )

    static let zhTW = SpotifyAdMuterStrings(
        title: "Spotify 廣告靜音",
        subtitle: "廣告開始時降低 Spotify 音量，結束時還原。",
        footer: "Sadoyo 大約每秒一次問尋 Spotify 正在播放什麼，認定是廣告時用 0.6 秒把它的音量降到無聲，結束時用 0.8 秒恢復。恢復的是 Spotify 自己的音量，絕不是輸出裝置的音量，讀到的零永遠不會取代已存的音量。播放器不是 Spotify 時、暫停時，什麼都不寫。",
        enable: "啟用 Spotify 廣告靜音",
        thaiRuleTitle: "把泰文當成廣告",
        thaiRuleFooter: "原版自帶的規則：正在播放項目的名稱、藝人或者專輯中出現任何泰文字元就被當成廣告。若你聽泰語音樂，請關閉。",
        knownAdsTitle: "你教給 Sadoyo 的廣告",
        knownAdsFooter: "廣告播放時按 Control Option Command Shift A，Sadoyo 就會記住這個項目：它下次出現時會依名稱靜音。記住的項目每個欄位都要相符，留空的欄位相符一切。",
        knownAdsAdd: "記住正在播放的",
        knownAdsRemove: "移除",
        knownAdsEmpty: "尚未記住任何項目。播放一則廣告，按 Control Option Command Shift A，下一則在你聽到之前就已無聲。",
        knownAdsCount: "已記住的廣告：%d",
        notRunningFooter: "已關閉。Spotify 維持你離開時的音量，記憶按鍵也未註冊。",
        runningFooter: "正在監看 Spotify。認出的廣告在 0.6 秒內無聲，你的音量在 0.8 秒內回來。",
        unavailableFooter: "Spotify 沒有執行，沒有可靜音的東西。Sadoyo 不寫入任何音量，也不動任何輸出裝置。",
        accessibilityFooter: "記住廣告的按鍵需要輔助使用權限。音量是 Spotify 自己的音量，透過 Apple Events 設定，所以 macOS 會請求自動化 Spotify 的權限；在你允許之前什麼都不寫。",
        resetAction: "全部忘記",
        learnedTitle: "已記住廣告"
    )

    static let zhHK = SpotifyAdMuterStrings(
        title: "Spotify 廣告靜音",
        subtitle: "廣告開始時降低 Spotify 音量，完結時還原。",
        footer: "Sadoyo 大概每秒一次問 Spotify 播緊乜，當係廣告就用 0.6 秒將佢嘅音量降到無聲，完結時用 0.8 秒恢復。恢復嘅係 Spotify 自己嘅音量，絕唔係輸出裝置嘅音量，讀到零永遠唔會頂替已經儲存嘅音量。播放器唔係 Spotify 時、暫停時，乜都唔寫。",
        enable: "啟用 Spotify 廣告靜音",
        thaiRuleTitle: "將泰文當做廣告",
        thaiRuleFooter: "原版自帶嘅規則：播緊嘅項目嘅名稱、藝人或者專輯出現任何泰文字元就當做廣告。如果你聽泰語音樂，請熄咗佢。",
        knownAdsTitle: "你教畀 Sadoyo 嘅廣告",
        knownAdsFooter: "廣告播緊時撳 Control Option Command Shift A，Sadoyo 會記住呢個項目：下次佢出現會按名稱靜音。記住嘅項目每個欄位都要匹配，留空嘅欄位匹配一切。",
        knownAdsAdd: "記住而家播緊嘅",
        knownAdsRemove: "移除",
        knownAdsEmpty: "未記住任何項目。播一則廣告，撳 Control Option Command Shift A，下一則喺你聽到之前已經無聲。",
        knownAdsCount: "已記住嘅廣告：%d",
        notRunningFooter: "熄咗。Spotify 保持你離開時嘅音量，記憶按鍵都冇註冊。",
        runningFooter: "而家監緊 Spotify。認出嘅廣告喺 0.6 秒內無聲，你嘅音量喺 0.8 秒內返嚟。",
        unavailableFooter: "Spotify 冇開，冇嘢可以靜音。Sadoyo 唔會寫任何音量，都唔會郁任何輸出裝置。",
        accessibilityFooter: "記住廣告嘅按鍵需要輔助使用權限。音量係 Spotify 自己嘅音量，靠 Apple Events 設定，所以 macOS 會問自動化 Spotify 嘅權限；你未準許之前乜都唔寫。",
        resetAction: "全部忘記",
        learnedTitle: "已記住廣告"
    )
}
