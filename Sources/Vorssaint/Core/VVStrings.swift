// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// The words of the VV remote-control host: its Features hub tile, the settings
/// page’s switches, and the pairing notice that tells a person how their iPhone
/// reaches this Mac. VV runs the vendored Sill macOS host, so the pairing flow
/// matches the Sill iOS app’s words.
struct VVFeatureStrings {
    let title: String
    let hubDescription: String
    let toggleName: String
    let caption: String
    let runningNow: String
    let notRunning: String
    let needsPermissions: String
    let pairingHeading: String
    let pairingCaption: String
    let startToPair: String
    let codeLabel: String
    let linkLabel: String
    let behaviorHeading: String
    let audioLabel: String
    let audioCaption: String
    let clipboardLabel: String
    let filesLabel: String
    let virtualDisplayLabel: String
    let virtualDisplayCaption: String
    let exposureHeading: String
    let remoteAccessLabel: String
    let remoteAccessCaption: String
    let internetLabel: String
    let internetCaption: String
    let requirePairingLabel: String
    let requirePairingCaption: String
    let screenPermission: String
    let accessibilityPermission: String
    let microphonePermission: String
}

extension FeatureStrings {
    static func vv(_ language: AppLanguage) -> VVFeatureStrings {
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

extension VVFeatureStrings {
    static let enUS = VVFeatureStrings(
        title: "VV Remote Control",
        hubDescription: "Stream this Mac’s screen to your iPhone and control it from there over your network.",
        toggleName: "Turn on VV Remote Control",
        caption: "Sadoyo starts a server that the Sill app on your iPhone pairs with. While it runs, a paired device can stream and control this Mac’s screen. It runs on every launch while this switch is on.",
        runningNow: "VV is running and pairing is open",
        notRunning: "Turn this on to start the server.",
        needsPermissions: "VV needs Screen Recording, Accessibility, and Microphone. Grant them in Privacy & Security, then reopen this switch.",
        pairingHeading: "Pair with your iPhone",
        pairingCaption: "Open the Sill app on your iPhone on the same network. It finds this Mac and asks for the code below.",
        startToPair: "Start VV to see a pairing code.",
        codeLabel: "Pairing code",
        linkLabel: "Pairing link",
        behaviorHeading: "What a device gets",
        audioLabel: "Send this Mac’s sound",
        audioCaption: "A device that plays sound hears the streamed app, or the whole Mac for the Desktop.",
        clipboardLabel: "Share the clipboard",
        filesLabel: "Share files",
        virtualDisplayLabel: "Use a Virtual Desktop",
        virtualDisplayCaption: "A picked window streams from its own HiDPI display. Turning this off restarts the server.",
        exposureHeading: "Exposure",
        remoteAccessLabel: "Remote access",
        remoteAccessCaption: "Admit paired devices from outside this Mac’s networks. Off keeps VV at home only.",
        internetLabel: "Allow internet access",
        internetCaption: "Let the remote door admit paired devices over the internet, not just on the local network.",
        requirePairingLabel: "Require pairing",
        requirePairingCaption: "The home door admits only paired devices. Turning this off lets anyone on the network connect.",
        screenPermission: "Screen Recording so VV can stream this Mac’s screen",
        accessibilityPermission: "Accessibility so VV can move the pointer and type",
        microphonePermission: "Microphone so VV can send the Mac’s sound"
    )

    static let ptBR = VVFeatureStrings(
        title: "Controle remoto VV",
        hubDescription: "Transmita a tela deste Mac para o seu iPhone e controle-a pela sua rede.",
        toggleName: "Ativar o Controle remoto VV",
        caption: "O Sadoyo inicia um servidor com o qual o app Sill no seu iPhone se pareia. Enquanto roda, um dispositivo pareado pode transmitir e controlar a tela deste Mac. Ele roda em cada inicialização enquanto este botão está ativado.",
        runningNow: "O VV está rodando e o pareamento está aberto",
        notRunning: "Ative isto para iniciar o servidor.",
        needsPermissions: "O VV precisa de Gravação de Tela, Acessibilidade e Microfone. Conceda-os em Privacidade e Segurança e reative este botão.",
        pairingHeading: "Pareie com o seu iPhone",
        pairingCaption: "Abra o app Sill no seu iPhone na mesma rede. Ele encontra este Mac e pede o código abaixo.",
        startToPair: "Inicie o VV para ver um código de pareamento.",
        codeLabel: "Código de pareamento",
        linkLabel: "Link de pareamento",
        behaviorHeading: "O que um dispositivo recebe",
        audioLabel: "Enviar o som deste Mac",
        audioCaption: "Um dispositivo que emite som ouve o app transmitido, ou o Mac inteiro no Desktop.",
        clipboardLabel: "Compartilhar a área de transferência",
        filesLabel: "Compartilhar arquivos",
        virtualDisplayLabel: "Usar uma Área de trabalho virtual",
        virtualDisplayCaption: "Uma janela escolhida transmite do seu próprio visor HiDPI. Desligar isto reinicia o servidor.",
        exposureHeading: "Exposição",
        remoteAccessLabel: "Acesso remoto",
        remoteAccessCaption: "Admite dispositivos pareados fora das redes deste Mac. Desligado mantém o VV só em casa.",
        internetLabel: "Permitir acesso à internet",
        internetCaption: "Deixa a porta remota admitir dispositivos pareados pela internet, não só na rede local.",
        requirePairingLabel: "Exigir pareamento",
        requirePairingCaption: "A porta da casa admite apenas dispositivos pareados. Desligar isto permite que qualquer um na rede se conecte.",
        screenPermission: "Gravação de Tela para o VV transmitir a tela deste Mac",
        accessibilityPermission: "Acessibilidade para o VV mover o ponteiro e digitar",
        microphonePermission: "Microfone para o VV enviar o som do Mac"
    )

    static let tr = VVFeatureStrings(
        title: "VV Uzaktan Denetim",
        hubDescription: "Bu Mac’in ekranını iPhone’unuzda yayınlayın ve ağınız üzerinden oradan denetleyin.",
        toggleName: "VV Uzaktan Denetim’i aç",
        caption: "Sadoyo, iPhone’unuzdaki Sill uygulamasının eşleştiği bir sunucu başlatır. Çalışırken eşleştirilmiş bir cihaz bu Mac’in ekranını yayınlayabilir ve denetleyebilir. Bu anahtar açıkken her açılışta çalışır.",
        runningNow: "VV çalışıyor ve eşleştirme açık",
        notRunning: "Sunucuyu başlatmak için bunu açın.",
        needsPermissions: "VV’nin Ekran Kaydı, Erişilebilirlik ve Mikrofon’a ihtiyacı var. Gizlilik ve Güvenlik’te bunlara izin verin, sonra bu anahtarı yeniden açın.",
        pairingHeading: "iPhone’unuzla eşleştirin",
        pairingCaption: "iPhone’unuzda aynı ağdaki Sill uygulamasını açın. Bu Mac’i bulur ve aşağıdaki kodu ister.",
        startToPair: "Bir eşleştirme kodu görmek için VV’yi başlatın.",
        codeLabel: "Eşleştirme kodu",
        linkLabel: "Eşleştirme bağlantısı",
        behaviorHeading: "Bir cihazın aldığı",
        audioLabel: "Bu Mac’in sesini gönder",
        audioCaption: "Ses çıkaran bir cihaz, yayınlanan uygulamayı ya da Masaüstü’nde tüm Mac’i duyar.",
        clipboardLabel: "Panoyu paylaş",
        filesLabel: "Dosyaları paylaş",
        virtualDisplayLabel: "Sanal Masaüstü kullan",
        virtualDisplayCaption: "Seçilen bir pencere kendi HiDPI ekranından yayınlanır. Kapatmak sunucuyu yeniden başlatır.",
        exposureHeading: "Erişim alanı",
        remoteAccessLabel: "Uzaktan erişim",
        remoteAccessCaption: "Eşleştirilmiş cihazları bu Mac’in ağlarının dışından kabul eder. Kapalı VV’yi yalnız evde tutar.",
        internetLabel: "İnternet erişimine izin ver",
        internetCaption: "Uzak kapının eşleştirilmiş cihazları internet üzerinden de kabul etmesine izin verir.",
        requirePairingLabel: "Eşleştirme zorunlu",
        requirePairingCaption: "Ev kapısı yalnız eşleştirilmiş cihazları kabul eder. Kapatmak ağdaki herkesin bağlanmasına izin verir.",
        screenPermission: "VV’nin bu Mac’in ekranını yayınlaması için Ekran Kaydı",
        accessibilityPermission: "VV’nin imleci hareket ettirmesi ve yazması için Erişilebilirlik",
        microphonePermission: "VV’nin Mac’in sesini göndermesi için Mikrofon"
    )

    static let ru = VVFeatureStrings(
        title: "Удалённое управление VV",
        hubDescription: "Транслируйте экран этого Mac на iPhone и управляйте им по вашей сети.",
        toggleName: "Включить удалённое управление VV",
        caption: "Sadoyo запускает сервер, с которым сопрягается приложение Sill на iPhone. Пока он работает, сопряжённое устройство может транслировать и управлять экраном этого Mac. Он запускается при каждом запуске, пока этот переключатель включён.",
        runningNow: "VV работает, сопряжение открыто",
        notRunning: "Включите это, чтобы запустить сервер.",
        needsPermissions: "VV нужны запись экрана, специальные возможности и микрофон. Разрешите их в «Конфиденциальность и безопасность» и включите переключатель снова.",
        pairingHeading: "Сопрягите с iPhone",
        pairingCaption: "Откройте приложение Sill на iPhone в той же сети. Оно найдёт этот Mac и запросит код ниже.",
        startToPair: "Запустите VV, чтобы увидеть код сопряжения.",
        codeLabel: "Код сопряжения",
        linkLabel: "Ссылка сопряжения",
        behaviorHeading: "Что получает устройство",
        audioLabel: "Отправлять звук этого Mac",
        audioCaption: "Устройство со звуком слышит транслируемое приложение или весь Mac на «Рабочем столе».",
        clipboardLabel: "Общий буфер обмена",
        filesLabel: "Общий доступ к файлам",
        virtualDisplayLabel: "Использовать виртуальный рабочий стол",
        virtualDisplayCaption: "Выбранное окно транслируется со своего HiDPI-дисплея. Выключение перезапускает сервер.",
        exposureHeading: "Доступность",
        remoteAccessLabel: "Удалённый доступ",
        remoteAccessCaption: "Пропускает сопряжённые устройства вне сетей этого Mac. Выключенный режим оставляет VV только дома.",
        internetLabel: "Разрешить доступ через интернет",
        internetCaption: "Позволяет удалённой двери пропускать сопряжённые устройства через интернет, а не только по локальной сети.",
        requirePairingLabel: "Требовать сопряжение",
        requirePairingCaption: "Домашняя дверь пропускает только сопряжённые устройства. Выключение позволяет подключаться любому в сети.",
        screenPermission: "Запись экрана, чтобы VV транслировал экран этого Mac",
        accessibilityPermission: "Специальные возможности, чтобы VV двигал указатель и печатал",
        microphonePermission: "Микрофон, чтобы VV отправлял звук Mac"
    )

    static let es = VVFeatureStrings(
        title: "Control remoto VV",
        hubDescription: "Transmite la pantalla de este Mac a tu iPhone y contrólala desde tu red.",
        toggleName: "Activar Control remoto VV",
        caption: "Sadoyo inicia un servidor con el que se empareja la app Sill de tu iPhone. Mientras funciona, un dispositivo emparejado puede transmitir y controlar la pantalla de este Mac. Se inicia en cada arranque mientras este interruptor esté activado.",
        runningNow: "VV se está ejecutando y el emparejamiento está abierto",
        notRunning: "Actívalo para iniciar el servidor.",
        needsPermissions: "VV necesita Grabación de pantalla, Accesibilidad y Micrófono. Concédelos en Privacidad y seguridad y vuelve a activar este interruptor.",
        pairingHeading: "Empareja con tu iPhone",
        pairingCaption: "Abre la app Sill en tu iPhone en la misma red. Encuentra este Mac y pide el código de abajo.",
        startToPair: "Inicia VV para ver un código de emparejamiento.",
        codeLabel: "Código de emparejamiento",
        linkLabel: "Enlace de emparejamiento",
        behaviorHeading: "Lo que obtiene un dispositivo",
        audioLabel: "Enviar el sonido de este Mac",
        audioCaption: "Un dispositivo con sonido escucha la app transmitida, o el Mac entero en el Escritorio.",
        clipboardLabel: "Compartir el portapapeles",
        filesLabel: "Compartir archivos",
        virtualDisplayLabel: "Usar un Escritorio virtual",
        virtualDisplayCaption: "Una ventana elegida se transmite desde su propia pantalla HiDPI. Desactivarlo reinicia el servidor.",
        exposureHeading: "Exposición",
        remoteAccessLabel: "Acceso remoto",
        remoteAccessCaption: "Admite dispositivos emparejados fuera de las redes de este Mac. Desactivado mantiene VV solo en casa.",
        internetLabel: "Permitir acceso por internet",
        internetCaption: "Permite que la puerta remota admita dispositivos emparejados por internet, no solo en la red local.",
        requirePairingLabel: "Requerir emparejamiento",
        requirePairingCaption: "La puerta de casa admite solo dispositivos emparejados. Desactivarlo permite que cualquiera en la red se conecte.",
        screenPermission: "Grabación de pantalla para que VV transmita la pantalla de este Mac",
        accessibilityPermission: "Accesibilidad para que VV mueva el puntero y escriba",
        microphonePermission: "Micrófono para que VV envíe el sonido del Mac"
    )

    static let sk = VVFeatureStrings(
        title: "VV Diaľkové ovládanie",
        hubDescription: "Streamujte obrazovku tohto Macu do iPhonu a ovládajte ju cez svoju sieť.",
        toggleName: "Zapnúť VV Diaľkové ovládanie",
        caption: "Sadoyo spustí server, s ktorým sa spáruje aplikácia Sill vo vašom iPhone. Kým beží, spárované zariadenie môže streamovať a ovládať obrazovku tohto Macu. Beží pri každom spustení, kým je tento prepínač zapnutý.",
        runningNow: "VV beží a párovanie je otvorené",
        notRunning: "Zapnite to a spustíte server.",
        needsPermissions: "VV potrebuje Nahrávanie obrazovky, Prístupnosť a Mikrofón. Udeľte ich v Súkromí a zabezpečení a potom prepínač znovu zapnite.",
        pairingHeading: "Spárujte s iPhonom",
        pairingCaption: "Otvorte aplikáciu Sill v iPhone v rovnakej sieti. Nájde tento Mac a vypýta si kód nižšie.",
        startToPair: "Spustite VV a uvidíte párovací kód.",
        codeLabel: "Párovací kód",
        linkLabel: "Párovací odkaz",
        behaviorHeading: " čo zariadenie získa",
        audioLabel: "Poslať zvuk tohto Macu",
        audioCaption: "Zariadenie so zvukom počúva streamovanú aplikáciu, alebo celý Mac na Pracovnej ploche.",
        clipboardLabel: "Zdieľať schránku",
        filesLabel: "Zdieľať súbory",
        virtualDisplayLabel: "Použiť virtuálnu pracovnú plochu",
        virtualDisplayCaption: "Vybrané okno streamuje z vlastného HiDPI displeja. Vypnutie reštartuje server.",
        exposureHeading: "Expozícia",
        remoteAccessLabel: "Vzdialený prístup",
        remoteAccessCaption: "Pripúšťa spárované zariadenia mimo sietí tohto Macu. Vypnuté necháva VV len doma.",
        internetLabel: "Povoliť prístup cez internet",
        internetCaption: "Umožní vzdialeným dverám pripustiť spárované zariadenia cez internet, nielen v lokálnej sieti.",
        requirePairingLabel: "Vyžadovať párovanie",
        requirePairingCaption: "Doma dvere pripúšťajú len spárované zariadenia. Vypnutie umožní pripojiť sa komukoľvek v sieti.",
        screenPermission: "Nahrávanie obrazovky, aby VV streamoval obrazovku tohto Macu",
        accessibilityPermission: "Prístupnosť, aby VV pohyboval kurzorom a písal",
        microphonePermission: "Mikrofón, aby VV posielal zvuk Macu"
    )

    static let de = VVFeatureStrings(
        title: "VV-Fernsteuerung",
        hubDescription: "Streamen Sie den Bildschirm dieses Macs auf Ihr iPhone und steuern Sie ihn über Ihr Netzwerk.",
        toggleName: "VV-Fernsteuerung aktivieren",
        caption: "Sadoyo startet einen Server, mit dem sich die Sill-App auf Ihrem iPhone koppelt. Während er läuft, kann ein gekoppeltes Gerät den Bildschirm dieses Macs streamen und steuern. Er läuft bei jedem Start, solange dieser Schalter eingeschaltet ist.",
        runningNow: "VV läuft, die Kopplung ist offen",
        notRunning: "Schalten Sie dies ein, um den Server zu starten.",
        needsPermissions: "VV benötigt Bildschirmaufnahme, Bedienungshilfen und Mikrofon. Erteilen Sie diese in Datenschutz & Sicherheit und schalten Sie den Schalter erneut ein.",
        pairingHeading: "Mit dem iPhone koppeln",
        pairingCaption: "Öffnen Sie die Sill-App auf Ihrem iPhone im selben Netzwerk. Es findet diesen Mac und fragt den Code unten an.",
        startToPair: "Starten Sie VV, um einen Kopplungscode zu sehen.",
        codeLabel: "Kopplungscode",
        linkLabel: "Kopplungslink",
        behaviorHeading: "Was ein Gerät erhält",
        audioLabel: "Ton dieses Macs senden",
        audioCaption: "Ein Gerät mit Ton hört die gestreamte App oder den ganzen Mac auf dem Desktop.",
        clipboardLabel: "Zwischenablage teilen",
        filesLabel: "Dateien teilen",
        virtualDisplayLabel: "Virtuellen Desktop verwenden",
        virtualDisplayCaption: "Ein gewähltes Fenster streamt vom eigenen HiDPI-Display. Ausschalten startet den Server neu.",
        exposureHeading: "Zugänglichkeit",
        remoteAccessLabel: "Fernzugriff",
        remoteAccessCaption: "Lässt gekoppelte Geräte außerhalb der Netzwerke dieses Macs zu. Aus hält VV zu Hause.",
        internetLabel: "Internetzugriff erlauben",
        internetCaption: "Erlaubt der Fernzugriffstür, gekoppelte Geräte über das Internet zuzulassen, nicht nur im lokalen Netzwerk.",
        requirePairingLabel: "Kopplung erforderlich",
        requirePairingCaption: "Die Heime-Tür lässt nur gekoppelte Geräte zu. Ausschalten lässt jeden im Netzwerk verbinden.",
        screenPermission: "Bildschirmaufnahme, damit VV den Bildschirm dieses Macs streamt",
        accessibilityPermission: "Bedienungshilfen, damit VV den Zeiger bewegt und tippt",
        microphonePermission: "Mikrofon, damit VV den Ton des Macs sendet"
    )

    static let fr = VVFeatureStrings(
        title: "Contrôle à distance VV",
        hubDescription: "Diffusez l’écran de ce Mac sur votre iPhone et contrôlez-le via votre réseau.",
        toggleName: "Activer le Contrôle à distance VV",
        caption: "Sadoyo démarre un serveur avec lequel l’app Sill de votre iPhone s’appaire. Pendant son fonctionnement, un appareil appairé peut diffuser et contrôler l’écran de ce Mac. Il se lance à chaque démarrage tant que ce bouton est activé.",
        runningNow: "VV fonctionne et l’appairage est ouvert",
        notRunning: "Activez ceci pour démarrer le serveur.",
        needsPermissions: "VV a besoin de l’Enregistrement de l’écran, de l’Accessibilité et du Micro. Accordez-les dans Confidentialité et sécurité, puis réactivez ce bouton.",
        pairingHeading: "Appairer avec votre iPhone",
        pairingCaption: "Ouvrez l’app Sill sur votre iPhone sur le même réseau. Il trouve ce Mac et demande le code ci-dessous.",
        startToPair: "Démarrez VV pour voir un code d’appairage.",
        codeLabel: "Code d’appairage",
        linkLabel: "Lien d’appairage",
        behaviorHeading: "Ce qu’un appareil obtient",
        audioLabel: "Envoyer le son de ce Mac",
        audioCaption: "Un appareil qui émet du son entend l’app diffusée, ou tout le Mac sur le Bureau.",
        clipboardLabel: "Partager le presse-papiers",
        filesLabel: "Partager les fichiers",
        virtualDisplayLabel: "Utiliser un Bureau virtuel",
        virtualDisplayCaption: "Une fenêtre choisie se diffuse depuis son propre affichage HiDPI. Désactiver redémarre le serveur.",
        exposureHeading: "Exposition",
        remoteAccessLabel: "Accès à distance",
        remoteAccessCaption: "Admet les appareils appairés hors des réseaux de ce Mac. Désactivé, VV reste à la maison.",
        internetLabel: "Autoriser l’accès internet",
        internetCaption: "Permet à la porte à distance d’admettre les appareils appairés via internet, pas seulement sur le réseau local.",
        requirePairingLabel: "Exiger l’appairage",
        requirePairingCaption: "La porte de la maison n’admet que les appareils appairés. Désactiver laisse n’importe qui sur le réseau se connecter.",
        screenPermission: "Enregistrement de l’écran pour que VV diffuse l’écran de ce Mac",
        accessibilityPermission: "Accessibilité pour que VV déplace le pointeur et tape",
        microphonePermission: "Micro pour que VV envoie le son du Mac"
    )

    static let it = VVFeatureStrings(
        title: "Controllo remoto VV",
        hubDescription: "Trasmetti lo schermo di questo Mac sul tuo iPhone e controllalo dalla tua rete.",
        toggleName: "Attiva il Controllo remoto VV",
        caption: "Sadoyo avvia un server con cui si abbina l’app Sill sul tuo iPhone. Mentre è in esecuzione, un dispositivo abbinato può trasmettere e controllare lo schermo di questo Mac. Viene avviato a ogni avvio finché questo interruttore è attivo.",
        runningNow: "VV è in esecuzione e l’abbinamento è aperto",
        notRunning: "Attivalo per avviare il server.",
        needsPermissions: "VV richiede Registrazione schermo, Accessibilità e Microfono. Concedili in Privacy e sicurezza, poi riattiva questo interruttore.",
        pairingHeading: "Abbina con il tuo iPhone",
        pairingCaption: "Apri l’app Sill sul tuo iPhone sulla stessa rete. Trova questo Mac e chiede il codice qui sotto.",
        startToPair: "Avvia VV per vedere un codice di abbinamento.",
        codeLabel: "Codice di abbinamento",
        linkLabel: "Link di abbinamento",
        behaviorHeading: "Cosa ottiene un dispositivo",
        audioLabel: "Invia l’audio di questo Mac",
        audioCaption: "Un dispositivo che riproduce audio sente l’app trasmessa, o l’intero Mac sul Desktop.",
        clipboardLabel: "Condividi gli appunti",
        filesLabel: "Condividi i file",
        virtualDisplayLabel: "Usa un Desktop virtuale",
        virtualDisplayCaption: "Una finestra scelta viene trasmessa dal proprio display HiDPI. Disattivare riavvia il server.",
        exposureHeading: "Esposizione",
        remoteAccessLabel: "Accesso remoto",
        remoteAccessCaption: "Ammette dispositivi abbinati dalle reti esterne a questo Mac. Disattivato tiene VV solo a casa.",
        internetLabel: "Consenti accesso internet",
        internetCaption: "Consente alla porta remota di ammettere dispositivi abbinati via internet, non solo sulla rete locale.",
        requirePairingLabel: "Richiedi abbinamento",
        requirePairingCaption: "La porta di casa ammette solo dispositivi abbinati. Disattivare permette a chiunque sulla rete di connettersi.",
        screenPermission: "Registrazione schermo affinché VV trasmetta lo schermo di questo Mac",
        accessibilityPermission: "Accessibilità affinché VV sposti il puntatore e scriva",
        microphonePermission: "Microfono affinché VV invii l’audio del Mac"
    )

    static let ja = VVFeatureStrings(
        title: "VV リモートコントロール",
        hubDescription: "この Mac の画面を iPhone にストリームし、ネットワーク経由でそこから操作します。",
        toggleName: "VV リモートコントロールをオン",
        caption: "Sadoyo は、iPhone の Sill アプリがペアリングするサーバーを起動します。起動中は、ペアリング済みのデバイスがこの Mac の画面をストリームし操作できます。このスイッチがオンの間、起動のたびに実行されます。",
        runningNow: "VV は起動中で、ペアリングを受け付けています",
        notRunning: "サーバーを起動するにはオンにしてください。",
        needsPermissions: "VV には画面収録、アクセシビリティ、マイクが必要です。プライバシーとセキュリティで許可し、このスイッチを再びオンにしてください。",
        pairingHeading: "iPhone とペアリング",
        pairingCaption: "同じネットワーク上の iPhone で Sill アプリを開いてください。この Mac を見つけ、下のコードを求めます。",
        startToPair: "ペアリングコードを見るには VV を起動してください。",
        codeLabel: "ペアリングコード",
        linkLabel: "ペアリングリンク",
        behaviorHeading: "デバイスが受け取るもの",
        audioLabel: "この Mac のサウンドを送る",
        audioCaption: "サウンドを再生するデバイスは、ストリーム中のアプリ、またはデスクトップでは Mac 全体のサウンドを再生します。",
        clipboardLabel: "クリップボードを共有",
        filesLabel: "ファイルを共有",
        virtualDisplayLabel: "仮想デスクトップを使う",
        virtualDisplayCaption: "選択したウィンドウは独自の HiDPI ディスプレイからストリームされます。オフにするとサーバーを再起動します。",
        exposureHeading: "公開範囲",
        remoteAccessLabel: "リモートアクセス",
        remoteAccessCaption: "この Mac のネットワーク外からペアリング済みデバイスを許可します。オフにすると VV はホーム内のみになります。",
        internetLabel: "インターネットアクセスを許可",
        internetCaption: "リモートドアがローカルネットワークだけでなくインターネット経由でペアリング済みデバイスを許可するようにします。",
        requirePairingLabel: "ペアリングを必須にする",
        requirePairingCaption: "ホームドアはペアリング済みデバイスだけを許可します。オフにするとネットワーク上の誰でも接続できます。",
        screenPermission: "VV がこの Mac の画面をストリームするための画面収録",
        accessibilityPermission: "VV がポインタを動かし入力するためのアクセシビリティ",
        microphonePermission: "VV が Mac のサウンドを送るためのマイク"
    )

    static let ko = VVFeatureStrings(
        title: "VV 원격 제어",
        hubDescription: "이 Mac의 화면을 iPhone으로 스트리밍하고 네트워크를 통해 거기서 제어하세요.",
        toggleName: "VV 원격 제어 켜기",
        caption: "Sadoyo는 iPhone의 Sill 앱이 페어링하는 서버를 시작합니다. 실행 중에는 페어링된 기기가 이 Mac의 화면을 스트리밍하고 제어할 수 있습니다. 이 스위치가 켜져 있는 동안 모든 시작 시 실행됩니다.",
        runningNow: "VV가 실행 중이며 페어링이 열려 있습니다",
        notRunning: "서버를 시작하려면 켜세요.",
        needsPermissions: "VV에는 화면 기록, 손쉬운 사용, 마이크가 필요합니다. 개인정보 보호 및 보안에서 허용한 후 이 스위치를 다시 켜세요.",
        pairingHeading: "iPhone과 페어링",
        pairingCaption: "동일한 네트워크의 iPhone에서 Sill 앱을 여세요. 이 Mac을 찾고 아래의 코드를 요청합니다.",
        startToPair: "페어링 코드를 보려면 VV를 시작하세요.",
        codeLabel: "페어링 코드",
        linkLabel: "페어링 링크",
        behaviorHeading: "기기가 얻는 것",
        audioLabel: "이 Mac의 소리 보내기",
        audioCaption: "소리를 재생하는 기기는 스트리밍 중인 앱, 또는 데스크톱에서는 Mac 전체의 소리를 듣습니다.",
        clipboardLabel: "클립보드 공유",
        filesLabel: "파일 공유",
        virtualDisplayLabel: "가상 데스크톱 사용",
        virtualDisplayCaption: "선택한 윈도우는 자체 HiDPI 디스플레이에서 스트리밍됩니다. 끄면 서버를 다시 시작합니다.",
        exposureHeading: "노출 범위",
        remoteAccessLabel: "원격 접근",
        remoteAccessCaption: "이 Mac의 네트워크 밖에서 페어링된 기기를 허용합니다. 끄면 VV는 로컬에서만 유지됩니다.",
        internetLabel: "인터넷 접근 허용",
        internetCaption: "원격 문이 로컬 네트워크뿐 아니라 인터넷을 통해 페어링된 기기를 허용하도록 합니다.",
        requirePairingLabel: "페어링 필수",
        requirePairingCaption: "홈 문은 페어링된 기기만 허용합니다. 끄면 네트워크의 누구나 연결할 수 있습니다.",
        screenPermission: "VV가 이 Mac의 화면을 스트리밍하기 위한 화면 기록",
        accessibilityPermission: "VV가 포인터를 이동하고 입력하기 위한 손쉬운 사용",
        microphonePermission: "VV가 Mac의 소리를 보내기 위한 마이크"
    )

    static let uk = VVFeatureStrings(
        title: "Віддалене керування VV",
        hubDescription: "Транслюйте екран цього Mac на iPhone і керуйте ним через вашу мережу.",
        toggleName: "Увімкнути віддалене керування VV",
        caption: "Sadoyo запускає сервер, з яким сполучається застосунок Sill на вашому iPhone. Поки він працює, сполучений пристрій може транслювати й керувати екраном цього Mac. Він запускається щоразу під час старту, доки цей перемикач увімкнено.",
        runningNow: "VV працює, сполучення відкрите",
        notRunning: "Увімкніть це, щоб запустити сервер.",
        needsPermissions: "VV потребують запису екрана, Спеціальних можливостей і Мікрофона. Надайте їх у Приватності та захисті, потім знову увімкніть цей перемикач.",
        pairingHeading: "Сполучити з iPhone",
        pairingCaption: "Відкрийте застосунок Sill на iPhone у тій самій мережі. Він знаходить цей Mac і просить код нижче.",
        startToPair: "Запустіть VV, щоб побачити код сполучення.",
        codeLabel: "Код сполучення",
        linkLabel: "Посилання сполучення",
        behaviorHeading: "Що отримує пристрій",
        audioLabel: "Надсилати звук цього Mac",
        audioCaption: "Пристрій зі звуком чує трансльований застосунок, або весь Mac на Стільниці.",
        clipboardLabel: "Спільний буфер обміну",
        filesLabel: "Спільний доступ до файлів",
        virtualDisplayLabel: "Використовувати віртуальну стільницю",
        virtualDisplayCaption: "Вибране вікно транслюється зі свого HiDPI-дисплея. Вимкнення перезавантажує сервер.",
        exposureHeading: "Доступність",
        remoteAccessLabel: "Віддалений доступ",
        remoteAccessCaption: "Пропускає сполучені пристрої поза мережами цього Mac. Вимкнений режим тримає VV лише вдома.",
        internetLabel: "Дозволити доступ через інтернет",
        internetCaption: "Дозволяє віддаленим дверям пропускати сполучені пристрої через інтернет, а не лише локальною мережею.",
        requirePairingLabel: "Вимагати сполучення",
        requirePairingCaption: "Домашні двері пропускають лише сполучені пристрої. Вимкнення дозволяє будь-кому в мережі під’єднуватися.",
        screenPermission: "Запис екрана, щоб VV транслював екран цього Mac",
        accessibilityPermission: "Спеціальні можливості, щоб VV рухав вказівник і друкував",
        microphonePermission: "Мікрофон, щоб VV надсилав звук Mac"
    )

    static let zhHans = VVFeatureStrings(
        title: "VV 远程控制",
        hubDescription: "通过您的网络把这台 Mac 的屏幕流式传输到您的 iPhone，并从那里控制它。",
        toggleName: "开启 VV 远程控制",
        caption: "Sadoyo 会启动一个服务器，供您 iPhone 上的 Sill 应用配对。运行时，已配对的设备可以流式传输并控制这台 Mac 的屏幕。只要此开关打开，它会在每次启动时运行。",
        runningNow: "VV 正在运行，正在接受配对",
        notRunning: "打开此项以启动服务器。",
        needsPermissions: "VV 需要屏幕录制、辅助功能和麦克风。请在“隐私与安全性”中授予这些权限，然后重新打开此开关。",
        pairingHeading: "与您的 iPhone 配对",
        pairingCaption: "在处于同一网络的 iPhone 上打开 Sill 应用。它会找到这台 Mac 并请求下面的代码。",
        startToPair: "启动 VV 以查看配对代码。",
        codeLabel: "配对代码",
        linkLabel: "配对链接",
        behaviorHeading: "设备获得的内容",
        audioLabel: "发送这台 Mac 的声音",
        audioCaption: "播放声音的设备会听到正在流式传输的应用，或在“桌面”中听到整台 Mac 的声音。",
        clipboardLabel: "共享剪贴板",
        filesLabel: "共享文件",
        virtualDisplayLabel: "使用虚拟桌面",
        virtualDisplayCaption: "选定的窗口会从其自己的 HiDPI 显示器进行流式传输。关闭会重启服务器。",
        exposureHeading: "暴露范围",
        remoteAccessLabel: "远程访问",
        remoteAccessCaption: "允许来自这台 Mac 网络之外的已配对设备。关闭会让 VV 仅限本地。",
        internetLabel: "允许互联网访问",
        internetCaption: "允许远程门通过互联网（而非仅局域网）允许已配对设备。",
        requirePairingLabel: "要求配对",
        requirePairingCaption: "家庭门只允许已配对的设备。关闭会让网络上的任何人都能连接。",
        screenPermission: "屏幕录制，以便 VV 能流式传输这台 Mac 的屏幕",
        accessibilityPermission: "辅助功能，以便 VV 能移动指针并输入",
        microphonePermission: "麦克风，以便 VV 能发送 Mac 的声音"
    )

    static let zhTW = VVFeatureStrings(
        title: "VV 遙距控制",
        hubDescription: "透過您的網路將這台 Mac 的螢幕串流至您的 iPhone，並從那裡控制它。",
        toggleName: "開啟 VV 遙距控制",
        caption: "Sadoyo 會啟動一個伺服器，供您 iPhone 上的 Sill App 配對。執行期間，已配對的裝置可以串流並控制這台 Mac 的螢幕。只要此開關開啟，它會在每次啟動時執行。",
        runningNow: "VV 正在執行，配對已開啟",
        notRunning: "開啟此项以啟動伺服器。",
        needsPermissions: "VV 需要螢幕記錄、輔助使用與麥克風。請在「隱私與安全性」中授予這些權限，然後重新開啟此開關。",
        pairingHeading: "與您的 iPhone 配對",
        pairingCaption: "在處於同一網路的 iPhone 上開啟 Sill App。它會找到這台 Mac 並要求下方的代碼。",
        startToPair: "啟動 VV 以檢視配對代碼。",
        codeLabel: "配對代碼",
        linkLabel: "配對連結",
        behaviorHeading: "裝置取得的內容",
        audioLabel: "發送這台 Mac 的聲音",
        audioCaption: "播放聲音的裝置會聽到串流中的 App，或在「桌面」中聽到整台 Mac 的聲音。",
        clipboardLabel: "共用剪貼簿",
        filesLabel: "共用檔案",
        virtualDisplayLabel: "使用虛擬桌面",
        virtualDisplayCaption: "選取的視窗會從其自己的 HiDPI 顯示器串流。關閉會重新啟動伺服器。",
        exposureHeading: "暴露範圍",
        remoteAccessLabel: "遙距存取",
        remoteAccessCaption: "允許來自這台 Mac 網路之外的已配對裝置。關閉會讓 VV 僅限本地。",
        internetLabel: "允許網路存取",
        internetCaption: "允許遙距門透過網際網路（而非僅區域網路）允許已配對裝置。",
        requirePairingLabel: "要求配對",
        requirePairingCaption: "家中門只允許已配對的裝置。關閉會讓網路上的任何人都能連線。",
        screenPermission: "螢幕記錄，以便 VV 能串流這台 Mac 的螢幕",
        accessibilityPermission: "輔助使用，以便 VV 能移動指標並輸入",
        microphonePermission: "麥克風，以便 VV 能發送 Mac 的聲音"
    )

    static let zhHK = VVFeatureStrings(
        title: "VV 遙距控制",
        hubDescription: "透過您嘅網絡將呢部 Mac 嘅螢幕串流去你嘅 iPhone，並由嗰度控制佢。",
        toggleName: "開啟 VV 遙距控制",
        caption: "Sadoyo 會啟動一個伺服器，比你 iPhone 上嘅 Sill App 配對。運行期間，已配對嘅裝置可以串流並控制呢部 Mac 嘅螢幕。只要呢個開關開啟，佢喺每次啟動時都會運行。",
        runningNow: "VV 正在運行，配對已經開啟",
        notRunning: "開啟呢項以啟動伺服器。",
        needsPermissions: "VV 需要螢幕記錄、輔助使用同麥克風。請喺「私隱與保安」授予呢啲權限，然後重新開啟呢個開關。",
        pairingHeading: "同你嘅 iPhone 配對",
        pairingCaption: "喺同一個網絡上嘅 iPhone 開啟 Sill App。佢會搵到呢部 Mac 並要求下面嘅代碼。",
        startToPair: "啟動 VV 以睇到配對代碼。",
        codeLabel: "配對代碼",
        linkLabel: "配對連結",
        behaviorHeading: "裝置獲得嘅內容",
        audioLabel: "發送呢部 Mac 嘅聲音",
        audioCaption: "播放聲音嘅裝置會聽到串流中嘅 App，或者喺「桌面」聽到成部 Mac 嘅聲音。",
        clipboardLabel: "共用剪貼簿",
        filesLabel: "共用檔案",
        virtualDisplayLabel: "使用虛擬桌面",
        virtualDisplayCaption: "選定嘅視窗會由佢自己嘅 HiDPI 顯示器串流。關閉會重新啟動伺服器。",
        exposureHeading: "暴露範圍",
        remoteAccessLabel: "遙距存取",
        remoteAccessCaption: "允許嚟自呢部 Mac 網絡以外嘅已配對裝置。關閉會令 VV 只限本地。",
        internetLabel: "允許互聯網存取",
        internetCaption: "允許遙距門透過互聯網（而唔只係區域網絡）允許已配對裝置。",
        requirePairingLabel: "要求配對",
        requirePairingCaption: "家中門只允許已配對嘅裝置。關閉會令網絡上嘅任何人都可以連線。",
        screenPermission: "螢幕記錄，以便 VV 可以串流呢部 Mac 嘅螢幕",
        accessibilityPermission: "輔助使用，以便 VV 可以移動指標並輸入",
        microphonePermission: "麥克風，以便 VV 可以發送 Mac 嘅聲音"
    )
}
