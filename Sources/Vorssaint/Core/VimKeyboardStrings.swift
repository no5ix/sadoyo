// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// Copy for the Vim keyboard page.
struct VimKeyboardStrings {
    let section: String
    let enable: String
    let footer: String
    let modifierRemap: String
    let modifierRemapFooter: String
    let remapConflict: String
    let escape: String
    let escapeFooter: String
    let accessibilityPrompt: String
    let openAccessibility: String
    let retry: String
}

extension FeatureStrings {
    static func vimKeyboard(_ language: AppLanguage) -> VimKeyboardStrings {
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

extension VimKeyboardStrings {
    static let enUS = VimKeyboardStrings(
        section: "Vim Keyboard",
        enable: "Enable Vim Keyboard",
        footer: "Caps Lock becomes the movement key: held with an arrow it jumps a word, held with a letter it edits text, and it moves the caret through a document without a mouse. The key keeps working as Caps Lock when tapped alone, and nothing is typed while a password field has focus. Needs Accessibility permission.",
        modifierRemap: "Swap the left-hand modifiers",
        modifierRemapFooter: "Off by default. It turns Caps Lock into Control, and rotates Left Command, Left Shift and Left Option, for every app on this Mac and until you clear it. Your keyboard layout, the input source, and System Settings will disagree with what the keys do, so switch it on only on purpose. It refuses to run when something else already maps those keys.",
        remapConflict: "Caps Lock or one of the left modifiers is already mapped by another feature or by System Settings, so the swap was not applied.",
        escape: "Restore the original keys",
        escapeFooter: "Control Option Command Shift U clears the modifier swap for every app, including after this feature is switched off.",
        accessibilityPrompt: "Vim Keyboard needs Accessibility permission to read the movement key and send the edits.",
        openAccessibility: "Open Accessibility settings",
        retry: "Check again"
    )

    static let ptBR = VimKeyboardStrings(
        section: "Teclado Vim",
        enable: "Ativar o Teclado Vim",
        footer: "O Caps Lock vira a tecla de movimento: com uma seta ele pula uma palavra, com uma letra ele edita o texto, e move o cursor pelo documento sem mouse. A tecla continua sendo Caps Lock quando apertada sozinha, e nada é digitado enquanto um campo de senha estiver em foco. Requer a permissão de Acessibilidade.",
        modifierRemap: "Trocar os modificadores da esquerda",
        modifierRemapFooter: "Desligado por padrão. Ele transforma o Caps Lock em Control e gira Command, Shift e Option da esquerda, em todos os apps deste Mac e até você desfazer. Seu layout de teclado, o fonte de entrada e os Ajustes do Sistema vão discordar do que as teclas fazem, então ligue só de propósito. Ele se recusa a funcionar quando algo já mapeia essas teclas.",
        remapConflict: "O Caps Lock ou um dos modificadores da esquerda já é mapeado por outro recurso ou pelos Ajustes do Sistema, então a troca não foi aplicada.",
        escape: "Devolver as teclas originais",
        escapeFooter: "Control Option Command Shift U desfaz a troca de modificadores em todos os apps, inclusive depois de desligar este recurso.",
        accessibilityPrompt: "O Teclado Vim precisa da permissão de Acessibilidade para ler a tecla de movimento e enviar as edições.",
        openAccessibility: "Abrir os ajustes de Acessibilidade",
        retry: "Verificar de novo"
    )

    static let tr = VimKeyboardStrings(
        section: "Vim Klavyesi",
        enable: "Vim Klavyesini Etkinleştir",
        footer: "Caps Lock hareket tuşu olur: bir okla birlikte basıldığında bir kelime atlar, bir harfle birlikte basıldığında metni düzenler ve imleci fare olmadan belgede gezdirir. Tuşa tek başına basıldığında Caps Lock olarak çalışmaya devam eder ve bir parola alanı odakta iken hiçbir şey yazılmaz. Erişilebilirlik izni gerektirir.",
        modifierRemap: "Sol taraftaki düzenleyicileri değiştir",
        modifierRemapFooter: "Varsayılan olarak kapalı. Caps Lock tuşunu Control yapar ve sol Command, sol Shift ile sol Option tuşlarını yer değiştirir; bu, bu Mac'teki her uygulamada ve siz temizleyene dek geçerlidir. Klavye düzeniniz, giriş kaynağınız ve Sistem Ayarları tuşların yaptıklarıyla uyuşmaz, o yüzden ancak bilerek açın. Bu tuşlar zaten başka bir şey tarafından eşlenmişse çalışmayı reddeder.",
        remapConflict: "Caps Lock veya sol düzenleyicilerden biri zaten başka bir özellik veya Sistem Ayarları tarafından eşlenmiş, bu yüzden değişim uygulanmadı.",
        escape: "Eski tuşlara dön",
        escapeFooter: "Control Option Command Shift U, bu özellik kapatıldıktan sonra bile, düzenleyici değişimini her uygulamada temizler.",
        accessibilityPrompt: "Vim Klavyesi, hareket tuşunu okumak ve düzenlemeleri göndermek için Erişilebilirlik iznine ihtiyaç duyar.",
        openAccessibility: "Erişilebilirlik ayarlarını aç",
        retry: "Yeniden denetle"
    )

    static let ru = VimKeyboardStrings(
        section: "Клавиатура Vim",
        enable: "Включить клавиатуру Vim",
        footer: "Caps Lock становится клавишей перемещения: со стрелкой он прыгает на слово, с буквой он правит текст и ведёт курсор по документу без мыши. При одиночном нажатии клавиша по-прежнему включает верхний регистр, а в поле пароля ничего не печатается. Требуется разрешение на специальные возможности.",
        modifierRemap: "Поменять левые модификаторы",
        modifierRemapFooter: "По умолчанию выключено. Caps Lock становится Control, а левые Command, Shift и Option меняются местами во всех приложениях этого Mac и до самого сброса. Раскладка клавиатуры, источник ввода и настройки системы будут не согласны с тем, что делают клавиши, поэтому включайте это осознанно. Оно откажется работать, если эти клавиши уже чем-то назначены.",
        remapConflict: "Caps Lock или один из левых модификаторов уже назначен другой функцией или настройками системы, поэтому замена не применена.",
        escape: "Вернуть прежние клавиши",
        escapeFooter: "Control Option Command Shift U снимает замену модификаторов во всех приложениях, даже после выключения этой функции.",
        accessibilityPrompt: "Клавиатуре Vim нужно разрешение на специальные возможности, чтобы читать клавишу перемещения и отправлять правки.",
        openAccessibility: "Открыть настройки специальных возможностей",
        retry: "Проверить снова"
    )

    static let es = VimKeyboardStrings(
        section: "Teclado Vim",
        enable: "Activar el teclado Vim",
        footer: "Bloq Mayús se convierte en la tecla de movimiento: con una flecha salta una palabra, con una letra edita el texto y lleva el cursor por el documento sin ratón. La tecla sigue siendo Bloq Mayús cuando se pulsa sola, y no se escribe nada mientras un campo de contraseña tiene el foco. Necesita permiso de accesibilidad.",
        modifierRemap: "Cambiar los modificadores de la izquierda",
        modifierRemapFooter: "Apagado de fábrica. Convierte Bloq Mayús en Control y gira Command, Shift y Option de la izquierda, en todas las apps de este Mac y hasta que lo deshagas. Tu distribución de teclado, el fuente de entrada y los Ajustes del Sistema no estarán de acuerdo con lo que hacen las teclas, así que enciéndelo solo a conciencia. Se niega a funcionar cuando algo ya asigna esas teclas.",
        remapConflict: "Bloq Mayús o uno de los modificadores izquierdos ya está asignado por otra función o por los Ajustes del Sistema, así que el cambio no se aplicó.",
        escape: "Devolver las teclas originales",
        escapeFooter: "Control Option Command Shift U borra el cambio de modificadores en todas las apps, incluso después de apagar esta función.",
        accessibilityPrompt: "El teclado Vim necesita permiso de accesibilidad para leer la tecla de movimiento y enviar las ediciones.",
        openAccessibility: "Abrir ajustes de accesibilidad",
        retry: "Volver a comprobar"
    )

    static let sk = VimKeyboardStrings(
        section: "Klávesnica Vim",
        enable: "Zapnúť klávesnicu Vim",
        footer: "Caps Lock sa stane klávesou presunu: so šípkou preskočí slovo, s písmenom upraví text a presúva kurzor dokumentom bez myši. Klávesa zostáva Caps Lock, keď ju stlačíte samostatne, a pri aktívnom poli s heslom sa nezapíše nič. Vyžaduje povolenie Zjednoduchenej pristupnosti.",
        modifierRemap: "Vymeniť ľavé modifikátory",
        modifierRemapFooter: "Predvolene vypnuté. Z Caps Lock urobí Control a pootočí ľavý Command, ľavý Shift a ľavý Option, a to vo všetkých aplikáciách tohto Macu, kým to nezrušíte. Rozloženie klávesnice, vstupný zdroj a Nastavenia systému nebudú sedieť s tým, čo klávesy robia, preto to zapínajte vedome. Odmieta fungovať, keď niečo iné už tieto klávesy mapuje.",
        remapConflict: "Caps Lock alebo jeden z ľavých modifikátorov už mapuje iná funkcia alebo Nastavenia systému, takže zámena sa neaplikovala.",
        escape: "Vrátiť pôvodné klávesy",
        escapeFooter: "Control Option Command Shift U zruší zmenu modifikátorov vo všetkých aplikáciách, aj po vypnutí tejto funkcie.",
        accessibilityPrompt: "Klávesnica Vim potrebuje povolenie Zjednoduchenej pristupnosti, aby prečítala klávesu presunu a poslala úpravy.",
        openAccessibility: "Otvoriť nastavenia pristupnosti",
        retry: "Skontrolovať znova"
    )

    static let de = VimKeyboardStrings(
        section: "Vim-Tastatur",
        enable: "Vim-Tastatur aktivieren",
        footer: "Die Feststelltaste wird zur Bewegungstaste: zusammen mit einem Pfeil springt sie ein Wort, zusammen mit einem Buchstaben bearbeitet sie den Text, und sie führt die Einfügemarke ohne Maus durch ein Dokument. Für sich allein getippt bleibt sie die Feststelltaste, und in einem Passwortfeld wird nichts geschrieben. Erfordert Bedienungshilfen.",
        modifierRemap: "Die linken Modifier tauschen",
        modifierRemapFooter: "Standardmäßig aus. Sie macht aus der Feststelltaste eine Control-Taste und dreht linke Command-, linke Shift- und linke Option-Taste durcheinander, in jeder App auf diesem Mac und bis Sie es zurücknehmen. Tastaturlayout, Eingabequelle und die Systemeinstellungen passen dann nicht mehr zu dem, was die Tasten tun, schalten Sie es daher nur bewusst ein. Sie verweigert den Dienst, wenn etwas anderes diese Tasten bereits belegt.",
        remapConflict: "Die Feststelltaste oder einer der linken Modifier ist bereits von einer anderen Funktion oder den Systemeinstellungen belegt, daher wurde der Tausch nicht angewendet.",
        escape: "Ursprüngliche Tasten wiederherstellen",
        escapeFooter: "Control Option Command Shift U entfernt den Modifier-Tausch in allen Apps, auch nachdem diese Funktion ausgeschaltet ist.",
        accessibilityPrompt: "Die Vim-Tastatur braucht Bedienungshilfen, um die Bewegungstaste zu lesen und die Bearbeitungen zu senden.",
        openAccessibility: "Bedienungshilfen öffnen",
        retry: "Erneut prüfen"
    )

    static let fr = VimKeyboardStrings(
        section: "Clavier Vim",
        enable: "Activer le clavier Vim",
        footer: "La touche Verr Maj devient la touche de déplacement : avec une flèche elle saute un mot, avec une lettre elle édite le texte, et elle déplace le curseur dans le document sans la souris. Seule, elle reste la touche Verr Maj, et rien n'est tapé pendant qu'un champ de mot de passe est actif. Nécessite l'accessibilité.",
        modifierRemap: "Permuter les modificateurs de gauche",
        modifierRemapFooter: "Désactivé par défaut. Il transforme Verr Maj en Control et fait tourner Command, Shift et Option de gauche, dans toutes les apps de ce Mac et jusqu'à ce que vous l'annuliez. Votre disposition clavier, la source de saisie et les Réglages système ne correspondront plus à ce que font les touches, alors activez-le en connaissance de cause. Il refuse de fonctionner lorsque quelque chose mappe déjà ces touches.",
        remapConflict: "Verr Maj ou l'un des modificateurs de gauche est déjà mappé par une autre fonction ou par les Réglages système, donc la permutation n'a pas été appliquée.",
        escape: "Rendre les touches d'origine",
        escapeFooter: "Control Option Command Shift U annule la permutation des modificateurs dans toutes les apps, même après avoir désactivé cette fonction.",
        accessibilityPrompt: "Le clavier Vim a besoin de l'accessibilité pour lire la touche de déplacement et envoyer les modifications.",
        openAccessibility: "Ouvrir les réglages d'accessibilité",
        retry: "Vérifier à nouveau"
    )

    static let it = VimKeyboardStrings(
        section: "Tastiera Vim",
        enable: "Attiva la tastiera Vim",
        footer: "Il Blocco Maiuscole diventa il tasto di spostamento: con una freccia salta una parola, con una lettera modifica il testo e porta il cursore nel documento senza mouse. Se lo premi da solo resta il Blocco Maiuscole, e con un campo password attivo non viene scritto nulla. Richiede l'accessibilità.",
        modifierRemap: "Scambia i modificatori di sinistra",
        modifierRemapFooter: "Spento per impostazione predefinita. Trasforma il Blocco Maiuscole in Control e ruota Command, Shift e Option di sinistra, in ogni app di questo Mac e finché non lo annulli. Il layout della tastiera, il sorgente di input e le Impostazioni di Sistema non saranno d'accordo con ciò che i tasti fanno, quindi attivalo solo consapevolmente. Rifiuta di funzionare quando qualcosa mappa già questi tasti.",
        remapConflict: "Il Blocco Maiuscole o uno dei modificatori di sinistra è già mappato da un'altra funzione o dalle Impostazioni di Sistema, quindi lo scambio non è stato applicato.",
        escape: "Ripristina i tasti originali",
        escapeFooter: "Control Option Command Shift U annulla lo scambio dei modificatori in ogni app, anche dopo aver spento questa funzione.",
        accessibilityPrompt: "La tastiera Vim ha bisogno dell'accessibilità per leggere il tasto di spostamento e inviare le modifiche.",
        openAccessibility: "Apri le impostazioni di accessibilità",
        retry: "Controlla di nuovo"
    )

    static let ja = VimKeyboardStrings(
        section: "Vim キーボード",
        enable: "Vim キーボードを有効にする",
        footer: "Caps Lock が移動キーになります。矢印と一緒に押すと単語を飛び越え、文字と一緒に押すとテキストを編集し、マウスを使わずにキャレットを文書の中へ進めます。単独で押したときは今までどおり Caps Lock で、パスワード入力中の欄では何も入力されません。アクセシビリティの許可が必要です。",
        modifierRemap: "左側の修飾キーを入れ替える",
        modifierRemapFooter: "既定でオフです。Caps Lock を Control に変え、左 Command、左 Shift、左 Option を受け渡します。この Mac のすべてのアプリで、解除するまで続きます。キー配列、入力ソース、システム設定がキーの動きと合わなくなるので、意図してオンにしてください。他の機能がすでにこれらのキーを割り当てているときは実行を拒否します。",
        remapConflict: "Caps Lock または左側の修飾キーのいずれかを、別の機能やシステム設定がすでに割り当てているため、入れ替えは適用されませんでした。",
        escape: "元のキーに戻す",
        escapeFooter: "Control Option Command Shift U で、この機能を切った後も含め、すべてのアプリの修飾キーの入れ替えが消えます。",
        accessibilityPrompt: "Vim キーボードは移動キーを読み取り、編集を送るためにアクセシビリティの許可を必要とします。",
        openAccessibility: "アクセシビリティの設定を開く",
        retry: "もう一度確認する"
    )

    static let ko = VimKeyboardStrings(
        section: "Vim 키보드",
        enable: "Vim 키보드 켜기",
        footer: "Caps Lock이 이동 키가 됩니다. 화살표와 함께 누르면 단어를 건너뛰고, 글자와 함께 누르면 텍스트를 고치며, 마우스 없이 삽입 위치를 문서 안에서 옮깁니다. 혼자 누르면 전처럼 Caps Lock으로 동작하고, 암호 입력 칸에 포커스가 있으면 아무것도 입력되지 않습니다. 손쉬운 사용 권한이 필요합니다.",
        modifierRemap: "왼쪽 수식 키 자리바꿈",
        modifierRemapFooter: "기본적으로 꺼져 있습니다. Caps Lock을 Control로 만들고 왼쪽 Command, 왼쪽 Shift, 왼쪽 Option을 서로 바꿔 씁니다. 이 Mac의 모든 앱에서 당신이 지울 때까지 이어집니다. 키보드 배열, 입력 원본, 시스템 설정이 키의 동작과 맞지 않게 되니 뜻을 정해서 켜십시오. 다른 것이 이미 이 키들을 할당했다면 실행을 거부합니다.",
        remapConflict: "Caps Lock이나 왼쪽 수식 키 중 하나를 다른 기능이나 시스템 설정이 이미 할당했기 때문에 자리바꿈이 적용되지 않았습니다.",
        escape: "원래 키로 되돌리기",
        escapeFooter: "Control Option Command Shift U를 누르면 이 기능을 끈 뒤에도 모든 앱에서 수식 키 자리바꿈이 풀립니다.",
        accessibilityPrompt: "Vim 키보드는 이동 키를 읽고 편집을 보내려면 손쉬운 사용 권한이 필요합니다.",
        openAccessibility: "손쉬운 사용 설정 열기",
        retry: "다시 확인"
    )

    static let uk = VimKeyboardStrings(
        section: "Клавіатура Vim",
        enable: "Увімкнути клавіатуру Vim",
        footer: "Caps Lock стає клавішею переміщення: зі стрілкою він перестрибує слово, з літерою він править текст і веде курсор документом без миші. Натиснута окремо, клавіша досі вмикає верхній регістр, а в полі пароля нічого не друкується. Потрібен дозвіл на спеціальні можливості.",
        modifierRemap: "Поміняти ліві модифікатори",
        modifierRemapFooter: "За замовчуванням вимкнено. Caps Lock стає Control, а ліві Command, Shift і Option міняються місцями в усіх застосунках цього Mac і до самого скидання. Розкладка клавіатури, джерело введення та системні параметри не згодні з тим, що роблять клавіші, тому вмикайте це свідомо. Воно відмовиться працювати, якщо щось інше вже призначило ці клавіші.",
        remapConflict: "Caps Lock або один із лівих модифікаторів уже призначений іншою функцією чи системними параметрами, тому заміна не застосована.",
        escape: "Повернути попередні клавіші",
        escapeFooter: "Control Option Command Shift U знімає заміну модифікаторів в усіх застосунках, навіть після вимкнення цієї функції.",
        accessibilityPrompt: "Клавіатурі Vim потрібен дозвіл на спеціальні можливості, щоб прочитати клавішу переміщення й надіслати правки.",
        openAccessibility: "Відкрити параметри спеціальних можливостей",
        retry: "Перевірити ще раз"
    )

    static let zhHans = VimKeyboardStrings(
        section: "Vim 键盘",
        enable: "启用 Vim 键盘",
        footer: "大写锁定键成为移动键：与方向键同按时跳过一个词，与字母同按时编辑文本，不用鼠标就能把插入点带到文档各处。单独按下时它仍然是大写锁定，密码框获得焦点时不会输入任何东西。需要辅助功能权限。",
        modifierRemap: "交换左侧修饰键",
        modifierRemapFooter: "默认关闭。它把大写锁定变成 Control，并把左侧 Command、左侧 Shift、左侧 Option 依次换位，对这台 Mac 上的每个应用生效，直到你清除为止。你的键盘布局、输入源和系统设置会与按键的实际行为不一致，所以请确认后再打开。当其他功能已经映射这些按键时，它会拒绝运行。",
        remapConflict: "大写锁定键或某个左侧修饰键已被其他功能或系统设置映射，因此交换未应用。",
        escape: "恢复原来的按键",
        escapeFooter: "Control Option Command Shift U 会为所有应用清除修饰键交换，本功能关闭之后也一样。",
        accessibilityPrompt: "Vim 键盘需要辅助功能权限，才能读取移动键并发送编辑。",
        openAccessibility: "打开辅助功能设置",
        retry: "重新检查"
    )

    static let zhTW = VimKeyboardStrings(
        section: "Vim 鍵盤",
        enable: "啟用 Vim 鍵盤",
        footer: "大寫鎖定鍵成為移動鍵：與方向鍵同按時跳過一個詞，與字母同按時編輯文字，不用滑鼠就能把插入點帶到文件各處。單獨按下時它仍是大寫鎖定，密碼欄取得焦點時不會輸入任何東西。需要輔助使用權限。",
        modifierRemap: "交換左側修飾鍵",
        modifierRemapFooter: "預設關閉。它把大寫鎖定變成 Control，並把左側 Command、左側 Shift、左側 Option 依次換位，對這台 Mac 上的每個應用程式生效，直到你清除為止。你的鍵盤配置、輸入來源與系統設定會與按鍵的實際行為不一致，所以請確定後再開啟。當其他功能已經對應這些按鍵時，它會拒絕執行。",
        remapConflict: "大寫鎖定鍵或某個左側修飾鍵已被其他功能或系統設定對應，因此交換未套用。",
        escape: "恢復原來的按鍵",
        escapeFooter: "Control Option Command Shift U 會為所有應用程式清除修飾鍵交換，本功能關閉之後也一樣。",
        accessibilityPrompt: "Vim 鍵盤需要輔助使用權限，才能讀取移動鍵並傳送編輯。",
        openAccessibility: "開啟輔助使用設定",
        retry: "重新檢查"
    )

    static let zhHK = VimKeyboardStrings(
        section: "Vim 鍵盤",
        enable: "啟用 Vim 鍵盤",
        footer: "大写锁定键成为移动键：同按方向键会跳过一个词，同按字母会编辑文本，唔使滑鼠都可以将插入点带到文档各处。单独撳时佢仍然系大写锁定，密码栏着焦时不会输入任何嘢。需要辅助使用权限。",
        modifierRemap: "交换左边嘅修饰键",
        modifierRemapFooter: "预设关闭。佢将大写锁定变成 Control，并且将左边 Command、左边 Shift、左边 Option 依次换位，对呢部 Mac 上每个应用生效，直到你清除为止。你嘅键盘布局、输入来源同系统设定会同按键嘅实际行为不一致，所以请确定后先开启。当其他功能已经映射呢啲按键时，佢会拒绝运行。",
        remapConflict: "大写锁定键或某个左边修饰键已经被其他功能或系统设定映射，所以交换冇应用。",
        escape: "还原原本嘅按键",
        escapeFooter: "Control Option Command Shift U 会为所有应用清除修饰键交换，关闭呢个功能之后都一样。",
        accessibilityPrompt: "Vim 键盘需要辅助使用权限，先可以读取移动键同传送编辑。",
        openAccessibility: "开启辅助使用设定",
        retry: "再次检查"
    )
}
