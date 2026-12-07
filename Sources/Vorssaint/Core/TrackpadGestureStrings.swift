// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// Copy for the trackpad gesture page.
struct TrackpadGestureStrings {
    let section: String
    let enable: String
    let footer: String
    let middleClick: String
    let middleClickCaption: String
    let closeWindow: String
    let quitApp: String
    let threeFingerDoubleTap: String
    let threeFingerDoubleTapCaption: String
    let fourFingerDoubleTap: String
    let fourFingerDoubleTapCaption: String
    let shortcutLabel: String
    let shortcutUnset: String
    let shortcutCaption: String
    let singleTapYields: String
    let noTouchDevice: String
    let accessibilityPrompt: String
    let openAccessibility: String
    let retry: String
}

extension FeatureStrings {
    static func trackpadGestures(_ language: AppLanguage) -> TrackpadGestureStrings {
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

extension TrackpadGestureStrings {
    static let enUS = TrackpadGestureStrings(
        section: "Trackpad Gestures",
        enable: "Enable Trackpad Gestures",
        footer: "The gestures are read from one place, so they never compete, and you switch each one on yourself. The first three are macOS’s own: System Settings decides under Trackpad when a double tap and when a circle are reported, and Vorssaint answers what the system recognized. The three- and four-finger double taps count the fingers themselves, because macOS reports no gesture of its own that counts them. Needs Accessibility permission.",
        middleClick: "Two-finger double tap middle-clicks",
        middleClickCaption: "A middle click where the pointer is, near the screen edges too. In a code editor the same gesture clicks and opens the definition, because there a middle click pastes.",
        closeWindow: "Clockwise circle closes the window",
        quitApp: "Counterclockwise circle quits the app",
        threeFingerDoubleTap: "Three-finger double tap sends a shortcut",
        threeFingerDoubleTapCaption: "Two quick taps with three fingers, kept still. A swipe, a pinch or a long rest is not a tap. While this is on, a single three-finger tap stops middle-clicking, because every double tap begins with one.",
        fourFingerDoubleTap: "Four-finger double tap sends a shortcut",
        fourFingerDoubleTapCaption: "Two quick taps with four fingers, kept still. Four-finger swipes stay macOS’s own, and a single four-finger tap stops opening the radial menu while this is on.",
        shortcutLabel: "Shortcut to send",
        shortcutUnset: "Record a shortcut",
        shortcutCaption: "When the gesture fires, the keys are typed into the app in front exactly as if you pressed them. Nothing is taken over: the combination stays the app’s own key.",
        singleTapYields: "A single tap with this many fingers is left to the double tap while it is on.",
        noTouchDevice: "No touch device was found, so the finger-count double taps cannot read the trackpad.",
        accessibilityPrompt: "Trackpad gestures need Accessibility permission to read the gesture stream.",
        openAccessibility: "Open Accessibility settings",
        retry: "Check again"
    )

    static let ptBR = TrackpadGestureStrings(
        section: "Gestos do Trackpad",
        enable: "Ativar os gestos do trackpad",
        footer: "Os gestos são lidos num só lugar, por isso não competem entre si, e cada um é ligado por você. Os três primeiros são do próprio macOS: os Ajustes do Sistema decidem, em Trackpad, quando informar um toque duplo e quando informar um círculo, e o Vorssaint responde ao que o sistema reconheceu. Os toques duplos com três e quatro dedos contam os dedos sozinhos, porque o macOS não informa nenhum gesto seu que os conte. Requer a permissão de Acessibilidade.",
        middleClick: "Toque duplo com dois dedos: clique do meio",
        middleClickCaption: "Um clique do meio onde o cursor está, perto das bordas da tela também. Num editor de código o mesmo gesto clica e abre a definição, pois lá o clique do meio cola.",
        closeWindow: "Círculo horário fecha a janela",
        quitApp: "Círculo anti-horário encerra o app",
        threeFingerDoubleTap: "Toque duplo com três dedos: envia um atalho",
        threeFingerDoubleTapCaption: "Dois toques rápidos com três dedos, sem sair do lugar. Um arrastar, um pinça ou um repouso longo não são toque. Com isto ligado, um toque único com três dedos deixa de clicar com o botão do meio, porque todo toque duplo começa com um toque único.",
        fourFingerDoubleTap: "Toque duplo com quatro dedos: envia um atalho",
        fourFingerDoubleTapCaption: "Dois toques rápidos com quatro dedos, sem sair do lugar. Os arrastar com quatro dedos continuam sendo do macOS, e um toque único com quatro dedos deixa de abrir o menu radial enquanto isto está ligado.",
        shortcutLabel: "Atalho a enviar",
        shortcutUnset: "Registrar um atalho",
        shortcutCaption: "Quando o gesto dispara, as teclas são digitadas no app à frente exatamente como se você as pressionasse. Nada é tomado: a combinação continua sendo a tecla do próprio app.",
        singleTapYields: "O toque único com essa quantidade de dedos fica com o toque duplo enquanto ele está ligado.",
        noTouchDevice: "Nenhum dispositivo de toque foi encontrado, então os toques duplos por número de dedos não conseguem ler o trackpad.",
        accessibilityPrompt: "Os gestos do trackpad precisam da permissão de Acessibilidade para ler o fluxo de gestos.",
        openAccessibility: "Abrir os ajustes de Acessibilidade",
        retry: "Verificar de novo"
    )

    static let tr = TrackpadGestureStrings(
        section: "Trackpad Hareketleri",
        enable: "Trackpad hareketlerini etkinleştir",
        footer: "Hareketler tek yerden okunur, bu yüzden birbirini engellemez ve her birini siz açarsınız. İlk üçü macOS’un kendisine aittir: Sistem Ayarları, Trackpad altında çift dokunuşun ve dairenin ne zaman bildirileceğine karar verir, Vorssaint de sistemin tanıdıklarına yanıt verir. Üç ve dört parmaklı çift dokunuşlar parmakları kendisi sayar, çünkü macOS parmakları sayan kendi hareketini bildirmez. Erişilebilirlik izni gerektirir.",
        middleClick: "İki parmakla çift dokunuş orta tuşa basar",
        middleClickCaption: "İmlecin olduğu yerde orta tuş tıklaması, ekran kenarlarında da. Bir kod düzenleyicide aynı hareket tıklar ve tanıma atlar, çünkü orada orta tuş yapıştırır.",
        closeWindow: "Saat yönünde daire pencereyi kapatır",
        quitApp: "Saat yönünün tersi uygulamayı kapatır",
        threeFingerDoubleTap: "Üç parmakla çift dokunuş bir kısayol gönderir",
        threeFingerDoubleTapCaption: "Üç parmakla, yerinden oynatmadan iki hızlı dokunuş. Kaydırma, sıkıştırma ya da uzun bekleme dokunuş sayılmaz. Bu açıkken tek üç parmaklı dokunuş orta tuşa basmayı bırakır, çünkü her çift dokunuş tek dokunuşla başlar.",
        fourFingerDoubleTap: "Dört parmakla çift dokunuş bir kısayol gönderir",
        fourFingerDoubleTapCaption: "Dört parmakla, yerinden oynatmadan iki hızlı dokunuş. Dört parmaklı kaydırmalar macOS’un kendisinde kalır; bu açıkken tek dört parmaklı dokunuş radyal menüyü açmayı bırakır.",
        shortcutLabel: "Gönderilecek kısayol",
        shortcutUnset: "Bir kısayol kaydedin",
        shortcutCaption: "Hareket çalıştığında tuşlar, kendi basmışınız gibi öndeki uygulamaya yazılır. Hiçbir şey devralınmaz: kombinasyon uygulamanın kendi tuşu olarak kalır.",
        singleTapYields: "Bu sayıda parmakla tek dokunuş, çift dokunuş açıkken ona bırakılır.",
        noTouchDevice: "Dokunma cihazı bulunamadı, bu yüzden parmak sayısına göre çift dokunuşlar trackpad’i okuyamıyor.",
        accessibilityPrompt: "Trackpad hareketleri, hareket akışını okumak için Erişilebilirlik izni ister.",
        openAccessibility: "Erişilebilirlik ayarlarını aç",
        retry: "Yeniden denetle"
    )

    static let ru = TrackpadGestureStrings(
        section: "Жесты трекпада",
        enable: "Включить жесты трекпада",
        footer: "Все жесты читаются в одном месте, поэтому не мешают друг другу, и каждый включаете вы сами. Первые три это жесты самой macOS: системные настройки в разделе «Трекпад» решают, когда сообщать о двойном касании и о круге, а Vorssaint отвечает на распознанное системой. Двойные касания тремя и четырьмя пальцами считают пальцы сами, потому что macOS не сообщает о жесте, который их считает. Требуется разрешение на специальные возможности.",
        middleClick: "Двойное касание двумя пальцами: средняя кнопка",
        middleClickCaption: "Средняя кнопка там, где курсор, в том числе у краёв экрана. В редакторе кода тот же жест нажимает и открывает определение, потому что там средняя кнопка вставляет.",
        closeWindow: "Круг по часовой стрелке закрывает окно",
        quitApp: "Круг против часовой стрелки завершает приложение",
        threeFingerDoubleTap: "Двойное касание тремя пальцами отправляет сочетание",
        threeFingerDoubleTapCaption: "Два быстрых касания тремя пальцами, без сдвига. Свайп, щипок или долгое удержание не считаются касанием. Пока это включено, одиночное касание тремя пальцами перестаёт нажимать среднюю кнопку, потому что любое двойное касание начинается с одиночного.",
        fourFingerDoubleTap: "Двойное касание четырьмя пальцами отправляет сочетание",
        fourFingerDoubleTapCaption: "Два быстрых касания четырьмя пальцами, без сдвига. Свайпы четырьмя пальцами остаются за macOS, а одиночное касание четырьмя пальцами перестаёт открывать радиальное меню, пока это включено.",
        shortcutLabel: "Отправляемое сочетание",
        shortcutUnset: "Записать сочетание",
        shortcutCaption: "Когда жест срабатывает, клавиши печатаются в переднем приложении ровно так, как если бы вы нажали их сами. Ничего не перехватывается: сочетание остаётся клавишей самого приложения.",
        singleTapYields: "Одиночное касание с таким числом пальцев отдаётся двойному, пока оно включено.",
        noTouchDevice: "Сенсорное устройство не найдено, поэтому двойные касания по числу пальцев не могут читать трекпад.",
        accessibilityPrompt: "Жестам трекпада нужно разрешение на специальные возможности, чтобы читать поток жестов.",
        openAccessibility: "Открыть настройки специальных возможностей",
        retry: "Проверить снова"
    )

    static let es = TrackpadGestureStrings(
        section: "Gestos del trackpad",
        enable: "Activar los gestos del trackpad",
        footer: "Los gestos se leen en un solo sitio, así que no se estorban, y cada uno lo activas tú. Los tres primeros son de macOS: los Ajustes del Sistema deciden, en Trackpad, cuándo se informa de un doble toque y cuándo de un círculo, y Vorssaint responde a lo que el sistema reconoce. Los dobles toques con tres y cuatro dedos cuentan los dedos por su cuenta, porque macOS no informa ningún gesto suyo que los cuente. Necesita permiso de accesibilidad.",
        middleClick: "Doble toque con dos dedos: botón central",
        middleClickCaption: "Un botón central donde está el puntero, también junto a los bordes. En un editor de código el mismo gesto hace clic y abre la definición, porque allí el botón central pega.",
        closeWindow: "El círculo horario cierra la ventana",
        quitApp: "El círculo antihorario cierra la app",
        threeFingerDoubleTap: "El doble toque con tres dedos envía un atajo",
        threeFingerDoubleTapCaption: "Dos toques rápidos con tres dedos, sin moverlos. Un deslizamiento, un pellizco o un reposo largo no son un toque. Mientras esto está activo, un toque simple con tres dedos deja de pulsar el botón central, porque todo doble toque empieza con uno.",
        fourFingerDoubleTap: "El doble toque con cuatro dedos envía un atajo",
        fourFingerDoubleTapCaption: "Dos toques rápidos con cuatro dedos, sin moverlos. Los deslizamientos con cuatro dedos siguen siendo de macOS, y un toque simple con cuatro dedos deja de abrir el menú radial mientras esto está activo.",
        shortcutLabel: "Atajo que se envía",
        shortcutUnset: "Grabar un atajo",
        shortcutCaption: "Cuando el gesto se activa, las teclas se escriben en la app de delante exactamente como si las pulsaras. No se toma nada: la combinación sigue siendo la tecla de la propia app.",
        singleTapYields: "El toque simple con esos dedos se deja al doble toque mientras esté activo.",
        noTouchDevice: "No se encontró ningún dispositivo táctil, así que los dobles toques por número de dedos no pueden leer el trackpad.",
        accessibilityPrompt: "Los gestos del trackpad necesitan permiso de accesibilidad para leer el flujo de gestos.",
        openAccessibility: "Abrir ajustes de accesibilidad",
        retry: "Volver a comprobar"
    )

    static let sk = TrackpadGestureStrings(
        section: "Gestá touchpadu",
        enable: "Zapnúť gestá touchpadu",
        footer: "Všetky gestá sa čítajú na jednom mieste, preto sa navzájom neobmedzujú, a každé si zapnete sami. Prvé tri sú gestá samotnej macOS: Nastavenia systému rozhodujú v časti Trackpad, kedy sa nahlási dvojdotyk a kedy kruh, a Vorssaint odpovedá na to, čo systém spoznal. Dvojdotyky tromi a štyrmi prstami počítajú prsty samy, lebo macOS nehlási žiadne svoje gesto, ktoré by ich počítalo. Vyžaduje povolenie Zjednodochenej pristupnosti.",
        middleClick: "Dvojdotyk dvoma prstami: prostredné tlačidlo",
        middleClickCaption: "Prostredné tlačidlo tam, kde je kurzor, aj pri okrajoch obrazovky. V editori kódu ten istý gest klikne a otvorí definíciu, lebo tam prostredné tlačidlo vkladá.",
        closeWindow: "Kruh v smere hodinových ručičiek zavrie okno",
        quitApp: "Kruh proti smeru hodinových ručičiek ukončí aplikáciu",
        threeFingerDoubleTap: "Dvojdotyk tromi prstami pošle skratku",
        threeFingerDoubleTapCaption: "Dva rýchle dotky tromi prstami, bez pohybu. Potiahnutie, zovretie ani dlhé polozenie nie sú dotyk. Zatiaľ čo je toto zapnuté, jeden dotyk tromi prstami prestáva stláčať prostredné tlačidlo, lebo každý dvojdotyk sa začína jedným dotykom.",
        fourFingerDoubleTap: "Dvojdotyk štyrmi prstami pošle skratku",
        fourFingerDoubleTapCaption: "Dva rýchle dotky štyrmi prstami, bez pohybu. Potiahnutia štyrmi prstami zostávajú gestá macOS a jeden dotyk štyrmi prstami prestáva otvárať radiálne menu, kým je toto zapnuté.",
        shortcutLabel: "Skratka, ktorá sa pošle",
        shortcutUnset: "Nahrať skratku",
        shortcutCaption: "Keď sa gesto spustí, klávesy sa napíšu do aplikácie v popredí presne, ako keby ste ich stlačili. Nič sa nepreberá: kombinácia ostáva klávesom samotnej aplikácie.",
        singleTapYields: "Jeden dotyk s týmto počtom prstov je počas zapnutého dvojdotyku ponechaný jemu.",
        noTouchDevice: "Nenašlo sa žiadne dotykové zariadenie, dvojdotyky podľa počtu prstov preto nevedia čítať touchpad.",
        accessibilityPrompt: "Gestá touchpadu potrebujú povolenie Zjednodochenej pristupnosti, aby prečítali prúd gest.",
        openAccessibility: "Otvoriť nastavenia pristupnosti",
        retry: "Skontrolovať znova"
    )

    static let de = TrackpadGestureStrings(
        section: "Trackpad-Gesten",
        enable: "Trackpad-Gesten aktivieren",
        footer: "Alle Gesten lesen an ein und derselben Stelle, darum behindern sie einander nicht, und jede einzelne schalten Sie selbst ein. Die ersten drei sind Gesten von macOS: die Systemeinstellungen entscheiden unter Trackpad, wann ein Doppeltipp und wann ein Kreis gemeldet werden, und Vorssaint antwortet auf das, was das System erkennt. Die Doppeltipps mit drei und vier Fingern zählen die Finger selbst, weil macOS keine eigene Geste meldet, die sie zählt. Erfordert Bedienungshilfen.",
        middleClick: "Zwei-Finger-Doppeltipp: mittlere Taste",
        middleClickCaption: "Ein Klick mit der mittleren Taste dort, wo der Zeiger steht, auch nahe am Bildschirmrand. Im Code-Editor klickt dieselbe Geste und springt zur Definition, weil die mittlere Taste dort einfügt.",
        closeWindow: "Kreis im Uhrzeigersinn schließt das Fenster",
        quitApp: "Kreis gegen den Uhrzeigersinn beendet die App",
        threeFingerDoubleTap: "Doppeltipp mit drei Fingern sendet eine Tastenkombination",
        threeFingerDoubleTapCaption: "Zwei schnelle Tipps mit drei Fingern, ohne sie zu bewegen. Ein Wisch, eine Klemme oder ein langes Ruhen ist kein Tipp. Solange dies an ist, hört ein einzelner Tipp mit drei Fingern auf, die mittlere Taste zu drücken, denn jeder Doppeltipp beginnt mit einem einzelnen.",
        fourFingerDoubleTap: "Doppeltipp mit vier Fingern sendet eine Tastenkombination",
        fourFingerDoubleTapCaption: "Zwei schnelle Tipps mit vier Fingern, ohne sie zu bewegen. Wischgesten mit vier Fingern bleiben Sache von macOS, und ein einzelner Tipp mit vier Fingern öffnet das radiale Menü nicht mehr, solange dies an ist.",
        shortcutLabel: "Zu sendende Kombination",
        shortcutUnset: "Kombination aufnehmen",
        shortcutCaption: "Wenn die Geste auslöst, werden die Tasten genau so in die vordere App geschrieben, als hätten Sie sie selbst gedrückt. Nichts wird übernommen: die Kombination bleibt die Taste der App selbst.",
        singleTapYields: "Ein einzelner Tipp mit so vielen Fingern bleibt dem Doppeltipp überlassen, solange er an ist.",
        noTouchDevice: "Es wurde kein Berührungsgerät gefunden, darum können die Doppeltipps nach Fingerzahl das Trackpad nicht lesen.",
        accessibilityPrompt: "Trackpad-Gesten brauchen Bedienungshilfen, um den Gestenstrom zu lesen.",
        openAccessibility: "Bedienungshilfen öffnen",
        retry: "Erneut prüfen"
    )

    static let fr = TrackpadGestureStrings(
        section: "Gestes du trackpad",
        enable: "Activer les gestes du trackpad",
        footer: "Les gestes sont lus au même endroit, ils ne se gênent donc jamais, et chacun s’active séparément. Les trois premiers sont les gestes de macOS : les Réglages système décident, dans Trackpad, quand signaler un double appui et quand signaler un cercle, et Vorssaint répond à ce que le système reconnaît. Les doubles appuis à trois et quatre doigts comptent les doigts eux-mêmes, car macOS ne signale aucun geste à lui qui les compte. Nécessite l’accessibilité.",
        middleClick: "Double appui à deux doigts : clic du milieu",
        middleClickCaption: "Un clic du milieu là où est le pointeur, même près du bord de l’écran. Dans un éditeur de code, le même geste clique et ouvre la définition, car là le clic du milieu colle.",
        closeWindow: "Le cercle horaire ferme la fenêtre",
        quitApp: "Le cercle anti-horaire quitte l’app",
        threeFingerDoubleTap: "Double appui à trois doigts : envoie un raccourci",
        threeFingerDoubleTapCaption: "Deux appuis rapides à trois doigts, sans bouger. Un balayage, un pincement ou un long repos n’est pas un appui. Pendant que ceci est activé, un appui unique à trois doigts cesse de produire un clic du milieu, car tout double appui commence par un appui unique.",
        fourFingerDoubleTap: "Double appui à quatre doigts : envoie un raccourci",
        fourFingerDoubleTapCaption: "Deux appuis rapides à quatre doigts, sans bouger. Les balayages à quatre doigts restent ceux de macOS, et un appui unique à quatre doigts cesse d’ouvrir le menu radial pendant que ceci est activé.",
        shortcutLabel: "Raccourci à envoyer",
        shortcutUnset: "Enregistrer un raccourci",
        shortcutCaption: "Quand le geste se déclenche, les touches sont tapées dans l’app au premier plan exactement comme si vous les pressiez. Rien n’est repris : la combinaison reste la touche de l’app elle-même.",
        singleTapYields: "Un appui unique avec ce nombre de doigts est laissé au double appui pendant qu’il est activé.",
        noTouchDevice: "Aucun appareil tactile trouvé, les doubles appuis par nombre de doigts ne peuvent donc pas lire le trackpad.",
        accessibilityPrompt: "Les gestes du trackpad ont besoin de l’accessibilité pour lire le flux de gestes.",
        openAccessibility: "Ouvrir les réglages d’accessibilité",
        retry: "Vérifier à nouveau"
    )

    static let it = TrackpadGestureStrings(
        section: "Gesti del trackpad",
        enable: "Attiva i gesti del trackpad",
        footer: "I gesti sono letti nello stesso punto, così non si disturbano a vicenda, e ognuno lo attivi tu. I primi tre sono gesti di macOS: le Impostazioni di Sistema decidono, in Trackpad, quando segnalare un doppio tocco e quando un cerchio, e Vorssaint risponde a ciò che il sistema riconosce. I doppi tocchi a tre e quattro dita contano le dita da soli, perché macOS non segnala alcun gesto proprio che le conti. Richiede l’accessibilità.",
        middleClick: "Doppio tocco a due dita: tasto centrale",
        middleClickCaption: "Un clic del tasto centrale dove si trova il puntatore, anche vicino ai bordi. In un editor di codice lo stesso gesto fa clic e apre la definizione, perché lì il tasto centrale incolla.",
        closeWindow: "Il cerchio in senso orario chiude la finestra",
        quitApp: "Il cerchio in senso antiorario chiude l’app",
        threeFingerDoubleTap: "Doppio tocco a tre dita invia una scorciatoia",
        threeFingerDoubleTapCaption: "Due tocchi rapidi con tre dita, senza muoverle. Uno scivolamento, un pizzico o un riposo lungo non sono un tocco. Mentre questa opzione è attiva, un tocco singolo con tre dita smette di premere il tasto centrale, perché ogni doppio tocco comincia con un tocco singolo.",
        fourFingerDoubleTap: "Doppio tocco a quattro dita invia una scorciatoia",
        fourFingerDoubleTapCaption: "Due tocchi rapidi con quattro dita, senza muoverle. Gli scivolamenti a quattro dita restano di macOS e un tocco singolo con quattro dita smette di aprire il menu radiale mentre questa opzione è attiva.",
        shortcutLabel: "Scorciatoia da inviare",
        shortcutUnset: "Registra una scorciatoia",
        shortcutCaption: "Quando il gesto scatta, i tasti vengono digitati nell’app in primo piano esattamente come se li premessi tu. Nulla viene rilevato: la combinazione resta il tasto dell’app stessa.",
        singleTapYields: "Il tocco singolo con questo numero di dita resta al doppio tocco finché è attivo.",
        noTouchDevice: "Nessun dispositivo tattile trovato, quindi i doppi tocchi per numero di dita non possono leggere il trackpad.",
        accessibilityPrompt: "I gesti del trackpad hanno bisogno dell’accessibilità per leggere il flusso dei gesti.",
        openAccessibility: "Apri le impostazioni di accessibilità",
        retry: "Controlla di nuovo"
    )

    static let ja = TrackpadGestureStrings(
        section: "トラックパッドのジェスチャ",
        enable: "トラックパッドのジェスチャを有効にする",
        footer: "ジェスチャは同じ一か所で読み取るので、互いにじゃませず、それぞれ個別にオンにできます。三つまでは macOS 自身のもの。システム設定のトラックパッドで、ダブルタップと円をいつ報告するかが決まり、Vorssaint はシステムが認識した中に答えます。三本指と四本指のダブルタップは指の本数自身を数えます。数えるジェスチャを macOS が報告しないからです。アクセシビリティの許可が必要です。",
        middleClick: "二本の指のダブルタップで中クリック",
        middleClickCaption: "ポインターのいる場所で中クリック、画面のふちの近くでも同じ。コードエディターでは同じジェスチャがクリックして定義を開きます。中クリックが貼り付けになるからです。",
        closeWindow: "時計回りの円でウインドウを閉じる",
        quitApp: "反時計回りの円でアプリを終了する",
        threeFingerDoubleTap: "三本指のダブルタップでショートカットを送る",
        threeFingerDoubleTapCaption: "三本指で素早く二度、動かずにタップします。払い、ピンチ、長い放置はタップではありません。これをオンにしている間、三本指の単独タップは中クリックをやめます。ダブルタップは毎回単独タップから始まるからです。",
        fourFingerDoubleTap: "四本指のダブルタップでショートカットを送る",
        fourFingerDoubleTapCaption: "四本指で素早く二度、動かずにタップします。四本指の払いは macOS 自身のまま、四本指の単独タップはこれをオンにしている間ラジアルメニューを開きません。",
        shortcutLabel: "送るショートカット",
        shortcutUnset: "ショートカットを記録",
        shortcutCaption: "ジェスチャが発火すると、自分で押したのと同じように最前面のアプリにキーが入力されます。何も奪いません。組み合わせはアプリ自身のキーのままです。",
        singleTapYields: "同じ本数の単独タップは、ダブルタップがオンの間はダブルタップに譲られます。",
        noTouchDevice: "タッチデバイスが見つからないため、指の本数によるダブルタップはトラックパッドを読み取れません。",
        accessibilityPrompt: "トラックパッドのジェスチャは、ジェスチャの列を読み取るためにアクセシビリティの許可を必要とします。",
        openAccessibility: "アクセシビリティの設定を開く",
        retry: "もう一度確認する"
    )

    static let ko = TrackpadGestureStrings(
        section: "트랙패드 제스처",
        enable: "트랙패드 제스처 켜기",
        footer: "제스처가 한 곳에서 읽히니 서로 앞지를 일이 없고, 각각 따로 켤 수 있습니다. 세 개까지는 macOS 자신의 것입니다. 시스템 설정의 트랙패드에서 두 번 치기와 원을 언제 보고할지 정하고, Vorssaint 은 시스템이 알아본 것에 답합니다. 세 손가락과 네 손가락 두 번 치기는 손가락 수를 스스로 셉니다. macOS 가 그 수를 세는 제스처를 보고하지 않기 때문입니다. 손쉬운 사용 권한이 필요합니다.",
        middleClick: "두 손가락 두 번 치기로 가운데 클릭",
        middleClickCaption: "포인터가 있는 자리에서 가운데 클릭, 화면 가장자리 근처에서도 같습니다. 코드 편집기에서는 같은 제스처가 클릭 후 정의로 이동합니다. 거기서 가운데 클릭은 붙여넣기이기 때문입니다.",
        closeWindow: "시계 방향 원으로 창 닫기",
        quitApp: "반시계 방향 원으로 앱 끝내기",
        threeFingerDoubleTap: "세 손가락 두 번 치기로 단축키 보내기",
        threeFingerDoubleTapCaption: "세 손가락으로 움직이지 않고 빠르게 두 번 칩니다. 쓸어넘기기, 집기, 오래 얹어 두기는 치기가 아닙니다. 이 기능을 켜 두는 동안 세 손가락 한 번 치기는 가운데 클릭을 하지 않습니다. 두 번 치기는 언제나 한 번 치기로 시작하기 때문입니다.",
        fourFingerDoubleTap: "네 손가락 두 번 치기로 단축키 보내기",
        fourFingerDoubleTapCaption: "네 손가락으로 움직이지 않고 빠르게 두 번 칩니다. 네 손가락 쓸어넘기기는 macOS 자신의 것으로 남고, 네 손가락 한 번 치기는 이 기능을 켜 두는 동안 방사형 메뉴를 열지 않습니다.",
        shortcutLabel: "보낼 단축키",
        shortcutUnset: "단축키 기록",
        shortcutCaption: "제스처가 실행되면 직접 눌렀을 때와 똑같이 앞의 앱에 키가 입력됩니다. 아무것도 빼앗지 않습니다. 조합은 그 앱 자신의 키로 남습니다.",
        singleTapYields: "같은 손가락 수의 한 번 치기는 두 번 치기가 켜진 동안 그에게 양보됩니다.",
        noTouchDevice: "터치 기기를 찾지 못해 손가락 수 기준 두 번 치기는 트랙패드를 읽을 수 없습니다.",
        accessibilityPrompt: "트랙패드 제스처는 제스처 흐름을 읽으려면 손쉬운 사용 권한이 필요합니다.",
        openAccessibility: "손쉬운 사용 설정 열기",
        retry: "다시 확인"
    )

    static let uk = TrackpadGestureStrings(
        section: "Жести трекпада",
        enable: "Увімкнути жести трекпада",
        footer: "Усі жести читаються в одному місці, тому не заважають одне одному, і кожен вмикаєте ви самі. Перші три це жести самої macOS: системні параметри в розділі «Трекпад» вирішують, коли повідомляти про подвійний дотик і про коло, а Vorssaint відповідає на розпізнане системою. Подвійні дотики трьома й чотирма пальцями рахують пальці самі, бо macOS не повідомляє про жест, який їх рахує. Потрібен дозвіл на спеціальні можливості.",
        middleClick: "Подвійний дотик двома пальцями: середня кнопка",
        middleClickCaption: "Середня кнопка там, де курсор, зокрема біля країв екрана. У редакторі коду той самий жест натискає й відкриває визначення, бо там середня кнопка вставляє.",
        closeWindow: "Коло за годинниковою стрілкою закриває вікно",
        quitApp: "Коло проти стрілки завершує застосунок",
        threeFingerDoubleTap: "Подвійний дотик трьома пальцями надсилає комбінацію",
        threeFingerDoubleTapCaption: "Два швидких дотики трьома пальцями, без зсуву. Светчип, щипок чи тривале утримання не є дотиком. Поки це ввімкнено, одиночний дотик трьома пальцями перестає натискати середню кнопку, бо будь-який подвійний дотик починається з одиночного.",
        fourFingerDoubleTap: "Подвійний дотик чотирма пальцями надсилає комбінацію",
        fourFingerDoubleTapCaption: "Два швидких дотики чотирма пальцями, без зсуву. Светчипи чотирма пальцями залишаються за macOS, а одиночний дотик чотирма пальцями перестає відкривати радіальне меню, поки це ввімкнено.",
        shortcutLabel: "Комбінація для надсилання",
        shortcutUnset: "Записати комбінацію",
        shortcutCaption: "Коли жест спрацьовує, клавіші вводяться в програмі на передньому плані ровно так, ніби ви натиснули їх самі. Ніщо не перехоплюється: комбінація лишається клавішею самої програми.",
        singleTapYields: "Одиночний дотик з такою кількістю пальців віддається подвійному, поки воно ввімкнено.",
        noTouchDevice: "Сенсорний пристрій не знайдено, тому подвійні дотики за кількістю пальців не можуть читати трекпад.",
        accessibilityPrompt: "Жестам трекпада потрібен дозвіл на спеціальні можливості, щоб прочитати потік жестів.",
        openAccessibility: "Відкрити параметри спеціальних можливостей",
        retry: "Перевірити ще раз"
    )

    static let zhHans = TrackpadGestureStrings(
        section: "触控板手势",
        enable: "启用触控板手势",
        footer: "手势从同一处读取，所以彼此不会抢，每一个都由你自己打开。前面三种是 macOS 自带的：系统设置的触控板面板决定何时上报轻点两下、何时上报画圈，Vorssaint 回应系统识别出的结果。三指和四指的轻点两下自己数手指，因为 macOS 不上报会数手指的手势。需要辅助功能权限。",
        middleClick: "双指轻点两下即中键点击",
        middleClickCaption: "在指针所在位置按中键，靠近屏幕边缘时也算。在代码编辑器里，同一个手势改为点击并打开定义，因为在那里中键是粘贴。",
        closeWindow: "顺时针画圈关闭当前窗口",
        quitApp: "逆时针画圈退出当前应用",
        threeFingerDoubleTap: "三指轻点两下发送快捷键",
        threeFingerDoubleTapCaption: "三指快速轻点两下，手指不要移动。滑动、捏合或长时间停放都不算轻点。开启此项时，三指轻点一下不再按中键，因为每次轻点两下都从一下开始。",
        fourFingerDoubleTap: "四指轻点两下发送快捷键",
        fourFingerDoubleTapCaption: "四指快速轻点两下，手指不要移动。四指滑动仍归 macOS 自己，开启此项时，四指轻点一下不再打开辐射菜单。",
        shortcutLabel: "要发送的快捷键",
        shortcutUnset: "录制快捷键",
        shortcutCaption: "手势触发时，按键就像你亲手按下一样送入最前面的应用。什么都不占用：这组键仍是应用自己的键。",
        singleTapYields: "相同指数的轻点一下在开启此项时让给轻点两下。",
        noTouchDevice: "未找到触摸设备，按指数的轻点两下无法读取触控板。",
        accessibilityPrompt: "触控板手势需要辅助功能权限，才能读取手势事件流。",
        openAccessibility: "打开辅助功能设置",
        retry: "重新检查"
    )

    static let zhTW = TrackpadGestureStrings(
        section: "觸控板手勢",
        enable: "啟用觸控板手勢",
        footer: "手勢從同一處讀取，所以彼此不會搶，每一個都由你自己開啟。前三種是 macOS 自帶的：系統設定的觸控板面板決定何時回報輕點兩下、何時回報畫圈，Vorssaint 回應系統辨識出的結果。三指和四指的輕點兩下自己數手指，因為 macOS 不上報會數手指的手勢。需要輔助使用權限。",
        middleClick: "雙指輕點兩下即中鍵點擊",
        middleClickCaption: "在指標所在位置按中鍵，靠近螢幕邊緣時也算。在程式碼編輯器裡，同一個手勢改為點擊並開啟定義，因為在那裡中鍵是貼上。",
        closeWindow: "順時針畫圈關閉目前視窗",
        quitApp: "逆時針畫圈退出目前應用程式",
        threeFingerDoubleTap: "三指輕點兩下傳送快捷鍵",
        threeFingerDoubleTapCaption: "三指快速輕點兩下，手指不要移動。滑動、捏合或長時間停放都不算輕點。開啟此項時，三指輕點一下不再按中鍵，因為每次輕點兩下都從一下開始。",
        fourFingerDoubleTap: "四指輕點兩下傳送快捷鍵",
        fourFingerDoubleTapCaption: "四指快速輕點兩下，手指不要移動。四指滑動仍歸 macOS 自己，開啟此項時，四指輕點一下不再開啟輻射選單。",
        shortcutLabel: "要傳送的快捷鍵",
        shortcutUnset: "錄取快捷鍵",
        shortcutCaption: "手勢觸發時，按鍵就像你親手按下一樣送入最前面的應用程式。什麼都不佔用：這組鍵仍是應用程式自己的鍵。",
        singleTapYields: "相同指數的輕點一下在開啟此項時讓給輕點兩下。",
        noTouchDevice: "未找到觸控裝置，按指數的輕點兩下無法讀取觸控板。",
        accessibilityPrompt: "觸控板手勢需要輔助使用權限，才能讀取手勢事件流。",
        openAccessibility: "開啟輔助使用設定",
        retry: "重新檢查"
    )

    static let zhHK = TrackpadGestureStrings(
        section: "觸控板手勢",
        enable: "啟用觸控板手勢",
        footer: "手勢喺同一處讀取，所以彼此唔會搶，每一個都由你自己開啟。頭三種係 macOS 自帶嘅：系統設定嘅觸控板面板決定幾時回報輕點兩下、幾時回報畫圈，Vorssaint 回應系統識別出嘅結果。三指同四指嘅輕點兩下自己數手指，因為 macOS 唔會回報識數手指嘅手勢。需要輔助使用權限。",
        middleClick: "雙指輕點兩下即中鍵點擊",
        middleClickCaption: "喺指標所在嘅位置按中鍵，靠近螢幕邊緣時都算。喺程式碼編輯器入面，同一個手勢改為點擊並開啟定義，因為喺嗰度中鍵係貼上。",
        closeWindow: "順時針畫圈關閉目前視窗",
        quitApp: "逆時針畫圈退出目前應用程式",
        threeFingerDoubleTap: "三指輕點兩下傳送快捷鍵",
        threeFingerDoubleTapCaption: "三指快速輕點兩下，手指唔好郁。抹動、捏埋或者長時間擺住都唔算輕點。開住呢項嘅時候，三指輕點一下唔再按中鍵，因為每次輕點兩下都由一下開始。",
        fourFingerDoubleTap: "四指輕點兩下傳送快捷鍵",
        fourFingerDoubleTapCaption: "四指快速輕點兩下，手指唔好郁。四指抹動依然係 macOS 自己嘅，開住呢項嘅時候，四指輕點一下唔再開啟輻射選單。",
        shortcutLabel: "要傳送嘅快捷鍵",
        shortcutUnset: "錄取快捷鍵",
        shortcutCaption: "手勢觸發嘅時候，按鍵就好似你親手咁樣送入最前面嘅應用程式。乜都唔佔用：呢組鍵依然係應用程式自己嘅鍵。",
        singleTapYields: "相同指數嘅輕點一下喺開住呢項嘅時候讓畀輕點兩下。",
        noTouchDevice: "搵唔到觸控裝置，按指數嘅輕點兩下讀唔到觸控板。",
        accessibilityPrompt: "觸控板手勢需要輔助使用權限，先可以讀取手勢事件流。",
        openAccessibility: "開啟輔助使用設定",
        retry: "再次檢查"
    )
}
