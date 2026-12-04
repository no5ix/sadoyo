// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// Copy for the "maximize on launch" section of the Window Management page.
struct AppAutoMaximizeStrings {
    let sectionTitle: String
    let enable: String
    let listTitle: String
    let addButton: String
    let removeButton: String
    let caption: String
}

extension FeatureStrings {
    static func appAutoMaximize(_ language: AppLanguage) -> AppAutoMaximizeStrings {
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

extension AppAutoMaximizeStrings {
    static let enUS = AppAutoMaximizeStrings(sectionTitle: "Maximize on launch", enable: "Maximize a window when these apps launch", listTitle: "Maximize in these apps", addButton: "Add an app…", removeButton: "Remove", caption: "The app's first window is placed by the same Maximize shortcut uses, shortly after the app appears. Only a real document window is placed, never a dialog, a panel, a minimized window or a full screen window, and only the app in front is touched. Needs Accessibility permission.")
    static let ptBR = AppAutoMaximizeStrings(sectionTitle: "Maximizar ao abrir", enable: "Maximizar uma janela quando estes apps abrirem", listTitle: "Maximizar nestes apps", addButton: "Adicionar app…", removeButton: "Remover", caption: "A primeira janela do app é posicionada pelo mesmo atalho de Maximizar, pouco depois de o app aparecer. Só uma janela de documento de verdade é posicionada, nunca um diálogo, um painel, uma janela minimizada ou uma janela em tela cheia, e só o app à frente é tocado. Requer a permissão de Acessibilidade.")
    static let tr = AppAutoMaximizeStrings(sectionTitle: "Açılışta büyüt", enable: "Bu uygulamalar açılınca bir pencereyi büyüt", listTitle: "Bu uygulamalarda büyüt", addButton: "Uygulama ekle…", removeButton: "Kaldır", caption: "Uygulamanın ilk penceresi, uygulama göründükten kısa süre sonra Büyüt kısayolunun verdiği yere yerleşir. Yalnızca gerçek bir belge penceresi yerleşir; iletişim kutusu, panel, küçültülmüş pencere ve tam ekran pencere yerleşmez, yalnızca öndeki uygulamaya dokunulur. Erişilebilirlik izni gerektirir.")
    static let ru = AppAutoMaximizeStrings(sectionTitle: "Разворачивать при запуске", enable: "Разворачивать окно при запуске этих приложений", listTitle: "Разворачивать в этих приложениях", addButton: "Добавить приложение…", removeButton: "Удалить", caption: "Первое окно приложения получает то же положение, что и сочетание «Развернуть», вскоре после появления приложения. Разворачивается только настоящее окно документа, но не диалог, панель, свернутое или полноэкранное окно, и только то приложение, что на переднем плане. Требуется разрешение на специальные возможности.")
    static let es = AppAutoMaximizeStrings(sectionTitle: "Maximizar al abrir", enable: "Maximizar una ventana cuando estas apps se abran", listTitle: "Maximizar en estas apps", addButton: "Añadir app…", removeButton: "Quitar", caption: "La primera ventana de la app recibe el mismo sitio que da el atajo de Maximizar, poco después de que la app aparezca. Solo se maximiza una ventana de documento real, nunca un diálogo, un panel, una ventana minimizada o una ventana a pantalla completa, y solo se toca la app que está delante. Necesita permiso de accesibilidad.")
    static let sk = AppAutoMaximizeStrings(sectionTitle: "Maximalizovať pri spustení", enable: "Maximalizovať okno pri spustení týchto aplikácií", listTitle: "Maximalizovať v týchto aplikáciách", addButton: "Pridať aplikáciu…", removeButton: "Odobrať", caption: "Prvé okno aplikácie dostane to isté miesto, ktoré dáva skratka Maximalizovať, krátko po tom, čo sa aplikácia objaví. Upraví sa len skutočné okno dokumentu, nikdy nie dialóg, panel, minimalizované okno ani okno na celú obrazovku, a len aplikácia v popredí. Vyžaduje povolenie Zjednodochenej pristupnosti.")
    static let de = AppAutoMaximizeStrings(sectionTitle: "Beim Start maximieren", enable: "Ein Fenster maximieren, wenn diese Apps starten", listTitle: "In diesen Apps maximieren", addButton: "App hinzufügen…", removeButton: "Entfernen", caption: "Das erste Fenster der App bekommt denselben Platz, den auch der Maximize-Kurzbefehl setzt, kurz nachdem die App erschienen ist. Nur ein echtes Dokumentfenster wird gesetzt, nie ein Dialog, ein Panel, ein minimiertes oder ein Vollbildfenster, und nur die App im Vordergrund wird angefasst. Erfordert Bedienungshilfen.")
    static let fr = AppAutoMaximizeStrings(sectionTitle: "Maximiser au lancement", enable: "Maximiser une fenêtre au lancement de ces apps", listTitle: "Maximiser dans ces apps", addButton: "Ajouter une app…", removeButton: "Retirer", caption: "La première fenêtre de l'app reçoit le même emplacement que le raccourci Maximiser, peu après l'apparition de l'app. Seule une vraie fenêtre de document est posée, jamais une boîte de dialogue, un panneau, une fenêtre réduite ou une fenêtre en plein écran, et seule l'app au premier plan est touchée. Nécessite l'accessibilité.")
    static let it = AppAutoMaximizeStrings(sectionTitle: "Massimizza all'avvio", enable: "Massimizza una finestra all'avvio di queste app", listTitle: "Massimizza in queste app", addButton: "Aggiungi app…", removeButton: "Rimuovi", caption: "La prima finestra dell'app riceve la stessa posizione del collegamento di massimizzazione, poco dopo la comparsa dell'app. Viene posizionata solo una vera finestra di documento, mai una finestra di dialogo, un pannello, una finestra ridotta a icona o una finestra a schermo intero, e solo l'app in primo piano viene toccata. Richiede l'accessibilità.")
    static let ja = AppAutoMaximizeStrings(sectionTitle: "起動時に最大化", enable: "これらのアプリが起動したらウインドウを最大化する", listTitle: "これらのアプリで最大化", addButton: "アプリを追加…", removeButton: "削除", caption: "アプリの最初のウインドウは、アプリが現れてすぐに、最大化ショートカットと同じ位置に置かれます。置かれるのは本物の文書ウインドウだけ。ダイアログ、パネル、最小化したウインドウ、全画面のウインドウには決して行わず、前面にあるアプリだけを対象にします。アクセシビリティの許可が必要です。")
    static let ko = AppAutoMaximizeStrings(sectionTitle: "실행 시 maximize", enable: "이 앱을 열 때 창 maximize 하기", listTitle: "이 앱에서 maximize", addButton: "앱 추가…", removeButton: "제거", caption: "앱의 첫 창은 앱이 나타난 직후, maximize 단축키와 같은 자리로 갑니다. 실제 문서 창만 옮깁니다. 대화상자, 패널, minimize 된 창, 전체 화면 창은 건드리지 않으며, 앞에 있는 앱만 대상으로 합니다. 손쉬운 사용 권한이 필요합니다.")
    static let uk = AppAutoMaximizeStrings(sectionTitle: "Розгортати під час запуску", enable: "Розгортати вікно під час запуску цих застосунків", listTitle: "Розгортати в цих застосунках", addButton: "Додати застосунок…", removeButton: "Вилучити", caption: "Перше вікно застосунку отримує те саме положення, що й комбінація «Розгорнути», незабаром після появи застосунку. Розгортається лише справжнє вікно документа, але не діалог, панель, згорнуте чи повноекранне вікно, і лише той застосунок, що на передньому плані. Потрібен дозвіл на спеціальні можливості.")
    static let zhHans = AppAutoMaximizeStrings(sectionTitle: "启动时最大化", enable: "这些 App 启动时最大化一个窗口", listTitle: "在这些 App 中最大化", addButton: "添加 App…", removeButton: "移除", caption: "App 的第一个窗口会在它出现后不久，被放到最大化快捷键所给的位置。只处理真正的文档窗口，绝不处理对话框、面板、已最小化的窗口和全屏窗口，也只动当前前台的 App。需要辅助功能权限。")
    static let zhTW = AppAutoMaximizeStrings(sectionTitle: "啟動時最大化", enable: "這些 App 啟動時最大化一個視窗", listTitle: "在這些 App 中最大化", addButton: "加入 App…", removeButton: "移除", caption: "App 的第一個視窗會在它出現後不久，被放到最大化快捷鍵所給的位置。只處理真正的文件視窗，絕不處理對話方塊、面板、已最小化的視窗與全螢幕視窗，也只動目前前景的 App。需要輔助使用權限。")
    static let zhHK = AppAutoMaximizeStrings(sectionTitle: "啟動時最大化", enable: "呢啲 App 啟動時最大化一個視窗", listTitle: "喺呢啲 App 中最大化", addButton: "加入 App…", removeButton: "移除", caption: "App 嘅第一個視窗會喺佢出現後唔耐，被放到最大化快捷鍵所畀嘅位置。只處理真正嘅文件視窗，絕不處理對話框、面板、已最小化嘅視窗同全螢幕視窗，都只動目前前景嘅 App。需要輔助使用權限。")
}
