// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// Copy for the floating text-selection toolbar and its settings.
struct SelectionToolbarStrings {
    let section: String
    let enable: String
    let footer: String
    let showActions: String
    let copy: String
    let cut: String
    let openLink: String
    let closeResult: String
    let copyResult: String
    let aiEndpoint: String
    let aiModel: String
    let aiAPIKey: String
    let aiFooter: String
    let accessibilityPrompt: String
}

extension FeatureStrings {
    static func selectionToolbar(_ language: AppLanguage) -> SelectionToolbarStrings {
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

extension SelectionToolbarStrings {
    static let enUS = SelectionToolbarStrings(
        section: "Selection Toolbar",
        enable: "Show a toolbar after selecting text",
        footer: "Drag to select text and a small bar appears beside the pointer with Copy, Cut, Open Link, web search and AI actions. It never touches your clipboard until you press a button, and it puts your clipboard back afterwards. Needs Accessibility permission.",
        showActions: "Show selection actions",
        copy: "Copy",
        cut: "Cut",
        openLink: "Open Link",
        closeResult: "Close",
        copyResult: "Copy result",
        aiEndpoint: "AI endpoint",
        aiModel: "AI model",
        aiAPIKey: "AI API key",
        aiFooter: "The AI actions send the selection to an OpenAI-compatible chat completions endpoint. The default is a local server; a key is only needed by providers that require one.",
        accessibilityPrompt: "The Selection Toolbar needs Accessibility permission to watch for selection drags."
    )

    static let ptBR = SelectionToolbarStrings(
        section: "Barra de Seleção",
        enable: "Mostrar uma barra após selecionar texto",
        footer: "Arraste para selecionar texto e uma pequena barra aparece ao lado do ponteiro com Copiar, Recortar, Abrir link, busca na web e ações de IA. Ela nunca toca sua área de transferência até você pressionar um botão, e a devolve depois. Requer a permissão de Acessibilidade.",
        showActions: "Mostrar ações de seleção",
        copy: "Copiar",
        cut: "Recortar",
        openLink: "Abrir link",
        closeResult: "Fechar",
        copyResult: "Copiar resultado",
        aiEndpoint: "Endpoint de IA",
        aiModel: "Modelo de IA",
        aiAPIKey: "Chave de API de IA",
        aiFooter: "As ações de IA enviam a seleção para um endpoint de chat completions compatível com OpenAI. O padrão é um servidor local; uma chave só é necessária para provedores que a exigem.",
        accessibilityPrompt: "A Barra de Seleção precisa da permissão de Acessibilidade para observar arrastos de seleção."
    )

    static let tr = SelectionToolbarStrings(
        section: "Seçim Araç Çubuğu",
        enable: "Metin seçtikten sonra bir araç çubuğu göster",
        footer: "Metni seçmek için sürükleyin ve imlecin yanında kopyala, kes, bağlantı aç, web araması ve yapay zeka eylemleri olan küçük bir çubuk belirir. Bir düğmeye basana dek panonuza hiç dokunmaz ve sonra geri koyar. Erişilebilirlik izni gerektirir.",
        showActions: "Seçim eylemlerini göster",
        copy: "Kopyala",
        cut: "Kes",
        openLink: "Bağlantı aç",
        closeResult: "Kapat",
        copyResult: "Sonucu kopyala",
        aiEndpoint: "Yapay zeka uç noktası",
        aiModel: "Yapay zeka modeli",
        aiAPIKey: "Yapay zeka API anahtarı",
        aiFooter: "Yapay zeka eylemleri seçimi OpenAI uyumlu bir sohbet tamamlama uç noktasına gönderir. Varsayılan yerel bir sunucudur; anahtar yalnızca isteyen sağlayıcılar için gereklidir.",
        accessibilityPrompt: "Seçim Araç Çubuğu, seçim sürüklemelerini izlemek için Erişilebilirlik izni ister."
    )

    static let ru = SelectionToolbarStrings(
        section: "Панель выделения",
        enable: "Показывать панель после выделения текста",
        footer: "Перетащите, чтобы выделить текст, и рядом с курсором появится небольшая панель с копированием, вырезанием, открытием ссылки, поиском в сети и действиями ИИ. Она не трогает буфер обмена, пока вы не нажмёте кнопку, и затем возвращает его. Требуется разрешение на специальные возможности.",
        showActions: "Показать действия с выделением",
        copy: "Копировать",
        cut: "Вырезать",
        openLink: "Открыть ссылку",
        closeResult: "Закрыть",
        copyResult: "Копировать результат",
        aiEndpoint: "Endpoint ИИ",
        aiModel: "Модель ИИ",
        aiAPIKey: "API-ключ ИИ",
        aiFooter: "Действия ИИ отправляют выделение в OpenAI-совместимый endpoint chat completions. По умолчанию это локальный сервер; ключ нужен только провайдерам, которые его требуют.",
        accessibilityPrompt: "Панели выделения нужно разрешение на специальные возможности, чтобы отслеживать перетаскивания выделения."
    )

    static let es = SelectionToolbarStrings(
        section: "Barra de selección",
        enable: "Mostrar una barra después de seleccionar texto",
        footer: "Arrastra para seleccionar texto y aparece una barra pequeña junto al puntero con Copiar, Cortar, Abrir enlace, búsqueda web y acciones de IA. Nunca toca tu portapapeles hasta que pulsas un botón, y lo devuelve después. Necesita permiso de accesibilidad.",
        showActions: "Mostrar acciones de selección",
        copy: "Copiar",
        cut: "Cortar",
        openLink: "Abrir enlace",
        closeResult: "Cerrar",
        copyResult: "Copiar resultado",
        aiEndpoint: "Punto de enlace de IA",
        aiModel: "Modelo de IA",
        aiAPIKey: "Clave de API de IA",
        aiFooter: "Las acciones de IA envían la selección a un punto de enlace de chat completions compatible con OpenAI. El predeterminado es un servidor local; solo se necesita clave para los proveedores que la exigen.",
        accessibilityPrompt: "La barra de selección necesita permiso de accesibilidad para observar arrastres de selección."
    )

    static let sk = SelectionToolbarStrings(
        section: "Panel výberu",
        enable: "Zobraziť panel po výbere textu",
        footer: "Ťahaním vyberte text a vedľa kurzora sa objaví malý panel s Kopírovať, Vyjať, Otvríť odkaz, vyhľadávaním na webe a akciami AI. Nedotkne sa vašej schránky, kým nestlačíte tlačidlo, a potom ju vráti. Vyžaduje povolenie Zjednoduchenej pristupnosti.",
        showActions: "Zobraziť akcie výberu",
        copy: "Kopírovať",
        cut: "Vyjať",
        openLink: "Otvoriť odkaz",
        closeResult: "Zavrieť",
        copyResult: "Kopírovať výsledok",
        aiEndpoint: "Conktor AI",
        aiModel: "Model AI",
        aiAPIKey: "API kľúč AI",
        aiFooter: "Akcie AI odosielajú výber na OpenAI-kompatibilný konktor chat completions. Predvolený je lokálny server; kľúč potrebujú len poskytovatelia, ktorí ho vyžadujú.",
        accessibilityPrompt: "Panel výberu potrebuje povolenie Zjednoduchenej pristupnosti na sledovanie ťahov výberu."
    )

    static let de = SelectionToolbarStrings(
        section: "Auswahl-Leiste",
        enable: "Leiste nach der Textauswahl zeigen",
        footer: "Ziehen Sie zum Auswählen von Text, und es erscheint eine kleine Leiste neben dem Zeiger mit Kopieren, Ausschneiden, Link öffnen, Websuche und KI-Aktionen. Sie berührt Ihre Zwischenablage erst, wenn Sie eine Taste drücken, und legt sie danach zurück. Erfordert Bedienungshilfen.",
        showActions: "Auswahlaktionen zeigen",
        copy: "Kopieren",
        cut: "Ausschneiden",
        openLink: "Link öffnen",
        closeResult: "Schließen",
        copyResult: "Ergebnis kopieren",
        aiEndpoint: "KI-Endpunkt",
        aiModel: "KI-Modell",
        aiAPIKey: "KI-API-Schlüssel",
        aiFooter: "Die KI-Aktionen senden die Auswahl an einen OpenAI-kompatiblen Chat-Completions-Endpunkt. Der Standard ist ein lokaler Server; ein Schlüssel wird nur von Anbietern benötigt, die ihn verlangen.",
        accessibilityPrompt: "Die Auswahl-Leiste braucht Bedienungshilfen, um Auswahl-Ziehungen zu beobachten."
    )

    static let fr = SelectionToolbarStrings(
        section: "Barre de sélection",
        enable: "Afficher une barre après la sélection de texte",
        footer: "Faites glisser pour sélectionner un texte et une petite barre apparaît près du pointeur avec Copier, Couper, Ouvrir le lien, la recherche web et les actions IA. Elle ne touche jamais votre presse-papiers tant que vous n’appuyez pas sur un bouton, et le rend ensuite. Nécessite l’accessibilité.",
        showActions: "Afficher les actions de sélection",
        copy: "Copier",
        cut: "Couper",
        openLink: "Ouvrir le lien",
        closeResult: "Fermer",
        copyResult: "Copier le résultat",
        aiEndpoint: "Point d’accès IA",
        aiModel: "Modèle IA",
        aiAPIKey: "Clé API IA",
        aiFooter: "Les actions IA envoient la sélection à un point d’accès de chat completions compatible OpenAI. Le défaut est un serveur local ; une clé n’est requise que par les fournisseurs qui l’exigent.",
        accessibilityPrompt: "La barre de sélection a besoin de l’accessibilité pour observer les glissements de sélection."
    )

    static let it = SelectionToolbarStrings(
        section: "Barra di selezione",
        enable: "Mostra una barra dopo la selezione del testo",
        footer: "Trascina per selezionare il testo e appare una piccola barra vicino al puntatore con Copia, Taglia, Apri link, ricerca web e azioni IA. Non tocca mai gli appunti finché non premi un pulsante, e li rimette dopo. Richiede l’accessibilità.",
        showActions: "Mostra azioni di selezione",
        copy: "Copia",
        cut: "Taglia",
        openLink: "Apri link",
        closeResult: "Chiudi",
        copyResult: "Copia risultato",
        aiEndpoint: "Punto di accesso IA",
        aiModel: "Modello IA",
        aiAPIKey: "Chiave API IA",
        aiFooter: "Le azioni IA inviano la selezione a un punto di accesso di chat completions compatibile con OpenAI. Il predefinito è un server locale; una chiave è necessaria solo ai provider che la richiedono.",
        accessibilityPrompt: "La barra di selezione ha bisogno dell’accessibilità per osservare i trascinamenti di selezione."
    )

    static let ja = SelectionToolbarStrings(
        section: "選択ツールバー",
        enable: "テキスト選択後にツールバーを表示",
        footer: "ドラッグしてテキストを選択すると、ポインタの近くにコピー、切り取り、リンクを開く、ウェブ検索、AIアクションを備えた小さなバーが現れます。ボタンを押すまでクリップボードに触れず、その後元に戻します。アクセシビリティの許可が必要です。",
        showActions: "選択アクションを表示",
        copy: "コピー",
        cut: "切り取り",
        openLink: "リンクを開く",
        closeResult: "閉じる",
        copyResult: "結果をコピー",
        aiEndpoint: "AIエンドポイント",
        aiModel: "AIモデル",
        aiAPIKey: "AI APIキー",
        aiFooter: "AIアクションは選択をOpenAI互換のチャット補完エンドポイントに送ります。既定はローカルサーバーで、キーが必要なプロバイダのみキーが必要です。",
        accessibilityPrompt: "選択ツールバーは選択ドラッグを見るためにアクセシビリティの許可を必要とします。"
    )

    static let ko = SelectionToolbarStrings(
        section: "선택 도구 모음",
        enable: "텍스트를 선택한 후 도구 모음 표시",
        footer: "드래그하여 텍스트를 선택하면 포인터 근처에 복사, 잘라내기, 링크 열기, 웹 검색, AI 작업이 있는 작은 막대가 나타납니다. 버튼을 누르기 전까지는 클립보드를 건드리지 않으며 그 후 다시 되돌립니다. 손쉬운 사용 권한이 필요합니다.",
        showActions: "선택 작업 표시",
        copy: "복사",
        cut: "잘라내기",
        openLink: "링크 열기",
        closeResult: "닫기",
        copyResult: "결과 복사",
        aiEndpoint: "AI 엔드포인트",
        aiModel: "AI 모델",
        aiAPIKey: "AI API 키",
        aiFooter: "AI 작업은 선택을 OpenAI 호환 채팅 completion 엔드포인트로 보냅니다. 기본값은 로컬 서버이며 키가 필요한 제공자에만 키가 필요합니다.",
        accessibilityPrompt: "선택 도구 모음은 선택 드래그를 보려면 손쉬운 사용 권한이 필요합니다."
    )

    static let uk = SelectionToolbarStrings(
        section: "Панель виділення",
        enable: "Показувати панель після виділення тексту",
        footer: "Перетягніть, щоб виділити текст, і поруч із курсором з’явиться невелика панель з копіюванням, вирізанням, відкриттям посилання, пошуком в інтернеті та діями ШІ. Вона не торкається буфера обміну, доки ви не натиснете кнопку, і потім повертає його. Потрібен дозвіл на спеціальні можливості.",
        showActions: "Показати дії з виділенням",
        copy: "Копіювати",
        cut: "Вирізати",
        openLink: "Відкрити посилання",
        closeResult: "Закрити",
        copyResult: "Копіювати результат",
        aiEndpoint: "Endpoint ШІ",
        aiModel: "Модель ШІ",
        aiAPIKey: "API-ключ ШІ",
        aiFooter: "Дії ШІ надсилають виділення на OpenAI-сумісний endpoint chat completions. За замовчуванням це локальний сервер; ключ потрібен лише провайдерам, які його вимагають.",
        accessibilityPrompt: "Панелі виділення потрібен дозвіл на спеціальні можливості, щоб відстежувати перетягування виділення."
    )

    static let zhHans = SelectionToolbarStrings(
        section: "选区工具栏",
        enable: "选中文本后显示工具栏",
        footer: "拖拽选中文本后，指针旁会出现一个小栏，包含复制、剪切、打开链接、网页搜索和 AI 操作。在你按下按钮之前它绝不会触碰剪贴板，之后会放回。需要辅助功能权限。",
        showActions: "显示选区操作",
        copy: "复制",
        cut: "剪切",
        openLink: "打开链接",
        closeResult: "关闭",
        copyResult: "复制结果",
        aiEndpoint: "AI 端点",
        aiModel: "AI 模型",
        aiAPIKey: "AI API 密钥",
        aiFooter: "AI 操作会把选区发送到兼容 OpenAI 的聊天补全端点。默认是本地服务器；只有需要密钥的服务商才需要密钥。",
        accessibilityPrompt: "选区工具栏需要辅助功能权限才能观察选区拖拽。"
    )

    static let zhTW = SelectionToolbarStrings(
        section: "選區工具列",
        enable: "選取文字後顯示工具列",
        footer: "拖曳選取文字後，指標旁會出現一個小列，包含複製、剪下、開啟連結、網頁搜尋和 AI 操作。在你按下按鈕之前它絕不會触碰剪貼簿，之後會放回。需要輔助使用權限。",
        showActions: "顯示選區操作",
        copy: "複製",
        cut: "剪下",
        openLink: "開啟連結",
        closeResult: "關閉",
        copyResult: "複製結果",
        aiEndpoint: "AI 端點",
        aiModel: "AI 模型",
        aiAPIKey: "AI API 金鑰",
        aiFooter: "AI 操作會把選區發送到相容 OpenAI 的聊天補全端點。預設是本地伺服器；只有需要金鑰的服務商才需要金鑰。",
        accessibilityPrompt: "選區工具列需要輔助使用權限才能觀察選區拖曳。"
    )

    static let zhHK = SelectionToolbarStrings(
        section: "選區工具列",
        enable: "揀選文字後顯示工具列",
        footer: "拖曳揀選文字後，指標旁邊會出現一個小列，包含複製、剪下、開啟連結、網頁搜尋同 AI 操作。喺你撳按鈕之前佢絕對不會觸碰剪貼簿，之後會還原。需要輔助使用權限。",
        showActions: "顯示選區操作",
        copy: "複製",
        cut: "剪下",
        openLink: "開啟連結",
        closeResult: "關閉",
        copyResult: "複製結果",
        aiEndpoint: "AI 端點",
        aiModel: "AI 模型",
        aiAPIKey: "AI API 金鑰",
        aiFooter: "AI 操作會將選區發送到兼容 OpenAI 嘅聊天補全端點。預設係本地伺服器；只有需要金鑰嘅服務商先需要金鑰。",
        accessibilityPrompt: "選區工具列需要輔助使用權限先可以觀察選區拖曳。"
    )
}
