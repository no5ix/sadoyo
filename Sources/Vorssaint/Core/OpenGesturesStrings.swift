// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// The words of the OpenGestures feature: its Features hub tile, the settings
/// page's switch, permission captions, and the embedded-pages note. The
/// OpenGestures engine itself is vendored under ThirdParty/OpenGestures and
/// keeps its own English UI inside the embedded configuration pages; only
/// Sadoyo's own words live here.
struct OpenGesturesFeatureStrings {
    let title: String
    let hubDescription: String
    let toggleName: String
    let caption: String
    let runningNow: String
    let notRunning: String
    let needsPermissions: String
    let permissionsHeading: String
    let accessibilityPermission: String
    let configurationHeading: String
    let embeddedNote: String
}

extension FeatureStrings {
    static func openGestures(_ language: AppLanguage) -> OpenGesturesFeatureStrings {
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

extension OpenGesturesFeatureStrings {
    static let enUS = OpenGesturesFeatureStrings(
        title: "OpenGestures",
        hubDescription: "OpenGestures’ trackpad gestures: multi-finger taps, swipes, pinches and edge gestures run the actions you bind, from window switching to media keys.",
        toggleName: "Turn on the OpenGestures engine",
        caption: "Sadoyo reads raw trackpad contacts, recognises OpenGestures’ gestures, and runs the bound actions inside this app. OpenGestures’ own configuration pages appear below.",
        runningNow: "Running: watching your trackpad",
        notRunning: "Stopped: no gesture is watched and no action can run.",
        needsPermissions: "OpenGestures needs Accessibility to control windows and press the keys and clicks your gestures ask for. Grant it in Privacy & Security, then reopen this switch.",
        permissionsHeading: "Permissions",
        accessibilityPermission: "Accessibility: control windows, press keys and clicks",
        configurationHeading: "OpenGestures configuration",
        embeddedNote: "These are OpenGestures’ own pages, running inside Sadoyo. Your gestures live in its config file and apply immediately."
    )
    static let ptBR = OpenGesturesFeatureStrings(
        title: "OpenGestures",
        hubDescription: "Os gestos de trackpad do OpenGestures: toques, deslizes, pinças e gestos de borda com vários dedos executam as ações que você vincula, de trocar janelas a teclas de mídia.",
        toggleName: "Ativar o mecanismo do OpenGestures",
        caption: "O Sadoyo lê os contatos brutos do trackpad, reconhece os gestos do OpenGestures e executa as ações vinculadas neste aplicativo. As páginas de configuração do OpenGestures aparecem abaixo.",
        runningNow: "Em execução: observando seu trackpad",
        notRunning: "Parado: nenhum gesto é observado e nenhuma ação pode ser executada.",
        needsPermissions: "O OpenGestures precisa de Acessibilidade para controlar janelas e pressionar as teclas e cliques dos seus gestos. Conceda em Privacidade e Segurança e reative esta chave.",
        permissionsHeading: "Permissões",
        accessibilityPermission: "Acessibilidade: controlar janelas, pressionar teclas e cliques",
        configurationHeading: "Configuração do OpenGestures",
        embeddedNote: "Estas são as páginas do próprio OpenGestures, executando dentro do Sadoyo. Seus gestos ficam no arquivo de configuração e se aplicam na hora."
    )
    static let tr = OpenGesturesFeatureStrings(
        title: "OpenGestures",
        hubDescription: "OpenGestures’ın trackpad jestleri: çok parmaklı dokunma, kaydırma, sıkıştırma ve kenar jestleri, bağladığınız eylemleri çalıştırır; pencere değiştirmeden medya tuşlarına.",
        toggleName: "OpenGestures motorunu aç",
        caption: "Sadoyo, ham trackpad temaslarını okur, OpenGestures jestlerini tanır ve bağlanan eylemleri bu uygulamanın içinde çalıştırır. OpenGestures’ın kendi ayar sayfaları aşağıda görünür.",
        runningNow: "Çalışıyor: trackpad’iniz izleniyor",
        notRunning: "Durduruldu: hiçbir jest izlenmiyor ve eylem çalıştırılamıyor.",
        needsPermissions: "OpenGestures, pencereleri yönetmek ve jestlerinizin istediği tuş ve tıklamalara basmak için Erişilebilirlik ister. Gizlilik ve Güvenlik bölümünde izin verin, sonra bu anahtarı yeniden açın.",
        permissionsHeading: "İzinler",
        accessibilityPermission: "Erişilebilirlik: pencereleri yönet, tuş ve tıklamalara bas",
        configurationHeading: "OpenGestures yapılandırması",
        embeddedNote: "Bunlar OpenGestures’ın kendi sayfalarıdır, Sadoyo içinde çalışır. Jestleri yapılandırma dosyasında durur ve hemen uygulanır."
    )
    static let ru = OpenGesturesFeatureStrings(
        title: "OpenGestures",
        hubDescription: "Жесты трекпада OpenGestures: касания, проведенья, щипки и жесты у края несколькими пальцами запускают назначенные действия  – от переключения окон до медиаклавиш.",
        toggleName: "Включить движок OpenGestures",
        caption: "Sadoyo читает сырые касания трекпада, распознаёт жесты OpenGestures и запускает назначенные действия внутри этого приложения. Собственные страницы настроек OpenGestures находятся ниже.",
        runningNow: "Работает: трекпад отслеживается",
        notRunning: "Остановлено: жесты не отслеживаются, действия не запускаются.",
        needsPermissions: "OpenGestures нужны права Специального доступа для управления окнами и нажатия клавиш и щелчков, назначенных жестами. Выдайте их в «Конфиденциальность и безопасность», затем включите этот переключатель снова.",
        permissionsHeading: "Разрешения",
        accessibilityPermission: "Специальный доступ: управление окнами, нажатия клавиш и щелчков",
        configurationHeading: "Настройки OpenGestures",
        embeddedNote: "Это собственные страницы OpenGestures, работающие внутри Sadoyo. Жесты хранятся в его файле настроек и применяются сразу."
    )
    static let es = OpenGesturesFeatureStrings(
        title: "OpenGestures",
        hubDescription: "Los gestos de trackpad de OpenGestures: toques, deslizamientos, pellizcos y gestos de borde con varios dedos ejecutan las acciones asignadas, desde cambiar ventanas hasta teclas de medios.",
        toggleName: "Activar el motor de OpenGestures",
        caption: "Sadoyo lee los contactos brutos del trackpad, reconoce los gestos de OpenGestures y ejecuta las acciones asignadas dentro de esta aplicación. Las páginas de configuración de OpenGestures aparecen abajo.",
        runningNow: "En marcha: vigilando tu trackpad",
        notRunning: "Detenido: ningún gesto se vigila y ninguna acción puede ejecutarse.",
        needsPermissions: "OpenGestures necesita Accesibilidad para controlar ventanas y pulsar las teclas y clics que piden tus gestos. Concedela en Privacidad y seguridad y vuelve a activar este interruptor.",
        permissionsHeading: "Permisos",
        accessibilityPermission: "Accesibilidad: controlar ventanas, pulsar teclas y clics",
        configurationHeading: "Configuración de OpenGestures",
        embeddedNote: "Estas son las páginas propias de OpenGestures, ejecutándose dentro de Sadoyo. Tus gestos se guardan en su archivo de configuración y se aplican al momento."
    )
    static let sk = OpenGesturesFeatureStrings(
        title: "OpenGestures",
        hubDescription: "Gestá touchpadu OpenGestures: dotyky, swipy, štipance a gesty pri okraji viacerými prstami spúšťajú priradené akcie, od prepínania okien po mediové klávesy.",
        toggleName: "Zapnúť motor OpenGestures",
        caption: "Sadoyo číta surové dotyky na touchpade, rozpozná gestá OpenGestures a spúšťa priradené akcie v rámci tejto aplikácie. Vlastné nastavenia OpenGestures sú nižšie.",
        runningNow: "Beží: sleduje sa váš touchpad",
        notRunning: "Zastavené: žiadne gesto sa nesleduje a žiadna akcia sa nespustí.",
        needsPermissions: "OpenGestures potrebuje Zjednodušenie prístupu, aby ovládal okná a stláčal klávesy a kliky, ktoré vyžadujú vaše gestá. Udeľte ho v Súkromí a zabezpečení a znova zapnite tento prepínač.",
        permissionsHeading: "Oprávnenia",
        accessibilityPermission: "Zjednodušenie prístupu: ovládanie okien, stláčanie kláves a klikov",
        configurationHeading: "Konfigurácia OpenGestures",
        embeddedNote: "Toto sú vlastné stránky OpenGestures, bežiace vnútri Sadoya. Vaše gestá sú v jeho konfiguračnom súbore a platia okamžite."
    )
    static let de = OpenGesturesFeatureStrings(
        title: "OpenGestures",
        hubDescription: "OpenGestures’ Trackpad-Gesten: Mehrfinger-Tippen, Wischen, Kneifen und Randgesten führen die von Ihnen zugewiesenen Aktionen aus, vom Fensterwechsel bis zu Medientasten.",
        toggleName: "OpenGestures-Engine einschalten",
        caption: "Sadoyo liest die Rohdaten der Trackpad-Berührungen, erkennt die Gesten von OpenGestures und führt die zugeordneten Aktionen in dieser App aus. Die eigenen Konfigurationsseiten von OpenGestures erscheinen unten.",
        runningNow: "Läuft: dein Trackpad wird beobachtet",
        notRunning: "Angehalten: keine Geste wird beobachtet, keine Aktion kann laufen.",
        needsPermissions: "OpenGestures benötigt Bedienungshilfen, um Fenster zu steuern und die Tasten und Klicks deiner Gesten auszulösen. Erlaube sie unter „Datenschutz & Sicherheit“, und öffne diesen Schalter erneut.",
        permissionsHeading: "Berechtigungen",
        accessibilityPermission: "Bedienungshilfen: Fenster steuern, Tasten und Klicks auslösen",
        configurationHeading: "OpenGestures-Konfiguration",
        embeddedNote: "Dies sind die eigenen Seiten von OpenGestures, laufend in Sadoyo. Deine Gesten liegen in seiner Konfigurationsdatei und wirken sofort."
    )
    static let fr = OpenGesturesFeatureStrings(
        title: "OpenGestures",
        hubDescription: "Les gestes du pavé tactile d’OpenGestures : tapements, glissements, pincements et gestes de bord à plusieurs doigts exécutent les actions que vous liez, du changement de fenêtre aux touches média.",
        toggleName: "Activer le moteur OpenGestures",
        caption: "Sadoyo lit les contacts bruts du pavé tactile, reconnaît les gestes d’OpenGestures et exécute les actions associées dans cette application. Les pages de configuration d’OpenGestures apparaissent ci-dessous.",
        runningNow: "En cours : votre pavé tactile est surveillé",
        notRunning: "Arrêté : aucun geste n’est surveillé et aucune action ne peut s’exécuter.",
        needsPermissions: "OpenGestures a besoin de l’accessibilité pour contrôler les fenêtres et presser les touches et clics demandés par vos gestes. Accorde-la dans Confidentialité et sécurité, puis rouvrez cet interrupteur.",
        permissionsHeading: "Autorisations",
        accessibilityPermission: "Accessibilité : contrôler les fenêtres, presser touches et clics",
        configurationHeading: "Configuration d’OpenGestures",
        embeddedNote: "Ce sont les pages propres d’OpenGestures, exécutées dans Sadoyo. Vos gestes sont dans son fichier de configuration et s’appliquent immédiatement."
    )
    static let it = OpenGesturesFeatureStrings(
        title: "OpenGestures",
        hubDescription: "I gesti del trackpad di OpenGestures: tocchi, scorrimenti, pizzichi e gesti sul bordo con più dita eseguono le azioni che associ, dal cambio finestra ai tasti multimediali.",
        toggleName: "Attiva il motore OpenGestures",
        caption: "Sadoyo legge i contatti grezzi del trackpad, riconosce i gesti di OpenGestures ed esegue le azioni associate in questa app. Le pagine di configurazione di OpenGestures compaiono qui sotto.",
        runningNow: "In esecuzione: il trackpad è osservato",
        notRunning: "Fermato: nessun gesto è osservato e nessuna azione può essere eseguita.",
        needsPermissions: "OpenGestures richiede Accessibilità per controllare le finestre e premere i tasti e i clic richiesti dai gesti. Concedila in Privacy e sicurezza, poi riapri questo interruttore.",
        permissionsHeading: "Permessi",
        accessibilityPermission: "Accessibilità: controlla finestre, premi tasti e clic",
        configurationHeading: "Configurazione di OpenGestures",
        embeddedNote: "Queste sono le pagine proprie di OpenGestures, in esecuzione dentro Sadoyo. I gesti sono nel suo file di configurazione e si applicano subito."
    )
    static let ja = OpenGesturesFeatureStrings(
        title: "OpenGestures",
        hubDescription: "OpenGestures のトラックパッドジェスチャー：複数本の指のタップ、スワイプ、ピンチ、端のジェスチャーで、ウィンドウ切り替えからメディアキーまで、割り当てたアクションを実行します。",
        toggleName: "OpenGestures エンジンをオンにする",
        caption: "Sadoyo がトラックパッドの生の接点をを読み、OpenGestures のジェスチャーを認識して、割り当てたアクションをこのアプリ内で実行します。OpenGestures 自身の設定ページは以下に表示されます。",
        runningNow: "実行中：トラックパッドを監視しています",
        notRunning: "停止中：ジェスチャーは監視されず、アクションは実行されません。",
        needsPermissions: "OpenGestures はウィンドウの操作やジェスチャーが要求するキー・クリックの入力するためにアクセシビリティ権限が必要です。「プライバシーとセキュリティ」で許可し、このスイッチを再度オンにしてください。",
        permissionsHeading: "権限",
        accessibilityPermission: "アクセシビリティ：ウィンドウの操作、キーとクリックの入力",
        configurationHeading: "OpenGestures の設定",
        embeddedNote: "これらは Sadoyo 内で動作する OpenGestures 自身のページです。ジェスチャーは設定ファイルに保存され、すぐに適用されます。"
    )
    static let ko = OpenGesturesFeatureStrings(
        title: "OpenGestures",
        hubDescription: "OpenGestures의 트랙패드 제스처: 여러 손가락으로 탭, 스와이프, 핀치, 가장자리 제스처를 하면 창 전환부터 미디어 키까지 지정한 작업이 실행됩니다.",
        toggleName: "OpenGestures 엔진 켜기",
        caption: "Sadoyo가 트랙패드의 원시 접촉을 읽고 OpenGestures의 제스처를 인식하여 지정한 작업을 이 앱 안에서 실행합니다. OpenGestures의 자체 설정 페이지가 아래에 나타납니다.",
        runningNow: "실행 중: 트랙패드를 관찰합니다",
        notRunning: "중지됨: 제스처를 관찰하지 않으며 작업도 실행되지 않습니다.",
        needsPermissions: "OpenGestures는 창을 제어하고 제스처가 요구하는 키와 클릭을 누르려면 손쉬운 사용 권한이 필요합니다. 개인정보 보호 및 보안에서 허용한 뒤 이 스위치를 다시 켜세요.",
        permissionsHeading: "권한",
        accessibilityPermission: "손쉬운 사용: 창 제어, 키와 클릭 입력",
        configurationHeading: "OpenGestures 구성",
        embeddedNote: "이 페이지들은 Sadoyo 안에서 실행되는 OpenGestures 자체 페이지입니다. 제스처는 설정 파일에 저장되며 즉시 적용됩니다."
    )
    static let uk = OpenGesturesFeatureStrings(
        title: "OpenGestures",
        hubDescription: "Жести трекпада OpenGestures: дотики, проведень, щипки та жести біля краю кількома пальцями запускають призначені дії  – від перемикання вікон до медіаклавіш.",
        toggleName: "Увімкнути рушій OpenGestures",
        caption: "Sadoyo читає сирі дотики трекпада, розпізнає жести OpenGestures і запускає призначені дії в цьому застосунку. Власні сторінки налаштувань OpenGestures  – нижче.",
        runningNow: "Працює: трекпад спостерігається",
        notRunning: "Зупинено: жести не спостерігаються, дії не запускаються.",
        needsPermissions: "OpenGestures потрібен Спеціальний доступ для керування вікнами та натискання клавіш і клацань, призначених жестами. Надайте його в «Конфіденційність і безпека», потім знову ввімкніть цей перемикач.",
        permissionsHeading: "Дозволи",
        accessibilityPermission: "Спеціальний доступ: керування вікнами, натискання клавіш і клацань",
        configurationHeading: "Налаштування OpenGestures",
        embeddedNote: "Це власні сторінки OpenGestures, що працюють усередині Sadoyo. Ваші жести зберігаються в його файлі налаштувань і застосовуються відразу."
    )
    static let zhHans = OpenGesturesFeatureStrings(
        title: "OpenGestures",
        hubDescription: "OpenGestures 的触控板手势：多指轻点、轻扫、捏合和边缘手势会运行你绑定的操作，从切换窗口到媒体键。",
        toggleName: "开启 OpenGestures 引擎",
        caption: "Sadoyo 读取触控板的原始触点，识别 OpenGestures 的手势，并在本应用内运行绑定的操作。OpenGestures 自己的配置页面显示在下方。",
        runningNow: "运行中：正在观察你的触控板",
        notRunning: "已停止：不观察任何手势，也不会运行操作。",
        needsPermissions: "OpenGestures 需要“辅助功能”权限来控制窗口，并按下手势要求的按键和点按。请在“隐私与安全性”中授权，然后重新打开此开关。",
        permissionsHeading: "权限",
        accessibilityPermission: "辅助功能：控制窗口，按下按键和点按",
        configurationHeading: "OpenGestures 配置",
        embeddedNote: "这些是 OpenGestures 自己的页面，运行在 Sadoyo 内。你的手势保存在它的配置文件中，并立即生效。"
    )
    static let zhTW = OpenGesturesFeatureStrings(
        title: "OpenGestures",
        hubDescription: "OpenGestures 的觸控板手勢：多指輕點、滑動、捏合與邊緣手勢會執行你綁定的操作，從切換視窗到媒體鍵。",
        toggleName: "開啟 OpenGestures 引擎",
        caption: "Sadoyo 讀取觸控板的原始觸點，辨識 OpenGestures 的手勢，並在本應用程式內執行綁定的操作。OpenGestures 自己的設定頁面顯示在下方。",
        runningNow: "執行中：正在觀察你的觸控板",
        notRunning: "已停止：不觀察任何手勢，也不會執行操作。",
        needsPermissions: "OpenGestures 需要「輔助使用」權限來控制視窗，並按下手勢要求的按鍵與點按。請在「隱私與安全性」中授權，然後重新開啟此開關。",
        permissionsHeading: "權限",
        accessibilityPermission: "輔助使用：控制視窗，按下按鍵與點按",
        configurationHeading: "OpenGestures 設定",
        embeddedNote: "這些是 OpenGestures 自己的頁面，執行在 Sadoyo 內。你的手勢存放在它的設定檔中，並立即生效。"
    )
    static let zhHK = OpenGesturesFeatureStrings(
        title: "OpenGestures",
        hubDescription: "OpenGestures 嘅觸控板手勢：多指輕擊、滑動、捏合同邊緣手勢會執行你綁定嘅操作，由切換視窗到媒體鍵。",
        toggleName: "開啟 OpenGestures 引擎",
        caption: "Sadoyo 讀取觸控板嘅原始觸點，識別 OpenGestures 嘅手勢，喺本應用內執行綁定嘅操作。OpenGestures 自己嘅設定頁面顯示喺下方。",
        runningNow: "運行中：正在觀察你嘅觸控板",
        notRunning: "已停止：唔觀察任何手勢，亦唔會執行操作。",
        needsPermissions: "OpenGestures 需要「輔助使用」權限去控制視窗，同按下手勢要求嘅按鍵同點擊。請喺「私隱同安全性」授權，然後重新開啟此開關。",
        permissionsHeading: "權限",
        accessibilityPermission: "輔助使用：控制視窗，按下按鍵同點擊",
        configurationHeading: "OpenGestures 設定",
        embeddedNote: "呢啲係 OpenGestures 自己嘅頁面，運行喺 Sadoyo 內。你嘅手勢存放喺佢嘅設定檔，即時生效。"
    )
}
