// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// The words of the QDuo text-selection popup: its Features hub tile, the switch
/// that starts the vendored popup, the Accessibility notice in front of it, and
/// the labels around the configuration pages QDuo itself draws.
///
/// The pages below the switch are QDuo's own, and their words come from the two
/// tables QDuo ships (Resources/QDuoL10n). Everything Sadoyo writes around those
/// pages is here, in every Sadoyo language.
struct QDuoFeatureStrings {
    let title: String
    let hubDescription: String
    let toggleName: String
    let caption: String
    let runningNow: String
    let notRunning: String
    let accessibilityNeeded: String
    let grantAccessibility: String
    let openAccessibilitySettings: String
    let privacyHeading: String
    let privacyBody: String
    let pagesHeading: String
    let configFileLabel: String
    let attribution: String
}

extension FeatureStrings {
    static func qduo(_ language: AppLanguage) -> QDuoFeatureStrings {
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

extension QDuoFeatureStrings {
    static let enUS = QDuoFeatureStrings(
        title: "Text Selection Popup",
        hubDescription: "Select text in any app and act on it at the cursor",
        toggleName: "Text selection popup",
        caption: "Watches for text you select in other apps and opens a ring of actions beside the cursor: translate, polish, search, read aloud, ask a model, write the result back.",
        runningNow: "Watching for selections",
        notRunning: "Off: nothing is watched",
        accessibilityNeeded: "Needs the Accessibility permission to read what you select.",
        grantAccessibility: "Ask for Accessibility",
        openAccessibilitySettings: "Open Accessibility settings",
        privacyHeading: "What leaves the Mac",
        privacyBody: "Reading a selection stays on this Mac. Text is sent out only by the actions you set up: the model services on the AI Models page, and the translation and voice services you add.",
        pagesHeading: "Popup settings",
        configFileLabel: "Settings file",
        attribution: "Popup and pages from QDuo, GPL-3.0"
    )

    static let ptBR = QDuoFeatureStrings(
        title: "Popup de seleção de texto",
        hubDescription: "Selecione texto em qualquer app e aja sobre ele no cursor",
        toggleName: "Popup de seleção de texto",
        caption: "Observa o texto que você seleciona em outros apps e abre um anel de ações ao lado do cursor: traduzir, melhorar, pesquisar, ler em voz alta, perguntar a um modelo, escrever o resultado de volta.",
        runningNow: "Observando seleções",
        notRunning: "Desligado: nada é observado",
        accessibilityNeeded: "Precisa da permissão de Acessibilidade para ler o que você seleciona.",
        grantAccessibility: "Pedir Acessibilidade",
        openAccessibilitySettings: "Abrir ajustes de Acessibilidade",
        privacyHeading: "O que sai do Mac",
        privacyBody: "Ler a seleção acontece neste Mac. O texto só é enviado pelas ações que você configurar: os serviços de modelo da página Modelos de IA e os serviços de tradução e voz que você adicionar.",
        pagesHeading: "Ajustes do popup",
        configFileLabel: "Arquivo de ajustes",
        attribution: "Popup e páginas de QDuo, GPL-3.0"
    )

    static let tr = QDuoFeatureStrings(
        title: "Metin seçimi açılır penceresi",
        hubDescription: "Herhangi bir uygulamada metin seçin ve imlecin yanında üzerine işlem yapın",
        toggleName: "Metin seçimi açılır penceresi",
        caption: "Başka uygulamalarda seçtiğiniz metni izler ve imlecin yanında bir eylem halkası açar: çevir, iyileştir, ara, sesli oku, bir modele sor, sonucu yerine yaz.",
        runningNow: "Seçimler izleniyor",
        notRunning: "Kapalı: hiçbir şey izlenmiyor",
        accessibilityNeeded: "Seçiminizi okumak için Erişilebilirlik izni gerekir.",
        grantAccessibility: "Erişilebilirlik iste",
        openAccessibilitySettings: "Erişilebilirlik ayarlarını aç",
        privacyHeading: "Mac’ten çıkanlar",
        privacyBody: "Seçimi okuma bu Mac’te kalır. Metin yalnızca kurduğunuz eylemlerle dışarı gider: Yapay zekâ modelleri sayfasındaki model hizmetleri ve eklediğiniz çeviri ile ses hizmetleri.",
        pagesHeading: "Açılır pencere ayarları",
        configFileLabel: "Ayar dosyası",
        attribution: "Açılır pencere ve sayfalar QDuo’dan, GPL-3.0"
    )

    static let ru = QDuoFeatureStrings(
        title: "Всплывающее окно выделения",
        hubDescription: "Выделяйте текст в любом приложении и действуйте рядом с курсором",
        toggleName: "Всплывающее окно выделения",
        caption: "Следит за выделением текста в других приложениях и открывает кольцо действий рядом с курсором: перевод, улучшение, поиск, озвучивание, вопрос модели, запись результата на место.",
        runningNow: "Выделения отслеживаются",
        notRunning: "Выключено: ничего не отслеживается",
        accessibilityNeeded: "Чтобы читать выделение, нужно разрешение «Универсальный доступ».",
        grantAccessibility: "Запросить «Универсальный доступ»",
        openAccessibilitySettings: "Открыть настройки «Универсальный доступ»",
        privacyHeading: "Что уходит с Mac",
        privacyBody: "Чтение выделения остаётся на этом Mac. Текст отправляется только действиями, которые настроите вы: сервисы моделей со страницы «Модели ИИ» и добавленные вами сервисы перевода и голоса.",
        pagesHeading: "Настройки окна",
        configFileLabel: "Файл настроек",
        attribution: "Окно и страницы из QDuo, GPL-3.0"
    )

    static let es = QDuoFeatureStrings(
        title: "Ventana de selección de texto",
        hubDescription: "Selecciona texto en cualquier app y actúa sobre él junto al cursor",
        toggleName: "Ventana de selección de texto",
        caption: "Observa el texto que seleccionas en otras apps y abre un anillo de acciones junto al cursor: traducir, mejorar, buscar, leer en voz alta, preguntar a un modelo, escribir el resultado en su sitio.",
        runningNow: "Observando selecciones",
        notRunning: "Apagado: no se observa nada",
        accessibilityNeeded: "Necesita el permiso de Accesibilidad para leer lo que seleccionas.",
        grantAccessibility: "Pedir Accesibilidad",
        openAccessibilitySettings: "Abrir ajustes de Accesibilidad",
        privacyHeading: "Lo que sale del Mac",
        privacyBody: "Leer la selección ocurre en este Mac. El texto solo lo envían las acciones que configures: los servicios de modelos de la página Modelos de IA y los servicios de traducción y voz que añadas.",
        pagesHeading: "Ajustes de la ventana",
        configFileLabel: "Archivo de ajustes",
        attribution: "Ventana y páginas de QDuo, GPL-3.0"
    )

    static let sk = QDuoFeatureStrings(
        title: "Okno výberu textu",
        hubDescription: "Vyber text v ľubovoľnej aplikácii a konaj pri kurzore",
        toggleName: "Okno výberu textu",
        caption: "Sleduje text, ktorý vyberieš v iných aplikáciách, a pri kurzore otvorí kruh akcií: preložiť, vylepšiť, hľadať, prečítať nahlas, opýtať sa modelu, zapísať výsledok na miesto.",
        runningNow: "Výbery sa sledujú",
        notRunning: "Vypnuté: nič sa nesleduje",
        accessibilityNeeded: "Na čítanie výberu potrebuje oprávnenie Univerzálny prístup.",
        grantAccessibility: "Požiadať o Univerzálny prístup",
        openAccessibilitySettings: "Otvoriť nastavenia Univerzálneho prístupu",
        privacyHeading: "Čo odchádza z Macu",
        privacyBody: "Čítanie výberu ostáva na tomto Maci. Text sa odosiela iba akciami, ktoré nastavíš: modelové služby na stránke Modely AI a vami pridané služby prekladu a hlasu.",
        pagesHeading: "Nastavenia okna",
        configFileLabel: "Súbor nastavení",
        attribution: "Okno a stránky z QDuo, GPL-3.0"
    )

    static let de = QDuoFeatureStrings(
        title: "Textauswahl-Popup",
        hubDescription: "Text in beliebiger App markieren und an der Cursorstelle handeln",
        toggleName: "Textauswahl-Popup",
        caption: "Beobachtet Text, den du in anderen Apps markierst, und öffnet einen Aktionsring neben dem Cursor: übersetzen, verbessern, suchen, vorlesen, ein Modell fragen, das Ergebnis zurückschreiben.",
        runningNow: "Auswahl wird beobachtet",
        notRunning: "Aus: nichts wird beobachtet",
        accessibilityNeeded: "Zum Lesen der Auswahl ist die Bedienungshilfen-Berechtigung nötig.",
        grantAccessibility: "Bedienungshilfen anfragen",
        openAccessibilitySettings: "Bedienungshilfen öffnen",
        privacyHeading: "Was den Mac verlässt",
        privacyBody: "Das Lesen der Auswahl bleibt auf diesem Mac. Text wird nur von den Aktionen verschickt, die du einrichtest: die Modelldienste auf der KI-Modelle-Seite und die von dir hinzugefügten Übersetzungs- und Sprachdienste.",
        pagesHeading: "Popup-Einstellungen",
        configFileLabel: "Einstellungsdatei",
        attribution: "Popup und Seiten von QDuo, GPL-3.0"
    )

    static let fr = QDuoFeatureStrings(
        title: "Popup de sélection de texte",
        hubDescription: "Sélectionne du texte dans n’importe quelle app et agis près du curseur",
        toggleName: "Popup de sélection de texte",
        caption: "Surveille le texte que tu sélectionnes dans les autres apps et ouvre un anneau d’actions près du curseur : traduire, améliorer, rechercher, lire à voix haute, interroger un modèle, réécrire le résultat sur place.",
        runningNow: "Surveillance des sélections",
        notRunning: "Arrêté : rien n’est surveillé",
        accessibilityNeeded: "L’autorisation d’accessibilité est nécessaire pour lire ta sélection.",
        grantAccessibility: "Demander l’accessibilité",
        openAccessibilitySettings: "Ouvrir les réglages d’accessibilité",
        privacyHeading: "Ce qui quitte le Mac",
        privacyBody: "La lecture de la sélection reste sur ce Mac. Le texte n’est envoyé que par les actions que tu configures : les services de modèles de la page Modèles d’IA et les services de traduction et de voix que tu ajoutes.",
        pagesHeading: "Réglages du popup",
        configFileLabel: "Fichier de réglages",
        attribution: "Popup et pages issus de QDuo, GPL-3.0"
    )

    static let it = QDuoFeatureStrings(
        title: "Popup di selezione del testo",
        hubDescription: "Seleziona testo in qualsiasi app e agisci accanto al cursore",
        toggleName: "Popup di selezione del testo",
        caption: "Osserva il testo che selezioni in altre app e apre un anello di azioni accanto al cursore: traduci, migliora, cerca, leggi ad alta voce, chiedi a un modello, riscrivi il risultato al suo posto.",
        runningNow: "Osservazione delle selezioni",
        notRunning: "Spento: nulla viene osservato",
        accessibilityNeeded: "Per leggere la selezione serve il permesso Accessibilità.",
        grantAccessibility: "Chiedi Accessibilità",
        openAccessibilitySettings: "Apri le impostazioni di Accessibilità",
        privacyHeading: "Cosa lascia il Mac",
        privacyBody: "La lettura della selezione resta su questo Mac. Il testo viene inviato solo dalle azioni che configuri: i servizi dei modelli nella pagina Modelli IA e i servizi di traduzione e voce che aggiungi.",
        pagesHeading: "Impostazioni del popup",
        configFileLabel: "File delle impostazioni",
        attribution: "Popup e pagine da QDuo, GPL-3.0"
    )

    static let ja = QDuoFeatureStrings(
        title: "文字選択ポップアップ",
        hubDescription: "任意のアプリで文字を選ぶと、カーソルの隣で操作できます",
        toggleName: "文字選択ポップアップ",
        caption: "他のアプリで選択した文字を見張り、カーソルの隣に操作のリングを開きます: 翻訳、推敲、検索、読み上げ、モデルへの質問、結果の書き戻し。",
        runningNow: "選択を見張っています",
        notRunning: "オフ: 何も見張りません",
        accessibilityNeeded: "選択を読み取るにはアクセシビリティの許可が必要です。",
        grantAccessibility: "アクセシビリティを要求",
        openAccessibilitySettings: "アクセシビリティ設定を開く",
        privacyHeading: "Mac から出るもの",
        privacyBody: "選択の読み取りはこの Mac の中だけです。外へ送るのはあなたが設定した操作だけです: AI モデルページのモデルサービスと、追加した翻訳・音声サービス。",
        pagesHeading: "ポップアップの設定",
        configFileLabel: "設定ファイル",
        attribution: "ポップアップとページは QDuo 製 (GPL-3.0)"
    )

    static let ko = QDuoFeatureStrings(
        title: "텍스트 선택 팝업",
        hubDescription: "어떤 앱에서든 텍스트를 선택하면 커서 옆에서 처리합니다",
        toggleName: "텍스트 선택 팝업",
        caption: "다른 앱에서 선택한 텍스트를 살피고 커서 옆에 작업 링을 엽니다: 번역, 다듬기, 검색, 소리 내어 읽기, 모델에게 묻기, 결과를 제자리에 쓰기.",
        runningNow: "선택을 살피는 중",
        notRunning: "꺼짐: 살피지 않음",
        accessibilityNeeded: "선택 내용을 읽으려면 손쉬운 사용 권한이 필요합니다.",
        grantAccessibility: "손쉬운 사용 요청",
        openAccessibilitySettings: "손쉬운 사용 설정 열기",
        privacyHeading: "Mac에서 나가는 것",
        privacyBody: "선택을 읽는 일은 이 Mac 안에서만 합니다. 내보내기는 당신이 설정한 작업만 합니다: AI 모델 페이지의 모델 서비스와 당신이 추가한 번역·음성 서비스.",
        pagesHeading: "팝업 설정",
        configFileLabel: "설정 파일",
        attribution: "팝업과 페이지는 QDuo에서 가져옴 (GPL-3.0)"
    )

    static let uk = QDuoFeatureStrings(
        title: "Спливне вікно виділення",
        hubDescription: "Виділяйте текст у будь-якій програмі та дійте біля курсора",
        toggleName: "Спливне вікно виділення",
        caption: "Стежить за виділеним текстом в інших програмах і відкриває коло дій біля курсора: переклад, покращення, пошук, озвучення, запитання до моделі, запис результату на місце.",
        runningNow: "Виділення відстежуються",
        notRunning: "Вимкнено: нічого не відстежується",
        accessibilityNeeded: "Щоб читати виділення, потрібен дозвіл «Універсальний доступ».",
        grantAccessibility: "Запитати «Універсальний доступ»",
        openAccessibilitySettings: "Відкрити налаштування «Універсальний доступ»",
        privacyHeading: "Що йде з Mac",
        privacyBody: "Читання виділення залишається на цьому Mac. Текст надсилають лише дії, які налаштуєте ви: сервіси моделей зі сторінки «Моделі ШІ» та додані вами сервіси перекладу й голосу.",
        pagesHeading: "Налаштування вікна",
        configFileLabel: "Файл налаштувань",
        attribution: "Вікно та сторінки з QDuo, GPL-3.0"
    )

    static let zhHans = QDuoFeatureStrings(
        title: "划词弹层",
        hubDescription: "在任意 app 里选中文字, 在光标旁直接处理",
        toggleName: "划词弹层",
        caption: "监视你在其他 app 里选中的文字, 在光标旁打开一圈操作: 翻译, 润色, 搜索, 朗读, 问大模型, 把结果写回原处。",
        runningNow: "正在监视选中的文字",
        notRunning: "已关闭: 不监视任何内容",
        accessibilityNeeded: "需要「辅助功能」权限才能读取你选中的文字。",
        grantAccessibility: "请求辅助功能权限",
        openAccessibilitySettings: "打开辅助功能设置",
        privacyHeading: "哪些内容会离开这台 Mac",
        privacyBody: "读取选中的文字只在这台 Mac 上进行。只有你设置的操作才会把文字发出去: 「AI 模型」页面里的模型服务, 以及你添加的翻译和语音服务。",
        pagesHeading: "弹层设置",
        configFileLabel: "设置文件",
        attribution: "弹层与页面来自 QDuo, GPL-3.0"
    )

    static let zhTW = QDuoFeatureStrings(
        title: "劃字彈出層",
        hubDescription: "在任意 app 裡選取文字, 在指標旁直接處理",
        toggleName: "劃字彈出層",
        caption: "監視你在其他 app 裡選取的文字, 在指標旁開啟一圈操作: 翻譯, 潤飾, 搜尋, 朗讀, 問大模型, 把結果寫回原處。",
        runningNow: "正在監視選取的文字",
        notRunning: "已關閉: 不監視任何內容",
        accessibilityNeeded: "需要「輔助使用」權限才能讀取你選取的文字。",
        grantAccessibility: "請求輔助使用權限",
        openAccessibilitySettings: "開啟輔助使用設定",
        privacyHeading: "哪些內容會離開這台 Mac",
        privacyBody: "讀取選取的文字只在這台 Mac 上進行。只有你設定的操作才會把文字送出: 「AI 模型」頁面裡的模型服務, 以及你新增的翻譯與語音服務。",
        pagesHeading: "彈出層設定",
        configFileLabel: "設定檔",
        attribution: "彈出層與頁面來自 QDuo, GPL-3.0"
    )

    static let zhHK = QDuoFeatureStrings(
        title: "劃字彈出層",
        hubDescription: "在任意 app 裡選取文字, 在指標旁直接處理",
        toggleName: "劃字彈出層",
        caption: "監視你在其他 app 裡選取的文字, 在指標旁開啟一圈操作: 翻譯, 潤飾, 搜尋, 朗讀, 問大模型, 把結果寫回原處。",
        runningNow: "正在監視選取的文字",
        notRunning: "已關閉: 不監視任何內容",
        accessibilityNeeded: "需要「輔助使用」權限才能讀取你選取的文字。",
        grantAccessibility: "請求輔助使用權限",
        openAccessibilitySettings: "開啟輔助使用設定",
        privacyHeading: "哪些內容會離開這台 Mac",
        privacyBody: "讀取選取的文字只在這台 Mac 上進行。只有你設定的操作才會把文字送出: 「AI 模型」頁面裡的模型服務, 以及你新增的翻譯與語音服務。",
        pagesHeading: "彈出層設定",
        configFileLabel: "設定檔",
        attribution: "彈出層與頁面來自 QDuo, GPL-3.0"
    )
}
