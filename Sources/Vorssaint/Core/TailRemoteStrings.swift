// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// The words of the TailRemote feature: its Features hub tile, the settings
/// page's switch, permission captions, and the menu bar dropdown. The
/// TailRemote host itself is vendored under ThirdParty/TailRemote and keeps
/// its own language catalog (AppLanguageStrings) inside its embedded hub
/// view; only Sadoyo's own words live here.
struct TailRemoteFeatureStrings {
    let title: String
    let hubDescription: String
    let toggleName: String
    let caption: String
    let runningNow: String
    let notRunning: String
    let needsPermissions: String
    let permissionsHeading: String
    let screenRecordingPermission: String
    let accessibilityPermission: String
    let openSettings: String
    let openHub: String
    let syncTailnet: String
    let statusConnected: String
    let statusLocal: String
    let configurationHeading: String
    let embeddedNote: String
}

extension FeatureStrings {
    static func tailRemote(_ language: AppLanguage) -> TailRemoteFeatureStrings {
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

extension TailRemoteFeatureStrings {
    static let enUS = TailRemoteFeatureStrings(
        title: "TailRemote",
        hubDescription: "TailRemote’s remote-desktop host: open your Mac’s screen from any browser on your tailnet, your LAN, or a share link.",
        toggleName: "Turn on the TailRemote host",
        caption: "Sadoyo runs TailRemote’s web host, media engine, and Tailscale sync inside this app. TailRemote’s own configuration hub appears below.",
        runningNow: "Running: the host is listening",
        notRunning: "Stopped: the host is not listening.",
        needsPermissions: "TailRemote needs Screen Recording to stream your screen and Accessibility to apply remote input. Grant them in Privacy & Security, then reopen this switch.",
        permissionsHeading: "Permissions",
        screenRecordingPermission: "Screen Recording: stream your screen",
        accessibilityPermission: "Accessibility: apply remote input",
        openSettings: "Open TailRemote Settings",
        openHub: "Open TailRemote Hub",
        syncTailnet: "Reconnect Tailscale",
        statusConnected: "Connected to the tailnet",
        statusLocal: "Local only: no tailnet was found",
        configurationHeading: "TailRemote configuration",
        embeddedNote: "TailRemote’s own hub, embedded: tailnet sharing, direct LAN sharing, ports, tokens, peers, and toggles all work as in the standalone app."
    )

    static let ptBR = TailRemoteFeatureStrings(
        title: "TailRemote",
        hubDescription: "O host de área remota do TailRemote: abra a tela do seu Mac de qualquer navegador na sua tailnet, na sua LAN ou por um link de compartilhamento.",
        toggleName: "Ativar o host do TailRemote",
        caption: "O Sadoyo executa o host web, o mecanismo de mídia e a sincronização do Tailscale do TailRemote neste app. O hub de configuração do TailRemote aparece abaixo.",
        runningNow: "Em execução: o host está ouvindo",
        notRunning: "Parado: o host não está ouvindo.",
        needsPermissions: "O TailRemote precisa de Gravação de Tela para transmitir sua tela e de Acessibilidade para aplicar entradas remotas. Conceda em Privacidade e Segurança e reative esta chave.",
        permissionsHeading: "Permissões",
        screenRecordingPermission: "Gravação de Tela: transmitir sua tela",
        accessibilityPermission: "Acessibilidade: aplicar entradas remotas",
        openSettings: "Abrir Ajustes do TailRemote",
        openHub: "Abrir o Hub do TailRemote",
        syncTailnet: "Reconectar ao Tailscale",
        statusConnected: "Conectado à tailnet",
        statusLocal: "Somente local: nenhuma tailnet encontrada",
        configurationHeading: "Configuração do TailRemote",
        embeddedNote: "O hub do TailRemote, embutido: compartilhamento pela tailnet, pela LAN, portas, tokens, peers e chaves funcionam como no app independente."
    )

    static let tr = TailRemoteFeatureStrings(
        title: "TailRemote",
        hubDescription: "TailRemote’ın uzak masaüstü sunucusu: Mac ekranınızı tailnet’te, yerel ağda veya bir paylaşım bağlantısıyla herhangi bir tarayıcıdan açın.",
        toggleName: "TailRemote sunucusunu aç",
        caption: "Sadoyo, TailRemote’ın web sunucusunu, medya motorunu ve Tailscale eşitliğini bu uygulamanın içinde çalıştırır. TailRemote’ın kendi yapılandırma merkezi aşağıda görünür.",
        runningNow: "Çalışıyor: sunucu dinliyor",
        notRunning: "Durduruldu: sunucu dinlemiyor.",
        needsPermissions: "TailRemote, ekranınızı yayınlamak için Ekran Kaydı, uzaktan girdileri uygulamak için Erişilebilirlik ister. Gizlilik ve Güvenlik’ten izin verin, sonra bu anahtarı yeniden açın.",
        permissionsHeading: "İzinler",
        screenRecordingPermission: "Ekran Kaydı: ekranınızı yayınlayın",
        accessibilityPermission: "Erişilebilirlik: uzaktan girdileri uygulayın",
        openSettings: "TailRemote Ayarlarını Aç",
        openHub: "TailRemote Merkezini Aç",
        syncTailnet: "Tailscale’e Yeniden Bağlan",
        statusConnected: "Tailnet’e bağlı",
        statusLocal: "Yalnızca yerel: tailnet bulunamadı",
        configurationHeading: "TailRemote yapılandırması",
        embeddedNote: "TailRemote’ın kendi merkezi gömülü: tailnet ve yerel ağ paylaşımı, portlar, jetonlar, eşler ve anahtarlar bağımsız uygulamadaki gibi çalışır."
    )

    static let ru = TailRemoteFeatureStrings(
        title: "TailRemote",
        hubDescription: "Хост удалённого рабочего стола TailRemote: открывайте экран Mac из любого браузера в tailnet, локальной сети или по ссылке.",
        toggleName: "Включить хост TailRemote",
        caption: "Sadoyo запускает веб-хост, медиадвижок и синхронизацию Tailscale от TailRemote внутри этого приложения. Собственный центр настройки TailRemote показан ниже.",
        runningNow: "Работает: хост слушает",
        notRunning: "Остановлено: хост не слушает.",
        needsPermissions: "TailRemote нужны «Запись экрана» для трансляции экрана и «Универсальный доступ» для удалённого ввода. Выдайте их в «Конфиденциальности и безопасности», затем снова включите этот переключатель.",
        permissionsHeading: "Разрешения",
        screenRecordingPermission: "Запись экрана: трансляция экрана",
        accessibilityPermission: "Универсальный доступ: удалённый ввод",
        openSettings: "Открыть настройки TailRemote",
        openHub: "Открыть центр TailRemote",
        syncTailnet: "Переподключить Tailscale",
        statusConnected: "Подключено к tailnet",
        statusLocal: "Только локально: tailnet не найдена",
        configurationHeading: "Настройка TailRemote",
        embeddedNote: "Встроенный центр TailRemote: доступ по tailnet и локальной сети, порты, токены, узлы и переключатели работают как в отдельном приложении."
    )

    static let es = TailRemoteFeatureStrings(
        title: "TailRemote",
        hubDescription: "El host de escritorio remoto de TailRemote: abre la pantalla de tu Mac desde cualquier navegador de tu tailnet, tu LAN o un enlace compartido.",
        toggleName: "Activar el host de TailRemote",
        caption: "Sadoyo ejecuta el host web, el motor multimedia y la sincronización con Tailscale de TailRemote dentro de esta app. El propio centro de configuración de TailRemote aparece debajo.",
        runningNow: "En ejecución: el host está a la escucha",
        notRunning: "Detenido: el host no está a la escucha.",
        needsPermissions: "TailRemote necesita Grabación de pantalla para transmitir tu pantalla y Accesibilidad para aplicar entradas remotas. Concédelas en Privacidad y seguridad y vuelve a activar este interruptor.",
        permissionsHeading: "Permisos",
        screenRecordingPermission: "Grabación de pantalla: transmitir tu pantalla",
        accessibilityPermission: "Accesibilidad: aplicar entradas remotas",
        openSettings: "Abrir ajustes de TailRemote",
        openHub: "Abrir el Hub de TailRemote",
        syncTailnet: "Reconectar Tailscale",
        statusConnected: "Conectado a la tailnet",
        statusLocal: "Solo local: no se encontró la tailnet",
        configurationHeading: "Configuración de TailRemote",
        embeddedNote: "El propio hub de TailRemote, incrustado: compartir por tailnet y LAN, puertos, fichas, pares e interruptores funcionan como en la app independiente."
    )

    static let sk = TailRemoteFeatureStrings(
        title: "TailRemote",
        hubDescription: "Host vzdialenej plochy TailRemote: otvorte obrazovku svojho Maca z ľubovoľného prehliadača v sieti tailnet, v lokálnej sieti alebo cez odkaz.",
        toggleName: "Zapnúť host TailRemote",
        caption: "Sadoyo spúšťa webový host, mediálny engine a synchronizáciu Tailscale aplikácie TailRemote v tejto aplikácii. Vlastný konfiguračný hub TailRemote sa zobrazí nižšie.",
        runningNow: "Beží: host počúva",
        notRunning: "Zastavené: host nepočúva.",
        needsPermissions: "TailRemote potrebuje Nahrávanie obrazovky na streamovanie obrazovky a Zjednotený prístup na aplikovanie vzdialeného vstupu. Udeľte ich v Súkromí a zabezpečení a prepínač znova zapnite.",
        permissionsHeading: "Oprávnenia",
        screenRecordingPermission: "Nahrávanie obrazovky: streamovanie obrazovky",
        accessibilityPermission: "Zjednotený prístup: aplikovanie vzdialeného vstupu",
        openSettings: "Otvoriť nastavenia TailRemote",
        openHub: "Otvoriť hub TailRemote",
        syncTailnet: "Znovu pripojiť Tailscale",
        statusConnected: "Pripojené k sieti tailnet",
        statusLocal: "Len lokálne: sieť tailnet sa nenašla",
        configurationHeading: "Konfigurácia TailRemote",
        embeddedNote: "Vstavaný hub TailRemote: zdieľanie cez tailnet a LAN, porty, tokeny, peerovia a prepínače fungujú ako v samostatnej aplikácii."
    )

    static let de = TailRemoteFeatureStrings(
        title: "TailRemote",
        hubDescription: "TailRemotes Remote-Desktop-Host: öffne den Bildschirm deines Macs in jedem Browser – im Tailnet, im LAN oder über einen Freigabelink.",
        toggleName: "TailRemote-Host aktivieren",
        caption: "Sadoyo führt TailRemotes Web-Host, Media-Engine und Tailscale-Synchronisierung in dieser App aus. TailRemotes eigene Konfigurationsansicht erscheint unten.",
        runningNow: "Läuft: Der Host lauscht",
        notRunning: "Angehalten: Der Host lauscht nicht.",
        needsPermissions: "TailRemote benötigt Bildschirmaufnahme für den Bildschirm-Stream und Bedienungshilfen für Eingaben von Gegenstellen. Gewähre beides in Datenschutz & Sicherheit und aktiviere den Schalter erneut.",
        permissionsHeading: "Berechtigungen",
        screenRecordingPermission: "Bildschirmaufnahme: Bildschirm streamen",
        accessibilityPermission: "Bedienungshilfen: Eingaben von Gegenstellen anwenden",
        openSettings: "TailRemote-Einstellungen öffnen",
        openHub: "TailRemote-Hub öffnen",
        syncTailnet: "Tailscale neu verbinden",
        statusConnected: "Mit dem Tailnet verbunden",
        statusLocal: "Nur lokal: kein Tailnet gefunden",
        configurationHeading: "TailRemote-Konfiguration",
        embeddedNote: "TailRemotes eigene Hub-Ansicht, eingebettet: Tailnet- und LAN-Freigaben, Ports, Tokens, Gegenstellen und Schalter funktionieren wie in der eigenständigen App."
    )

    static let fr = TailRemoteFeatureStrings(
        title: "TailRemote",
        hubDescription: "L’hôte de bureau à distance de TailRemote : ouvrez l’écran de votre Mac depuis n’importe quel navigateur de votre tailnet, de votre réseau local ou via un lien de partage.",
        toggleName: "Activer l’hôte TailRemote",
        caption: "Sadoyo exécute l’hôte web, le moteur média et la synchronisation Tailscale de TailRemote dans cette application. Le centre de configuration de TailRemote apparaît ci-dessous.",
        runningNow: "En cours : l’hôte écoute",
        notRunning: "Arrêté : l’hôte n’écoute pas.",
        needsPermissions: "TailRemote a besoin de l’Enregistrement de l’écran pour diffuser votre écran et de l’Accessibilité pour appliquer les saisies à distance. Accordez-les dans Confidentialité et sécurité , puis réactivez ce commutateur.",
        permissionsHeading: "Autorisations",
        screenRecordingPermission: "Enregistrement de l’écran : diffuser l’écran",
        accessibilityPermission: "Accessibilité : appliquer les saisies à distance",
        openSettings: "Ouvrir les réglages TailRemote",
        openHub: "Ouvrir le hub TailRemote",
        syncTailnet: "Reconnecter Tailscale",
        statusConnected: "Connecté au tailnet",
        statusLocal: "Local uniquement : aucun tailnet trouvé",
        configurationHeading: "Configuration TailRemote",
        embeddedNote: "Le hub de TailRemote, intégré : partage tailnet et LAN, ports, jetons, pairs et commutateurs fonctionnent comme dans l’app autonome."
    )

    static let it = TailRemoteFeatureStrings(
        title: "TailRemote",
        hubDescription: "L’host desktop remoto di TailRemote: apri lo schermo del Mac da qualsiasi browser del tailnet, della LAN o da un link di condivisione.",
        toggleName: "Attiva l’host TailRemote",
        caption: "Sadoyo esegue l’host web, il motore multimediale e la sincronizzazione Tailscale di TailRemote in questa app. L’hub di configurazione di TailRemote appare qui sotto.",
        runningNow: "In esecuzione: l’host è in ascolto",
        notRunning: "Fermato: l’host non è in ascolto.",
        needsPermissions: "TailRemote richiede Registrazione schermo per trasmettere lo schermo e Accessibilità per applicare gli input remoti. Concedili in Privacy e sicurezza, riattiva l’interruttore.",
        permissionsHeading: "Permessi",
        screenRecordingPermission: "Registrazione schermo: trasmetti lo schermo",
        accessibilityPermission: "Accessibilità: applica input remoti",
        openSettings: "Apri le impostazioni di TailRemote",
        openHub: "Apri l’hub di TailRemote",
        syncTailnet: "Riconnetti Tailscale",
        statusConnected: "Connesso al tailnet",
        statusLocal: "Solo locale: nessun tailnet trovato",
        configurationHeading: "Configurazione di TailRemote",
        embeddedNote: "L’hub di TailRemote, incorporato: condivisione tailnet e LAN, porte, token, peer e interruttori funzionano come nell’app autonoma."
    )

    static let ja = TailRemoteFeatureStrings(
        title: "TailRemote",
        hubDescription: "TailRemote のリモートデスクトップホスト：tailnet、LAN、共有リンクのブラウザから Mac の画面を開けます。",
        toggleName: "TailRemote ホストをオンにする",
        caption: "Sadoyo は TailRemote の Web ホスト、メディアエンジン、Tailscale 同期をこのアプリ内で動かします。TailRemote 自身の設定ハブが下に表示されます。",
        runningNow: "実行中：ホストが待受しています",
        notRunning: "停止中：ホストは待受していません。",
        needsPermissions: "TailRemote は画面収録（画面の配信）とアクセシビリティ（リモート入力の適用）が必要です。プライバシーとセキュリティで許可した後、このスイッチを再度オンにしてください。",
        permissionsHeading: "権限",
        screenRecordingPermission: "画面収録：画面を配信",
        accessibilityPermission: "アクセシビリティ：リモート入力を適用",
        openSettings: "TailRemote 設定を開く",
        openHub: "TailRemote ハブを開く",
        syncTailnet: "Tailscale に再接続",
        statusConnected: "tailnet に接続中",
        statusLocal: "ローカルのみ：tailnet が見つかりません",
        configurationHeading: "TailRemote の設定",
        embeddedNote: "TailRemote 自身のハブを埋め込みました：tailnet/LAN 共有、ポート、トークン、ピア、スイッチは単体アプリと同じように動きます。"
    )

    static let ko = TailRemoteFeatureStrings(
        title: "TailRemote",
        hubDescription: "TailRemote의 원격 데스크톱 호스트: tailnet, LAN, 공유 링크의 모든 브라우저에서 Mac 화면을 여세요.",
        toggleName: "TailRemote 호스트 켜기",
        caption: "Sadoyo는 TailRemote의 웹 호스트, 미디어 엔진, Tailscale 동기화를 이 앱 안에서 실행합니다. TailRemote의 구성 허브가 아래에 나타납니다.",
        runningNow: "실행 중: 호스트가 수신 중",
        notRunning: "중지됨: 호스트가 수신하지 않습니다.",
        needsPermissions: "TailRemote는 화면 스트리밍을 위해 화면 기록이, 원격 입력 적용을 위해 손쉬운 사용이 필요합니다. 개인 정보 보호 및 보안에서 허용한 뒤 이 스위치를 다시 켜세요.",
        permissionsHeading: "권한",
        screenRecordingPermission: "화면 기록: 화면 스트리밍",
        accessibilityPermission: "손쉬운 사용: 원격 입력 적용",
        openSettings: "TailRemote 설정 열기",
        openHub: "TailRemote 허브 열기",
        syncTailnet: "Tailscale 다시 연결",
        statusConnected: "tailnet에 연결됨",
        statusLocal: "로컬 전용: tailnet을 찾지 못함",
        configurationHeading: "TailRemote 구성",
        embeddedNote: "TailRemote의 자체 허브가 내장되었습니다: tailnet/LAN 공유, 포트, 토큰, 피어, 스위치가 단독 앱과 같이 동작합니다."
    )

    static let uk = TailRemoteFeatureStrings(
        title: "TailRemote",
        hubDescription: "Хост віддаленої стільниці TailRemote: відкривайте екран Mac у будь-якому браузері у tailnet, локальній мережі чи за посиланням.",
        toggleName: "Увімкнути хост TailRemote",
        caption: "Sadoyo запускає вебхост, медіядвигун і синхронізацію Tailscale від TailRemote у цьому застосунку. Власний центр налаштувань TailRemote показано нижче.",
        runningNow: "Працює: хост очікує з’єднань",
        notRunning: "Зупинено: хост не очікує з’єднань.",
        needsPermissions: "TailRemote потрібне «Запис екрана» для трансляції екрана та «Універсальний доступ» для віддаленого введення. Надайте їх у «Приватності та захисті», потім увімкніть цей перемикач знову.",
        permissionsHeading: "Дозволи",
        screenRecordingPermission: "Запис екрана: трансляція екрана",
        accessibilityPermission: "Універсальний доступ: віддалене введення",
        openSettings: "Відкрити налаштування TailRemote",
        openHub: "Відкрити центр TailRemote",
        syncTailnet: "Перепідключити Tailscale",
        statusConnected: "Під’єднано до tailnet",
        statusLocal: "Лише локально: tailnet не знайдено",
        configurationHeading: "Налаштування TailRemote",
        embeddedNote: "Вбудований центр TailRemote: доступ через tailnet і LAN, порти, токени, вузли й перемикачі працюють як в окремому застосунку."
    )

    static let zhHans = TailRemoteFeatureStrings(
        title: "TailRemote",
        hubDescription: "TailRemote 的远程桌面主机：在 tailnet、局域网或分享链接的任意浏览器中打开你的 Mac 屏幕。",
        toggleName: "开启 TailRemote 主机",
        caption: "Sadoyo 在本应用内运行 TailRemote 的 Web 主机、媒体引擎和 Tailscale 同步。TailRemote 自身的配置中心显示在下方。",
        runningNow: "正在运行：主机正在监听",
        notRunning: "已停止：主机未在监听。",
        needsPermissions: "TailRemote 需要“屏幕录制”来直播你的屏幕，需要“辅助功能”来应用远程输入。请在“隐私与安全性”中授权，然后重新打开此开关。",
        permissionsHeading: "权限",
        screenRecordingPermission: "屏幕录制：直播你的屏幕",
        accessibilityPermission: "辅助功能：应用远程输入",
        openSettings: "打开 TailRemote 设置",
        openHub: "打开 TailRemote 中心",
        syncTailnet: "重新连接 Tailscale",
        statusConnected: "已连接到 tailnet",
        statusLocal: "仅本机：未找到 tailnet",
        configurationHeading: "TailRemote 配置",
        embeddedNote: "已内嵌 TailRemote 自身的中心：tailnet 与局域网分享、端口、令牌、对端和开关都按独立应用的方式工作。"
    )

    static let zhTW = TailRemoteFeatureStrings(
        title: "TailRemote",
        hubDescription: "TailRemote 的遠端桌面主機：在 tailnet、區域網路或分享連結的任意瀏覽器中開啟你的 Mac 畫面。",
        toggleName: "開啟 TailRemote 主機",
        caption: "Sadoyo 在本應用程式內執行 TailRemote 的 Web 主機、媒體引擎與 Tailscale 同步。TailRemote 自身的設定中心顯示在下方。",
        runningNow: "執行中：主機正在監聽",
        notRunning: "已停止：主機未在監聽。",
        needsPermissions: "TailRemote 需要「螢幕錄製」來直播你的螢幕，需要「輔助使用」來套用遠端輸入。請在「隱私與安全性」中授權，然後重新開啟此開關。",
        permissionsHeading: "權限",
        screenRecordingPermission: "螢幕錄製：直播你的螢幕",
        accessibilityPermission: "輔助使用：套用遠端輸入",
        openSettings: "開啟 TailRemote 設定",
        openHub: "開啟 TailRemote 中心",
        syncTailnet: "重新連線 Tailscale",
        statusConnected: "已連線至 tailnet",
        statusLocal: "僅本機：找不到 tailnet",
        configurationHeading: "TailRemote 設定",
        embeddedNote: "已內嵌 TailRemote 自身的中心：tailnet 與區域網路共用、連接埠、權杖、同儕與開關皆以獨立應用程式的方式運作。"
    )

    static let zhHK = TailRemoteFeatureStrings(
        title: "TailRemote",
        hubDescription: "TailRemote 嘅遠程桌面主機：喺 tailnet、區域網絡或者分享連結嘅任何瀏覽器入面開啟你嘅 Mac 畫面。",
        toggleName: "開啟 TailRemote 主機",
        caption: "Sadoyo 喺呢個 App 入面運行 TailRemote 嘅 Web 主機、媒體引擎同 Tailscale 同步。TailRemote 自身嘅設置中心顯示喺下面。",
        runningNow: "運行緊：主機正喺度監聽",
        notRunning: "已停止：主機冇喺度監聽。",
        needsPermissions: "TailRemote 需要「螢幕記錄」去直播你嘅螢幕，需要「無障礙功能」去套用遠程輸入。請喺「私隱同安全性」授權，然後重新開啟呢個開關。",
        permissionsHeading: "權限",
        screenRecordingPermission: "螢幕記錄：直播你嘅螢幕",
        accessibilityPermission: "無障礙功能：套用遠程輸入",
        openSettings: "開啟 TailRemote 設置",
        openHub: "開啟 TailRemote 中心",
        syncTailnet: "重新連接 Tailscale",
        statusConnected: "已連接至 tailnet",
        statusLocal: "只限本機：搵唔到 tailnet",
        configurationHeading: "TailRemote 設置",
        embeddedNote: "已內嵌 TailRemote 自身嘅中心：tailnet 同區域網絡分享、端口、代幣、同儕同開關都照獨立 App 嘅方式運行。"
    )
}
