// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// The dialogs a dictation session needs, in every language Sadoyo speaks.
///
/// These are the two conversations that cannot happen in the island: granting
/// Accessibility in System Settings, and relaunching so macOS applies it. The
/// English is the fallback, as everywhere in the app.
struct TalkifyPermissionStrings {
    let accessibilityTitle: String
    let accessibilityBody: String
    let relaunchTitle: String
    let relaunchBody: String
    let openSettings: String
    let relaunch: String
    let later: String

    static func text(_ language: AppLanguage) -> TalkifyPermissionStrings {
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
        case .zhHans: return .zhHans
        case .zhTW: return .zhTW
        case .zhHK: return .zhHK
        case .uk: return .uk
        }
    }

    static let enUS = TalkifyPermissionStrings(
        accessibilityTitle: "Dictation needs Accessibility",
        accessibilityBody: "Turn Sadoyo on in System Settings → Privacy & Security → Accessibility, so dictation can put your words into the app you were typing in.\n\nmacOS only applies this when Sadoyo starts, so reopen it once you have granted the permission.",
        relaunchTitle: "Reopen Sadoyo to finish",
        relaunchBody: "The permission is granted. macOS applies it to Sadoyo only when the app starts, so the dictation key stays inactive until you reopen it.",
        openSettings: "Open Settings",
        relaunch: "Quit and Reopen",
        later: "Later"
    )
    static let ptBR = TalkifyPermissionStrings(
        accessibilityTitle: "O ditado precisa de Acessibilidade",
        accessibilityBody: "Ative o Sadoyo em Ajustes do Sistema → Privacidade e Segurança → Acessibilidade, para que o ditado consiga escrever suas palavras no aplicativo em que você estava digitando.\n\no macOS aplica isso apenas quando o Sadoyo é iniciado; reabra o aplicativo depois de conceder a permissão.",
        relaunchTitle: "Reabra o Sadoyo para concluir",
        relaunchBody: "A permissão foi concedida. O macOS a aplica ao Sadoyo apenas quando o aplicativo inicia, então a tecla de ditado continua inativa até você reabri-lo.",
        openSettings: "Abrir Ajustes",
        relaunch: "Sair e reabrir",
        later: "Depois"
    )
    static let tr = TalkifyPermissionStrings(
        accessibilityTitle: "Sesli yazım Erişilebilirlik istiyor",
        accessibilityBody: "Sadoyo'yu System Settings → Gizlilik ve Güvenlik → Erişilebilirlik bölümünde açın; sesli yazım sözcüklerinizi yazdığınız uygulamaya yazabilsin.\n\nmacOS bunu yalnızca Sadoyo başlarken uyguladığı için izni verdikten sonra uygulamayı yeniden açın.",
        relaunchTitle: "Bitirmek için Sadoyo'yu yeniden açın",
        relaunchBody: "İzin verildi. macOS bunu yalnızca uygulama başlarken Sadoyo'ya uygular; bu yüzden sesli yazım tuşu yeniden açana kadar etkisiz kalır.",
        openSettings: "Ayarları Aç",
        relaunch: "Kapat ve yeniden aç",
        later: "Sonra"
    )
    static let ru = TalkifyPermissionStrings(
        accessibilityTitle: "Диктовке нужно Универсальный доступ",
        accessibilityBody: "Включите Sadoyo в Настройках Системы → Конфиденциальность и безопасность → Универсальный доступ, чтобы диктовка могла вставлять слова в приложение, где вы печатаете.\n\nmacOS применяет это только при запуске Sadoyo — перезапустите приложение после разрешения.",
        relaunchTitle: "Перезапустите Sadoyo",
        relaunchBody: "Разрешение выдано. macOS применяет его к Sadoyo только при запуске, поэтому клавиша диктовки не работает до перезапуска.",
        openSettings: "Открыть Настройки",
        relaunch: "Выйти и заново",
        later: "Позже"
    )
    static let es = TalkifyPermissionStrings(
        accessibilityTitle: "El dictado necesita Accesibilidad",
        accessibilityBody: "Activa Sadoyo en Ajustes del Sistema → Privacidad y seguridad → Accesibilidad para que el dictado pueda escribir tus palabras en la aplicación donde estás escribiendo.\n\nmacOS solo aplica esto cuando Sadoyo se inicia; vuelve a abrirlo tras conceder el permiso.",
        relaunchTitle: "Vuelve a abrir Sadoyo para terminar",
        relaunchBody: "El permiso está concedido. macOS lo aplica a Sadoyo solo cuando la aplicación se inicia, así que la tecla de dictado sigue inactiva hasta que la vuelvas a abrir.",
        openSettings: "Abrir Ajustes",
        relaunch: "Salir y volver a abrir",
        later: "Más tarde"
    )
    static let sk = TalkifyPermissionStrings(
        accessibilityTitle: "Diktovanie potrebuje Zjednotený prístup",
        accessibilityBody: "Zapnite Sadoyo v Nastaveniach Systému → Súkromie a zabezpečenie → Zjednotený prístup, aby diktovanie mohlo vpisovať vaše slová do aplikácie, v ktorej píšete.\n\nmacOS to uplatňuje až pri spustení Sadoya — po udelení povolenia aplikáciu znovu otvorte.",
        relaunchTitle: "Dokončite znovu otvorením Sadoya",
        relaunchBody: "Povolenie je udelené. macOS ho uplatňuje voči Sadoyu až pri spustení aplikácie, preto klávesa diktovania zostáva nečinná, ký ju znovu neotvoríte.",
        openSettings: "Otvoriť Nastavenia",
        relaunch: "Ukončiť a znovu otvoriť",
        later: "Neskôr"
    )
    static let de = TalkifyPermissionStrings(
        accessibilityTitle: "Diktat benötigt Bedienungshilfen",
        accessibilityBody: "Aktiviere Sadoyo in Systemeinstellungen → Datenschutz & Sicherheit → Bedienungshilfen, damit das Diktat deine Worte in die App schreiben kann, in der du gerade schreibst.\n\nmacOS wendet dies nur beim Start von Sadoyo an — öffne die App nach der Genehmigung erneut.",
        relaunchTitle: "Sadoyo neu öffnen, um fertig zu werden",
        relaunchBody: "Die Genehmigung ist erteilt. macOS wendet sie auf Sadoyo nur beim App-Start an, daher bleibt die Diktattaste inaktiv, bis du die App neu öffnest.",
        openSettings: "Einstellungen öffnen",
        relaunch: "Beenden und neu öffnen",
        later: "Später"
    )
    static let fr = TalkifyPermissionStrings(
        accessibilityTitle: "La dictée a besoin d'Accessibilité",
        accessibilityBody: "Activez Sadoyo dans Réglages Système → Confidentialité et sécurité → Accessibilité pour que la dictée puisse écrire vos mots dans l'app où vous tapez.\n\nmacOS n'applique cela qu'au démarrage de Sadoyo : rouvrez-le après avoir accordé l'autorisation.",
        relaunchTitle: "Rouvrez Sadoyo pour terminer",
        relaunchBody: "L'autorisation est accordée. macOS l'applique à Sadoyo uniquement au démarrage de l'app ; la touche de dictée reste donc inactive jusqu'à sa réouverture.",
        openSettings: "Ouvrir Réglages",
        relaunch: "Quitter et rouvrir",
        later: "Plus tard"
    )
    static let it = TalkifyPermissionStrings(
        accessibilityTitle: "La dettatura richiede Accessibilità",
        accessibilityBody: "Attiva Sadoyo in Impostazioni di Sistema → Privacy e sicurezza → Accessibilità, così la dettatura può scrivere le tue parole nell'app in cui stai scrivendo.\n\nmacOS applica la modifica solo all'avvio di Sadoyo: riapri l'app dopo aver concesso il permesso.",
        relaunchTitle: "Riapri Sadoyo per completare",
        relaunchBody: "Il permesso è concesso. macOS lo applica a Sadoyo solo all'avvio dell'app, quindi il tasto della dettatura resta inattivo finché non la riapri.",
        openSettings: "Apri Impostazioni",
        relaunch: "Esci e riapri",
        later: "Più tardi"
    )
    static let ja = TalkifyPermissionStrings(
        accessibilityTitle: "口述にはアクセシビリティが必要です",
        accessibilityBody: "システム設定 → プライバシーとセキュリティ → アクセシビリティ で Sadoyo を有効にしてください。口述は、入力中のアプリに文字を入力できるようになります。\n\nmacOS はこれを Sadoyo の起動時にのみ適用するため、許可後に再起動してください。",
        relaunchTitle: "Sadoyo を再開いて完了させる",
        relaunchBody: "許可は与えられています。macOS はアプリの起動時にのみ Sadoyo に適用するため、再開くまで口述キーは無効です。",
        openSettings: "設定を開く",
        relaunch: "終了して再開く",
        later: "後で"
    )
    static let ko = TalkifyPermissionStrings(
        accessibilityTitle: "받아쓰기에 접근성 권한이 필요합니다",
        accessibilityBody: "시스템 설정 → 개인정보 및 보호 → 접근성 에서 Sadoyo를 활성화하면 받아쓰기가 당신이 입력 중인 앱에 말을 입력할 수 있습니다.\n\nmacOS는 Sadoyo가 시작할 때만 이 설정을 적용하므로, 권한을 허용한 뒤 앱을 다시 열어 주세요.",
        relaunchTitle: "마무리하려면 Sadoyo를 다시 여세요",
        relaunchBody: "권한이 허용되었습니다. macOS는 앱이 시작할 때만 Sadoyo에 이 권한을 적용하므로, 다시 열기 전까지 받아쓰기 키는 작동하지 않습니다.",
        openSettings: "설정 열기",
        relaunch: "종료 뒤 다시 열기",
        later: "나중에"
    )
    static let zhHans = TalkifyPermissionStrings(
        accessibilityTitle: "听写需要辅助功能权限",
        accessibilityBody: "请在系统设置 → 隐私与安全性 → 辅助功能 中开启 Sadoyo，这样听写才能把你说的话输入你正在输入的应用。\n\nmacOS 只在 Sadoyo 启动时应用这项设置，授权后请重新打开它。",
        relaunchTitle: "重新打开 Sadoyo 以完成",
        relaunchBody: "权限已授予。macOS 只在应用启动时把权限应用于 Sadoyo，所以重新打开之前听写键仍然无效。",
        openSettings: "打开设置",
        relaunch: "退出并重新打开",
        later: "稍后"
    )
    static let zhTW = TalkifyPermissionStrings(
        accessibilityTitle: "聽寫需要輔助功能權限",
        accessibilityBody: "請在系統設定 → 隱私與安全性 → 輔助功能 中啟用 Sadoyo，這樣聽寫才能把你說的話輸入你正在輸入的應用。\n\nmacOS 只在 Sadoyo 啟動時套用這項設定，授權後請重新開啟。",
        relaunchTitle: "重新開啟 Sadoyo 以完成",
        relaunchBody: "權限已授予。macOS 只在應用啟動時把權限套用到 Sadoyo，所以重新開啟之前聽寫鍵仍然無效。",
        openSettings: "開啟設定",
        relaunch: "退出並重新開啟",
        later: "稍後"
    )
    static let zhHK = TalkifyPermissionStrings(
        accessibilityTitle: "聽寫要用到輔助功能權限",
        accessibilityBody: "請喺系統設定 → 私隱與安全性 → 輔助功能 入面啟用 Sadoyo，咁樣聽寫先可以將你講嘅字輸入你正在輸入嘅應用。\n\nmacOS 只係喺 Sadoyo 啟動嘅時候先會套用，授權之後請重新開啟。",
        relaunchTitle: "重新開啟 Sadoyo 先搞得完",
        relaunchBody: "權限已經給咗。macOS 只係喺應用啟動嘅時候先會將權限套用喺 Sadoyo，所以未重新開啟之前，聽寫鍵盤一直冇用。",
        openSettings: "開啟設定",
        relaunch: "退出並重新開啟",
        later: "陣間話"
    )
    static let uk = TalkifyPermissionStrings(
        accessibilityTitle: "Диктуванню потрібен Універсальний доступ",
        accessibilityBody: "Увімкніть Sadoyo в Налаштуваннях Системи → Приватність і безпека → Універсальний доступ, щоб диктування могло вставляти слова у застосунок, де ви друкуєте.\n\nmacOS застосовує це лише під час запуску Sadoyo — перезапустіть його після надання дозволу.",
        relaunchTitle: "Перезапустіть Sadoyo",
        relaunchBody: "Дозвіл надано. macOS застосовує його до Sadoyo лише під час запуску, тому клавіша диктування не працює до перезапуску.",
        openSettings: "Відкрити Налаштування",
        relaunch: "Вийти і знову запустити",
        later: "Пізніше"
    )
}
