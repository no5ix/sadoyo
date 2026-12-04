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
        footer: "The three gestures are read from one place, so they never compete, and you switch each one on yourself. They are macOS's own gestures: System Settings decides under Trackpad when a double tap and when a circle are reported, and Vorssaint answers what the system recognized. Needs Accessibility permission.",
        middleClick: "Two-finger double tap middle-clicks",
        middleClickCaption: "A middle click where the pointer is, near the screen edges too. In a code editor the same gesture clicks and opens the definition, because there a middle click pastes.",
        closeWindow: "Clockwise circle closes the window",
        quitApp: "Counterclockwise circle quits the app",
        accessibilityPrompt: "Trackpad gestures need Accessibility permission to read the gesture stream.",
        openAccessibility: "Open Accessibility settings",
        retry: "Check again"
    )

    static let ptBR = TrackpadGestureStrings(
        section: "Gestos do Trackpad",
        enable: "Ativar os gestos do trackpad",
        footer: "Os três gestos são lidos num só lugar, por isso não competem entre si, e cada um é ligado por você. São gestos do próprio macOS: os Ajustes do Sistema decidem, em Trackpad, quando informar um toque duplo e quando informar um círculo, e o Vorssaint responde ao que o sistema reconheceu. Requer a permissão de Acessibilidade.",
        middleClick: "Toque duplo com dois dedos: clique do meio",
        middleClickCaption: "Um clique do meio onde o cursor está, perto das bordas da tela também. Num editor de código o mesmo gesto clica e abre a definição, pois lá o clique do meio cola.",
        closeWindow: "Círculo horário fecha a janela",
        quitApp: "Círculo anti-horário encerra o app",
        accessibilityPrompt: "Os gestos do trackpad precisam da permissão de Acessibilidade para ler o fluxo de gestos.",
        openAccessibility: "Abrir os ajustes de Acessibilidade",
        retry: "Verificar de novo"
    )

    static let tr = TrackpadGestureStrings(
        section: "Trackpad Hareketleri",
        enable: "Trackpad hareketlerini etkinleştir",
        footer: "Üç hareket tek yerden okunur, bu yüzden birbirini engellemez ve her birini siz açarsınız. Hareketler macOS'un kendisine aittir: Sistem Ayarları, Trackpad altında çift dokunuşun ve dairenin ne zaman bildirileceğine karar verir, Vorssaint de sistemin tanıdıklarına yanıt verir. Erişilebilirlik izni gerektirir.",
        middleClick: "İki parmakla çift dokunuş orta tuşa basar",
        middleClickCaption: "İmlecin olduğu yerde orta tuş tıklaması, ekran kenarlarında da. Bir kod düzenleyicide aynı hareket tıklar ve tanıma atlar, çünkü orada orta tuş yapıştırır.",
        closeWindow: "Saat yönünde daire pencereyi kapatır",
        quitApp: "Saat yönünün tersi uygulamayı kapatır",
        accessibilityPrompt: "Trackpad hareketleri, hareket akışını okumak için Erişilebilirlik izni ister.",
        openAccessibility: "Erişilebilirlik ayarlarını aç",
        retry: "Yeniden denetle"
    )

    static let ru = TrackpadGestureStrings(
        section: "Жесты трекпада",
        enable: "Включить жесты трекпада",
        footer: "Все три жеста читаются в одном месте, поэтому не мешают друг другу, и каждый включаете вы сами. Это жесты самой macOS: системные настройки в разделе «Трекпад» решают, когда сообщать о двойном касании и о круге, а Vorssaint отвечает на распознанное системой. Требуется разрешение на специальные возможности.",
        middleClick: "Двойное касание двумя пальцами: средняя кнопка",
        middleClickCaption: "Средняя кнопка там, где курсор, в том числе у краёв экрана. В редакторе кода тот же жест нажимает и открывает определение, потому что там средняя кнопка вставляет.",
        closeWindow: "Круг по часовой стрелке закрывает окно",
        quitApp: "Круг против часовой стрелки завершает приложение",
        accessibilityPrompt: "Жестам трекпада нужно разрешение на специальные возможности, чтобы читать поток жестов.",
        openAccessibility: "Открыть настройки специальных возможностей",
        retry: "Проверить снова"
    )

    static let es = TrackpadGestureStrings(
        section: "Gestos del trackpad",
        enable: "Activar los gestos del trackpad",
        footer: "Los tres gestos se leen en un solo sitio, así que no se estorban, y cada uno lo activas tú. Son gestos de macOS: los Ajustes del Sistema deciden, en Trackpad, cuándo se informa de un doble toque y cuándo de un círculo, y Vorssaint responde a lo que el sistema reconoce. Necesita permiso de accesibilidad.",
        middleClick: "Doble toque con dos dedos: botón central",
        middleClickCaption: "Un botón central donde está el puntero, también junto a los bordes. En un editor de código el mismo gesto hace clic y abre la definición, porque allí el botón central pega.",
        closeWindow: "El círculo horario cierra la ventana",
        quitApp: "El círculo antihorario cierra la app",
        accessibilityPrompt: "Los gestos del trackpad necesitan permiso de accesibilidad para leer el flujo de gestos.",
        openAccessibility: "Abrir ajustes de accesibilidad",
        retry: "Volver a comprobar"
    )

    static let sk = TrackpadGestureStrings(
        section: "Gestá touchpadu",
        enable: "Zapnúť gestá touchpadu",
        footer: "Všetky tri gestá sa čítajú na jednom mieste, preto sa navzájom neobmedzujú, a každé si zapnete sami. Sú to gestá samotnej macOS: Nastavenia systému rozhodujú v časti Trackpad, kedy sa nahlási dvojdotyk a kedy kruh, a Vorssaint odpovedá na to, čo systém spoznal. Vyžaduje povolenie Zjednodochenej pristupnosti.",
        middleClick: "Dvojdotyk dvoma prstami: prostredné tlačidlo",
        middleClickCaption: "Prostredné tlačidlo tam, kde je kurzor, aj pri okrajoch obrazovky. V editori kódu ten istý gest klikne a otvorí definíciu, lebo tam prostredné tlačidlo vkladá.",
        closeWindow: "Kruh v smere hodinových ručičiek zavrie okno",
        quitApp: "Kruh proti smeru hodinových ručičiek ukončí aplikáciu",
        accessibilityPrompt: "Gestá touchpadu potrebujú povolenie Zjednodochenej pristupnosti, aby prečítali prúd gest.",
        openAccessibility: "Otvoriť nastavenia pristupnosti",
        retry: "Skontrolovať znova"
    )

    static let de = TrackpadGestureStrings(
        section: "Trackpad-Gesten",
        enable: "Trackpad-Gesten aktivieren",
        footer: "Alle drei Gesten lesen an ein und derselben Stelle, darum behindern sie einander nicht, und jede einzelne schalten Sie selbst ein. Es sind Gesten von macOS: die Systemeinstellungen entscheiden unter Trackpad, wann ein Doppeltipp und wann ein Kreis gemeldet werden, und Vorssaint antwortet auf das, was das System erkennt. Erfordert Bedienungshilfen.",
        middleClick: "Zwei-Finger-Doppeltipp: mittlere Taste",
        middleClickCaption: "Ein Klick mit der mittleren Taste dort, wo der Zeiger steht, auch nahe am Bildschirmrand. Im Code-Editor klickt dieselbe Geste und springt zur Definition, weil die mittlere Taste dort einfügt.",
        closeWindow: "Kreis im Uhrzeigersinn schließt das Fenster",
        quitApp: "Kreis gegen den Uhrzeigersinn beendet die App",
        accessibilityPrompt: "Trackpad-Gesten brauchen Bedienungshilfen, um den Gestenstrom zu lesen.",
        openAccessibility: "Bedienungshilfen öffnen",
        retry: "Erneut prüfen"
    )

    static let fr = TrackpadGestureStrings(
        section: "Gestes du trackpad",
        enable: "Activer les gestes du trackpad",
        footer: "Les trois gestes sont lus au même endroit, ils ne se gênent donc jamais, et chacun s'active séparément. Ce sont les gestes de macOS : les Réglages système décident, dans Trackpad, quand signaler un double appui et quand signaler un cercle, et Vorssaint répond à ce que le système reconnaît. Nécessite l'accessibilité.",
        middleClick: "Double appui à deux doigts : clic du milieu",
        middleClickCaption: "Un clic du milieu là où est le pointeur, même près du bord de l'écran. Dans un éditeur de code, le même geste clique et ouvre la définition, car là le clic du milieu colle.",
        closeWindow: "Le cercle horaire ferme la fenêtre",
        quitApp: "Le cercle anti-horaire quitte l'app",
        accessibilityPrompt: "Les gestes du trackpad ont besoin de l'accessibilité pour lire le flux de gestes.",
        openAccessibility: "Ouvrir les réglages d'accessibilité",
        retry: "Vérifier à nouveau"
    )

    static let it = TrackpadGestureStrings(
        section: "Gesti del trackpad",
        enable: "Attiva i gesti del trackpad",
        footer: "I tre gesti sono letti nello stesso punto, così non si disturbano a vicenda, e ognuno lo attivi tu. Sono gesti di macOS: le Impostazioni di Sistema decidono, in Trackpad, quando segnalare un doppio tocco e quando un cerchio, e Vorssaint risponde a ciò che il sistema riconosce. Richiede l'accessibilità.",
        middleClick: "Doppio tocco a due dita: tasto centrale",
        middleClickCaption: "Un clic del tasto centrale dove si trova il puntatore, anche vicino ai bordi. In un editor di codice lo stesso gesto fa clic e apre la definizione, perché lì il tasto centrale incolla.",
        closeWindow: "Il cerchio in senso orario chiude la finestra",
        quitApp: "Il cerchio in senso antiorario chiude l'app",
        accessibilityPrompt: "I gesti del trackpad hanno bisogno dell'accessibilità per leggere il flusso dei gesti.",
        openAccessibility: "Apri le impostazioni di accessibilità",
        retry: "Controlla di nuovo"
    )

    static let ja = TrackpadGestureStrings(
        section: "トラックパッドのジェスチャ",
        enable: "トラックパッドのジェスチャを有効にする",
        footer: "三つのジェスチャは同じ一か所で読み取るので、互いにじゃませず、それぞれ個別にオンにできます。ジェスチャは macOS 自身のもの。システム設定のトラックパッドで、ダブルタップと円をいつ報告するかが決まり、Vorssaint はシステムが認識した中に答えます。アクセシビリティの許可が必要です。",
        middleClick: "二本の指のダブルタップで中クリック",
        middleClickCaption: "ポインターのいる場所で中クリック、画面のふちの近くでも同じ。コードエディターでは同じジェスチャがクリックして定義を開きます。中クリックが貼り付けになるからです。",
        closeWindow: "時計回りの円でウインドウを閉じる",
        quitApp: "反時計回りの円でアプリを終了する",
        accessibilityPrompt: "トラックパッドのジェスチャは、ジェスチャの列を読み取るためにアクセシビリティの許可を必要とします。",
        openAccessibility: "アクセシビリティの設定を開く",
        retry: "もう一度確認する"
    )

    static let ko = TrackpadGestureStrings(
        section: "트랙패드 제스처",
        enable: "트랙패드 제스처 켜기",
        footer: "세 제스처가 한 곳에서 읽히니 서로 앞지를 일이 없고, 각각 따로 켤 수 있습니다. 제스처는 macOS 자신의 것입니다. 시스템 설정의 트랙패드에서 두 번 치기와 원을 언제 보고할지 정하고, Vorssaint 은 시스템이 알아본 것에 답합니다. 손쉬운 사용 권한이 필요합니다.",
        middleClick: "두 손가락 두 번 치기로 가운데 클릭",
        middleClickCaption: "포인터가 있는 자리에서 가운데 클릭, 화면 가장자리 근처에서도 같습니다. 코드 편집기에서는 같은 제스처가 클릭 후 정의로 이동합니다. 거기서 가운데 클릭은 붙여넣기이기 때문입니다.",
        closeWindow: "시계 방향 원으로 창 닫기",
        quitApp: "반시계 방향 원으로 앱 끝내기",
        accessibilityPrompt: "트랙패드 제스처는 제스처 흐름을 읽으려면 손쉬운 사용 권한이 필요합니다.",
        openAccessibility: "손쉬운 사용 설정 열기",
        retry: "다시 확인"
    )

    static let uk = TrackpadGestureStrings(
        section: "Жести трекпада",
        enable: "Увімкнути жести трекпада",
        footer: "Усі три жести читаються в одному місці, тому не заважають одне одному, і кожен вмикаєте ви самі. Це жести самої macOS: системні параметри в розділі «Трекпад» вирішують, коли повідомляти про подвійне дотики й про коло, а Vorssaint відповідає на розпізнане системою. Потрібен дозвіл на спеціальні можливості.",
        middleClick: "Подвійний дотик двома пальцями: середня кнопка",
        middleClickCaption: "Середня кнопка там, де курсор, зокрема біля країв екрана. У редакторі коду той самий жест натискає й відкриває визначення, бо там середня кнопка вставляє.",
        closeWindow: "Коло за годинниковою стрілкою закриває вікно",
        quitApp: "Коло проти стрілки завершує застосунок",
        accessibilityPrompt: "Жестам трекпада потрібен дозвіл на спеціальні можливості, щоб прочитати потік жестів.",
        openAccessibility: "Відкрити параметри спеціальних можливостей",
        retry: "Перевірити ще раз"
    )

    static let zhHans = TrackpadGestureStrings(
        section: "触控板手势",
        enable: "启用触控板手势",
        footer: "三种手势从同一处读取，所以彼此不会抢，每一个都由你自己打开。手势是 macOS 自带的：系统设置的触控板面板决定何时上报轻点两下、何时上报画圈，Vorssaint 回应系统识别出的结果。需要辅助功能权限。",
        middleClick: "双指轻点两下即中键点击",
        middleClickCaption: "在指针所在位置按中键，靠近屏幕边缘时也算。在代码编辑器里，同一个手势改为点击并打开定义，因为在那里中键是粘贴。",
        closeWindow: "顺时针画圈关闭当前窗口",
        quitApp: "逆时针画圈退出当前应用",
        accessibilityPrompt: "触控板手势需要辅助功能权限，才能读取手势事件流。",
        openAccessibility: "打开辅助功能设置",
        retry: "重新检查"
    )

    static let zhTW = TrackpadGestureStrings(
        section: "觸控板手勢",
        enable: "啟用觸控板手勢",
        footer: "三種手勢從同一處讀取，所以彼此不會搶，每一個都由你自己開啟。手勢是 macOS 自帶的：系統設定的觸控板面板決定何時回報輕點兩下、何時回報畫圈，Vorssaint 回應系統辨識出的結果。需要輔助使用權限。",
        middleClick: "雙指輕點兩下即中鍵點擊",
        middleClickCaption: "在指標所在位置按中鍵，靠近螢幕邊緣時也算。在程式碼編輯器裡，同一個手勢改為點擊並開啟定義，因為在那裡中鍵是貼上。",
        closeWindow: "順時針畫圈關閉目前視窗",
        quitApp: "逆時針畫圈退出目前應用程式",
        accessibilityPrompt: "觸控板手勢需要輔助使用權限，才能讀取手勢事件流。",
        openAccessibility: "開啟輔助使用設定",
        retry: "重新檢查"
    )

    static let zhHK = TrackpadGestureStrings(
        section: "觸控板手勢",
        enable: "啟用觸控板手勢",
        footer: "三種手勢喺同一處讀取，所以彼此唔會搶，每一個都由你自己開啟。手勢係 macOS 自帶嘅：系統設定嘅觸控板面板決定幾時回報輕點兩下、幾時回報畫圈，Vorssaint 回應系統識別出嘅結果。需要輔助使用權限。",
        middleClick: "雙指輕點兩下即中鍵點擊",
        middleClickCaption: "喺指標所在嘅位置按中鍵，靠近螢幕邊緣時都算。喺程式碼編輯器入面，同一個手勢改為點擊並開啟定義，因為喺嗰度中鍵係貼上。",
        closeWindow: "順時針畫圈關閉目前視窗",
        quitApp: "逆時針畫圈退出目前應用程式",
        accessibilityPrompt: "觸控板手勢需要輔助使用權限，先可以讀取手勢事件流。",
        openAccessibility: "開啟輔助使用設定",
        retry: "再次檢查"
    )
}
