// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// What a dictation session says, in the island.
///
/// The words belong to the session's state, and the session is a Talkify
/// thing: it is listening, finalizing, shaping, and it notices a microphone
/// that has gone quiet. The English is the fallback, as everywhere else.
struct TalkifyIslandStrings {
    let listening: String
    let latched: String
    let finalizing: String
    let shaping: String
    let deadMicrophone: String
    let cancelHint: String
    let pageName: String

    /// The caption naming the prompt the finished words are being shaped with.
    func shapingWith(_ promptName: String) -> String {
        shaping.replacingOccurrences(of: "%@", with: promptName)
    }
}

extension TalkifyIslandStrings {
    static func text(_ language: AppLanguage) -> TalkifyIslandStrings {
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

    static let enUS = TalkifyIslandStrings(
        listening: "Listening…",
        latched: "Listening (latched)",
        finalizing: "Finalizing…",
        shaping: "Shaping with %@",
        deadMicrophone: "No microphone audio",
        cancelHint: "Escape cancels",
        pageName: "Dictation"
    )
    static let ptBR = TalkifyIslandStrings(
        listening: "Ouvindo…",
        latched: "Ouvindo (fixo)",
        finalizing: "Finalizando…",
        shaping: "Ajustando com %@",
        deadMicrophone: "Sem áudio do microfone",
        cancelHint: "Esc cancela",
        pageName: "Ditado"
    )
    static let tr = TalkifyIslandStrings(
        listening: "Dinliyor…",
        latched: "Dinliyor (sabit)",
        finalizing: "Sonlandırılıyor…",
        shaping: "%@ ile şekillendiriliyor",
        deadMicrophone: "Mikrofon sesi yok",
        cancelHint: "Esc iptal eder",
        pageName: "Sesli yazım"
    )
    static let ru = TalkifyIslandStrings(
        listening: "Слушаю…",
        latched: "Слушаю (зафикс.)",
        finalizing: "Завершение…",
        shaping: "Обработка: %@",
        deadMicrophone: "Нет звука с микрофона",
        cancelHint: "Esc — отмена",
        pageName: "Диктовка"
    )
    static let es = TalkifyIslandStrings(
        listening: "Escuchando…",
        latched: "Escuchando (fijo)",
        finalizing: "Finalizando…",
        shaping: "Ajustando con %@",
        deadMicrophone: "No hay audio del micrófono",
        cancelHint: "Esc cancela",
        pageName: "Dictado"
    )
    static let sk = TalkifyIslandStrings(
        listening: "Počúvam…",
        latched: "Počúvam (zafixované)",
        finalizing: "Dokončuje sa…",
        shaping: "Spracuje sa pomocou %@",
        deadMicrophone: "Žiadny zvuk z mikrofónu",
        cancelHint: "Escape zruší",
        pageName: "Diktovanie"
    )
    static let de = TalkifyIslandStrings(
        listening: "Höre zu…",
        latched: "Höre zu (fixiert)",
        finalizing: "Abschluss…",
        shaping: "Formt mit %@",
        deadMicrophone: "Kein Mikrofon-Audio",
        cancelHint: "Escape bricht ab",
        pageName: "Diktat"
    )
    static let fr = TalkifyIslandStrings(
        listening: "À l'écoute…",
        latched: "À l'écoute (fixé)",
        finalizing: "Finalisation…",
        shaping: "Façonné avec %@",
        deadMicrophone: "Aucun son du micro",
        cancelHint: "Échap annule",
        pageName: "Dictée"
    )
    static let it = TalkifyIslandStrings(
        listening: "In ascolto…",
        latched: "In ascolto (fisso)",
        finalizing: "Finalizzazione…",
        shaping: "Elaborato con %@",
        deadMicrophone: "Nessun audio dal microfono",
        cancelHint: "Esc annulla",
        pageName: "Dettatura"
    )
    static let ja = TalkifyIslandStrings(
        listening: "聞き取り中…",
        latched: "聞き取り中（固定）",
        finalizing: "確定中…",
        shaping: "%@ で整えています",
        deadMicrophone: "マイクの音声がありません",
        cancelHint: "Escape でキャンセル",
        pageName: "口述"
    )
    static let ko = TalkifyIslandStrings(
        listening: "듣는 중…",
        latched: "듣는 중(고정)",
        finalizing: "마무리 중…",
        shaping: "%(으)로 다듬는 중",
        deadMicrophone: "마이크 소리 없음",
        cancelHint: "Escape로 취소",
        pageName: "받아쓰기"
    )
    static let zhHans = TalkifyIslandStrings(
        listening: "正在聆听…",
        latched: "正在聆听（已锁定）",
        finalizing: "正在完成…",
        shaping: "正在用%@整理",
        deadMicrophone: "没有麦克风音频",
        cancelHint: "按 Escape 取消",
        pageName: "听写"
    )
    static let zhTW = TalkifyIslandStrings(
        listening: "正在聆聽…",
        latched: "正在聆聽（已鎖定）",
        finalizing: "正在完成…",
        shaping: "正在用%@整理",
        deadMicrophone: "沒有麥克風音訊",
        cancelHint: "按 Escape 取消",
        pageName: "聽寫"
    )
    static let zhHK = TalkifyIslandStrings(
        listening: "正在聆聽…",
        latched: "正在聆聽（已鎖定）",
        finalizing: "正在完成…",
        shaping: "正在用%@整理",
        deadMicrophone: "冇麥克風音訊",
        cancelHint: "按 Escape 取消",
        pageName: "聽寫"
    )
    static let uk = TalkifyIslandStrings(
        listening: "Слухаю…",
        latched: "Слухаю (зафікс.)",
        finalizing: "Завершення…",
        shaping: "Оформлює через %@",
        deadMicrophone: "Немає звуку з мікрофона",
        cancelHint: "Esc скасовує",
        pageName: "Диктування"
    )
}
