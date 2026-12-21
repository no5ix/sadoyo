// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// The words of the OmniWM feature: its Features hub tile, the settings page's
/// switch, permission captions, and the button that opens OmniWM's own
/// settings window. The window manager itself is vendored under
/// ThirdParty/OmniWM; its settings window ships with upstream's own
/// (English) UI, so only Sadoyo's words live here.
struct OmniwmFeatureStrings {
    let title: String
    let hubDescription: String
    let toggleName: String
    let caption: String
    let runningNow: String
    let notRunning: String
    let needsPermissions: String
    let permissionsHeading: String
    let accessibilityPermission: String
    let screenRecordingPermission: String
    let openSettings: String
    let configurationNote: String
    let systemRequired: String
}

extension FeatureStrings {
    static func omniwm(_ language: AppLanguage) -> OmniwmFeatureStrings {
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

extension OmniwmFeatureStrings {
    static let enUS = OmniwmFeatureStrings(
        title: "OmniWM",
        hubDescription: "The OmniWM tiling window manager inside Sadoyo: orientation-aware scrolling columns and dwindling splits, per workspace, with hotkeys, rules, and a workspace bar.",
        toggleName: "Turn on the OmniWM window manager",
        caption: "Sadoyo runs OmniWM’s full engine inside this app. OmniWM’s own settings window - hotkeys, layouts, app rules, workspace bar, diagnostics - opens from the button below; its configuration file lives in ~/.config/omniwm.",
        runningNow: "Running: OmniWM is tiling your windows",
        notRunning: "Stopped: OmniWM is not managing windows.",
        needsPermissions: "OmniWM needs Accessibility to move and resize windows and register its hotkeys, and Screen Recording for its overlays. Grant them in Privacy & Security, then reopen this switch.",
        permissionsHeading: "Permissions",
        accessibilityPermission: "Accessibility: manage windows and hotkeys",
        screenRecordingPermission: "Screen Recording: draw overlays (optional)",
        openSettings: "Open OmniWM Settings",
        configurationNote: "Running with the configuration from ~/.config/omniwm. Every OmniWM option is editable in its own settings window.",
        systemRequired: "OmniWM needs macOS 26 or newer; this version of macOS cannot run the engine."
    )

    static let ptBR = OmniwmFeatureStrings(
        title: "OmniWM",
        hubDescription: "O gerenciador de janelas em mosaico OmniWM dentro do Sadoyo: colunas roláveis por orientação e divisões decrescentes, por espaço de trabalho, com atalhos, regras e uma barra de espaços.",
        toggleName: "Ativar o gerenciador de janelas OmniWM",
        caption: "O Sadoyo executa o motor completo do OmniWM neste app. A própria janela de ajustes do OmniWM - atalhos, layouts, regras de apps, barra de espaços, diagnóstico - abre pelo botão abaixo; o arquivo de configuração fica em ~/.config/omniwm.",
        runningNow: "Em execução: o OmniWM está organizando suas janelas",
        notRunning: "Parado: o OmniWM não está gerenciando janelas.",
        needsPermissions: "O OmniWM precisa de Acessibilidade para mover e redimensionar janelas e registrar atalhos, e de Gravação de Tela para seus painéis. Conceda em Privacidade e Segurança e reative esta chave.",
        permissionsHeading: "Permissões",
        accessibilityPermission: "Acessibilidade: gerenciar janelas e atalhos",
        screenRecordingPermission: "Gravação de Tela: desenhar painéis (opcional)",
        openSettings: "Abrir Ajustes do OmniWM",
        configurationNote: "Operando com a configuração de ~/.config/omniwm. Toda opção do OmniWM é editável na própria janela de ajustes.",
        systemRequired: "O OmniWM requer macOS 26 ou mais recente; esta versão do macOS não pode executar o motor."
    )

    static let tr = OmniwmFeatureStrings(
        title: "OmniWM",
        hubDescription: "Sadoyo içindeki OmniWM döşemeli pencere yöneticisi: çalışma alanı başına yön duyarlı kaydırmalı sütunlar ve ikili bölünmeler; kısayollar, kurallar ve bir çalışma alanı çubuğuyla.",
        toggleName: "OmniWM pencere yöneticisini aç",
        caption: "Sadoyo, OmniWM’ın tam motorunu bu uygulamanın içinde çalıştırır. OmniWM’ın kendi ayar penceresi - kısayollar, düzenler, uygulama kuralları, çalışma alanı çubuğu, tanılama - aşağıdaki düğmeyle açılır; yapılandırma dosyası ~/.config/omniwm içindedir.",
        runningNow: "Çalışıyor: OmniWM pencerelerinizi döşüyor",
        notRunning: "Durduruldu: OmniWM pencereleri yönetmiyor.",
        needsPermissions: "OmniWM; pencereleri taşımak, yeniden boyutlandırmak ve kısayolları kaydetmek için Erişilebilirlik, katmanları çizmek için Ekran Kaydı ister. Gizlilik ve Güvenlik’ten izin verin, sonra bu anahtarı yeniden açın.",
        permissionsHeading: "İzinler",
        accessibilityPermission: "Erişilebilirlik: pencereleri ve kısayolları yönet",
        screenRecordingPermission: "Ekran Kaydı: katmanları çiz (isteğe bağlı)",
        openSettings: "OmniWM Ayarlarını Aç",
        configurationNote: "~/.config/omniwm içindeki yapılandırmayla çalışıyor. OmniWM’daki her seçenek kendi ayar penceresinden düzenlenebilir.",
        systemRequired: "OmniWM macOS 26 veya daha yenisini ister; bu macOS sürümü motoru çalıştıramaz."
    )

    static let ru = OmniwmFeatureStrings(
        title: "OmniWM",
        hubDescription: "Менеджер окон OmniWM с плиточной раскладкой внутри Sadoyo: прокручиваемые колонки с учётом ориентации и двоичные деления для каждого рабочего пространства, с горячими клавишами, правилами и панелью пространств.",
        toggleName: "Включить менеджер окон OmniWM",
        caption: "Sadoyo запускает полный движок OmniWM внутри этого приложения. Собственное окно настроек OmniWM - горячие клавиши, раскладки, правила приложений, панель пространств, диагностика - открывается кнопкой ниже; файл настройки лежит в ~/.config/omniwm.",
        runningNow: "Работает: OmniWM управляет вашими окнами",
        notRunning: "Остановлено: OmniWM не управляет окнами.",
        needsPermissions: "OmniWM нужны «Универсальный доступ» для перемещения и изменения окон и регистрации горячих клавиш и «Запись экрана» для его наложений. Выдайте их в «Конфиденциальности и безопасности», затем снова включите этот переключатель.",
        permissionsHeading: "Разрешения",
        accessibilityPermission: "Универсальный доступ: окна и горячие клавиши",
        screenRecordingPermission: "Запись экрана: отрисовка наложений (необязательно)",
        openSettings: "Открыть настройки OmniWM",
        configurationNote: "Работает с настройкой из ~/.config/omniwm. Каждый параметр OmniWM редактируется в его собственном окне настроек.",
        systemRequired: "OmniWM требует macOS 26 или новее; эта версия macOS не может запустить движок."
    )

    static let es = OmniwmFeatureStrings(
        title: "OmniWM",
        hubDescription: "El gestor de ventanas en mosaico OmniWM dentro de Sadoyo: columnas deslizables según la orientación y divisiones binarias por espacio de trabajo, con atajos, reglas y una barra de espacios.",
        toggleName: "Activar el gestor de ventanas OmniWM",
        caption: "Sadoyo ejecuta el motor completo de OmniWM dentro de esta app. La propia ventana de ajustes de OmniWM - atajos, distribuciones, reglas de apps, barra de espacios, diagnóstico - se abre con el botón de abajo; su archivo de configuración está en ~/.config/omniwm.",
        runningNow: "En ejecución: OmniWM está mosaiqueando tus ventanas",
        notRunning: "Detenido: OmniWM no está gestionando ventanas.",
        needsPermissions: "OmniWM necesita Accesibilidad para mover y redimensionar ventanas y registrar atajos, y Grabación de pantalla para sus superposiciones. Concédelas en Privacidad y seguridad y vuelve a activar este interruptor.",
        permissionsHeading: "Permisos",
        accessibilityPermission: "Accesibilidad: gestionar ventanas y atajos",
        screenRecordingPermission: "Grabación de pantalla: dibujar superposiciones (opcional)",
        openSettings: "Abrir ajustes de OmniWM",
        configurationNote: "Funciona con la configuración de ~/.config/omniwm. Cada opción de OmniWM es editable en su propia ventana de ajustes.",
        systemRequired: "OmniWM necesita macOS 26 o más reciente; esta versión de macOS no puede ejecutar el motor."
    )

    static let sk = OmniwmFeatureStrings(
        title: "OmniWM",
        hubDescription: "Dlaždicový správca okien OmniWM v aplikácii Sadoyo: orientáciou riadené posuvné stĺpce a binárne delenia pre každý pracovný priestor, s klávesovými skratkami, pravidlami a panelom prác.",
        toggleName: "Zapnúť správcu okien OmniWM",
        caption: " Sadoyo spúšťa plný engine OmniWM v tejto aplikácii. Vlastné nastavenia OmniWM - klávesové skratky, rozloženia, pravidlá aplikácií, panel prác, diagnostika - sa otvoria tlačidlom nižšie; konfiguračný súbor je v ~/.config/omniwm.",
        runningNow: "Beží: OmniWM dlaždí vaše okná",
        notRunning: "Zastavené: OmniWM nespravuje okná.",
        needsPermissions: "OmniWM potrebuje Zjednotený prístup na presúvanie a zmenu veľkosti okien a registráciu skratiek a Nahrávanie obrazovky na svoje prekrytia. Udeľte ich v Súkromí a zabezpečení a prepínač znova zapnite.",
        permissionsHeading: "Oprávnenia",
        accessibilityPermission: "Zjednotený prístup: správa okien a skratiek",
        screenRecordingPermission: "Nahrávanie obrazovky: kreslenie prekrytí (voliteľné)",
        openSettings: "Otvoriť nastavenia OmniWM",
        configurationNote: "Beží s konfiguráciou z ~/.config/omniwm. Každá voľba OmniWM sa dá upraviť v jeho vlastnom okne nastavení.",
        systemRequired: "OmniWM vyžaduje macOS 26 alebo novší; táto verzia macOS nedokáže spustiť engine."
    )

    static let de = OmniwmFeatureStrings(
        title: "OmniWM",
        hubDescription: "Der kachelnde Fenstermanager OmniWM in Sadoyo: ausrichtungs-bewusste Scroll-Spalten und halbierende Teilungen je Arbeitsbereich, mit Hotkeys, Regeln und Workspace-Leiste.",
        toggleName: "OmniWM-Fenstermanager aktivieren",
        caption: "Sadoyo führt OmnimWMs vollständige Engine in dieser App. OmnimWMs eigenes Einstellungsfenster - Hotkeys, Layouts, App-Regeln, Workspace-Leiste, Diagnose - öffnet der Button unten; die Konfigurationsdatei liegt in ~/.config/omniwm.",
        runningNow: "Läuft: OmniWM kachelt deine Fenster",
        notRunning: "Angehalten: OmniWM verwaltet keine Fenster.",
        needsPermissions: "OmniWM benötigt Bedienungshilfen zum Verschieben und Skalieren von Fenstern und zum Registrieren der Hotkeys sowie Bildschirmaufnahme für seine Überlagerungen. Gewähre beides in Datenschutz & Sicherheit und aktiviere den Schalter erneut.",
        permissionsHeading: "Berechtigungen",
        accessibilityPermission: "Bedienungshilfen: Fenster und Hotkeys verwalten",
        screenRecordingPermission: "Bildschirmaufnahme: Überlagerungen zeichnen (optional)",
        openSettings: "OmniWM-Einstellungen öffnen",
        configurationNote: "Läuft mit der Konfiguration aus ~/.config/omniwm. Jede OmniWM-Option ist im eigenen Einstellungsfenster bearbeitbar.",
        systemRequired: "OmniWM verlangt macOS 26 oder neuer; diese macOS-Version kann die Engine nicht ausführen."
    )

    static let fr = OmniwmFeatureStrings(
        title: "OmniWM",
        hubDescription: "Le gestionnaire de fenêtres en mosaïque OmniWM dans Sadoyo : colonnes défilantes sensibles à l’orientation et partages binaires par espace de travail, avec raccourcis, règles et barre d’espaces.",
        toggleName: "Activer le gestionnaire de fenêtres OmniWM",
        caption: "Sadoyo exécute le moteur complet d’OmniWM dans cette application. La propre fenêtre de réglages d’OmniWM - raccourcis, dispositions, règles d’apps, barre d’espaces, diagnostic - s’ouvre par le bouton ci-dessous ; son fichier de configuration est dans ~/.config/omniwm.",
        runningNow: "En cours : OmniWM dispose vos fenêtres",
        notRunning: "Arrêté : OmniWM ne gère pas les fenêtres.",
        needsPermissions: "OmniWM a besoin de l’Accessibilité pour déplacer et redimensionner les fenêtres et enregistrer les raccourcis, et de l’Enregistrement de l’écran pour ses incrustations. Accordez-les dans Confidentialité et sécurité, puis réactivez ce commutateur.",
        permissionsHeading: "Autorisations",
        accessibilityPermission: "Accessibilité : gérer fenêtres et raccourcis",
        screenRecordingPermission: "Enregistrement de l’écran : dessiner les incrustations (facultatif)",
        openSettings: "Ouvrir les réglages OmniWM",
        configurationNote: "Fonctionne avec la configuration de ~/.config/omniwm. Chaque option d’OmniWM s’édite dans sa propre fenêtre de réglages.",
        systemRequired: "OmniWM exige macOS 26 ou plus récent ; cette version de macOS ne peut pas exécuter le moteur."
    )

    static let it = OmniwmFeatureStrings(
        title: "OmniWM",
        hubDescription: "Il gestore di finestre a mosaico OmniWM dentro Sadoyo: colonne scorrevoli orientate e divisioni binarie per spazio di lavoro, con scorciatoie, regole e barra degli spazi.",
        toggleName: "Attiva il gestore di finestre OmniWM",
        caption: "Sadoyo esegue il motore completo di OmniWM in questa app. La finestra di impostazioni di OmniWM - scorciatoie, layout, regole delle app, barra degli spazi, diagnostica - si apre col pulsante qui sotto; il file di configurazione è in ~/.config/omniwm.",
        runningNow: "In esecuzione: OmniWM sta affiancando le finestre",
        notRunning: "Fermato: OmniWM non gestisce le finestre.",
        needsPermissions: "OmniWM richiede Accessibilità per spostare e ridimensionare le finestre e registrare le scorciatoie, e Registrazione schermo per le sue sovrapposizioni. Concedili in Privacy e sicurezza, riattiva l’interruttore.",
        permissionsHeading: "Permessi",
        accessibilityPermission: "Accessibilità: gestisci finestre e scorciatoie",
        screenRecordingPermission: "Registrazione schermo: disegna sovrapposizioni (facoltativo)",
        openSettings: "Apri le impostazioni di OmniWM",
        configurationNote: "In esecuzione con la configurazione da ~/.config/omniwm. Ogni opzione di OmniWM è modificabile nella sua finestra di impostazioni.",
        systemRequired: "OmniWM richiede macOS 26 o successivo; questa versione di macOS non può eseguire il motore."
    )

    static let ja = OmniwmFeatureStrings(
        title: "OmniWM",
        hubDescription: "Sadoyo の中に動く OmniWM タイル式ウィンドウマネージャー：ワークスペースごとに方向対応のスクロール列と二分分割を、ホットキー・ルール・ワークスペースバー付きで提供します。",
        toggleName: "OmniWM ウィンドウマネージャーをオンにする",
        caption: "Sadoyo は OmniWM の完全なエンジンをこのアプリ内で動かします。OmniWM 自身の設定ウィンドウ（ホットキー、レイアウト、アプリルール、ワークスペースバー、診断）は下のボタンから開き、設定ファイルは ~/.config/omniwm に置かれます。",
        runningNow: "実行中：OmniWM がウィンドウをタイル化しています",
        notRunning: "停止中：OmniWM はウィンドウを管理していません。",
        needsPermissions: "OmniWM はウィンドウの移動・リサイズとホットキー登録にアクセシビリティを、オーバーレイの描画に画面収録を必要とします。プライバシーとセキュリティで許可した後、このスイッチを再度オンにしてください。",
        permissionsHeading: "権限",
        accessibilityPermission: "アクセシビリティ：ウィンドウとホットキーの管理",
        screenRecordingPermission: "画面収録：オーバーレイの描画（任意）",
        openSettings: "OmniWM 設定を開く",
        configurationNote: "~/.config/omniwm の設定で実行中です。OmniWM の全オプションは自身の設定ウィンドウで編集できます。",
        systemRequired: "OmniWM は macOS 26 以降が必要です。この macOS ではエンジンを実行できません。"
    )

    static let ko = OmniwmFeatureStrings(
        title: "OmniWM",
        hubDescription: "Sadoyo 안에서 동작하는 OmniWM 타일링 창 관리자: 작업 공간별 방향 인식 스크롤 열과 이분 분할, 단축키·규칙·작업 공간 표시줄 포함.",
        toggleName: "OmniWM 창 관리자 켜기",
        caption: "Sadoyo는 이 앱 안에서 OmniWM의 완전한 엔진을 실행합니다. OmniWM의 설정 창(단축키, 레이아웃, 앱 규칙, 작업 공간 표시줄, 진단)은 아래 버튼으로 열리며, 설정 파일은 ~/.config/omniwm에 있습니다.",
        runningNow: "실행 중: OmniWM이 창을 타일링하고 있습니다",
        notRunning: "중지됨: OmniWM이 창을 관리하지 않습니다.",
        needsPermissions: "OmniWM은 창 이동·크기 조정과 단축키 등록을 위해 손쉬운 사용이, 오버레이 그리기를 위해 화면 기록이 필요합니다. 개인 정보 보호 및 보안에서 허용한 뒤 이 스위치를 다시 켜세요.",
        permissionsHeading: "권한",
        accessibilityPermission: "손쉬운 사용: 창과 단축키 관리",
        screenRecordingPermission: "화면 기록: 오버레이 그리기 (선택)",
        openSettings: "OmniWM 설정 열기",
        configurationNote: "~/.config/omniwm의 설정으로 실행 중입니다. OmniWM의 모든 옵션은 자체 설정 창에서 편집할 수 있습니다.",
        systemRequired: "OmniWM은 macOS 26 이상이 필요합니다. 이 macOS 버전은 엔진을 실행할 수 없습니다."
    )

    static let uk = OmniwmFeatureStrings(
        title: "OmniWM",
        hubDescription: "Плитковий менеджер вікон OmniWM у складі Sadoyo: прокручувані колонки з урахуванням орієнтації та бінарні поділи для кожного робочого простору, із гарячими клавішами, правилами й панеллю просторів.",
        toggleName: "Увімкнути менеджер вікон OmniWM",
        caption: "Sadoyo запускає повний рушій OmniWM у цьому застосунку. Власне вікно налаштувань OmniWM - гарячі клавіші, розкладки, правила застосунків, панель просторів, діагностика - відкривається кнопкою нижче; файл налаштувань лежить у ~/.config/omniwm.",
        runningNow: "Працює: OmniWM впорядковує ваші вікна",
        notRunning: "Зупинено: OmniWM не керує вікнами.",
        needsPermissions: "OmniWM потрібен «Універсальний доступ» для переміщення й зміни розміру вікон та реєстрації гарячих клавіш і «Запис екрана» для його накладань. Надайте їх у «Приватності та захисті», потім увімкніть цей перемикач знову.",
        permissionsHeading: "Дозволи",
        accessibilityPermission: "Універсальний доступ: керування вікнами та гарячими клавішами",
        screenRecordingPermission: "Запис екрана: малювання накладань (необов’язково)",
        openSettings: "Відкрити налаштування OmniWM",
        configurationNote: "Працює з налаштуваннями з ~/.config/omniwm. Кожну опцію OmniWM можна редагувати у власному вікні налаштувань.",
        systemRequired: "OmniWM потребує macOS 26 або новішої; ця версія macOS не може запустити рушій."
    )

    static let zhHans = OmniwmFeatureStrings(
        title: "OmniWM",
        hubDescription: "运行在 Sadoyo 内的 OmniWM 平铺窗口管理器：按工作区提供感知方向的滚动列与二分分割，配备快捷键、规则与工作区栏。",
        toggleName: "开启 OmniWM 窗口管理器",
        caption: "Sadoyo 在本应用内运行 OmniWM 的完整引擎。OmniWM 自身的设置窗口（快捷键、布局、应用规则、工作区栏、诊断）通过下方按钮打开；其配置文件位于 ~/.config/omniwm。",
        runningNow: "正在运行：OmniWM 正在平铺你的窗口",
        notRunning: "已停止：OmniWM 未在管理窗口。",
        needsPermissions: "OmniWM 需要“辅助功能”来移动和调整窗口、注册快捷键，需要“屏幕录制”来绘制其叠加层。请在“隐私与安全性”中授权，然后重新打开此开关。",
        permissionsHeading: "权限",
        accessibilityPermission: "辅助功能：管理窗口与快捷键",
        screenRecordingPermission: "屏幕录制：绘制叠加层（可选）",
        openSettings: "打开 OmniWM 设置",
        configurationNote: "正在使用 ~/.config/omniwm 中的配置运行。OmniWM 的每个选项都可在其自身的设置窗口中编辑。",
        systemRequired: "OmniWM 需要 macOS 26 或更新版本；当前 macOS 无法运行该引擎。"
    )

    static let zhTW = OmniwmFeatureStrings(
        title: "OmniWM",
        hubDescription: "執行於 Sadoyo 內的 OmniWM 平鋪視窗管理員：依工作區提供感知方向的捲動欄與二分分割，配備快速鍵、規則與工作區列。",
        toggleName: "開啟 OmniWM 視窗管理員",
        caption: "Sadoyo 在本應用程式內執行 OmniWM 的完整引擎。OmniWM 自身的設定視窗（快速鍵、版面配置、應用程式規則、工作區列、診斷）透過下方按鈕開啟；其設定檔案位於 ~/.config/omniwm。",
        runningNow: "執行中：OmniWM 正在平鋪你的視窗",
        notRunning: "已停止：OmniWM 未在管理視窗。",
        needsPermissions: "OmniWM 需要「輔助使用」來移動與調整視窗、註冊快速鍵，需要「螢幕錄製」來繪製其疊加層。請在「隱私與安全性」中授權，然後重新開啟此開關。",
        permissionsHeading: "權限",
        accessibilityPermission: "輔助使用：管理視窗與快速鍵",
        screenRecordingPermission: "螢幕錄製：繪製疊加層（選用）",
        openSettings: "開啟 OmniWM 設定",
        configurationNote: "正在使用 ~/.config/omniwm 中的設定執行。OmniWM 的每個選項皆可在其自身的設定視窗中編輯。",
        systemRequired: "OmniWM 需要 macOS 26 或更新版本；目前的 macOS 無法執行此引擎。"
    )

    static let zhHK = OmniwmFeatureStrings(
        title: "OmniWM",
        hubDescription: "喺 Sadoyo 入面運行嘅 OmniWM 平鋪視窗管理器：按工作區提供感知方向嘅捲動欄同二分分割，配備快捷鍵、規則同工作區欄。",
        toggleName: "開啟 OmniWM 視窗管理器",
        caption: "Sadoyo 喺呢個 App 入面運行 OmniWM 嘅完整引擎。OmniWM 自身嘅設置視窗（快捷鍵、佈局、App 規則、工作區欄、診斷）撳下面個按鈕開啟；設置檔案喺 ~/.config/omniwm。",
        runningNow: "運行緊：OmniWM 正喺度平鋪你嘅視窗",
        notRunning: "已停止：OmniWM 冇喺度管理視窗。",
        needsPermissions: "OmniWM 需要「無障礙功能」去移動同調整視窗、登記快捷鍵，需要「螢幕記錄」去畫疊加層。請喺「私隱同安全性」授權，然後重新開啟呢個開關。",
        permissionsHeading: "權限",
        accessibilityPermission: "無障礙功能：管理視窗同快捷鍵",
        screenRecordingPermission: "螢幕記錄：畫疊加層（可選）",
        openSettings: "開啟 OmniWM 設置",
        configurationNote: "正用 ~/.config/omniwm 入面嘅設置運行。OmniWM 每個選項都可以喺佢自身嘅設置視窗編輯。",
        systemRequired: "OmniWM 需要 macOS 26 或者更新版本；而家嘅 macOS 運行唔到呢個引擎。"
    )
}
