// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// Copy for X Clipboard History, the clipboard history that lives beside, and
/// entirely separate from, the one this app already ships.
struct XClipboardHistoryStrings {
    let section: String
    let enable: String
    let footer: String
    let hotkeyCaption: String
    let searchPlaceholder: String
    let filterAll: String
    let filterText: String
    let filterImage: String
    let pinnedOnly: String
    let allDays: String
    let today: String
    let empty: String
    let select: String
    let top: String
    let pinned: String
    let copy: String
    let paste: String
    let pin: String
    let unpin: String
    let removeTop: String
    let markTop: String
    let copyPath: String
    let preview: String
    let delete: String
    let pasteSelected: String
    let clearSelection: String
    let clearAll: String
    let itemsLabel: String
    let selectedLabel: String
    let imagePreview: String
    let textPreview: String
    let close: String
}

extension FeatureStrings {
    static func xClipboardHistory(_ language: AppLanguage) -> XClipboardHistoryStrings {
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

extension XClipboardHistoryStrings {
    static let enUS = XClipboardHistoryStrings(
        section: "X Clipboard History",
        enable: "Enable X Clipboard History",
        footer: "Keeps its own history of copied text and images for a week, beside the clipboard history this app already ships. It never touches that one. Concealed content from password managers is never recorded.",
        hotkeyCaption: "Open with the shortcut, then search, filter by day or kind, pin and promote entries, and paste one item or a whole selection back.",
        searchPlaceholder: "Search history",
        filterAll: "All",
        filterText: "Text",
        filterImage: "Images",
        pinnedOnly: "Pinned",
        allDays: "All days",
        today: "Today",
        empty: "Nothing copied yet",
        select: "Select",
        top: "At the top",
        pinned: "Pinned",
        copy: "Copy",
        paste: "Paste",
        pin: "Pin",
        unpin: "Unpin",
        removeTop: "Remove from top",
        markTop: "Move to top",
        copyPath: "Copy file path",
        preview: "Preview",
        delete: "Delete",
        pasteSelected: "Paste selected",
        clearSelection: "Clear selection",
        clearAll: "Clear all",
        itemsLabel: "items",
        selectedLabel: "selected",
        imagePreview: "Image",
        textPreview: "Text",
        close: "Close"
    )

    static let ptBR = XClipboardHistoryStrings(
        section: "Histórico da área de transferência X",
        enable: "Ativar o histórico da área de transferência X",
        footer: "Mantém seu próprio histórico de textos e imagens copiados por uma semana, ao lado do histórico da área de transferência que este app já oferece. Ele nunca toca naquele. Conteúdo oculto de gerenciadores de senhas nunca é registrado.",
        hotkeyCaption: "Abra com o atalho, depois pesquise, filtre por dia ou tipo, fixe e promova itens e cole um item ou uma seleção inteira de volta.",
        searchPlaceholder: "Pesquisar no histórico",
        filterAll: "Tudo",
        filterText: "Texto",
        filterImage: "Imagens",
        pinnedOnly: "Fixados",
        allDays: "Todos os dias",
        today: "Hoje",
        empty: "Nada copiado ainda",
        select: "Selecionar",
        top: "No topo",
        pinned: "Fixado",
        copy: "Copiar",
        paste: "Colar",
        pin: "Fixar",
        unpin: "Desafixar",
        removeTop: "Remover do topo",
        markTop: "Mover para o topo",
        copyPath: "Copiar caminho do arquivo",
        preview: "Visualizar",
        delete: "Excluir",
        pasteSelected: "Colar seleção",
        clearSelection: "Limpar seleção",
        clearAll: "Limpar tudo",
        itemsLabel: "itens",
        selectedLabel: "selecionados",
        imagePreview: "Imagem",
        textPreview: "Texto",
        close: "Fechar"
    )

    static let tr = XClipboardHistoryStrings(
        section: "X Pano Klavye Geçmişi",
        enable: "X Pano Klavye Geçmişini etkinleştir",
        footer: "Bu uygulamanın zaten sunduğu pano geçmişinin yanında, kopyalanan metin ve görsellerin bir haftalık kendi geçmişini tutar. Ona asla dokunmaz. Parola yöneticilerinden gelen gizli içerik asla kaydedilmez.",
        hotkeyCaption: "Kısayolla açın, ardından arayın, güne veya türe göre süzün, öğeleri sabitleyin ve yükseltin, tek bir öğeyi veya tüm seçimi geri yapıştırın.",
        searchPlaceholder: "Geçmişte ara",
        filterAll: "Tümü",
        filterText: "Metin",
        filterImage: "Görseller",
        pinnedOnly: "Sabitlenenler",
        allDays: "Tüm günler",
        today: "Bugün",
        empty: "Henüz bir şey kopyalanmadı",
        select: "Seç",
        top: "En üstte",
        pinned: "Sabitlendi",
        copy: "Kopyala",
        paste: "Yapıştır",
        pin: "Sabitle",
        unpin: "Sabitlemeyi kaldır",
        removeTop: "Üstten kaldır",
        markTop: "Üste taşı",
        copyPath: "Dosya yolunu kopyala",
        preview: "Önizle",
        delete: "Sil",
        pasteSelected: "Seçimi yapıştır",
        clearSelection: "Seçimi temizle",
        clearAll: "Tümünü temizle",
        itemsLabel: "öğe",
        selectedLabel: "seçildi",
        imagePreview: "Görsel",
        textPreview: "Metin",
        close: "Kapat"
    )

    static let ru = XClipboardHistoryStrings(
        section: "X Clipboard History",
        enable: "Включить X Clipboard History",
        footer: "Ведёт собственную историю скопированного текста и изображений за неделю, рядом с историей буфера обмена, которая уже есть в этом приложении. Она её никогда не касается. Скрытое содержимое менеджеров паролей никогда не записывается.",
        hotkeyCaption: "Откройте сочетанием клавиш, затем ищите, фильтруйте по дню или типу, закрепляйте и продвигайте записи и вставляйте один элемент или всю выборку обратно.",
        searchPlaceholder: "Искать в истории",
        filterAll: "Все",
        filterText: "Текст",
        filterImage: "Изображения",
        pinnedOnly: "Закреплённые",
        allDays: "Все дни",
        today: "Сегодня",
        empty: "Пока ничего не скопировано",
        select: "Выбрать",
        top: "Наверху",
        pinned: "Закреплено",
        copy: "Копировать",
        paste: "Вставить",
        pin: "Закрепить",
        unpin: "Открепить",
        removeTop: "Убрать с вершины",
        markTop: "Переместить наверх",
        copyPath: "Копировать путь к файлу",
        preview: "Просмотр",
        delete: "Удалить",
        pasteSelected: "Вставить выбранное",
        clearSelection: "Очистить выбор",
        clearAll: "Очистить всё",
        itemsLabel: "элементов",
        selectedLabel: "выбрано",
        imagePreview: "Изображение",
        textPreview: "Текст",
        close: "Закрыть"
    )

    static let es = XClipboardHistoryStrings(
        section: "Historial del portapapeles X",
        enable: "Activar el historial del portapapeles X",
        footer: "Mantiene su propio historial de textos e imágenes copiados durante una semana, junto al historial del portapapeles que esta app ya ofrece. Nunca toca ese. El contenido oculto de los gestores de contraseñas nunca se registra.",
        hotkeyCaption: "Ábrelo con el atajo, luego busca, filtra por día o tipo, fija y promote elementos, y pega un elemento o toda una selección de vuelta.",
        searchPlaceholder: "Buscar en el historial",
        filterAll: "Todo",
        filterText: "Texto",
        filterImage: "Imágenes",
        pinnedOnly: "Fijados",
        allDays: "Todos los días",
        today: "Hoy",
        empty: "Todavía no se ha copiado nada",
        select: "Seleccionar",
        top: "Arriba",
        pinned: "Fijado",
        copy: "Copiar",
        paste: "Pegar",
        pin: "Fijar",
        unpin: "Desfijar",
        removeTop: "Quitar de arriba",
        markTop: "Mover arriba",
        copyPath: "Copiar ruta del archivo",
        preview: "Vista previa",
        delete: "Eliminar",
        pasteSelected: "Pegar selección",
        clearSelection: "Limpiar selección",
        clearAll: "Limpiar todo",
        itemsLabel: "elementos",
        selectedLabel: "seleccionados",
        imagePreview: "Imagen",
        textPreview: "Texto",
        close: "Cerrar"
    )

    static let sk = XClipboardHistoryStrings(
        section: "Dejiny schránky X",
        enable: "Zapnúť Dejiny schránky X",
        footer: "Udržiava vlastnú dejiny kopírovaného textu a obrázkov týždeň, popri dejinách schránky, ktoré má táto appka už. Nikdy sa ich nedotkne. Skrytý obsah Manažérov hesiel sa nikdy nezaznamenáva.",
        hotkeyCaption: "Otvorte skratkou, potom hľadajte, filtrujte podľa dňa alebo typu, pripínajte a zvyšujte položky a vložte jednu položku alebo celý výber späť.",
        searchPlaceholder: "Hľadať v dejinách",
        filterAll: "Všetko",
        filterText: "Text",
        filterImage: "Obrázky",
        pinnedOnly: "Pripnuté",
        allDays: "Všetky dni",
        today: "Dnes",
        empty: "Zatiaľ nebolo nič kopírované",
        select: "Vybrať",
        top: "Nahore",
        pinned: "Pripnuté",
        copy: "Kopírovať",
        paste: "Vložiť",
        pin: "Pripnúť",
        unpin: "Odpojiť",
        removeTop: "Odstrániť z vrchu",
        markTop: "Presunúť nahor",
        copyPath: "Kopírovať cestu k súboru",
        preview: "Náhľad",
        delete: "Odstrániť",
        pasteSelected: "Vložiť výber",
        clearSelection: "Vymazať výber",
        clearAll: "Vymazať všetko",
        itemsLabel: "položiek",
        selectedLabel: "vybraných",
        imagePreview: "Obrázok",
        textPreview: "Text",
        close: "Zavrieť"
    )

    static let de = XClipboardHistoryStrings(
        section: "X-Zwischenablage-Verlauf",
        enable: "X-Zwischenablage-Verlauf aktivieren",
        footer: "Führt eine eigene Woche über kopierten Text und Bilder, neben dem Zwischenablage-Verlauf, den diese App schon bietet. Berührt ihn nie. Verborgene Inhalte aus Passwort-Manager werden nie aufgezeichnet.",
        hotkeyCaption: "Öffnen Sie es mit dem Kürzel, suchen Sie dann, filtern Sie nach Tag oder Art, heften Sie Einträge an und schieben Sie sie nach oben, und fügen Sie ein Element oder eine ganze Auswahl wieder ein.",
        searchPlaceholder: "Verlauf durchsuchen",
        filterAll: "Alle",
        filterText: "Text",
        filterImage: "Bilder",
        pinnedOnly: "Angeheftet",
        allDays: "Alle Tage",
        today: "Heute",
        empty: "Noch nichts kopiert",
        select: "Auswählen",
        top: "Oben",
        pinned: "Angeheftet",
        copy: "Kopieren",
        paste: "Einfügen",
        pin: "Anheften",
        unpin: "Lösen",
        removeTop: "Von oben entfernen",
        markTop: "Nach oben",
        copyPath: "Dateipfad kopieren",
        preview: "Vorschau",
        delete: "Löschen",
        pasteSelected: "Auswahl einfügen",
        clearSelection: "Auswahl aufheben",
        clearAll: "Alle löschen",
        itemsLabel: "Elemente",
        selectedLabel: "ausgewählt",
        imagePreview: "Bild",
        textPreview: "Text",
        close: "Schließen"
    )

    static let fr = XClipboardHistoryStrings(
        section: "Historique du presse-papiers X",
        enable: "Activer l’historique du presse-papiers X",
        footer: "Tient son propre historique des textes et images copiés pendant une semaine, à côté de l’historique du presse-papiers que cette app offre déjà. Il ne le touche jamais. Le contenu masqué des gestionnaires de mots de passe n’est jamais enregistré.",
        hotkeyCaption: "Ouvrez-le avec le raccourci, puis cherchez, filtrez par jour ou par type, épinglez et promotez des entrées, et collez un élément ou toute une sélection.",
        searchPlaceholder: "Rechercher dans l’historique",
        filterAll: "Tout",
        filterText: "Texte",
        filterImage: "Images",
        pinnedOnly: "Épinglés",
        allDays: "Tous les jours",
        today: "Aujourd’hui",
        empty: "Rien de copié pour l’instant",
        select: "Sélectionner",
        top: "En haut",
        pinned: "Épinglé",
        copy: "Copier",
        paste: "Coller",
        pin: "Épingler",
        unpin: "Détacher",
        removeTop: "Retirer du haut",
        markTop: "Remonter",
        copyPath: "Copier le chemin du fichier",
        preview: "Aperçu",
        delete: "Supprimer",
        pasteSelected: "Coller la sélection",
        clearSelection: "Effacer la sélection",
        clearAll: "Tout effacer",
        itemsLabel: "éléments",
        selectedLabel: "sélectionnés",
        imagePreview: "Image",
        textPreview: "Texte",
        close: "Fermer"
    )

    static let it = XClipboardHistoryStrings(
        section: "Cronologia appunti X",
        enable: "Attiva la cronologia appunti X",
        footer: "Mantiene una propria cronologia di testi e immagini copiati per una settimana, accanto alla cronologia appunti che questa app già offre. Non la tocca mai. Il contenuto nascosto dei gestori di password non viene mai registrato.",
        hotkeyCaption: "Aprilo con la scorciatoia, poi cerca, filtra per giorno o tipo, fissa e promuovi voci e incolla un elemento o tutta una selezione di nuovo.",
        searchPlaceholder: "Cerca nella cronologia",
        filterAll: "Tutto",
        filterText: "Testo",
        filterImage: "Immagini",
        pinnedOnly: "Fissati",
        allDays: "Tutti i giorni",
        today: "Oggi",
        empty: "Non è stato ancora copiato nulla",
        select: "Seleziona",
        top: "In cima",
        pinned: "Fissato",
        copy: "Copia",
        paste: "Incolla",
        pin: "Fissa",
        unpin: "Rimuovi fix",
        removeTop: "Rimuovi dalla cima",
        markTop: "Sposta in cima",
        copyPath: "Copia percorso file",
        preview: "Anteprima",
        delete: "Elimina",
        pasteSelected: "Incolla selezione",
        clearSelection: "Annulla selezione",
        clearAll: "Cancella tutto",
        itemsLabel: "elementi",
        selectedLabel: "selezionati",
        imagePreview: "Immagine",
        textPreview: "Testo",
        close: "Chiudi"
    )

    static let ja = XClipboardHistoryStrings(
        section: "X クリップボード履歴",
        enable: "X クリップボード履歴を有効にする",
        footer: "このアプリがすでに備えているクリップボード履歴の隣に、コピーしたテキストと画像の一週間分の独自履歴を保ちます。あれには決して触れません。パスワード管理機の隠した内容は決して記録されません。",
        hotkeyCaption: "ショートカットで開き、検索し、日付や種類で絞り込み、項目を固定して上に上げ、一つの項目や選択全体を貼り戻します。",
        searchPlaceholder: "履歴を検索",
        filterAll: "すべて",
        filterText: "テキスト",
        filterImage: "画像",
        pinnedOnly: "固定済み",
        allDays: "全日程",
        today: "今日",
        empty: "まだコピーされていません",
        select: "選択",
        top: "上部",
        pinned: "固定済み",
        copy: "コピー",
        paste: "貼り付け",
        pin: "固定",
        unpin: "固定解除",
        removeTop: "上部から外す",
        markTop: "上部へ移動",
        copyPath: "ファイルパスをコピー",
        preview: "プレビュー",
        delete: "削除",
        pasteSelected: "選択を貼り付け",
        clearSelection: "選択を解除",
        clearAll: "すべて消去",
        itemsLabel: "項目",
        selectedLabel: "選択中",
        imagePreview: "画像",
        textPreview: "テキスト",
        close: "閉じる"
    )

    static let ko = XClipboardHistoryStrings(
        section: "X 클립보드 기록",
        enable: "X 클립보드 기록 켜기",
        footer: "이 앱이 이미 제공하는 클립보드 기록 옆에, 복사한 텍스트와 이미지의 일주일치 자체 기록을 남깁니다. 저 기록은 절대 건드리지 않습니다. 비밀번호 관리자의 숨긴 내용은 절대 기록되지 않습니다.",
        hotkeyCaption: "단축키로 열고, 검색하고, 날짜나 종류로 필터링하고, 항목을 고정하고 맨 위로 올린 뒤, 한 항목이나 전체 선택을 다시 붙여넣습니다.",
        searchPlaceholder: "기록 검색",
        filterAll: "전체",
        filterText: "텍스트",
        filterImage: "이미지",
        pinnedOnly: "고정됨",
        allDays: "모든 날",
        today: "오늘",
        empty: "아직 복사한 것이 없습니다",
        select: "선택",
        top: "맨 위",
        pinned: "고정됨",
        copy: "복사",
        paste: "붙여넣기",
        pin: "고정",
        unpin: "고정 해제",
        removeTop: "맨 위에서 제거",
        markTop: "맨 위로 이동",
        copyPath: "파일 경로 복사",
        preview: "미리보기",
        delete: "삭제",
        pasteSelected: "선택 붙여넣기",
        clearSelection: "선택 해제",
        clearAll: "모두 지우기",
        itemsLabel: "항목",
        selectedLabel: "선택됨",
        imagePreview: "이미지",
        textPreview: "텍스트",
        close: "닫기"
    )

    static let uk = XClipboardHistoryStrings(
        section: "X Clipboard History",
        enable: "Увімкнути X Clipboard History",
        footer: "Веде власну історію скопійованого тексту та зображень за тиждень, поруч з історією буфера обміну, яка вже є в цьому застосунку. Вона її ніколи не торкається. Приховане вміст менеджера паролів ніколи не записується.",
        hotkeyCaption: "Відкрийте комбінацією клавіш, потім шукайте, фільтруйте за днем або типом, закріплюйте та підіймайте записи й вставляйте один елемент або всю вибірку назад.",
        searchPlaceholder: "Шукати в історії",
        filterAll: "Усе",
        filterText: "Текст",
        filterImage: "Зображення",
        pinnedOnly: "Закріплені",
        allDays: "Усі дні",
        today: "Сьогодні",
        empty: "Поки нічого не скопійовано",
        select: "Вибрати",
        top: "Зверху",
        pinned: "Закріплено",
        copy: "Копіювати",
        paste: "Вставити",
        pin: "Закріпити",
        unpin: "Відкріпити",
        removeTop: "Прибрати з вершини",
        markTop: "Перемістити нагору",
        copyPath: "Копіювати шлях до файлу",
        preview: "Перегляд",
        delete: "Видалити",
        pasteSelected: "Вставити вибране",
        clearSelection: "Очистити вибір",
        clearAll: "Очистити все",
        itemsLabel: "елементів",
        selectedLabel: "вибрано",
        imagePreview: "Зображення",
        textPreview: "Текст",
        close: "Закрити"
    )

    static let zhHans = XClipboardHistoryStrings(
        section: "X 剪贴板历史",
        enable: "启用 X 剪贴板历史",
        footer: "在本应用已有的剪贴板历史旁边，单独保留一周内复制的文本和图片历史。它绝不会改动那个。密码管理器标记为隐藏的内容绝不会记录。",
        hotkeyCaption: "用快捷键打开，然后搜索、按日期或类型筛选、固定并提升条目，并粘贴单个条目或整个选区。",
        searchPlaceholder: "搜索历史",
        filterAll: "全部",
        filterText: "文本",
        filterImage: "图片",
        pinnedOnly: "已固定",
        allDays: "所有日期",
        today: "今天",
        empty: "尚未复制任何内容",
        select: "选择",
        top: "顶部",
        pinned: "已固定",
        copy: "复制",
        paste: "粘贴",
        pin: "固定",
        unpin: "取消固定",
        removeTop: "从顶部移除",
        markTop: "移到顶部",
        copyPath: "拷贝文件路径",
        preview: "预览",
        delete: "删除",
        pasteSelected: "粘贴所选",
        clearSelection: "取消选择",
        clearAll: "全部清除",
        itemsLabel: "项",
        selectedLabel: "已选",
        imagePreview: "图片",
        textPreview: "文本",
        close: "关闭"
    )

    static let zhTW = XClipboardHistoryStrings(
        section: "X 剪貼簿歷史",
        enable: "啟用 X 剪貼簿歷史",
        footer: "在本 App 已有的剪貼簿歷史旁邊，單獨保留一週內複製的文字和圖片歷史。它絕不會更動那個。密碼管理器標記為隱藏的內容絕不會記錄。",
        hotkeyCaption: "用快捷鍵開啟，然後搜尋、按日期或類型篩選、固定並提升項目，並貼上單個項目或整個選取範圍。",
        searchPlaceholder: "搜尋歷史",
        filterAll: "全部",
        filterText: "文字",
        filterImage: "圖片",
        pinnedOnly: "已固定",
        allDays: "所有日期",
        today: "今天",
        empty: "尚未複製任何內容",
        select: "選擇",
        top: "頂部",
        pinned: "已固定",
        copy: "複製",
        paste: "貼上",
        pin: "固定",
        unpin: "取消固定",
        removeTop: "從頂部移除",
        markTop: "移到頂部",
        copyPath: "拷貝檔案路徑",
        preview: "預覽",
        delete: "刪除",
        pasteSelected: "貼上所選",
        clearSelection: "取消選擇",
        clearAll: "全部清除",
        itemsLabel: "項",
        selectedLabel: "已選",
        imagePreview: "圖片",
        textPreview: "文字",
        close: "關閉"
    )

    static let zhHK = XClipboardHistoryStrings(
        section: "X 剪貼簿歷史",
        enable: "啟用 X 剪貼簿歷史",
        footer: "喺本 App 已有嘅剪貼簿歷史隔籬，單獨保留一個星期內複製嘅文字同圖片歷史。佢絕對不會改動嗰個。密碼管理器標記為隱藏嘅內容絕對不會記錄。",
        hotkeyCaption: "用快捷鍵開啟，然後搜尋、按日期或類型篩選、固定並提升項目，並貼上單個項目或者整個選取範圍。",
        searchPlaceholder: "搜尋歷史",
        filterAll: "全部",
        filterText: "文字",
        filterImage: "圖片",
        pinnedOnly: "已固定",
        allDays: "所有日期",
        today: "今日",
        empty: "尚未複製任何內容",
        select: "選擇",
        top: "頂部",
        pinned: "已固定",
        copy: "複製",
        paste: "貼上",
        pin: "固定",
        unpin: "取消固定",
        removeTop: "從頂部移除",
        markTop: "移到頂部",
        copyPath: "拷貝檔案路徑",
        preview: "預覽",
        delete: "刪除",
        pasteSelected: "貼上所選",
        clearSelection: "取消選擇",
        clearAll: "全部清除",
        itemsLabel: "項",
        selectedLabel: "已選",
        imagePreview: "圖片",
        textPreview: "文字",
        close: "關閉"
    )
}
