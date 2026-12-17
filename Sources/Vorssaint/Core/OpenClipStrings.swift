// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// The words of the OpenClip feature: its Features hub tile, the settings page's
/// switch, permission captions, and the menu bar dropdown. The OpenClip engine
/// itself is vendored under ThirdParty/OpenClip and keeps its own string
/// catalogs inside the embedded configuration pages; only Sadoyo's own words
/// live here.
struct OpenClipFeatureStrings {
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
    let showPopup: String
    let configurationHeading: String
    let embeddedNote: String
}

extension FeatureStrings {
    static func openClip(_ language: AppLanguage) -> OpenClipFeatureStrings {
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

extension OpenClipFeatureStrings {
    static let enUS = OpenClipFeatureStrings(
        title: "OpenClip",
        hubDescription: "OpenClip’s selection action bar: a floating bar at your cursor that copies, pastes, searches, and transforms the text you select.",
        toggleName: "Turn on the OpenClip engine",
        caption: "Sadoyo runs OpenClip’s selection monitor, action popup, and hotkeys inside this app. OpenClip’s own configuration pages appear below.",
        runningNow: "Running: watching your selections",
        notRunning: "Stopped: nothing is watched and no hotkey is armed.",
        needsPermissions: "OpenClip needs Accessibility to watch selections and paste results. Grant it in Privacy & Security, then reopen this switch.",
        permissionsHeading: "Permissions",
        accessibilityPermission: "Accessibility: read selections, paste results",
        screenRecordingPermission: "Screen Recording: text capture from screen (OCR)",
        openSettings: "Open OpenClip Settings",
        showPopup: "Show the popup at the frontmost app",
        configurationHeading: "OpenClip configuration",
        embeddedNote: "These are OpenClip’s own pages, running inside Sadoyo. Changes apply immediately."
    )
    static let ptBR = OpenClipFeatureStrings(
        title: "OpenClip",
        hubDescription: "A barra de ações de seleção do OpenClip: uma barra flutuante ao lado do cursor que copia, cola, pesquisa e transforma o texto selecionado.",
        toggleName: "Ativar o mecanismo do OpenClip",
        caption: "O Sadoyo executa o monitor de seleção, o popup de ações e os atalhos do OpenClip neste aplicativo. As páginas de configuração do OpenClip aparecem abaixo.",
        runningNow: "Em execução: observando suas seleções",
        notRunning: "Parado: nada é observado e nenhum atalho está armado.",
        needsPermissions: "O OpenClip precisa de Acessibilidade para ler seleções e colar resultados. Conceda em Privacidade e Segurança e reative esta chave.",
        permissionsHeading: "Permissões",
        accessibilityPermission: "Acessibilidade: ler seleções, colar resultados",
        screenRecordingPermission: "Gravação de Tela: captura de texto da tela (OCR)",
        openSettings: "Abrir os Ajustes do OpenClip",
        showPopup: "Mostrar o popup no aplicativo em primeiro plano",
        configurationHeading: "Configuração do OpenClip",
        embeddedNote: "Estas são as páginas do próprio OpenClip, executando dentro do Sadoyo. As alterações se aplicam na hora."
    )
    static let tr = OpenClipFeatureStrings(
        title: "OpenClip",
        hubDescription: "OpenClip’ın seçim eylem çubuğu: imlecin yanında beliren, seçtiğiniz metni kopyalayan, yapıştıran, aratan ve dönüştüren yüzen bir çubuk.",
        toggleName: "OpenClip motorunu aç",
        caption: "Sadoyo, OpenClip’ın seçim izleyicisini, eylem penceresini ve kısayollarını bu uygulamanın içinde çalıştırır. OpenClip’ın kendi ayar sayfaları aşağıda görünür.",
        runningNow: "Çalışıyor: seçimler izleniyor",
        notRunning: "Durduruldu: hiçbir şey izlenmiyor ve kısayollar hazır değil.",
        needsPermissions: "OpenClip, seçimleri okumak ve sonuçları yapıştırmak için Erişilebilirlik ister. Gizlilik ve Güvenlik bölümünde izin verin, sonra bu anahtarı yeniden açın.",
        permissionsHeading: "İzinler",
        accessibilityPermission: "Erişilebilirlik: seçimleri oku, sonuçları yapıştır",
        screenRecordingPermission: "Ekran Kaydı: ekrandan metin alma (OCR)",
        openSettings: "OpenClip Ayarlarını Aç",
        showPopup: "Öndeki uygulamada pencereyi göster",
        configurationHeading: "OpenClip yapılandırması",
        embeddedNote: "Bunlar OpenClip’ın kendi sayfalarıdır, Sadoyo içinde çalışır. Değişiklikler hemen uygulanır."
    )
    static let ru = OpenClipFeatureStrings(
        title: "OpenClip",
        hubDescription: "Панель действий выделения OpenClip: плавающая панель у курсора, которая копирует, вставляет, ищет и преобразует выделенный текст.",
        toggleName: "Включить движок OpenClip",
        caption: "Sadoyo запускает монитор выделения, всплывающую панель и горячие клавиши OpenClip внутри этого приложения. Собственные страницы настроек OpenClip находятся ниже.",
        runningNow: "Работает: выделения отслеживаются",
        notRunning: "Остановлено: ничего не отслеживается, горячие клавиши выключены.",
        needsPermissions: "OpenClip нужны права Специального доступа для чтения выделений и вставки результатов. Выдайте их в «Конфиденциальность и безопасность», затем включите этот переключатель снова.",
        permissionsHeading: "Разрешения",
        accessibilityPermission: "Специальный доступ: чтение выделений, вставка",
        screenRecordingPermission: "Запись экрана: распознавание текста (OCR)",
        openSettings: "Открыть настройки OpenClip",
        showPopup: "Показать панель в активном приложении",
        configurationHeading: "Настройки OpenClip",
        embeddedNote: "Это собственные страницы OpenClip, работающие внутри Sadoyo. Изменения применяются сразу."
    )
    static let es = OpenClipFeatureStrings(
        title: "OpenClip",
        hubDescription: "La barra de acciones de selección de OpenClip: una barra flotante junto al cursor que copia, pega, busca y transforma el texto seleccionado.",
        toggleName: "Activar el motor de OpenClip",
        caption: "Sadoyo ejecuta el monitor de selección, la ventana de acciones y los atajos de OpenClip dentro de esta app. Las páginas de configuración de OpenClip aparecen abajo.",
        runningNow: "En ejecución: observando tus selecciones",
        notRunning: "Detenido: nada se observa y ningún atajo está activo.",
        needsPermissions: "OpenClip necesita Accesibilidad para leer selecciones y pegar resultados. Concedela en Privacidad y seguridad, y vuelve a activar este interruptor.",
        permissionsHeading: "Permisos",
        accessibilityPermission: "Accesibilidad: leer selecciones, pegar resultados",
        screenRecordingPermission: "Grabación de pantalla: captura de texto (OCR)",
        openSettings: "Abrir ajustes de OpenClip",
        showPopup: "Mostrar la ventana en la app activa",
        configurationHeading: "Configuración de OpenClip",
        embeddedNote: "Estas son las páginas propias de OpenClip, ejecutándose dentro de Sadoyo. Los cambios se aplican de inmediato."
    )
    static let sk = OpenClipFeatureStrings(
        title: "OpenClip",
        hubDescription: "Panel akcií výberu OpenClip: plávajúca lišta pri kurzore, ktorá kopíruje, vkladá, hľadá a premieňa vybraný text.",
        toggleName: "Zapnúť motor OpenClip",
        caption: "Sadoyo spúšťa monitor výberu, kontextové okno akcií a klávesové skratky OpenClip vnútri tejto aplikácie. Vlastné stránky nastavení OpenClip sú nižšie.",
        runningNow: "Beží: výbery sa sledujú",
        notRunning: "Zastavené: nič sa nesleduje a žiadna skratka nie je aktívna.",
        needsPermissions: "OpenClip potrebuje Prístup pre handikapovaných na čítanie výberov a vkladanie výsledkov. Udeľte ho v časti Súkromie a zabezpečenie, potom prepínač znovu zapnite.",
        permissionsHeading: "Oprávnenia",
        accessibilityPermission: "Prístupnosť: čítanie výberov, vkladanie",
        screenRecordingPermission: "Záznam obrazovky: rozpoznávanie textu (OCR)",
        openSettings: "Otvoriť nastavenia OpenClip",
        showPopup: "Zobraziť okno v aktívnej aplikácii",
        configurationHeading: "Konfigurácia OpenClip",
        embeddedNote: "Toto sú vlastné stránky OpenClip, bežiace vnútri Sadoyo. Zmeny sa aplikujú okamžite."
    )
    static let de = OpenClipFeatureStrings(
        title: "OpenClip",
        hubDescription: "Die Auswahl-Aktionsleiste von OpenClip: eine schwimmende Leiste am Cursor, die markierten Text kopiert, einfügt, sucht und umwandelt.",
        toggleName: "OpenClip-Engine aktivieren",
        caption: "Sadoyo startet den Auswahmonitor, das Aktions-Popup und die Hotkeys von OpenClip innerhalb dieser App. Die eigenen Konfigurationsseiten von OpenClip erscheinen unten.",
        runningNow: "Läuft: Auswahlen werden beobachtet",
        notRunning: "Angehalten: nichts wird beobachtet, keine Hotkeys scharf.",
        needsPermissions: "OpenClip benötigt Bedienungshilfen, um Auswahlen zu lesen und Ergebnisse einzufügen. Erteilen Sie sie in Datenschutz & Sicherheit und aktivieren Sie den Schalter erneut.",
        permissionsHeading: "Berechtigungen",
        accessibilityPermission: "Bedienungshilfen: Auswahlen lesen, Ergebnisse einfügen",
        screenRecordingPermission: "Bildschirmaufnahme: Text vom Bildschirm (OCR)",
        openSettings: "OpenClip-Einstellungen öffnen",
        showPopup: "Popup in der vordersten App anzeigen",
        configurationHeading: "OpenClip-Konfiguration",
        embeddedNote: "Dies sind die eigenen Seiten von OpenClip, laufend in Sadoyo. Änderungen wirken sofort."
    )
    static let fr = OpenClipFeatureStrings(
        title: "OpenClip",
        hubDescription: "La barre d’actions de sélection d’OpenClip : une barre flottante près du curseur qui copie, colle, recherche et transforme le texte sélectionné.",
        toggleName: "Activer le moteur OpenClip",
        caption: "Sadoyo exécute le moniteur de sélection, la fenêtre d’actions et les raccourcis d’OpenClip dans cette application. Les pages de configuration d’OpenClip apparaissent ci-dessous.",
        runningNow: "En cours : vos sélections sont surveillées",
        notRunning: "Arrêté : rien n’est surveillé, aucun raccourci armé.",
        needsPermissions: "OpenClip a besoin de l’Accessibilité pour lire les sélections et coller les résultats. Accordez-la dans Confidentialité et sécurité, puis réactivez ce commutateur.",
        permissionsHeading: "Autorisations",
        accessibilityPermission: "Accessibilité : lire les sélections, coller les résultats",
        screenRecordingPermission: "Enregistrement de l’écran : capture de texte (OCR)",
        openSettings: "Ouvrir les réglages d’OpenClip",
        showPopup: "Afficher la fenêtre dans l’application active",
        configurationHeading: "Configuration d’OpenClip",
        embeddedNote: "Ce sont les pages propres d’OpenClip, exécutées dans Sadoyo. Les modifications s’appliquent aussitôt."
    )
    static let it = OpenClipFeatureStrings(
        title: "OpenClip",
        hubDescription: "La barra delle azioni di selezione di OpenClip: una barra fluttuante accanto al cursore che copia, incolla, cerca e trasforma il testo selezionato.",
        toggleName: "Attiva il motore OpenClip",
        caption: "Sadoyo esegue il monitor delle selezioni, la finestra delle azioni e le scorciatoie di OpenClip dentro questa app. Le pagine di configurazione di OpenClip compaiono qui sotto.",
        runningNow: "In esecuzione: le selezioni sono osservate",
        notRunning: "Fermato: nulla è osservato e nessuna scorciatoia è attiva.",
        needsPermissions: "OpenClip richiede Accessibilità per leggere le selezioni e incollare i risultati. Concedila in Privacy e sicurezza, poi riattiva questo interruttore.",
        permissionsHeading: "Autorizzazioni",
        accessibilityPermission: "Accessibilità: leggere selezioni, incollare risultati",
        screenRecordingPermission: "Registrazione schermo: cattura di testo (OCR)",
        openSettings: "Apri le impostazioni di OpenClip",
        showPopup: "Mostra la finestra nell’app attiva",
        configurationHeading: "Configurazione di OpenClip",
        embeddedNote: "Queste sono le pagine proprie di OpenClip, in esecuzione dentro Sadoyo. Le modifiche si applicano subito."
    )
    static let ja = OpenClipFeatureStrings(
        title: "OpenClip",
        hubDescription: "OpenClipの選択アクションバー: カーソルのそばに現れ、選択したテキストのコピー、貼り付け、検索、変換を行うフローティングバー。",
        toggleName: "OpenClipエンジンをオンにする",
        caption: "Sadoyo内でOpenClipの選択モニタ、アクションポップアップ、ホットキーを実行します。OpenClip自身の設定ページは下に表示されます。",
        runningNow: "実行中: 選択を監視しています",
        notRunning: "停止中: 監視はなく、ホットキーも無効です。",
        needsPermissions: "OpenClipは選択の読み取りと結果の貼り付けにアクセシビリティを必要とします。プライバシーとセキュリティで許可し、このスイッチを再度オンにしてください。",
        permissionsHeading: "権限",
        accessibilityPermission: "アクセシビリティ: 選択の読み取り、貼り付け",
        screenRecordingPermission: "画面収録: 画面からの文字認識 (OCR)",
        openSettings: "OpenClipの設定を開く",
        showPopup: "最前面のアプリでポップアップを表示",
        configurationHeading: "OpenClipの設定",
        embeddedNote: "これらはSadoyo内で動作するOpenClip自身のページです。変更はすぐ反映されます。"
    )
    static let ko = OpenClipFeatureStrings(
        title: "OpenClip",
        hubDescription: "OpenClip의 선택 작업 바: 커서 옆에 뜨는 플로팅 바에서 선택한 텍스트를 복사하고 붙여넣고 검색하고 변환합니다.",
        toggleName: "OpenClip 엔진 켜기",
        caption: "Sadoyo 안에서 OpenClip의 선택 감시, 작업 팝업, 단축키가 실행됩니다. OpenClip의 고유 설정 페이지가 아래에 나타납니다.",
        runningNow: "실행 중: 선택을 감시하는 중",
        notRunning: "중지됨: 감시 없음, 단축키도 꺼져 있음.",
        needsPermissions: "OpenClip은 선택 읽기와 붙여넣기에 손쉬운 사용 권한이 필요합니다. 개인 정보 보호 및 보안에서 허용한 뒤 이 스위치를 다시 켜세요.",
        permissionsHeading: "권한",
        accessibilityPermission: "손쉬운 사용: 선택 읽기, 붙여넣기",
        screenRecordingPermission: "화면 기록: 화면 텍스트 인식 (OCR)",
        openSettings: "OpenClip 설정 열기",
        showPopup: "가장 앞의 앱에서 팝업 표시",
        configurationHeading: "OpenClip 구성",
        embeddedNote: "이 페이지들은 Sadoyo 안에서 실행되는 OpenClip 자체 페이지입니다. 변경은 즉시 적용됩니다."
    )
    static let uk = OpenClipFeatureStrings(
        title: "OpenClip",
        hubDescription: "Панель дій вибору OpenClip: плаваюча панель біля курсора, яка копіює, вставляє, шукає та перетворює виділений текст.",
        toggleName: "Увімкнути рушій OpenClip",
        caption: "Sadoyo запускає монітор виділень, спливаючу панель дій і гарячі клавіші OpenClip у цьому застосунку. Власні сторінки налаштувань OpenClip нижче.",
        runningNow: "Працює: виділення відстежуються",
        notRunning: "Зупинено: нічого не відстежується, гарячі клавіші вимкнено.",
        needsPermissions: "OpenClip потребує Спеціального доступу, щоб читати виділення та вставляти результати. Надайте його в розділі Приватність і безпека, потім увімкніть цей перемикач знову.",
        permissionsHeading: "Дозволи",
        accessibilityPermission: "Спеціальний доступ: читання виділень, вставка",
        screenRecordingPermission: "Запис екрана: розпізнавання тексту (OCR)",
        openSettings: "Відкрити налаштування OpenClip",
        showPopup: "Показати панель у активному застосунку",
        configurationHeading: "Налаштування OpenClip",
        embeddedNote: "Це власні сторінки OpenClip, що працюють у Sadoyo. Зміни застосовуються миттєво."
    )
    static let zhHans = OpenClipFeatureStrings(
        title: "OpenClip",
        hubDescription: "OpenClip 的选择操作条：在光标旁浮现的浮动条，可复制、粘贴、搜索并转换您选中的文字。",
        toggleName: "开启 OpenClip 引擎",
        caption: "Sadoyo 在本应用内运行 OpenClip 的选择监视器、操作弹窗与快捷键。OpenClip 自身的配置页面显示在下方。",
        runningNow: "运行中：正在监视您的选择",
        notRunning: "已停止：不监视任何内容，快捷键也未启用。",
        needsPermissions: "OpenClip 需要辅助功能权限来读取选择并粘贴结果。请在隐私与安全性中授予，然后重新打开此开关。",
        permissionsHeading: "权限",
        accessibilityPermission: "辅助功能：读取选择、粘贴结果",
        screenRecordingPermission: "屏幕录制：从屏幕抓取文字（OCR）",
        openSettings: "打开 OpenClip 设置",
        showPopup: "在当前应用显示弹窗",
        configurationHeading: "OpenClip 配置",
        embeddedNote: "这些是在 Sadoyo 内运行的 OpenClip 自带页面。更改立即生效。"
    )
    static let zhTW = OpenClipFeatureStrings(
        title: "OpenClip",
        hubDescription: "OpenClip 的選取動作列：在游標旁浮現的浮動列，可複製、貼上、搜尋並轉換您選取的文字。",
        toggleName: "開啟 OpenClip 引擎",
        caption: "Sadoyo 在本應用程式內執行 OpenClip 的選取監視器、動作彈出視窗與快速鍵。OpenClip 自身的設定頁面顯示在下方。",
        runningNow: "執行中：正在監視您的選取",
        notRunning: "已停止：不監視任何內容，快速鍵也未啟用。",
        needsPermissions: "OpenClip 需要輔助使用權限來讀取選取並貼上結果。請在隱私與安全性中授予，然後重新開啟此開關。",
        permissionsHeading: "權限",
        accessibilityPermission: "輔助使用：讀取選取、貼上結果",
        screenRecordingPermission: "螢幕錄製：從畫面擷取文字（OCR）",
        openSettings: "開啟 OpenClip 設定",
        showPopup: "在最前方應用程式顯示彈出視窗",
        configurationHeading: "OpenClip 設定",
        embeddedNote: "這些是在 Sadoyo 內執行的 OpenClip 自帶頁面。變更立即生效。"
    )
    static let zhHK = OpenClipFeatureStrings(
        title: "OpenClip",
        hubDescription: "OpenClip 的選取動作列：在游標旁浮現的浮動列，可複製、貼上、搜尋並轉換您選取的文字。",
        toggleName: "開啟 OpenClip 引擎",
        caption: "Sadoyo 在本應用程式內執行 OpenClip 的選取監視器、動作彈出視窗與快速鍵。OpenClip 自身的設定頁面顯示在下方。",
        runningNow: "執行中：正在監視您的選取",
        notRunning: "已停止：不監視任何內容，快速鍵也未啟用。",
        needsPermissions: "OpenClip 需要輔助使用權限來讀取選取並貼上結果。請在私隱與安全性中授予，然後重新開啟此開關。",
        permissionsHeading: "權限",
        accessibilityPermission: "輔助使用：讀取選取、貼上結果",
        screenRecordingPermission: "螢幕錄製：從畫面擷取文字（OCR）",
        openSettings: "開啟 OpenClip 設定",
        showPopup: "在最前方應用程式顯示彈出視窗",
        configurationHeading: "OpenClip 設定",
        embeddedNote: "這些是在 Sadoyo 內執行的 OpenClip 自帶頁面。變更即時生效。"
    )
}
