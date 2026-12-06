// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// The words of the Vim keyboard page: the page frame, the six section labels
/// the table files its actions under, the keycap columns, the modifier remap
/// with its escape hatch and its three refusals, and the state lines.
///
/// The actions themselves are deliberately absent. A row shows the keycaps it
/// emits, and keycaps are notation, not text: `⌥←` reads the same in every
/// language, so a translated name per action would only add chances to be
/// wrong. What needs translating is what the row is filed under, and that is the
/// six category labels below, mirroring `VimKeyboardCategory` case for case.
struct VimKeyboardStrings {
    let title: String
    let subtitle: String
    let footer: String
    let enable: String
    let categoryNavigation: String
    let categorySelection: String
    let categoryDeletion: String
    let categoryLineMotion: String
    let categoryCharacters: String
    let categorySystem: String
    let emitsLabel: String
    let modifierRemapTitle: String
    let modifierRemapFooter: String
    let modifierRemapEnable: String
    let escapeFooter: String
    let accessibility: String
    let openAccessibility: String
    let retry: String
    let mappingClearedTitle: String
    let mappingClearedBody: String
    let mappingForeign: String
    let mappingRefused: String
    let secureInputFooter: String
    let shortcutColumn: String
    let resetAction: String
    let resetAllAction: String
    let conflictsFooter: String
    let reservedFooter: String
    let unusableFooter: String
    let refusedFooter: String
    let runningFooter: String
    let offFooter: String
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
        title: "Vim Keyboard",
        subtitle: "Keys that move, select and delete, in every app.",
        footer: "Each row is a global shortcut that posts the keystroke the app in front already understands, so the same keys work in a text field, a terminal, a browser field and an editor. Change any combination you like: every combination needs a modifier, so no plain key is taken from another app. Needs Accessibility permission.",
        enable: "Turn on the Vim keyboard",
        categoryNavigation: "Navigation",
        categorySelection: "Selection",
        categoryDeletion: "Deletion",
        categoryLineMotion: "Line motion",
        categoryCharacters: "Characters",
        categorySystem: "System",
        emitsLabel: "Sends",
        modifierRemapTitle: "Modifier remap",
        modifierRemapFooter: "Caps Lock becomes Control, and the three left-hand modifiers rotate: left Command becomes left Shift, left Shift becomes left Option, left Option becomes left Command. The keys are moved in the keyboard’s own mapping, so they reach every app, the login window and the boot screen, and they stay in place after Sadoyo quits. Keyboard Setup Assistant, System Settings and every keyboard layout will keep naming the old keys.",
        modifierRemapEnable: "Remap these keys",
        escapeFooter: "Control Option Command Shift U gives the keyboard back, and it removes only Sadoyo’s remap. The key is fixed: no row can re-bind it, move it, or take it.",
        accessibility: "The Vim keyboard needs Accessibility permission to post its keystrokes.",
        openAccessibility: "Open Accessibility settings",
        retry: "Check again",
        mappingClearedTitle: "Keyboard given back",
        mappingClearedBody: "Sadoyo removed its own modifier remap and left every other mapping alone.",
        mappingForeign: "Another tool already maps this keyboard, and Sadoyo does not write over a mapping it does not own. Remove it in that tool, then switch this back on.",
        mappingRefused: "macOS refused the mapping, the read, or the read back. Reconnect the keyboard or restart the Mac, then switch this back on.",
        secureInputFooter: "While a password field, a secure window or the login window holds secure input, the keys stay silent: macOS accepts no synthetic keystroke then, and a key that fires into a password you cannot see is a keystroke lost.",
        shortcutColumn: "Shortcut",
        resetAction: "Reset",
        resetAllAction: "Restore all shipped keys",
        conflictsFooter: "Two rows cannot share one combination. The earlier row keeps the key and the other is not registered.",
        reservedFooter: "Control Option Command Shift U belongs to the escape hatch. No row can take it.",
        unusableFooter: "The rows named here are not registered: their combination has no modifier, another row uses it, or it is the escape hatch.",
        refusedFooter: "This row registered with nobody: another application already answers that key, so pressing it does what the other application wants. Record the row on a combination nothing else uses.",
        runningFooter: "Working now. Keys go to the app in front, and a key you changed is read again at the next launch.",
        offFooter: "Off. No key is taken from any app."
    )

    static let ptBR = VimKeyboardStrings(
        title: "Teclado Vim",
        subtitle: "Teclas para navegar, selecionar e excluir, em todos os apps.",
        footer: "Cada linha é um atalho global que envia o toque que o app à frente já entende, então as mesmas teclas funcionam num campo de texto, num terminal, num campo do navegador e num editor. Troque qualquer combinação: toda combinação precisa de um modificador, por isso nenhuma tecla simples é tirada de outro app. Requer a permissão de Acessibilidade.",
        enable: "Ativar o teclado Vim",
        categoryNavigation: "Navegação",
        categorySelection: "Seleção",
        categoryDeletion: "Exclusão",
        categoryLineMotion: "Movimento na linha",
        categoryCharacters: "Caracteres",
        categorySystem: "Sistema",
        emitsLabel: "Envia",
        modifierRemapTitle: "Remapeamento dos modificadores",
        modifierRemapFooter: "Caps Lock vira Control, e os três modificadores da mão esquerda giram: Command da esquerda vira Shift da esquerda, Shift da esquerda vira Option da esquerda, Option da esquerda vira Command da esquerda. As teclas são movidas no próprio mapa do teclado, por isso alcançam todo app, a janela de início de sessão e a tela de inicialização, e continuam lá depois que o Sadoyo é encerrado. O Assistente de Configuração do Teclado, os Ajustes do Sistema e todo layout de teclado continuarão nomeando as teclas antigas.",
        modifierRemapEnable: "Remapear essas teclas",
        escapeFooter: "Control Option Command Shift U devolve o teclado e remove só o remapeamento do Sadoyo. A tecla é fixa: nenhuma linha a remapeia, move ou toma.",
        accessibility: "O teclado Vim precisa da permissão de Acessibilidade para enviar seus toques.",
        openAccessibility: "Abrir os ajustes de Acessibilidade",
        retry: "Verificar de novo",
        mappingClearedTitle: "Teclado devolvido",
        mappingClearedBody: "O Sadoyo removeu o seu próprio remapeamento de modificadores e deixou os outros mapas intactos.",
        mappingForeign: "Outra ferramenta já mapeia este teclado, e o Sadoyo não escreve sobre um mapa que não é seu. Remova-o nessa ferramenta e ative isto de novo.",
        mappingRefused: "O macOS recusou o mapa, a leitura ou a leitura de confirmação. Reconecte o teclado ou reinicie o Mac e ative isto de novo.",
        secureInputFooter: "Enquanto um campo de senha, uma janela segura ou a janela de início de sessão mantêm a entrada segura, as teclas ficam caladas: o macOS não aceita um toque sintético nesse momento, e uma tecla que dispara numa senha que você não vê é um toque perdido.",
        shortcutColumn: "Atalho",
        resetAction: "Restaurar",
        resetAllAction: "Restaurar todas as teclas originais",
        conflictsFooter: "Duas linhas não podem dividir a mesma combinação. A linha que vem primeiro fica com a tecla e a outra não é registrada.",
        reservedFooter: "Control Option Command Shift U é da tecla de saída de emergência. Nenhuma linha pode tomá-la.",
        unusableFooter: "As linhas indicadas aqui não estão registradas: a combinação delas não tem modificador, é usada por outra linha, ou é a tecla de saída de emergência.",
        refusedFooter: "Esta linha não registrou com ninguém: outra aplicação já responde por essa tecla, então pressioná-la faz o que a outra aplicação quer. Registre a linha numa combinação que mais ninguém use.",
        runningFooter: "Funcionando agora. As teclas vão para o app à frente, e uma tecla que você mudou é lida de novo na próxima abertura.",
        offFooter: "Desligado. Nenhuma tecla é tirada de nenhum app."
    )

    static let tr = VimKeyboardStrings(
        title: "Vim Klavyesi",
        subtitle: "Taşımak, seçmek ve silmek için tuşlar, her uygulamada.",
        footer: "Her satır, öndeki uygulamanın zaten anladığı tuş vuruşunu gönderen bir genel kısayoldur; aynı tuşlar bir metin alanında, bir uçbirimde, bir tarayıcı alanında ve bir düzenleyicide iş görür. Beğendiğiniz kombinasyonu değiştirin: her kombinasyon bir düzenleyici ister, bu yüzden sade bir tuş başka bir uygulamadan alınmaz. Erişilebilirlik izni gerektirir.",
        enable: "Vim klavyesini etkinleştir",
        categoryNavigation: "Dolaşım",
        categorySelection: "Seçim",
        categoryDeletion: "Silme",
        categoryLineMotion: "Satır hareketi",
        categoryCharacters: "Karakterler",
        categorySystem: "Sistem",
        emitsLabel: "Gönderir",
        modifierRemapTitle: "Düzenleyicileri yeniden eşleme",
        modifierRemapFooter: "Caps Lock, Control olur ve sol elin üç düzenleyicisi sıraya girer: sol Command sol Shift olur, sol Shift sol Option olur, sol Option sol Command olur. Tuşlar klavyenin kendi eşlemesinde taşınır, bu yüzden her uygulamaya, oturum açma ekranına ve açılış ekranına ulaşırlar ve Sadoyo kapandıktan sonra da yerlerinde kalırlar. Klavye Kurulum Yardımcısı, Sistem Ayarları ve her klavye düzeni eski tuş adlarını göstermeye devam eder.",
        modifierRemapEnable: "Bu tuşları yeniden eşle",
        escapeFooter: "Control Option Command Shift U klavyeyi geri verir ve yalnızca Sadoyo’nun eşlemesini kaldırır. Tuş sabittir: hiçbir satır onu yeniden bağlayamaz, taşıyamaz, alamaz.",
        accessibility: "Vim klavyesi, tuş vuruşlarını göndermek için Erişilebilirlik izni ister.",
        openAccessibility: "Erişilebilirlik ayarlarını aç",
        retry: "Yeniden denetle",
        mappingClearedTitle: "Klavye geri verildi",
        mappingClearedBody: "Sadoyo kendi düzenleyici eşlemesini kaldırdı, diğer eşlemelere dokunmadı.",
        mappingForeign: "Başka bir araç bu klavyeyi zaten eşliyor; Sadoyo kendi olmayan bir eşlemenin üstüne yazmaz. Önce o araçtan kaldırın, sonra bunu yeniden açın.",
        mappingRefused: "macOS eşlemeyi, okumayı ya da geri okumayı reddetti. Klavyeyi yeniden takın ya da Mac’i yeniden başlatın, sonra bunu yeniden açın.",
        secureInputFooter: "Bir parola alanı, güvenli bir pencere ya da oturum açma ekranı güvenli girişi elinde tutarken tuşlar sessiz kalır: macOS o sırada sonradan üretilen bir tuş vuruşunu kabul etmez, ve göremediğiniz bir parolaya ateşleyen tuş kaybolur.",
        shortcutColumn: "Kısayol",
        resetAction: "Sıfırla",
        resetAllAction: "Tüm kutudaki tuşlara döndür",
        conflictsFooter: "İki satır aynı kombinasyonu paylaşamaz. Önce gelen satır tuşu alır, diğer kayıt edilmez.",
        reservedFooter: "Control Option Command Shift U çıkış anahtarına aittir. Hiçbir satır onu alamaz.",
        unusableFooter: "Burada adı geçen satırlar kayıt edilmedi: kombinasyonlarında düzenleyici yok, başka bir satır onları kullanıyor, ya da çıkış anahtarı.",
        refusedFooter: "Bu satır hiçbir yere kayıt edilmedi: o tuşa başka bir uygulama zaten cevap veriyor, bu yüzden ona basmak diğer uygulamanın istediğini yapar. Satırı başka hiçbir uygulamanın kullanmadığı bir kombinasyona kaydedin.",
        runningFooter: "Şimdi çalışıyor. Tuşlar öndeki uygulamaya gider; değiştirdiğiniz bir tuş bir sonraki açılışta yeniden okunur.",
        offFooter: "Kapalı. Hiçbir uygulamadan hiçbir tuş alınmıyor."
    )

    static let ru = VimKeyboardStrings(
        title: "Vim-клавиатура",
        subtitle: "Клавиши перемещения, выделения и удаления, в любом приложении.",
        footer: "Каждая строка представляет собой глобальное сочетание, которое посылает то нажатие, которое переднее приложение уже понимает, поэтому одни и те же клавиши работают в текстовом поле, в терминале, в поле браузера и в редакторе. Меняйте любое сочетание: каждое сочетание требует модификатор, поэтому ни одна обычная клавиша не отбирается у других приложений. Требуется разрешение на специальные возможности.",
        enable: "Включить Vim-клавиатуру",
        categoryNavigation: "Перемещение",
        categorySelection: "Выделение",
        categoryDeletion: "Удаление",
        categoryLineMotion: "Движение по строке",
        categoryCharacters: "Символы",
        categorySystem: "Система",
        emitsLabel: "Отправляет",
        modifierRemapTitle: "Переназначение модификаторов",
        modifierRemapFooter: "Caps Lock становится Control, а три левых модификатора меняются по кругу: левый Command становится левым Shift, левый Shift становится левым Option, левый Option становится левым Command. Клавиши перемещаются в собственном отображении клавиатуры, поэтому достигают любого приложения, окна входа и экрана загрузки и остаются там, когда Sadoyo завершён. Мастер настройки клавиатуры, системные настройки и любая раскладка продолжат называть прежние клавиши.",
        modifierRemapEnable: "Переназначить эти клавиши",
        escapeFooter: "Control Option Command Shift U возвращает клавиатуру и убирает только переназначение Sadoyo. Клавиша неизменна: ни одна строка не может её переназначить, перенести или занять.",
        accessibility: "Vim-клавиатуре нужно разрешение на специальные возможности, чтобы отправлять нажатия.",
        openAccessibility: "Открыть настройки специальных возможностей",
        retry: "Проверить снова",
        mappingClearedTitle: "Клавиатура возвращена",
        mappingClearedBody: "Sadoyo убрал своё собственное переназначение модификаторов и не тронул чужие.",
        mappingForeign: "Эту клавиатуру уже переназначает другая программа, и Sadoyo не будет писать поверх чужого отображения. Уберите его в той программе, затем включите это снова.",
        mappingRefused: "macOS отклонил отображение, чтение или проверочное чтение. Переподключите клавиатуру или перезагрузите Mac, затем включите это снова.",
        secureInputFooter: "Пока поле пароля, защищённое окно или окно входа держит защищённый ввод, клавиши молчат: macOS в этот момент не принимает искусственное нажатие, а клавиша, сработавшая в пароль, который вы не видите, потеряна.",
        shortcutColumn: "Сочетание",
        resetAction: "Сброс",
        resetAllAction: "Вернуть все исходные клавиши",
        conflictsFooter: "Две строки не могут занимать одно сочетание. Первая строка оставляет клавишу, вторая не регистрируется.",
        reservedFooter: "Control Option Command Shift U принадлежит аварийной клавише. Ни одна строка её не займёт.",
        unusableFooter: "Перечисленные строки не зарегистрированы: в их сочетании нет модификатора, оно занято другой строкой, или это аварийная клавиша.",
        refusedFooter: "Эта строка ни с кем не зарегистрирована: на эту клавишу уже откликается другое приложение, поэтому нажатие делает то, что нужно ему. Запишите строку на сочетание, которое больше никто не использует.",
        runningFooter: "Работает сейчас. Клавиши уходят переднему приложению, а изменённую клавишу Sadoyo прочитает при следующем запуске.",
        offFooter: "Выключено. Ни одна клавиша ни у кого не отбирается."
    )

    static let es = VimKeyboardStrings(
        title: "Teclado Vim",
        subtitle: "Teclas para moverte, seleccionar y borrar, en todas las apps.",
        footer: "Cada fila es un acceso global que envía la pulsación que la app de delante ya entiende, así que las mismas teclas valen para un campo de texto, una terminal, un campo del navegador y un editor. Cambia la combinación que quieras: cada combinación necesita un modificador, así que no se quita ninguna tecla simple a otra app. Necesita permiso de accesibilidad.",
        enable: "Activar el teclado Vim",
        categoryNavigation: "Desplazarse",
        categorySelection: "Selección",
        categoryDeletion: "Borrado",
        categoryLineMotion: "Movimiento por línea",
        categoryCharacters: "Caracteres",
        categorySystem: "Sistema",
        emitsLabel: "Envía",
        modifierRemapTitle: "Remapeo de modificadores",
        modifierRemapFooter: "Bloq Mayús pasa a Control y los tres modificadores de la mano izquierda rotan: Command izquierda pasa a Shift izquierda, Shift izquierda a Option izquierda, Option izquierda a Command izquierda. Las teclas se mueven en el propio mapa del teclado, así que llegan a todas las apps, a la ventana de inicio de sesión y a la pantalla de arranque, y siguen ahí después de que Sadoyo se cierre. El Asistente para configurar el teclado, los Ajustes del Sistema y todos los diseños de teclado seguirán nombrando las teclas antiguas.",
        modifierRemapEnable: "Remapear estas teclas",
        escapeFooter: "Control Option Command Shift U devuelve el teclado y solo quita el remapeo de Sadoyo. La tecla es fija: ninguna fila la puede reasignar, mover ni tomar.",
        accessibility: "El teclado Vim necesita permiso de accesibilidad para enviar sus pulsaciones.",
        openAccessibility: "Abrir ajustes de accesibilidad",
        retry: "Volver a comprobar",
        mappingClearedTitle: "Teclado devuelto",
        mappingClearedBody: "Sadoyo quitó su propio remapeo de modificadores y dejó intactos los demás mapas.",
        mappingForeign: "Otra herramienta ya mapea este teclado y Sadoyo no escribe sobre un mapa que no es suyo. Quítalo en esa herramienta y vuelve a activar esto.",
        mappingRefused: "macOS rechazó el mapa, la lectura o la lectura de comprobación. Reconecta el teclado o reinicia el Mac y vuelve a activar esto.",
        secureInputFooter: "Mientras un campo de contraseña, una ventana segura o la ventana de inicio de sesión mantienen la entrada segura, las teclas callan: macOS no acepta una pulsación sintética en ese momento, y una tecla que dispara en una contraseña que no ves es una pulsación perdida.",
        shortcutColumn: "Combinación",
        resetAction: "Restablecer",
        resetAllAction: "Restaurar las teclas originales",
        conflictsFooter: "Dos filas no pueden compartir una combinación. La fila anterior se queda la tecla y la otra no se registra.",
        reservedFooter: "Control Option Command Shift U es la tecla de salida. Ninguna fila puede tomarla.",
        unusableFooter: "Las filas indicadas no están registradas: su combinación no tiene modificador, la usa otra fila, o es la tecla de salida.",
        refusedFooter: "Esta fila no quedó registrada con nadie: otra aplicación ya responde por esa tecla, así que pulsarla hace lo que esa aplicación quiere. Registre la fila en una combinación que nadie más use.",
        runningFooter: "Funcionando ahora. Las teclas van a la app de delante, y una tecla que cambies se lee al próximo arranque.",
        offFooter: "Apagado. No se quita ninguna tecla a ninguna app."
    )

    static let sk = VimKeyboardStrings(
        title: "Klávesnica Vim",
        subtitle: "Klávesy na presúvanie, výber a mazanie, v každej aplikácii.",
        footer: "Každý riadok je globálna skratka, ktorá pošle stlačenie, ktoré aplikácia v popredí už pozná, takže rovnaké klávesy fungujú v texte, v termináli, v poli prehliadača aj v editore. Zmeňte ľubovoľnú kombináciu: každá kombinácia potrebuje modifikátor, preto sa žiadna čistá klávesa inej aplikácii neberie. Vyžaduje povolenie Zjednodochenej pristupnosti.",
        enable: "Zapnúť klávesnicu Vim",
        categoryNavigation: "Presúvanie",
        categorySelection: "Výber",
        categoryDeletion: "Mazanie",
        categoryLineMotion: "Pohyb po riadku",
        categoryCharacters: "Znaky",
        categorySystem: "Systém",
        emitsLabel: "Posiela",
        modifierRemapTitle: "Premapovanie modifikátorov",
        modifierRemapFooter: "Caps Lock sa stane Control a tri ľavé modifikátory sa otočia: ľavý Command sa stane ľavým Shift, ľavý Shift ľavým Option a ľavý Option ľavým Command. Klávesy sa presúvajú vo vlastnom mapovaní klávesnice, takže dosiahnu každú aplikáciu, prihlasovacie okno aj obrazovku pri štarte, a zostávajú, aj keď Sadoyo skončí. Sprievodca nastavením klávesnice, Nastavenia systému aj každé rozloženie budú ďalej používať staré názvy.",
        modifierRemapEnable: "Premapovať tieto klávesy",
        escapeFooter: "Control Option Command Shift U vráti klávesnicu a odstráni len premapovanie Sadoya. Klávesa je pevná: žiadny riadok ju nedá premapovať, neposunie ani nevezme.",
        accessibility: "Klávesnica Vim potrebuje povolenie Zjednodochenej pristupnosti, aby posielala stlačenia.",
        openAccessibility: "Otvoriť nastavenia pristupnosti",
        retry: "Skontrolovať znova",
        mappingClearedTitle: "Klávesnica vrátená",
        mappingClearedBody: "Sadoyo odstránil svoje vlastné premapovanie modifikátorov a do ostatných mapovaní nezasiahol.",
        mappingForeign: "Túto klávesnicu už mapuje iný nástroj a Sadoyo neprepíše mapovanie, ktoré nevlastní. Odstráňte ho v tom nástroji a potom to zapnite znova.",
        mappingRefused: "macOS zamietol mapovanie, čítanie aj kontrolné čítanie. Znovu pripojte klávesnicu alebo reštartujte Mac a potom to zapnite znova.",
        secureInputFooter: "Kým pole hesla, zabezpečené okno alebo prihlasovacie okno drží zabezpečený vstup, klávesy mlčia: macOS vtedy neprijíma umelé stlačenie, a klávesa, ktorá vystrelí do hesla, ktoré nevidíte, je stratená.",
        shortcutColumn: "Skratka",
        resetAction: "Obnoviť",
        resetAllAction: "Obnoviť všetky dodané klávesy",
        conflictsFooter: "Dva riadky nemôžu zdieľať jednu kombináciu. Skôr položený riadok si klávesu necháva, druhý sa neregistruje.",
        reservedFooter: "Control Option Command Shift U patrí núdzovému klúču. Žiadny riadok si ho nemôže vziať.",
        unusableFooter: "Uvedené riadky nie sú registrované: ich kombinácia nemá modifikátor, používa ju iný riadok, alebo je to núdzový klúč.",
        refusedFooter: "Tento riadok nie je nikde registrovaný: na túto kláves už odpovedá iná aplikácia, takže stlačenie urobí to, čo chce ona. Nahuďte riadok na kombináciu, ktorú nič iné nepoužíva.",
        runningFooter: "Teraz pracuje. Klávesy idú aplikácii v popredí a zmenenú klávesu Sadoyo načíta pri ďalšom spustení.",
        offFooter: "Vypnuté. Žiadnej aplikácii sa neberie žiadna klávesa."
    )

    static let de = VimKeyboardStrings(
        title: "Vim-Tastatur",
        subtitle: "Tasten zum Bewegen, Auswählen und Löschen, in jeder App.",
        footer: "Jede Zeile ist ein globaler Kurzbefehl, der den Tastendruck sendet, den die vordere App schon kennt; dieselben Tasten funktionieren also im Textfeld, im Terminal, im Browserfeld und im Editor. Ändern Sie jede Kombination: Jede Kombination braucht einen Modifikator, darum wird keiner App eine reine Taste weggenommen. Erfordert Bedienungshilfen.",
        enable: "Vim-Tastatur aktivieren",
        categoryNavigation: "Bewegen",
        categorySelection: "Auswahl",
        categoryDeletion: "Löschen",
        categoryLineMotion: "Zeilenbewegung",
        categoryCharacters: "Zeichen",
        categorySystem: "System",
        emitsLabel: "Sendet",
        modifierRemapTitle: "Modifikatoren umbelegen",
        modifierRemapFooter: "Caps Lock wird Strg, und die drei linken Modifikatoren rotieren: linkes Command wird linkes Shift, linkes Shift wird linkes Option, linkes Option wird linkes Command. Die Tasten werden in der eigenen Zuordnung der Tastatur verschoben, darum erreichen sie jede App, den Anmeldebildschirm und den Startbildschirm, und sie bleiben bestehen, nachdem Sadoyo beendet ist. Der Assistent zum Einrichten der Tastatur, die Systemeinstellungen und jedes Tastaturlayout nennen weiter die alten Tasten.",
        modifierRemapEnable: "Diese Tasten umbelegen",
        escapeFooter: "Control Option Command Shift U gibt die Tastatur zurück und entfernt nur die Zuordnung von Sadoyo. Die Taste steht fest: Keine Zeile kann sie neu zuweisen, verschieben oder übernehmen.",
        accessibility: "Die Vim-Tastatur braucht Bedienungshilfen, um ihre Tastendrücke zu senden.",
        openAccessibility: "Bedienungshilfen öffnen",
        retry: "Erneut prüfen",
        mappingClearedTitle: "Tastatur zurückgegeben",
        mappingClearedBody: "Sadoyo hat seine eigene Modifikatorzuordnung entfernt und die anderen unangetastet gelassen.",
        mappingForeign: "Ein anderes Werkzeug belegt diese Tastatur schon. Sadoyo schreibt nicht über eine Zuordnung, die ihm nicht gehört. Entfernen Sie sie in dem Werkzeug und schalten Sie dies wieder ein.",
        mappingRefused: "macOS hat die Zuordnung, das Auslesen oder das Nachlesen abgelehnt. Schließen Sie die Tastatur erneut an oder starten Sie den Mac neu und schalten Sie dies wieder ein.",
        secureInputFooter: "Während ein Passwortfeld, ein gesichertes Fenster oder der Anmeldebildschirm die sichere Eingabe hält, bleiben die Tasten still: macOS nimmt in dem Augenblick keinen künstlichen Tastendruck an, und eine Taste, die in ein Passwort feuert, das Sie nicht sehen, ist verloren.",
        shortcutColumn: "Tastenkombination",
        resetAction: "Zurücksetzen",
        resetAllAction: "Alle mitgelieferten Tasten wiederherstellen",
        conflictsFooter: "Zwei Zeilen können sich nicht eine Kombination teilen. Die frühere Zeile behält die Taste, die andere wird nicht registriert.",
        reservedFooter: "Control Option Command Shift U gehört zum Notausgang. Keine Zeile kann sie übernehmen.",
        unusableFooter: "Die genannten Zeilen sind nicht registriert: Ihre Kombination hat keinen Modifikator, eine andere Zeile nutzt sie, oder sie ist die Notausgangstaste.",
        refusedFooter: "Diese Zeile ist nirgends registriert: eine andere Anwendung beantwortet diese Taste schon, ein Druck tut also, was diese Anwendung will. Nehmen Sie die Zeile auf einer Kombination auf, die sonst niemand nutzt.",
        runningFooter: "Arbeitet jetzt. Die Tasten gehen an die vordere App, eine geänderte Taste wird beim nächsten Start wieder gelesen.",
        offFooter: "Aus. Keiner App wird eine Taste weggenommen."
    )

    static let fr = VimKeyboardStrings(
        title: "Clavier Vim",
        subtitle: "Des touches pour se déplacer, sélectionner et supprimer, dans toutes les apps.",
        footer: "Chaque ligne est un raccourci global qui envoie la frappe que l’app au premier plan comprend déjà ; les mêmes touches agissent donc dans un champ de texte, un terminal, un champ de navigateur et un éditeur. Changez la combinaison de votre choix : chaque combinaison exige un modificateur, aucune touche simple n’est donc prise à une autre app. Nécessite l’accessibilité.",
        enable: "Activer le clavier Vim",
        categoryNavigation: "Déplacement",
        categorySelection: "Sélection",
        categoryDeletion: "Suppression",
        categoryLineMotion: "Déplacement sur la ligne",
        categoryCharacters: "Caractères",
        categorySystem: "Système",
        emitsLabel: "Envoie",
        modifierRemapTitle: "Redistribution des modificateurs",
        modifierRemapFooter: "Verrouillage majuscule devient Control, et les trois modificateurs de la main gauche tournent : Command gauche devient Shift gauche, Shift gauche devient Option gauche, Option gauche devient Command gauche. Les touches sont déplacées dans le propre mappage du clavier, elles touchent donc toutes les apps, la fenêtre de connexion et l’écran de démarrage, et elles restent après la fermeture de Sadoyo. L’Assistant de configuration du clavier, les Réglages système et toute disposition de clavier continueront de nommer les anciennes touches.",
        modifierRemapEnable: "Redistribuer ces touches",
        escapeFooter: "Control Option Command Shift U rend le clavier et ne supprime que le mappage de Sadoyo. La touche est figée : aucune ligne ne peut la réaffecter, la déplacer ni la prendre.",
        accessibility: "Le clavier Vim a besoin de l’accessibilité pour envoyer ses frappes.",
        openAccessibility: "Ouvrir les réglages d’accessibilité",
        retry: "Vérifier à nouveau",
        mappingClearedTitle: "Clavier rendu",
        mappingClearedBody: "Sadoyo a supprimé son propre mappage de modificateurs et laissé les autres intacts.",
        mappingForeign: "Un autre outil mappe déjà ce clavier, et Sadoyo n’écrit pas sur un mappage qui ne lui appartient pas. Retirez-le dans cet outil, puis réactivez ceci.",
        mappingRefused: "macOS a refusé le mappage, la lecture ou la lecture de contrôle. Rebranchez le clavier ou redémarrez le Mac, puis réactivez ceci.",
        secureInputFooter: "Tant qu’un champ de mot de passe, une fenêtre sécurisée ou la fenêtre de connexion gardent la saisie sécurisée, les touches restent muettes : macOS n’accepte aucune frappe synthétique à ce moment, et une touche qui part dans un mot de passe que vous ne voyez pas est perdue.",
        shortcutColumn: "Raccourci",
        resetAction: "Réinitialiser",
        resetAllAction: "Rendre toutes les touches d’origine",
        conflictsFooter: "Deux lignes ne peuvent pas partager une combinaison. La ligne du haut garde la touche, l’autre n’est pas enregistrée.",
        reservedFooter: "Control Option Command Shift U appartient à la touche de secours. Aucune ligne ne peut la prendre.",
        unusableFooter: "Les lignes signalées ici ne sont pas enregistrées : leur combinaison n’a pas de modificateur, une autre ligne l’utilise, ou c’est la touche de secours.",
        refusedFooter: "Cette ligne n’est enregistrée nulle part : une autre application répond déjà à cette touche, donc l’enfoncer fait ce que veut cette application. Enregistrez la ligne sur une combinaison qu’aucune autre n’utilise.",
        runningFooter: "Fonctionne maintenant. Les touches vont à l’app au premier plan, et une touche modifiée est relue au prochain lancement.",
        offFooter: "Arrêté. Aucune touche n’est prise à aucune app."
    )

    static let it = VimKeyboardStrings(
        title: "Tastiera Vim",
        subtitle: "Tasti per spostarti, selezionare ed eliminare, in ogni app.",
        footer: "Ogni riga è una scorciatoia globale che invia la battuta che l’app in primo piano già capisce, quindi gli stessi tasti funzionano in un campo di testo, in un terminale, in un campo del browser e in un editor. Cambia la combinazione che vuoi: ogni combinazione richiede un modificatore, così nessun tasto semplice viene tolto a un’altra app. Richiede l’accessibilità.",
        enable: "Attiva la tastiera Vim",
        categoryNavigation: "Spostamento",
        categorySelection: "Selezione",
        categoryDeletion: "Eliminazione",
        categoryLineMotion: "Spostamento sulla riga",
        categoryCharacters: "Caratteri",
        categorySystem: "Sistema",
        emitsLabel: "Invia",
        modifierRemapTitle: "Rimappatura dei modificatori",
        modifierRemapFooter: "Bloc Maiusc diventa Control e i tre modificatori della mano sinistra ruotano: Command sinistro diventa Shift sinistro, Shift sinistro diventa Option sinistro, Option sinistro diventa Command sinistro. I tasti sono spostati nella mappatura stessa della tastiera, quindi raggiungono ogni app, la finestra di accesso e la schermata di avvio, e restano anche dopo che Sadoyo si è chiuso. L’Assistente per la configurazione della tastiera, le Impostazioni di Sistema e ogni layout continueranno a nominare i tasti vecchi.",
        modifierRemapEnable: "Rimappa questi tasti",
        escapeFooter: "Control Option Command Shift U restituisce la tastiera e rimuove solo la rimappatura di Sadoyo. Il tasto è fisso: nessuna riga può riassegnarlo, spostarlo o prenderlo.",
        accessibility: "La tastiera Vim ha bisogno dell’accessibilità per inviare le sue battute.",
        openAccessibility: "Apri le impostazioni di accessibilità",
        retry: "Controlla di nuovo",
        mappingClearedTitle: "Tastiera ripristinata",
        mappingClearedBody: "Sadoyo ha rimosso la sua rimappatura dei modificatori e non ha toccato le altre.",
        mappingForeign: "Un altro strumento mappa già questa tastiera e Sadoyo non scrive sopra una mappatura che non è sua. Rimuovila in quello strumento e riattiva questa opzione.",
        mappingRefused: "macOS ha rifiutato la mappatura, la lettura o la lettura di controllo. Ricollega la tastiera o riavvia il Mac e riattiva questa opzione.",
        secureInputFooter: "Finché un campo password, una finestra sicura o la finestra di accesso mantengono l’immissione protetta, i tasti restano in silenzio: macOS non accetta una battuta sintetica in quel momento, e un tasto che parte in una password che non vedi è perduto.",
        shortcutColumn: "Scorciatoia",
        resetAction: "Ripristina",
        resetAllAction: "Ripristina i tasti originali",
        conflictsFooter: "Due righe non possono condividere una combinazione. La riga precedente tiene il tasto, l’altra non viene registrata.",
        reservedFooter: "Control Option Command Shift U appartiene al tasto di emergenza. Nessuna riga può prenderlo.",
        unusableFooter: "Le righe indicate qui non sono registrate: la loro combinazione non ha modificatori, la usa un’altra riga, oppure è il tasto di emergenza.",
        refusedFooter: "Questa riga non è registrata da nessuna parte: un’altra applicazione risponde già a quel tasto, quindi premerlo fa ciò che vuole quell’applicazione. Registrate la riga su una combinazione che nessun altro usa.",
        runningFooter: "Ora è in funzione. I tasti vanno all’app in primo piano e un tasto modificato viene riletto al prossimo avvio.",
        offFooter: "Spenta. Nessun tasto viene tolto a nessuna app."
    )

    static let ja = VimKeyboardStrings(
        title: "Vim キーボード",
        subtitle: "移動、選択、削除のキー。どのアプリでも使えます。",
        footer: "各行はグローバルショートカットで、前面のアプリがすでに理解するキー入力を送ります。同じキーがテキストフィールド、ターミナル、ブラウザのフィールド、エディターで動きます。組み合わせは自由に変えられます。どの組み合わせも修飾キーを必要とするので、他のアプリから素のキーが奪われることはありません。アクセシビリティの許可が必要です。",
        enable: "Vim キーボードをオンにする",
        categoryNavigation: "移動",
        categorySelection: "選択",
        categoryDeletion: "削除",
        categoryLineMotion: "行内の移動",
        categoryCharacters: "文字",
        categorySystem: "システム",
        emitsLabel: "送信するキー",
        modifierRemapTitle: "修飾キーの割り替え",
        modifierRemapFooter: "Caps Lock が Control になり、左側の三つの修飾キーが入れ替わります。左 Command は左 Shift に、左 Shift は左 Option に、左 Option は左 Command になります。キーはキーボード自身の割り付けで入れ替えるため、すべてのアプリ、ログインウインドウ、起動画面にまで及び、Sadoyo を終えたあともそのまま残ります。キーボードセットアップアシスタント、システム設定、入力ソースは古いキー名を表示し続けます。",
        modifierRemapEnable: "これらのキーを割り替える",
        escapeFooter: "Control Option Command Shift U でキーボードをもとに戻せます。解除されるのは Sadoyo の割り替えだけです。このキーは固定で、どの行でも割り替え・移動・取得はできません。",
        accessibility: "Vim キーボードはキー入力を送るためにアクセシビリティの許可を必要とします。",
        openAccessibility: "アクセシビリティの設定を開く",
        retry: "もう一度確認する",
        mappingClearedTitle: "キーボードをもとに戻しました",
        mappingClearedBody: "Sadoyo は自分の修飾キー割り替えを解除し、他の割り付けには触れませんでした。",
        mappingForeign: "他のツールがこのキーボードをすでに割り替えています。Sadoyo は自分のものではない割り付けを上書きしません。そのツールで解除してから、もう一度オンにしてください。",
        mappingRefused: "macOS が割り付け、読み取り、確認の読み取りのいずれかを拒否しました。キーボードを接続し直すか Mac を再起動して、もう一度オンにしてください。",
        secureInputFooter: "パスワードフィールド、保護されたウインドウ、ログインウインドウが保護入力をつかんでいるあいだ、キーは黙ります。macOS はそのあいだ合成したキー入力を認めず、見えないパスワードに打たれたキーはそのまま失せます。",
        shortcutColumn: "ショートカット",
        resetAction: "リセット",
        resetAllAction: "出荷時のキーにすべて戻す",
        conflictsFooter: "二つの行が同じ組み合わせを共有できません。先に来た行がキーを使い、後の行は登録されません。",
        reservedFooter: "Control Option Command Shift U は緊急の解除キーです。どの行も取れません。",
        unusableFooter: "ここに示した行は登録されていません。組み合わせに修飾キーがない、他の行が使っている、緊急の解除キーである、のいずれかです。",
        refusedFooter: "この行は登録できませんでした。そのキーには他のアプリがすでに応答するため、押すと他のアプリが望む動作になります。他は何も使っていない組み合わせに行を登録してください。",
        runningFooter: "いま動いています。キーは前面のアプリに届き、変えたキーは次の起動時に読み込まれます。",
        offFooter: "オフです。どのアプリからもキーを奪いません。"
    )

    static let ko = VimKeyboardStrings(
        title: "Vim 키보드",
        subtitle: "이동, 선택, 삭제 키. 모든 앱에서 씁니다.",
        footer: "각 줄은 전역 단축키로, 앞에 있는 앱이 이미 아는 키 입력을 보냅니다. 같은 키로 텍스트 필드, 터미널, 브라우저 입력란, 편집기에서 움직입니다. 조합은 마음대로 바꿉니다. 모든 조합은 수식 키를 요구하니, 다른 앱에서 그대로인 키를 빼앗지 않습니다. 손쉬운 사용 권한이 필요합니다.",
        enable: "Vim 키보드 켜기",
        categoryNavigation: "이동",
        categorySelection: "선택",
        categoryDeletion: "삭제",
        categoryLineMotion: "줄 이동",
        categoryCharacters: "문자",
        categorySystem: "시스템",
        emitsLabel: "보내는 키",
        modifierRemapTitle: "수식 키 재배치",
        modifierRemapFooter: "Caps Lock 이 Control 이 되고, 왼쪽 수식 키 세 개가 순서대로 밀립니다. 왼쪽 Command 는 왼쪽 Shift, 왼쪽 Shift 는 왼쪽 Option, 왼쪽 Option 은 왼쪽 Command 가 됩니다. 키는 키보드 자신의 매핑에서 바꾸므로 모든 앱, 로그인 창, 부팅 화면까지 미치며, Sadoyo 를 끝낸 뒤에도 그대로 남습니다. 키보드 설정 지원, 시스템 설정, 모든 자판 배열은 예전 키 이름을 계속 씁니다.",
        modifierRemapEnable: "이 키들 재배치",
        escapeFooter: "Control Option Command Shift U 로 키보드를 되돌립니다. 지워지는 것은 Sadoyo 의 재배치뿐입니다. 이 키는 고정이라 어떤 줄도 다시 배정하거나 옮기거나 가져올 수 없습니다.",
        accessibility: "Vim 키보드는 키 입력을 보내려면 손쉬운 사용 권한이 필요합니다.",
        openAccessibility: "손쉬운 사용 설정 열기",
        retry: "다시 확인",
        mappingClearedTitle: "키보드를 되돌렸습니다",
        mappingClearedBody: "Sadoyo 는 자기 수식 키 재배치만 지웠고, 다른 매핑은 건드리지 않았습니다.",
        mappingForeign: "다른 도구가 이 키보드를 이미 매핑하고 있습니다. Sadoyo 는 자기가 만들지 않은 매핑을 덮어쓰지 않습니다. 그 도구에서 지운 뒤 다시 켜십시오.",
        mappingRefused: "macOS 가 매핑, 읽기, 확인 읽기 중 하나를 거부했습니다. 키보드를 다시 연결하거나 Mac 을 재시작한 뒤 다시 켜십시오.",
        secureInputFooter: "비밀번호 필드, 보안 창, 로그인 창이 보안 입력을 잡고 있는 동안 키는 조용합니다. macOS 는 그 동안 합성 키 입력을 받지 않으며, 당신이 볼 수 없는 비밀번호에 들어간 키는 그대로 사라집니다.",
        shortcutColumn: "단축키",
        resetAction: "초기화",
        resetAllAction: "처음 키들로 모두 되돌리기",
        conflictsFooter: "두 줄이 같은 조합을 함께 쓸 수 없습니다. 앞의 줄이 키를 쓰고, 뒤의 줄은 등록되지 않습니다.",
        reservedFooter: "Control Option Command Shift U 는 비상 해제 키입니다. 어떤 줄도 가져올 수 없습니다.",
        unusableFooter: "여기에 나온 줄은 등록되지 않았습니다. 조합에 수식 키가 없거나, 다른 줄이 쓰고 있거나, 비상 해제 키입니다.",
        refusedFooter: "이 줄은 어디에도 등록되지 않았습니다. 그 키에는 다른 앱이 이미 응답하므로 누르면 다른 앱이 원하는 동작을 합니다. 다른 어떤 것도 쓰지 않는 조합에 줄을 기록하세요.",
        runningFooter: "지금 작동합니다. 키는 앞에 있는 앱으로 가고, 바꾼 키는 다음에 열 때 다시 읽습니다.",
        offFooter: "꺼짐. 어떤 앱에서도 키를 빼앗지 않습니다."
    )

    static let uk = VimKeyboardStrings(
        title: "Vim-клавіатура",
        subtitle: "Клавіші переміщення, виділення та видалення, в будь-якій програмі.",
        footer: "Кожен рядок є глобальною комбінацією, яка надсилає те натискання, яке програма на передньому плані вже розуміє, тому одні й ті самі клавіші працюють у текстовому полі, в терміналі, у полі браузера і в редакторі. Змінюйте будь-яку комбінацію: кожна комбінація потребує модифікатора, тому жодна звичайна клавіша в іншої програми не забирається. Потрібен дозвіл на спеціальні можливості.",
        enable: "Увімкнути Vim-клавіатуру",
        categoryNavigation: "Переміщення",
        categorySelection: "Виділення",
        categoryDeletion: "Видалення",
        categoryLineMotion: "Рух рядком",
        categoryCharacters: "Символи",
        categorySystem: "Система",
        emitsLabel: "Надсилає",
        modifierRemapTitle: "Перепризначення модифікаторів",
        modifierRemapFooter: "Caps Lock стає Control, а три ліві модифікатори обертаються: лівий Command стає лівим Shift, лівий Shift стає лівим Option, лівий Option стає лівим Command. Клавіші переміщуються у власному відображенні клавіатури, тому доходять до кожної програми, вікна входу й екрана завантаження та залишаються, коли Sadoyo завершено. Майстер налаштування клавіатури, системні параметри й будь-яка розкладка й далі називатимуть попередні клавіші.",
        modifierRemapEnable: "Перепризначити ці клавіші",
        escapeFooter: "Control Option Command Shift U повертає клавіатуру й прибирає лише перепризначення Sadoyo. Клавіша незмінна: жоден рядок не може її перепризначити, перенести чи зайняти.",
        accessibility: "Vim-клавіатурі потрібен дозвіл на спеціальні можливості, щоб надсилати натискання.",
        openAccessibility: "Відкрити параметри спеціальних можливостей",
        retry: "Перевірити ще раз",
        mappingClearedTitle: "Клавіатуру повернуто",
        mappingClearedBody: "Sadoyo прибрав своє власне перепризначення модифікаторів і не чіпав інших.",
        mappingForeign: "Цю клавіатуру вже відображає інший інструмент, і Sadoyo не писатиме поверх чужого відображення. Приберіть його в тому інструменті, потім увімкніть це знову.",
        mappingRefused: "macOS відхилив відображення, читання чи перевірку читання. Перепідключіть клавіатуру або перезавантажте Mac, потім увімкніть це знову.",
        secureInputFooter: "Поки поле пароля, захищене вікно чи вікно входу тримає захищений ввід, клавіші мовчать: macOS у цей момент не приймає штучне натискання, а клавіша, що влучила в пароль, якого ви не бачите, втрачена.",
        shortcutColumn: "Комбінація",
        resetAction: "Скинути",
        resetAllAction: "Повернути всі початкові клавіші",
        conflictsFooter: "Два рядки не можуть займати одну комбінацію. Раніший рядок залишає клавішу, інший не реєструється.",
        reservedFooter: "Control Option Command Shift U належить аварійній клавіші. Жоден рядок її не займе.",
        unusableFooter: "Перелічені рядки не зареєстровані: у їхній комбінації немає модифікатора, її займає інший рядок, або це аварійна клавіша.",
        refusedFooter: "Цей рядок ні з ким не зареєстрований: на цю клавішу вже відгукується інша програма, тому натискання робить те, чого вона хоче. Запишіть рядок на комбінацію, яку більше ніхто не використовує.",
        runningFooter: "Працює зараз. Клавіші йдуть програмі на передньому плані, а змінену клавішу перечитується наступного запуску.",
        offFooter: "Вимкнено. Жодній програмі не забирається жодна клавіша."
    )

    static let zhHans = VimKeyboardStrings(
        title: "Vim 键盘",
        subtitle: "移动、选择和删除的按键，在所有 App 里都可用。",
        footer: "每一行都是一个全局快捷键，把前台 App 本就认识的按键发出去，所以同样的按键在文本框、终端、浏览器输入框和编辑器里都能用。你可以改任何组合：每个组合都需要修饰键，因此不会从其他 App 抢走裸键。需要辅助功能权限。",
        enable: "启用 Vim 键盘",
        categoryNavigation: "移动",
        categorySelection: "选择",
        categoryDeletion: "删除",
        categoryLineMotion: "行内移动",
        categoryCharacters: "字符",
        categorySystem: "系统",
        emitsLabel: "发送",
        modifierRemapTitle: "修饰键重映射",
        modifierRemapFooter: "Caps Lock 变成 Control，左手的三个修饰键轮换：左 Command 变左 Shift，左 Shift 变左 Option，左 Option 变左 Command。按键改在键盘自身的映射里，所以触及所有 App、登录窗口和启动画面，Sadoyo 退出后仍然保留。键盘设置助理、系统设置和任何键盘布局仍会显示原来的键名。",
        modifierRemapEnable: "重映射这些按键",
        escapeFooter: "Control Option Command Shift U 把键盘交还，并且只清除 Sadoyo 的重映射。这个键是固定的，任何一行都无法重新指定、移动或占用它。",
        accessibility: "Vim 键盘需要辅助功能权限才能发出按键。",
        openAccessibility: "打开辅助功能设置",
        retry: "重新检查",
        mappingClearedTitle: "键盘已交还",
        mappingClearedBody: "Sadoyo 清除了自己的修饰键重映射，没有动其他映射。",
        mappingForeign: "已有其他工具在重映射这块键盘，Sadoyo 不会改写不属于它的映射。请先在该工具中清除，再重新打开此项。",
        mappingRefused: "macOS 拒绝了该映射、读取或回读。请重新连接键盘或重启 Mac，再重新打开此项。",
        secureInputFooter: "当密码框、安全窗口或登录窗口占用安全输入时，按键保持沉默：macOS 那时不接受合成按键，打进你看不见的密码里的按键也就丢失了。",
        shortcutColumn: "快捷键",
        resetAction: "重置",
        resetAllAction: "全部恢复为出厂按键",
        conflictsFooter: "两行不能共用一个组合。靠前的一行保留该键，另一行不注册。",
        reservedFooter: "Control Option Command Shift U 属于应急键，任何一行都不能占用。",
        unusableFooter: "此处列出的行未注册：它们的组合没有修饰键，被另一行使用，或者是应急键。",
        refusedFooter: "这一行没有注册成功：其他应用已经响应这个按键，按下它只会做那个应用想做的事。请在没有任何其他应用使用的组合上记录这一行。",
        runningFooter: "正在工作。按键发给前台 App，你改过的键会在下次启动时重新读取。",
        offFooter: "已关闭。不会从任何 App 抢走按键。"
    )

    static let zhTW = VimKeyboardStrings(
        title: "Vim 鍵盤",
        subtitle: "移動、選擇與刪除的按鍵，在所有 App 中都能用。",
        footer: "每一行都是一個全域快捷鍵，把前景 App 本來就認識的按鍵發出去，所以同樣的按鍵在文字欄位、終端機、瀏覽器輸入欄與編輯器裡都能用。你可以改任何組合：每個組合都需要修飾鍵，因此不會從其他 App 搶走單純的按鍵。需要輔助使用權限。",
        enable: "啟用 Vim 鍵盤",
        categoryNavigation: "移動",
        categorySelection: "選擇",
        categoryDeletion: "刪除",
        categoryLineMotion: "行內移動",
        categoryCharacters: "字元",
        categorySystem: "系統",
        emitsLabel: "送出",
        modifierRemapTitle: "修飾鍵重新對應",
        modifierRemapFooter: "Caps Lock 變成 Control，左手的三個修飾鍵輪替：左 Command 變左 Shift，左 Shift 變左 Option，左 Option 變左 Command。按鍵改在鍵盤自身的對應裡，所以會觸及所有 App、登入視窗與開機畫面，Sadoyo 結束後仍然保留。鍵盤設定輔助程式、系統設定與任何鍵盤組態仍會顯示原本的鍵名。",
        modifierRemapEnable: "重新對應這些按鍵",
        escapeFooter: "Control Option Command Shift U 會交還鍵盤，並且只清除 Sadoyo 的重新對應。這個鍵是固定的，任何一行都無法重新指定、移動或佔用它。",
        accessibility: "Vim 鍵盤需要輔助使用權限才能發出按鍵。",
        openAccessibility: "開啟輔助使用設定",
        retry: "重新檢查",
        mappingClearedTitle: "鍵盤已交還",
        mappingClearedBody: "Sadoyo 清除了自己的修飾鍵重新對應，沒有動到其他對應。",
        mappingForeign: "已有其他工具在重新對應這塊鍵盤，Sadoyo 不會覆寫不屬於它的對應。請先在該工具中清除，再重新開啟此項。",
        mappingRefused: "macOS 拒絕了該對應、讀取或回讀。請重新連接鍵盤或重新啟動 Mac，再重新開啟此項。",
        secureInputFooter: "當密碼欄位、安全視窗或登入視窗佔用安全輸入時，按鍵保持沉默：macOS 那時不接受合成按鍵，打進你看不見的密碼裡的按鍵也就失落了。",
        shortcutColumn: "快捷鍵",
        resetAction: "重設",
        resetAllAction: "全部回復為原廠按鍵",
        conflictsFooter: "兩行不能共用一個組合。較前面的一行保留該鍵，另一行不會註冊。",
        reservedFooter: "Control Option Command Shift U 屬於緊急按鍵，任何一行都不能佔用。",
        unusableFooter: "此處列出的行未註冊：它們的組合沒有修飾鍵、被另一行使用，或是緊急按鍵。",
        refusedFooter: "這一行沒有註冊成功：其他應用程式已經回應這個按鍵，按下它只會做那個應用程式想做的事。請在沒有任何其他應用程式使用的組合上記錄這一行。",
        runningFooter: "作用中。按鍵會送給前景 App，你改過的按鍵會在下次啟動時重新讀取。",
        offFooter: "已關閉。不會從任何 App 搶走按鍵。"
    )

    static let zhHK = VimKeyboardStrings(
        title: "Vim 鍵盤",
        subtitle: "移動、選擇同刪除嘅按鍵，喺所有 App 都用到。",
        footer: "每一行都係一個全域快捷鍵，將前景 App 本來就識嘅按鍵發送出去，所以同一啲按鍵喺文字欄、終端機、瀏覽器輸入欄同編輯器都用得。你想改邊個組合都得：每個組合都要修飾鍵，所以唔會喺其他 App 搶走一個淨鍵。需要輔助使用權限。",
        enable: "啟用 Vim 鍵盤",
        categoryNavigation: "移動",
        categorySelection: "選擇",
        categoryDeletion: "刪除",
        categoryLineMotion: "行內移動",
        categoryCharacters: "字元",
        categorySystem: "系統",
        emitsLabel: "送出",
        modifierRemapTitle: "修飾鍵重新對應",
        modifierRemapFooter: "Caps Lock 變 Control，左手三個修飾鍵輪流：左 Command 變左 Shift，左 Shift 變左 Option，左 Option 變左 Command。按鍵喺鍵盤自己嘅對應入面改，所以會碰到所有 App、登入視窗同開機畫面，Sadoyo 收咗之後仍然保留。鍵盤設定輔助程式、系統設定同任何鍵盤佈局都會繼續用返舊鍵名。",
        modifierRemapEnable: "重新對應呢啲按鍵",
        escapeFooter: "Control Option Command Shift U 會交返鍵盤出嚟，而且淨係清除 Sadoyo 嘅重新對應。呢個鍵係固定嘅，任何一行都唔可以重新指派、移動或者佔用佢。",
        accessibility: "Vim 鍵盤需要輔助使用權限先可以發出按鍵。",
        openAccessibility: "開啟輔助使用設定",
        retry: "再次檢查",
        mappingClearedTitle: "鍵盤已交返",
        mappingClearedBody: "Sadoyo 清除咗自己嘅修飾鍵重新對應，冇郁過其他對應。",
        mappingForeign: "已經有其他工具喺度重新對應呢塊鍵盤，Sadoyo 唔會改寫唔係佢嘅對應。請喺嗰個工具清除，然後再開啟呢項。",
        mappingRefused: "macOS 拒絕咗對應、讀取或者讀返。請重新連接鍵盤或者重啟 Mac，然後再開啟呢項。",
        secureInputFooter: "當密碼欄、安全視窗或者登入視窗佔住安全輸入時，按鍵會沉默：macOS 嗰時唔會收合成按鍵，打入你睇唔到嘅密碼嘅按鍵就咁失咗。",
        shortcutColumn: "快捷鍵",
        resetAction: "重設",
        resetAllAction: "全部還返原廠按鍵",
        conflictsFooter: "兩行唔可以共用一個組合。較前嘅一行保留該鍵，另一行唔會註冊。",
        reservedFooter: "Control Option Command Shift U 屬於緊急鍵，任何一行都唔可以佔用。",
        unusableFooter: "呢度列出嘅行冇註冊：佢哋嘅組合冇修飾鍵、被另一行用緊，或者係緊急鍵。",
        refusedFooter: "呢一行冇註冊成功：其他應用已經回應呢個按鍵，撳佢只会做嗰個應用想嘅事。請喺冇其他應用使用嘅組合上記錄呢一行。",
        runningFooter: "而家喺度做。按鍵會送去前景 App，你改過嘅按鍵會喺下次啟動時再讀一次。",
        offFooter: "熄咗。唔會喺任何 App 搶走按鍵。"
    )
}
