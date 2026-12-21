// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// The words of the Rapto feature: its Features hub tile, the settings page's
/// switch, permission captions, the pause control, and the menu bar dropdown.
/// The Rapto engine itself is vendored under ThirdParty/Rapto and keeps its
/// own English copy inside the embedded configuration pages; only Sadoyo's
/// own words live here.
struct RaptoFeatureStrings {
    let title: String
    let hubDescription: String
    let toggleName: String
    let caption: String
    let runningNow: String
    let pausedNow: String
    let notRunning: String
    let needsPermissions: String
    let permissionsHeading: String
    let accessibilityPermission: String
    let screenRecordingPermission: String
    let openSettings: String
    let pauseTiling: String
    let resumeTiling: String
    let configurationHeading: String
    let embeddedNote: String
}

extension FeatureStrings {
    static func rapto(_ language: AppLanguage) -> RaptoFeatureStrings {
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

extension RaptoFeatureStrings {
    static let enUS = RaptoFeatureStrings(
        title: "Rapto",
        hubDescription: "Rapto’s tiling window manager: layouts, automatic tiling, drag-to-snap, window groups, the desktops bar, and keyboard shortcuts.",
        toggleName: "Turn on the Rapto window manager",
        caption: "Sadoyo runs Rapto’s tiling runtime, hotkeys, and Desktops Bar inside this app. Rapto’s own configuration pages appear below.",
        runningNow: "Running: managing your windows",
        pausedNow: "Paused: windows are left alone, saved layouts keep.",
        notRunning: "Stopped: nothing arranges windows and no hotkey is armed.",
        needsPermissions: "Rapto needs Accessibility to move, resize, and focus windows, and Screen Recording for the Window Flow previews. Grant them in Privacy & Security, then reopen this switch.",
        permissionsHeading: "Permissions",
        accessibilityPermission: "Accessibility: move, resize, and focus windows",
        screenRecordingPermission: "Screen Recording: live window previews in Window Flow",
        openSettings: "Open Rapto Settings",
        pauseTiling: "Pause tiling",
        resumeTiling: "Resume tiling",
        configurationHeading: "Rapto configuration",
        embeddedNote: "These are Rapto’s own pages, running inside Sadoyo. Changes apply as they do in the standalone app."
    )

    static let ptBR = RaptoFeatureStrings(
        title: "Rapto",
        hubDescription: "O gerenciador de janelas em mosaico da Rapto: layouts, mosaico automático, arrastar para encaixar, grupos de janelas, a barra de desktops e atalhos de teclado.",
        toggleName: "Ativar o gerenciador de janelas Rapto",
        caption: "O Sadoyo executa o motor de mosaico, os atalhos e a Barra de Desktops da Rapto neste app. As páginas de configuração da Rapto aparecem abaixo.",
        runningNow: "Em execução: gerenciando suas janelas",
        pausedNow: "Pausado: as janelas ficam em paz e os layouts salvos continuam.",
        notRunning: "Parado: nada arrange janelas e nenhum atalho está armado.",
        needsPermissions: "A Rapto precisa de Acessibilidade para mover, redimensionar e focar janelas, e de Gravação de Tela para as prévias do Window Flow. Conceda em Privacidade e Segurança e reative esta chave.",
        permissionsHeading: "Permissões",
        accessibilityPermission: "Acessibilidade: mover, redimensionar e focar janelas",
        screenRecordingPermission: "Gravação de Tela: prévias ao vivo no Window Flow",
        openSettings: "Abrir os Ajustes da Rapto",
        pauseTiling: "Pausar o mosaico",
        resumeTiling: "Retomar o mosaico",
        configurationHeading: "Configuração da Rapto",
        embeddedNote: "Estas são as páginas da Rapto, executadas dentro do Sadoyo. As mudanças se aplicam como no app independente."
    )

    static let tr = RaptoFeatureStrings(
        title: "Rapto",
        hubDescription: "Rapto’nun döşeyen pencere yöneticisi: yerleşimler, otomatik döşeme, sürükle-yerleştir, pencere grupları, masaüstü çubuğu ve klavye kısayolları.",
        toggleName: "Rapto pencere yöneticisini aç",
        caption: "Sadoyo, Rapto’nun döşeme motorunu, kısayollarını ve Masaüstü Çubuğunu bu uygulamanın içinde çalıştırır. Rapto’nun kendi yapılandırma sayfaları aşağıda görünür.",
        runningNow: "Çalışıyor: pencereler yönetiliyor",
        pausedNow: "Duraklatıldı: pencerelere dokunulmaz, kayıtlı yerleşimler kalır.",
        notRunning: "Durduruldu: pencereleri düzenleyen yok ve hiçbir kısayol hazır değil.",
        needsPermissions: "Rapto pencereleri taşımak, yeniden boyutlandırmak ve odaklamak için Erişilebilirlik, Window Flow önizlemeleri için Ek Kaydı ister. Gizlilik ve Güvenlik bölümünden verin, sonra bu anahtarı yeniden açın.",
        permissionsHeading: "İzinler",
        accessibilityPermission: "Erişilebilirlik: pencereleri taşı, yeniden boyutlandır, odakla",
        screenRecordingPermission: "Ek Kaydı: Window Flow’da canlı pencere önizlemeleri",
        openSettings: "Rapto Ayarlarını Aç",
        pauseTiling: "Döşemeyi duraklat",
        resumeTiling: "Döşemeyi sürdür",
        configurationHeading: "Rapto yapılandırması",
        embeddedNote: "Bunlar Rapto’nun kendi sayfaları, Sadoyo içinde çalışıyor. Değişiklikler bağımsız uygulamadaki gibi uygulanır."
    )

    static let ru = RaptoFeatureStrings(
        title: "Rapto",
        hubDescription: "Тайловый оконный менеджер Rapto: макеты, автоматическая раскладка, перетаскивание для привязки, группы окон, панель рабочих столов и сочетания клавиш.",
        toggleName: "Включить оконный менеджер Rapto",
        caption: "Sadoyo запускает среду раскладки, горячие клавиши и панель рабочих столов Rapto внутри этого приложения. Собственные страницы настроек Rapto появятся ниже.",
        runningNow: "Работает: управляет вашими окнами",
        pausedNow: "Пауза: окна не трогаются, сохранённые макеты остаются.",
        notRunning: "Остановлено: окна никто не раскладывает, горячие клавиши не вооружены.",
        needsPermissions: "Rapto нужны «Универсальный доступ» для перемещения, изменения размера и фокуса окон и «Запись экрана» для предпросмотра Window Flow. Выдайте их в «Приватность и защита», затем включите этот переключатель.",
        permissionsHeading: "Разрешения",
        accessibilityPermission: "Универсальный доступ: перемещение, изменение размера и фокус окон",
        screenRecordingPermission: "Запись экрана: живые предпросмотры окон в Window Flow",
        openSettings: "Открыть настройки Rapto",
        pauseTiling: "Поставить раскладку на паузу",
        resumeTiling: "Продолжить раскладку",
        configurationHeading: "Настройки Rapto",
        embeddedNote: "Это собственные страницы Rapto, работающие внутри Sadoyo. Изменения применяются так же, как в отдельном приложении."
    )

    static let es = RaptoFeatureStrings(
        title: "Rapto",
        hubDescription: "El gestor de ventanas en mosaico de Rapto: distribuciones, mosaico automático, arrastrar para encajar, grupos de ventanas, la barra de escritorios y atajos de teclado.",
        toggleName: "Activar el gestor de ventanas Rapto",
        caption: "Sadoyo ejecuta el motor de mosaico, los atajos y la Barra de Escritorios de Rapto dentro de esta app. Las páginas de configuración de Rapto aparecen abajo.",
        runningNow: "En marcha: gestionando tus ventanas",
        pausedNow: "En pausa: las ventanas se quedan tranquilas y los diseños guardados siguen.",
        notRunning: "Detenido: nada ordena ventanas y ningún atajo está armado.",
        needsPermissions: "Rapto necesita Accesibilidad para mover, redimensionar y enfocar ventanas, y Grabación de pantalla para las vistas previas de Window Flow. Concédelos en Privacidad y seguridad y vuelve a activar este interruptor.",
        permissionsHeading: "Permisos",
        accessibilityPermission: "Accesibilidad: mover, redimensionar y enfocar ventanas",
        screenRecordingPermission: "Grabación de pantalla: vistas previas en vivo en Window Flow",
        openSettings: "Abrir los Ajustes de Rapto",
        pauseTiling: "Pausar el mosaico",
        resumeTiling: "Reanudar el mosaico",
        configurationHeading: "Configuración de Rapto",
        embeddedNote: "Estas son las páginas propias de Rapto, funcionando dentro de Sadoyo. Los cambios se aplican como en la app independiente."
    )

    static let sk = RaptoFeatureStrings(
        title: "Rapto",
        hubDescription: "Správca okien s dlaždicami od Rapto: rozloženia, automatické skladanie, presunutie na prichytenie, skupiny okien, panel plôch a klávesové skratky.",
        toggleName: "Zapnúť správcu okien Rapto",
        caption: "Sadoyo spúšťa prostredie skladania, klávesové skratky a Panel plôch Rapto vnútri tejto aplikácie. Vlastné stránky nastavení Rapto sa zobrazia nižšie.",
        runningNow: "Beží: spravuje vaše okná",
        pausedNow: "Pozastavené: okná sa nedotýkajú, uložené rozloženia zostávajú.",
        notRunning: "Zastavené: nič neusporadúva okná a žiadna skratka nie je pripravená.",
        needsPermissions: "Rapto potrebuje Zjednotený prístup na presúvanie, zmenu veľkosti a zameranie okien a Nahrávanie obrazovky pre náhľady Window Flow. Udeľte ich v Súkromí a zabezpečení a prepínač znovu zapnite.",
        permissionsHeading: "Oprávnenia",
        accessibilityPermission: "Zjednotený prístup: presúvať, meniť veľkosť a zamerať okná",
        screenRecordingPermission: "Nahrávanie obrazovky: živé náhľady okien v Window Flow",
        openSettings: "Otvoriť nastavenia Rapto",
        pauseTiling: "Pozastaviť skladanie",
        resumeTiling: "Pokračovať v skladaní",
        configurationHeading: "Nastavenie Rapto",
        embeddedNote: "Toto sú vlastné stránky Rapto, bežia vnútri Sada. Zmeny sa prejavia rovnako ako v samostatnej aplikácii."
    )

    static let de = RaptoFeatureStrings(
        title: "Rapto",
        hubDescription: "Rapto’s Kachel-Fenstermanager: Layouts, automatisches Anordnen, Ziehen zum Andocken, Fenstergruppen, die Desktop-Leiste und Tastaturkürzel.",
        toggleName: "Rapto-Fenstermanager einschalten",
        caption: "Sadoyo führt Rapto’s Anordnungs-Laufzeit, Hotkeys und Desktop-Leiste in dieser App aus. Rapto’s eigene Konfigurationsseiten erscheinen darunter.",
        runningNow: "Läuft: verwaltet deine Fenster",
        pausedNow: "Pausiert: Fenster bleiben in Ruhe, gespeicherte Layouts bleiben.",
        notRunning: "Angehalten: nichts ordnet Fenster, kein Hotkey ist scharf.",
        needsPermissions: "Rapto benötigt Bedienungshilfen zum Bewegen, Größenändern und Fokussieren von Fenstern sowie Bildschirmaufnahme für die Window-Flow-Vorschauen. Gewähre sie in Datenschutz & Sicherheit und schalte den Regler erneut ein.",
        permissionsHeading: "Berechtigungen",
        accessibilityPermission: "Bedienungshilfen: Fenster bewegen, größen und fokussieren",
        screenRecordingPermission: "Bildschirmaufnahme: lebende Fenstervorschauen in Window Flow",
        openSettings: "Rapto-Einstellungen öffnen",
        pauseTiling: "Anordnung pausieren",
        resumeTiling: "Anordnung fortsetzen",
        configurationHeading: "Rapto-Konfiguration",
        embeddedNote: "Das sind Rapto’s eigene Seiten, laufend in Sadoyo. Änderungen wirken wie in der eigenständigen App."
    )

    static let fr = RaptoFeatureStrings(
        title: "Rapto",
        hubDescription: "Le gestionnaire de fenêtres en mosaïque de Rapto \u{A0}: dispositions, agencement automatique, glisser pour ancrer, groupes de fenêtres, barre des bureaux et raccourcis clavier.",
        toggleName: "Activer le gestionnaire de fenêtres Rapto",
        caption: "Sadoyo exécute le moteur d’agencement, les raccourcis et la barre des bureaux de Rapto dans cette app. Les pages de configuration de Rapto apparaissent en dessous.",
        runningNow: "En marche \u{A0}: gère vos fenêtres",
        pausedNow: "En pause \u{A0}: les fenêtres sont tranquilles et les dispositions enregistrées restent.",
        notRunning: "Arrêté \u{A0}: rien n’organise les fenêtres et aucun raccourci n’est armé.",
        needsPermissions: "Rapto a besoin de l’Accessibilité pour déplacer, redimensionner et concentrer les fenêtres, et de l’Enregistrement de l’écran pour les aperçus Window Flow. Accordez-les dans Confidentialité et sécurité, puis réactivez ce commutateur.",
        permissionsHeading: "Autorisations",
        accessibilityPermission: "Accessibilité \u{A0}: déplacer, redimensionner et concentrer les fenêtres",
        screenRecordingPermission: "Enregistrement de l’écran \u{A0}: aperçus en direct dans Window Flow",
        openSettings: "Ouvrir les Réglages de Rapto",
        pauseTiling: "Mettre l’agencement en pause",
        resumeTiling: "Reprendre l’agencement",
        configurationHeading: "Configuration de Rapto",
        embeddedNote: "Ce sont les pages propres à Rapto, exécutées dans Sadoyo. Les changements s’appliquent comme dans l’app autonome."
    )

    static let it = RaptoFeatureStrings(
        title: "Rapto",
        hubDescription: "Il gestore di finestre a mosaico di Rapto: layout, affiancamento automatico, trascinamento per agganciare, gruppi di finestre, la barra dei desktop e scorciatoie da tastiera.",
        toggleName: "Attiva il gestore di finestre Rapto",
        caption: "Sadoyo esegue il motore di affiancamento, le scorciatoie e la Barra dei Desktop di Rapto dentro questa app. Le pagine di configurazione di Rapto compaiono qui sotto.",
        runningNow: "In esecuzione: gestisce le tue finestre",
        pausedNow: "In pausa: le finestre restano tranquille e i layout salvati restano.",
        notRunning: "Fermato: nulla sistema le finestre e nessuna scorciatoia è armata.",
        needsPermissions: "Rapto richiede Accessibilità per spostare, ridimensionare e mettere a fuoco le finestre, e Registrazione dello schermo per le anteprime di Window Flow. Concedile in Privacy e sicurezza, poi riattiva questo interruttore.",
        permissionsHeading: "Permessi",
        accessibilityPermission: "Accessibilità: spostare, ridimensionare e mettere a fuoco le finestre",
        screenRecordingPermission: "Registrazione dello schermo: anteprime live delle finestre in Window Flow",
        openSettings: "Apri le Impostazioni di Rapto",
        pauseTiling: "Metti in pausa l’affiancamento",
        resumeTiling: "Riprendi l’affiancamento",
        configurationHeading: "Configurazione di Rapto",
        embeddedNote: "Queste sono le pagine di Rapto, in esecuzione dentro Sadoyo. Le modifiche si applicano come nell’app autonoma."
    )

    static let ja = RaptoFeatureStrings(
        title: "Rapto",
        hubDescription: "Rapto のタイル型ウィンドウマネージャー：レイアウト、自動タイル化、ドラッグでスナップ、ウィンドウグループ、デスクトップバー、キーボードショートカット。",
        toggleName: "Rapto ウィンドウマネージャーをオンにする",
        caption: "Sadoyo はこのアプリ内で Rapto のタイル化ランタイム、ホットキー、デスクトップバーを実行します。Rapto 自身の設定ページは以下に表示されます。",
        runningNow: "実行中：ウィンドウを管理しています",
        pausedNow: "一時停止中：ウィンドウには干渉せず、保存済みレイアウトは残ります。",
        notRunning: "停止中：ウィンドウを配置するものもなく、ホットキーも待機していません。",
        needsPermissions: "Rapto はウィンドウの移動・サイズ変更・フォーカスのためにアクセシビリティを、Window Flow のプレビューのために画面収録を必要とします。「プライバシーとセキュリティ」で許可し、このスイッチを入れ直してください。",
        permissionsHeading: "権限",
        accessibilityPermission: "アクセシビリティ：ウィンドウの移動、サイズ変更、フォーカス",
        screenRecordingPermission: "画面収録：Window Flow のライブウィンドウプレビュー",
        openSettings: "Rapto の設定を開く",
        pauseTiling: "タイル化を一時停止",
        resumeTiling: "タイル化を再開",
        configurationHeading: "Rapto の設定",
        embeddedNote: "これらは Sadoyo 内で動作している Rapto 自身のページです。変更はスタンドアロンアプリと同じように適用されます。"
    )

    static let ko = RaptoFeatureStrings(
        title: "Rapto",
        hubDescription: "Rapto의 타일형 창 관리자: 레이아웃, 자동 타일링, 드래그로 스냅, 창 그룹, 데스크톱 바, 키보드 단축키.",
        toggleName: "Rapto 창 관리자 켜기",
        caption: "Sadoyo가 이 앱 안에서 Rapto의 타일링 런타임, 단축키, 데스크톱 바를 실행합니다. Rapto의 자체 설정 페이지가 아래에 나타납니다.",
        runningNow: "실행 중: 창을 관리하고 있습니다",
        pausedNow: "일시정지: 창은 그대로 두고, 저장된 레이아웃은 유지됩니다.",
        notRunning: "중지됨: 창을 배열하는 것이 없고 단축키도 준비되지 않았습니다.",
        needsPermissions: "Rapto는 창 이동·크기 조정·포커스를 위해 손쉬운 사용이, Window Flow 미리보기 위해 화면 기록이 필요합니다. 개인정보 보호 및 보안에서 허용한 뒤 이 스위치를 다시 켜세요.",
        permissionsHeading: "권한",
        accessibilityPermission: "손쉬운 사용: 창 이동, 크기 조정, 포커스",
        screenRecordingPermission: "화면 기록: Window Flow의 라이브 창 미리보기",
        openSettings: "Rapto 설정 열기",
        pauseTiling: "타일링 일시정지",
        resumeTiling: "타일링 재개",
        configurationHeading: "Rapto 구성",
        embeddedNote: "이 페이지들은 Sadoyo 안에서 실행되는 Rapto 자체 페이지입니다. 변경 사항은 독립 앱과 동일하게 적용됩니다."
    )

    static let uk = RaptoFeatureStrings(
        title: "Rapto",
        hubDescription: "Тайловий віконний менеджер Rapto: макети, автоматичне компонування, перетягування для прив’язки, групи вікон, панель робочих столів і скорочення клавіатури.",
        toggleName: "Увімкнути віконний менеджер Rapto",
        caption: "Sadoyo запускає середовище компонування, гарячі клавіші та панель робочих столів Rapto всередині цієї застосунку. Власні сторінки налаштувань Rapto з’являться нижче.",
        runningNow: "Працює: керує вашими вікнами",
        pausedNow: "Призупинено: вікна не чіпаються, збережені макети лишаються.",
        notRunning: "Зупинено: ніхто не компонує вікна, жодне скорочення не наготові.",
        needsPermissions: "Rapto потрібен «Універсальний доступ» для переміщення, зміни розміру й фокусу вікон та «Запис екрана» для попереднього перегляду Window Flow. Надайте їх у «Приватність і безпека», потім увімкніть цей перемикач знову.",
        permissionsHeading: "Дозволи",
        accessibilityPermission: "Універсальний доступ: переміщення, зміна розміру та фокус вікон",
        screenRecordingPermission: "Запис екрана: живі попередні перегляди вікон у Window Flow",
        openSettings: "Відкрити налаштування Rapto",
        pauseTiling: "Призупинити компонування",
        resumeTiling: "Продовжити компонування",
        configurationHeading: "Налаштування Rapto",
        embeddedNote: "Це власні сторінки Rapto, що працюють всередині Sadoyo. Зміни застосовуються так само, як в окремому застосунку."
    )

    static let zhHans = RaptoFeatureStrings(
        title: "Rapto",
        hubDescription: "Rapto 的平铺式窗口管理器：布局、自动平铺、拖拽吸附、窗口分组、桌面栏和键盘快捷键。",
        toggleName: "开启 Rapto 窗口管理器",
        caption: "Sadoyo 在本应用内运行 Rapto 的平铺运行时、快捷键和桌面栏。Rapto 自己的配置页面显示在下方。",
        runningNow: "运行中：正在管理你的窗口",
        pausedNow: "已暂停：不干预窗口，已保存的布局保持不变。",
        notRunning: "已停止：没有内容在排列窗口，也没有快捷键在待命。",
        needsPermissions: "Rapto 需要“辅助功能”来移动、调整大小和聚焦窗口，需要“屏幕录制”来显示 Window Flow 的预览。请在“隐私与安全性”中授予，然后重新打开此开关。",
        permissionsHeading: "权限",
        accessibilityPermission: "辅助功能：移动、调整大小和聚焦窗口",
        screenRecordingPermission: "屏幕录制：Window Flow 中的实时窗口预览",
        openSettings: "打开 Rapto 设置",
        pauseTiling: "暂停平铺",
        resumeTiling: "恢复平铺",
        configurationHeading: "Rapto 配置",
        embeddedNote: "这些是 Rapto 自己的页面，在 Sadoyo 内运行。更改的生效方式与独立应用相同。"
    )

    static let zhTW = RaptoFeatureStrings(
        title: "Rapto",
        hubDescription: "Rapto 的平鋪式視窗管理員：版面配置、自動平鋪、拖曳吸附、視窗群組、桌面列與鍵盤快速鍵。",
        toggleName: "開啟 Rapto 視窗管理員",
        caption: "Sadoyo 在本應用程式內執行 Rapto 的平鋪執行環境、快速鍵與桌面列。Rapto 自己的設定頁面顯示在下方。",
        runningNow: "執行中：正在管理你的視窗",
        pausedNow: "已暫停：不干預視窗，已儲存的版面配置保持不變。",
        notRunning: "已停止：沒有內容在排列視窗，也沒有快速鍵在待命。",
        needsPermissions: "Rapto 需要「輔助使用」來移動、調整大小與聚焦視窗，需要「螢幕錄影」來顯示 Window Flow 的預覽。請在「隱私與安全性」中授予，然後重新開啟此開關。",
        permissionsHeading: "權限",
        accessibilityPermission: "輔助使用：移動、調整大小與聚焦視窗",
        screenRecordingPermission: "螢幕錄影：Window Flow 中的即時視窗預覽",
        openSettings: "開啟 Rapto 設定",
        pauseTiling: "暫停平鋪",
        resumeTiling: "恢復平鋪",
        configurationHeading: "Rapto 設定",
        embeddedNote: "這些是 Rapto 自己的頁面，在 Sadoyo 內執行。變更的生效方式與獨立應用程式相同。"
    )

    static let zhHK = RaptoFeatureStrings(
        title: "Rapto",
        hubDescription: "Rapto 嘅平鋪式視窗管理器：版面配置、自動平鋪、拖曳吸附、視窗群組、桌面欄同鍵盤快速鍵。",
        toggleName: "開啟 Rapto 視窗管理器",
        caption: "Sadoyo 喺本應用程式內執行 Rapto 嘅平鋪執行環境、快速鍵同桌面欄。Rapto 自己嘅設定頁面顯示喺下方。",
        runningNow: "運行中：正喺度管理你嘅視窗",
        pausedNow: "已暫停：干預視窗，已儲存嘅版面配置保持不變。",
        notRunning: "已停止：冇嘢排列視窗，亦冇快速鍵喺待命。",
        needsPermissions: "Rapto 需要「輔助使用」嚒移動、調整大小同聚焦視窗，需要「螢幕錄影」嚒顯示 Window Flow 嘅預覽。請喺「私隱同安全性」授予，然後重新開啟呢個開關。",
        permissionsHeading: "權限",
        accessibilityPermission: "輔助使用：移動、調整大小同聚焦視窗",
        screenRecordingPermission: "螢幕錄影：Window Flow 中嘅即時視窗預覽",
        openSettings: "開啟 Rapto 設定",
        pauseTiling: "暫停平鋪",
        resumeTiling: "恢復平鋪",
        configurationHeading: "Rapto 配置",
        embeddedNote: "呢啲係 Rapto 自己嘅頁面，喺 Sadoyo 內執行。變更生效方式同獨立應用程式一樣。"
    )
}
