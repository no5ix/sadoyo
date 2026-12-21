// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// The words of the Rootshell feature: its Features hub tile, the settings
/// page's switch, the configuration captions, and the status line. The
/// terminal itself (the Ghostty engine, its renderer, key handling, and
/// surfaces) is vendored under ThirdParty/Rootshell and lives entirely in
/// English like rootshell's own app; only Sadoyo's words live here.
struct RootshellFeatureStrings {
    let title: String
    let hubDescription: String
    let toggleName: String
    let caption: String
    let runningNow: String
    let notRunning: String
    let openTerminal: String
    let configurationHeading: String
    let engineNote: String
    let fontLabel: String
    let fontSizeLabel: String
    let themeLabel: String
    let scrollbackLabel: String
    let shellLabel: String
    let applyNote: String
}

extension FeatureStrings {
    static func rootshell(_ language: AppLanguage) -> RootshellFeatureStrings {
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

extension RootshellFeatureStrings {
    static let enUS = RootshellFeatureStrings(
        title: "Rootshell Terminal",
        hubDescription: "rootshell's terminal, inside Sadoyo: a GPU-accelerated local terminal with splits, themes, and keybinds from the terminal engine rootshell ships.",
        toggleName: "Turn on the rootshell terminal",
        caption: "Sadoyo runs rootshell's Ghostty terminal engine inside this app. Turn the switch on, then open a terminal window from here.",
        runningNow: "Running: the terminal engine is live",
        notRunning: "Stopped: the terminal engine is off.",
        openTerminal: "Open Terminal",
        configurationHeading: "Terminal settings",
        engineNote: "Powered by the Ghostty engine rootshell ships, vendored inside Sadoyo. The window, splits, themes, and keybinds behave as they do in rootshell.",
        fontLabel: "Font",
        fontSizeLabel: "Font size",
        themeLabel: "Theme",
        scrollbackLabel: "Scrollback lines",
        shellLabel: "Shell (blank uses your login shell)",
        applyNote: "Choices are written to the engine's config file and apply to the next terminal window you open."
    )

    static let ptBR = RootshellFeatureStrings(
        title: "Terminal Rootshell",
        hubDescription: "O terminal do rootshell dentro do Sadoyo: um terminal local com aceleração de GPU, divisões, temas e atalhos do motor de terminal do rootshell.",
        toggleName: "Ativar o terminal do rootshell",
        caption: "O Sadoyo executa o motor de terminal Ghostty do rootshell neste app. Ative a chave e abra uma janela de terminal aqui.",
        runningNow: "Em execução: o motor do terminal está ativo",
        notRunning: "Parado: o motor do terminal está desligado.",
        openTerminal: "Abrir Terminal",
        configurationHeading: "Ajustes do terminal",
        engineNote: "Movido pelo motor Ghostty que o rootshell usa, embutido no Sadoyo. A janela, as divisões, os temas e os atalhos funcionam como no rootshell.",
        fontLabel: "Fonte",
        fontSizeLabel: "Tamanho da fonte",
        themeLabel: "Tema",
        scrollbackLabel: "Linhas de rolagem",
        shellLabel: "Shell (vazio usa o shell de login)",
        applyNote: "As escolhas são gravadas no arquivo de configuração do motor e valem para a próxima janela de terminal."
    )

    static let tr = RootshellFeatureStrings(
        title: "Rootshell Terminali",
        hubDescription: "rootshell'ın terminali Sadoyo içinde: rootshell'ın taşıdığı terminal motorundan GPU hızlandırmalı yerel bir terminal, bölmeler, temalar ve kısayollarla.",
        toggleName: "rootshell terminalini aç",
        caption: "Sadoyo, rootshell'ın Ghostty terminal motorunu bu uygulamanın içinde çalıştırır. Anahtarı açın, sonra buradan bir terminal penceresi açın.",
        runningNow: "Çalışıyor: terminal motoru etkin",
        notRunning: "Durduruldu: terminal motoru kapalı.",
        openTerminal: "Terminali Aç",
        configurationHeading: "Terminal ayarları",
        engineNote: "rootshell'ın taşıdığı Ghostty motoru Sadoyo'nun içine katılmıştır. Pencere, bölmeler, temalar ve kısayollar rootshell'daki gibi çalışır.",
        fontLabel: "Yazı tipi",
        fontSizeLabel: "Yazı tipi boyutu",
        themeLabel: "Tema",
        scrollbackLabel: "Kaydırma satırları",
        shellLabel: "Kabuk (boşsa oturum kabuğunuz kullanılır)",
        applyNote: "Seçimler motorun yapılandırma dosyasına yazılır ve açacağınız sonraki terminal penceresinde geçerli olur."
    )

    static let ru = RootshellFeatureStrings(
        title: "Терминал Rootshell",
        hubDescription: "Терминал rootshell внутри Sadoyo: локальный терминал с GPU-ускорением, сплитами, темами и сочетаниями клавиш из терминального движка rootshell.",
        toggleName: "Включить терминал rootshell",
        caption: "Sadoyo запускает терминальный движок Ghostty от rootshell внутри этого приложения. Включите переключатель и откройте окно терминала отсюда.",
        runningNow: "Работает: движок терминала активен",
        notRunning: "Остановлено: движок терминала выключен.",
        openTerminal: "Открыть терминал",
        configurationHeading: "Настройки терминала",
        engineNote: "Работает на движке Ghostty из rootshell, встроенном в Sadoyo. Окно, сплиты, темы и сочетания клавиш ведут себя как в rootshell.",
        fontLabel: "Шрифт",
        fontSizeLabel: "Размер шрифта",
        themeLabel: "Тема",
        scrollbackLabel: "Строк прокрутки",
        shellLabel: "Оболочка (пусто = входная оболочка)",
        applyNote: "Выбор записывается в файл конфигурации движка и применяется к следующему окну терминала."
    )

    static let es = RootshellFeatureStrings(
        title: "Terminal de Rootshell",
        hubDescription: "El terminal de rootshell dentro de Sadoyo: un terminal local con aceleración por GPU, divisiones, temas y atajos del motor de terminal de rootshell.",
        toggleName: "Activar el terminal de rootshell",
        caption: "Sadoyo ejecuta el motor de terminal Ghostty de rootshell dentro de esta app. Activa el interruptor y abre una ventana de terminal desde aquí.",
        runningNow: "En ejecución: el motor del terminal está activo",
        notRunning: "Detenido: el motor del terminal está apagado.",
        openTerminal: "Abrir terminal",
        configurationHeading: "Ajustes del terminal",
        engineNote: "Impulsado por el motor Ghostty que incluye rootshell, integrado en Sadoyo. La ventana, las divisiones, los temas y los atajos funcionan como en rootshell.",
        fontLabel: "Fuente",
        fontSizeLabel: "Tamaño de fuente",
        themeLabel: "Tema",
        scrollbackLabel: "Líneas de desplazamiento",
        shellLabel: "Intérprete (vacío usa tu shell de inicio)",
        applyNote: "Las opciones se escriben en el archivo de configuración del motor y se aplican a la siguiente ventana de terminal."
    )

    static let sk = RootshellFeatureStrings(
        title: "Terminál Rootshell",
        hubDescription: "Terminál od rootshell v Sadoyu: lokálny terminál s GPU akceleráciou, deleniami, motívmi a klávesovými skratkami z terminálového engine rootshell.",
        toggleName: "Zapnúť terminál rootshell",
        caption: "Sadoyo spúšťa Ghostty terminálový engine z rootshell v tejto aplikácii. Zapnite prepínač a otvorte okno terminálu odtiaľto.",
        runningNow: "Beží: terminálový engine je aktívny",
        notRunning: "Zastavené: terminálový engine je vypnutý.",
        openTerminal: "Otvoriť terminál",
        configurationHeading: "Nastavenia terminálu",
        engineNote: "Poháňaný engineom Ghostty z rootshell, zabudovaným v Sadoyu. Okno, delenia, motívy a skratky sa správajú ako v rootshell.",
        fontLabel: "Písmo",
        fontSizeLabel: "Veľkosť písma",
        themeLabel: "Motív",
        scrollbackLabel: "Riadkov histórie",
        shellLabel: "Shell (prázdne použije váš prihlasovací shell)",
        applyNote: "Voľby sa zapíšu do konfiguračného súboru enginu a platia pre ďalšie okno terminálu."
    )

    static let de = RootshellFeatureStrings(
        title: "Rootshell-Terminal",
        hubDescription: "Das Terminal von rootshell in Sadoyo: ein lokales Terminal mit GPU-Beschleunigung, Splits, Themes und Tastenkürzeln aus dem Terminal-Engine von rootshell.",
        toggleName: "Rootshell-Terminal aktivieren",
        caption: "Sadoyo führt die Ghostty-Terminal-Engine von rootshell in dieser App. Schalter einschalten und hier ein Terminalfenster öffnen.",
        runningNow: "Läuft: die Terminal-Engine ist aktiv",
        notRunning: "Angehalten: die Terminal-Engine ist aus.",
        openTerminal: "Terminal öffnen",
        configurationHeading: "Terminal-Einstellungen",
        engineNote: "Betrieben von der Ghostty-Engine aus rootshell, in Sadoyo eingebunden. Fenster, Splits, Themes und Tastenkürzel verhalten sich wie in rootshell.",
        fontLabel: "Schrift",
        fontSizeLabel: "Schriftgröße",
        themeLabel: "Theme",
        scrollbackLabel: "Scrollback-Zeilen",
        shellLabel: "Shell (leer nutzt deine Login-Shell)",
        applyNote: "Die Auswahl wird in die Konfigurationsdatei der Engine geschrieben und gilt für das nächste Terminalfenster."
    )

    static let fr = RootshellFeatureStrings(
        title: "Terminal Rootshell",
        hubDescription: "Le terminal de rootshell dans Sadoyo : un terminal local accéléré par GPU avec volets, thèmes et raccourcis du moteur de terminal de rootshell.",
        toggleName: "Activer le terminal rootshell",
        caption: "Sadoyo exécute le moteur de terminal Ghostty de rootshell dans cette app. Activez le commutateur, puis ouvrez une fenêtre de terminal ici.",
        runningNow: "En cours : le moteur du terminal est actif",
        notRunning: "Arrêté : le moteur du terminal est désactivé.",
        openTerminal: "Ouvrir le terminal",
        configurationHeading: "Réglages du terminal",
        engineNote: "Propulsé par le moteur Ghostty de rootshell, intégré dans Sadoyo. Fenêtre, volets, thèmes et raccourcis se comportent comme dans rootshell.",
        fontLabel: "Police",
        fontSizeLabel: "Taille de police",
        themeLabel: "Thème",
        scrollbackLabel: "Lignes de défilement",
        shellLabel: "Shell (vide : votre shell de connexion)",
        applyNote: "Les choix sont écrits dans le fichier de configuration du moteur et s'appliquent à la prochaine fenêtre de terminal."
    )

    static let it = RootshellFeatureStrings(
        title: "Terminal di Rootshell",
        hubDescription: "Il terminal di rootshell dentro Sadoyo: un terminale locale con accelerazione GPU, divisioni, temi e scorciatoie dal motore terminal di rootshell.",
        toggleName: "Attiva il terminal rootshell",
        caption: "Sadoyo esegue il motore terminal Ghostty di rootshell in questa app. Attiva l'interruttore, poi apri una finestra del terminale da qui.",
        runningNow: "In esecuzione: il motore del terminale è attivo",
        notRunning: "Fermo: il motore del terminale è spento.",
        openTerminal: "Apri terminale",
        configurationHeading: "Impostazioni del terminale",
        engineNote: "Basato sul motore Ghostty di rootshell, integrato in Sadoyo. Finestra, divisioni, temi e scorciatoie si comportano come in rootshell.",
        fontLabel: "Carattere",
        fontSizeLabel: "Dimensione del carattere",
        themeLabel: "Tema",
        scrollbackLabel: "Righe di scorrimento",
        shellLabel: "Shell (vuoto usa la shell di accesso)",
        applyNote: "Le scelte vengono scritte nel file di configurazione del motore e valgono per la prossima finestra del terminale."
    )

    static let ja = RootshellFeatureStrings(
        title: "Rootshell ターミナル",
        hubDescription: "rootshell のターミナルを Sadoyo に: rootshell 搭載のターミナルエンジンによる、GPU アクセラレーション、スプリット、テーマ、キーバインドを備えたローカルターミナル。",
        toggleName: "rootshell ターミナルをオンにする",
        caption: "Sadoyo は rootshell の Ghostty ターミナルエンジンをこのアプリ内で動かします。スイッチをオンにし、ここからターミナルウィンドウを開けます。",
        runningNow: "実行中: ターミナルエンジンは稼働中です",
        notRunning: "停止中: ターミナルエンジンはオフです。",
        openTerminal: "ターミナルを開く",
        configurationHeading: "ターミナルの設定",
        engineNote: "rootshell が搭載する Ghostty エンジンを Sadoyo に組み込んでいます。ウィンドウ、スプリット、テーマ、キーバインドは rootshell と同じように動作します。",
        fontLabel: "フォント",
        fontSizeLabel: "フォントサイズ",
        themeLabel: "テーマ",
        scrollbackLabel: "スクロールバック行数",
        shellLabel: "シェル (空欄ではログインシェルを使用)",
        applyNote: "選択はエンジンの設定ファイルに書き込まれ、次に開くターミナルウィンドウに適用されます。"
    )

    static let ko = RootshellFeatureStrings(
        title: "Rootshell 터미널",
        hubDescription: "Sadoyo 안에 담긴 rootshell의 터미널: rootshell이 사용하는 터미널 엔진의 GPU 가속, 분할, 테마, 단축키를 갖춘 로컬 터미널입니다.",
        toggleName: "rootshell 터미널 켜기",
        caption: "Sadoyo는 rootshell의 Ghostty 터미널 엔진을 이 앱 안에서 실행합니다. 스위치를 켜고 여기서 터미널 창을 여세요.",
        runningNow: "실행 중: 터미널 엔진이 살아 있습니다",
        notRunning: "중지됨: 터미널 엔진이 꺼져 있습니다.",
        openTerminal: "터미널 열기",
        configurationHeading: "터미널 설정",
        engineNote: "rootshell이 사용하는 Ghostty 엔진을 Sadoyo에 내장했습니다. 창, 분할, 테마, 단축키는 rootshell과 동일하게 동작합니다.",
        fontLabel: "글꼴",
        fontSizeLabel: "글꼴 크기",
        themeLabel: "테마",
        scrollbackLabel: "스크롤백 줄 수",
        shellLabel: "셸 (비우면 로그인 셸 사용)",
        applyNote: "선택은 엔진의 설정 파일에 기록되며 다음에 여는 터미널 창에 적용됩니다."
    )

    static let uk = RootshellFeatureStrings(
        title: "Термінал Rootshell",
        hubDescription: "Термінал rootshell усередині Sadoyo: локальний термінал з GPU-прискоренням, сплітами, темами та комбінаціями клавіш із термінального рушія rootshell.",
        toggleName: "Увімкнути термінал rootshell",
        caption: "Sadoyo запускає термінальний рушій Ghostty від rootshell усередині цієї застосунку. Увімкніть перемикач і відкрийте вікно термінала звідси.",
        runningNow: "Працює: рушій термінала активний",
        notRunning: "Зупинено: рушій термінала вимкнено.",
        openTerminal: "Відкрити термінал",
        configurationHeading: "Налаштування термінала",
        engineNote: "На рушії Ghostty з rootshell, вбудованому в Sadoyo. Вікно, спліти, теми та комбінації клавіш працюють як у rootshell.",
        fontLabel: "Шрифт",
        fontSizeLabel: "Розмір шрифту",
        themeLabel: "Тема",
        scrollbackLabel: "Рядків прокрутки",
        shellLabel: "Оболонка (порожня = вхідна оболонка)",
        applyNote: "Вибір записується до файла налаштувань рушія та застосовується до наступного вікна термінала."
    )

    static let zhHans = RootshellFeatureStrings(
        title: "Rootshell 终端",
        hubDescription: "rootshell 的终端内置于 Sadoyo：由 rootshell 搭载的终端引擎提供 GPU 加速，支持分屏、主题和按键绑定。",
        toggleName: "开启 rootshell 终端",
        caption: "Sadoyo 在本应用内运行 rootshell 的 Ghostty 终端引擎。打开开关后，从这里打开一个终端窗口。",
        runningNow: "运行中：终端引擎已就绪",
        notRunning: "已停止：终端引擎已关闭。",
        openTerminal: "打开终端",
        configurationHeading: "终端设置",
        engineNote: "由内置于 Sadoyo 的 rootshell 同款 Ghostty 引擎驱动。窗口、分屏、主题和按键绑定的表现与 rootshell 一致。",
        fontLabel: "字体",
        fontSizeLabel: "字号",
        themeLabel: "主题",
        scrollbackLabel: "回滚行数",
        shellLabel: "Shell（留空使用登录 Shell）",
        applyNote: "选择会写入引擎配置文件，并对下一个打开的终端窗口生效。"
    )

    static let zhTW = RootshellFeatureStrings(
        title: "Rootshell 終端機",
        hubDescription: "rootshell 的終端機內建於 Sadoyo：由 rootshell 搭載的終端機引擎提供 GPU 加速，支援分割面板、佈景主題與按鍵綁定。",
        toggleName: "開啟 rootshell 終端機",
        caption: "Sadoyo 在本應用程式內執行 rootshell 的 Ghostty 終端機引擎。開啟開關後，從這裡開啟終端機視窗。",
        runningNow: "執行中：終端機引擎已啟動",
        notRunning: "已停止：終端機引擎已關閉。",
        openTerminal: "開啟終端機",
        configurationHeading: "終端機設定",
        engineNote: "由內建於 Sadoyo 的 rootshell 同款 Ghostty 引擎驅動。視窗、分割面板、佈景主題與按鍵綁定的表現與 rootshell 一致。",
        fontLabel: "字型",
        fontSizeLabel: "字型大小",
        themeLabel: "佈景主題",
        scrollbackLabel: "捲動回溯行數",
        shellLabel: "Shell（留空使用登入 Shell）",
        applyNote: "選擇會寫入引擎設定檔，並套用到下一個開啟的終端機視窗。"
    )

    static let zhHK = RootshellFeatureStrings(
        title: "Rootshell 終端機",
        hubDescription: "rootshell 嘅終端機內置喺 Sadoyo 入面：由 rootshell 搭載嘅終端機引擎提供 GPU 加速，支援分割面板、主題同按鍵綁定。",
        toggleName: "開啟 rootshell 終端機",
        caption: "Sadoyo 喺呢個應用程式入面執行 rootshell 嘅 Ghostty 終端機引擎。撳開開關之後，由呢度開啟終端機視窗。",
        runningNow: "運行中：終端機引擎已經啟動",
        notRunning: "已停止：終端機引擎已經關閉。",
        openTerminal: "開啟終端機",
        configurationHeading: "終端機設定",
        engineNote: "由內置喺 Sadoyo 入面嘅 rootshell 同款 Ghostty 引擎驅動。視窗、分割面板、主題同按鍵綁定嘅表現同 rootshell 一樣。",
        fontLabel: "字型",
        fontSizeLabel: "字型大小",
        themeLabel: "主題",
        scrollbackLabel: "捲動回溯行數",
        shellLabel: "Shell（留空使用登入 Shell）",
        applyNote: "選擇會寫入引擎設定檔，並套用至下一個開啟嘅終端機視窗。"
    )
}
