// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// Localized copy for the app-wide quit confirmation.
enum QuitConfirmationStrings {
    static func title(appName: String, language: AppLanguage) -> String {
        let format: String
        switch language {
        case .enUS: format = "Quit %@?"
        case .ptBR: format = "Sair do %@?"
        case .tr: format = "%@ uygulamasından çıkılsın mı?"
        case .ru: format = "Выйти из %@?"
        case .es: format = "¿Salir de %@?"
        case .sk: format = "Ukončiť %@?"
        case .de: format = "%@ beenden?"
        case .fr: format = "Quitter %@ ?"
        case .it: format = "Uscire da %@?"
        case .ja: format = "%@を終了しますか？"
        case .ko: format = "%@을(를) 종료할까요?"
        case .uk: format = "Вийти з %@?"
        case .zhHans: format = "退出 %@？"
        case .zhTW: format = "結束 %@？"
        case .zhHK: format = "結束 %@？"
        }
        return String(format: format, appName)
    }

    static func message(language: AppLanguage) -> String {
        switch language {
        case .enUS: return "Are you sure you want to quit?"
        case .ptBR: return "Tem certeza de que deseja sair?"
        case .tr: return "Çıkmak istediğinizden emin misiniz?"
        case .ru: return "Вы действительно хотите выйти?"
        case .es: return "¿Seguro que quieres salir?"
        case .sk: return "Naozaj chcete ukončiť aplikáciu?"
        case .de: return "Möchtest du die App wirklich beenden?"
        case .fr: return "Voulez-vous vraiment quitter l’app ?"
        case .it: return "Vuoi davvero uscire dall’app?"
        case .ja: return "本当にアプリを終了しますか？"
        case .ko: return "정말 앱을 종료하시겠습니까?"
        case .uk: return "Ви справді хочете вийти?"
        case .zhHans: return "确定要退出吗？"
        case .zhTW: return "確定要結束嗎？"
        case .zhHK: return "確定要結束嗎？"
        }
    }

    static func no(language: AppLanguage) -> String {
        switch language {
        case .enUS: return "No"
        case .ptBR: return "Não"
        case .tr: return "Hayır"
        case .ru: return "Нет"
        case .es: return "No"
        case .sk: return "Nie"
        case .de: return "Nein"
        case .fr: return "Non"
        case .it: return "No"
        case .ja: return "いいえ"
        case .ko: return "아니요"
        case .uk: return "Ні"
        case .zhHans: return "否"
        case .zhTW: return "否"
        case .zhHK: return "否"
        }
    }

    static func yesQuit(language: AppLanguage) -> String {
        switch language {
        case .enUS: return "Yes, Quit"
        case .ptBR: return "Sim, sair"
        case .tr: return "Evet, çık"
        case .ru: return "Да, выйти"
        case .es: return "Sí, salir"
        case .sk: return "Áno, ukončiť"
        case .de: return "Ja, beenden"
        case .fr: return "Oui, quitter"
        case .it: return "Sì, esci"
        case .ja: return "はい、終了"
        case .ko: return "예, 종료"
        case .uk: return "Так, вийти"
        case .zhHans: return "是，退出"
        case .zhTW: return "是，結束"
        case .zhHK: return "是，結束"
        }
    }
}
