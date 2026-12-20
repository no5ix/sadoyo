// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// The words of the Thaw window-manager feature: its Features hub tile, its
/// settings page, and the menu bar dropdown. Thaw is vendored from the upstream
/// Thaw window manager and only its dependency-light modules compile in this
/// build, so the sentences never promise live window snapping or tiling.
///
/// Thaw upstream ships no translations, and this is a private-use, educational
/// import (see ThirdPartyNotices/Thaw-NOTICE.txt), so the feature-specific
/// sentences below stay English in every language. Only labels that name no
/// feature and state no reason (the permission heading, "Open Privacy &
/// Security…", "Settings…" and "Quit Sadoyo") reuse VV's localized words
/// verbatim, so those read in the user's language.
struct ThawFeatureStrings {

    let title: String
    let hubDescription: String
    let toggleName: String
    let caption: String
    let runningNow: String
    let notRunning: String
    let needsPermissions: String
    let engineHeading: String
    let engineNotice: String
    let engineStatusLabel: String
    let engineUnavailable: String
    let configurationHeading: String
    let openConfiguration: String
    let permissionsHeading: String
    let accessibilityPermission: String
    let screenRecordingPermission: String
    let menuMasterCaption: String
    let menuEngineNotice: String
    let menuPermissionsHeading: String
    let menuOpenPrivacy: String
    let menuSettings: String
    let menuQuit: String
}

extension FeatureStrings {
    static func thaw(_ language: AppLanguage) -> ThawFeatureStrings {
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

extension ThawFeatureStrings {
    static let enUS = ThawFeatureStrings(
        title: "Thaw Window Manager",
        hubDescription: "Thaw’s window snapping, tiling and keyboard navigation, imported for study. The window-management engine is not enabled in this build.",
        toggleName: "Turn on Thaw Window Manager",
        caption: "Sadoyo loads the vendored Thaw modules and adds Thaw’s menu bar item and this page. It runs on every launch while this switch is on.",
        runningNow: "Thaw is loaded, engine not enabled",
        notRunning: "Turn this on to load the Thaw modules.",
        needsPermissions: "Thaw asks for Accessibility and Screen Recording for its window management. Grant them in Privacy & Security, then reopen this switch.",
        engineHeading: "Window-management engine",
        engineNotice: "Window snapping, tiling and Space switching are not enabled in this build. Thaw is vendored for study, and only its dependency-light modules are compiled: the engine needs helper services and macOS APIs this build does not ship.",
        engineStatusLabel: "Engine",
        engineUnavailable: "Not enabled in this build",
        configurationHeading: "Configuration",
        openConfiguration: "Open Thaw Configuration",
        permissionsHeading: "Permissions",
        accessibilityPermission: "Accessibility so Thaw can read and move windows",
        screenRecordingPermission: "Screen Recording so Thaw can see window frames on screen",
        menuMasterCaption: "Loads the Thaw modules and this menu",
        menuEngineNotice: "Window snapping and tiling are not enabled in this build",
        menuPermissionsHeading: "Permissions",
        menuOpenPrivacy: "Open Privacy & Security…",
        menuSettings: "Settings…",
        menuQuit: "Quit Sadoyo",
    )

    static let ptBR = ThawFeatureStrings(
        title: "Thaw Window Manager",
        hubDescription: "Thaw’s window snapping, tiling and keyboard navigation, imported for study. The window-management engine is not enabled in this build.",
        toggleName: "Turn on Thaw Window Manager",
        caption: "Sadoyo loads the vendored Thaw modules and adds Thaw’s menu bar item and this page. It runs on every launch while this switch is on.",
        runningNow: "Thaw is loaded, engine not enabled",
        notRunning: "Turn this on to load the Thaw modules.",
        needsPermissions: "Thaw asks for Accessibility and Screen Recording for its window management. Grant them in Privacy & Security, then reopen this switch.",
        engineHeading: "Window-management engine",
        engineNotice: "Window snapping, tiling and Space switching are not enabled in this build. Thaw is vendored for study, and only its dependency-light modules are compiled: the engine needs helper services and macOS APIs this build does not ship.",
        engineStatusLabel: "Engine",
        engineUnavailable: "Not enabled in this build",
        configurationHeading: "Configuration",
        openConfiguration: "Open Thaw Configuration",
        permissionsHeading: "Permissões",
        accessibilityPermission: "Accessibility so Thaw can read and move windows",
        screenRecordingPermission: "Screen Recording so Thaw can see window frames on screen",
        menuMasterCaption: "Loads the Thaw modules and this menu",
        menuEngineNotice: "Window snapping and tiling are not enabled in this build",
        menuPermissionsHeading: "Permissões",
        menuOpenPrivacy: "Abrir Privacidade e Segurança…",
        menuSettings: "Ajustes…",
        menuQuit: "Sair do Sadoyo",
    )

    static let tr = ThawFeatureStrings(
        title: "Thaw Window Manager",
        hubDescription: "Thaw’s window snapping, tiling and keyboard navigation, imported for study. The window-management engine is not enabled in this build.",
        toggleName: "Turn on Thaw Window Manager",
        caption: "Sadoyo loads the vendored Thaw modules and adds Thaw’s menu bar item and this page. It runs on every launch while this switch is on.",
        runningNow: "Thaw is loaded, engine not enabled",
        notRunning: "Turn this on to load the Thaw modules.",
        needsPermissions: "Thaw asks for Accessibility and Screen Recording for its window management. Grant them in Privacy & Security, then reopen this switch.",
        engineHeading: "Window-management engine",
        engineNotice: "Window snapping, tiling and Space switching are not enabled in this build. Thaw is vendored for study, and only its dependency-light modules are compiled: the engine needs helper services and macOS APIs this build does not ship.",
        engineStatusLabel: "Engine",
        engineUnavailable: "Not enabled in this build",
        configurationHeading: "Configuration",
        openConfiguration: "Open Thaw Configuration",
        permissionsHeading: "İzinler",
        accessibilityPermission: "Accessibility so Thaw can read and move windows",
        screenRecordingPermission: "Screen Recording so Thaw can see window frames on screen",
        menuMasterCaption: "Loads the Thaw modules and this menu",
        menuEngineNotice: "Window snapping and tiling are not enabled in this build",
        menuPermissionsHeading: "İzinler",
        menuOpenPrivacy: "Gizlilik ve Güvenliği Aç…",
        menuSettings: "Ayarlar…",
        menuQuit: "Sadoyo’dan çık",
    )

    static let ru = ThawFeatureStrings(
        title: "Thaw Window Manager",
        hubDescription: "Thaw’s window snapping, tiling and keyboard navigation, imported for study. The window-management engine is not enabled in this build.",
        toggleName: "Turn on Thaw Window Manager",
        caption: "Sadoyo loads the vendored Thaw modules and adds Thaw’s menu bar item and this page. It runs on every launch while this switch is on.",
        runningNow: "Thaw is loaded, engine not enabled",
        notRunning: "Turn this on to load the Thaw modules.",
        needsPermissions: "Thaw asks for Accessibility and Screen Recording for its window management. Grant them in Privacy & Security, then reopen this switch.",
        engineHeading: "Window-management engine",
        engineNotice: "Window snapping, tiling and Space switching are not enabled in this build. Thaw is vendored for study, and only its dependency-light modules are compiled: the engine needs helper services and macOS APIs this build does not ship.",
        engineStatusLabel: "Engine",
        engineUnavailable: "Not enabled in this build",
        configurationHeading: "Configuration",
        openConfiguration: "Open Thaw Configuration",
        permissionsHeading: "Разрешения",
        accessibilityPermission: "Accessibility so Thaw can read and move windows",
        screenRecordingPermission: "Screen Recording so Thaw can see window frames on screen",
        menuMasterCaption: "Loads the Thaw modules and this menu",
        menuEngineNotice: "Window snapping and tiling are not enabled in this build",
        menuPermissionsHeading: "Разрешения",
        menuOpenPrivacy: "Открыть «Конфиденциальность»…",
        menuSettings: "Настройки…",
        menuQuit: "Выйти из Sadoyo",
    )

    static let es = ThawFeatureStrings(
        title: "Thaw Window Manager",
        hubDescription: "Thaw’s window snapping, tiling and keyboard navigation, imported for study. The window-management engine is not enabled in this build.",
        toggleName: "Turn on Thaw Window Manager",
        caption: "Sadoyo loads the vendored Thaw modules and adds Thaw’s menu bar item and this page. It runs on every launch while this switch is on.",
        runningNow: "Thaw is loaded, engine not enabled",
        notRunning: "Turn this on to load the Thaw modules.",
        needsPermissions: "Thaw asks for Accessibility and Screen Recording for its window management. Grant them in Privacy & Security, then reopen this switch.",
        engineHeading: "Window-management engine",
        engineNotice: "Window snapping, tiling and Space switching are not enabled in this build. Thaw is vendored for study, and only its dependency-light modules are compiled: the engine needs helper services and macOS APIs this build does not ship.",
        engineStatusLabel: "Engine",
        engineUnavailable: "Not enabled in this build",
        configurationHeading: "Configuration",
        openConfiguration: "Open Thaw Configuration",
        permissionsHeading: "Permisos",
        accessibilityPermission: "Accessibility so Thaw can read and move windows",
        screenRecordingPermission: "Screen Recording so Thaw can see window frames on screen",
        menuMasterCaption: "Loads the Thaw modules and this menu",
        menuEngineNotice: "Window snapping and tiling are not enabled in this build",
        menuPermissionsHeading: "Permisos",
        menuOpenPrivacy: "Abrir Privacidad y Seguridad…",
        menuSettings: "Ajustes…",
        menuQuit: "Salir de Sadoyo",
    )

    static let sk = ThawFeatureStrings(
        title: "Thaw Window Manager",
        hubDescription: "Thaw’s window snapping, tiling and keyboard navigation, imported for study. The window-management engine is not enabled in this build.",
        toggleName: "Turn on Thaw Window Manager",
        caption: "Sadoyo loads the vendored Thaw modules and adds Thaw’s menu bar item and this page. It runs on every launch while this switch is on.",
        runningNow: "Thaw is loaded, engine not enabled",
        notRunning: "Turn this on to load the Thaw modules.",
        needsPermissions: "Thaw asks for Accessibility and Screen Recording for its window management. Grant them in Privacy & Security, then reopen this switch.",
        engineHeading: "Window-management engine",
        engineNotice: "Window snapping, tiling and Space switching are not enabled in this build. Thaw is vendored for study, and only its dependency-light modules are compiled: the engine needs helper services and macOS APIs this build does not ship.",
        engineStatusLabel: "Engine",
        engineUnavailable: "Not enabled in this build",
        configurationHeading: "Configuration",
        openConfiguration: "Open Thaw Configuration",
        permissionsHeading: "Oprávnenia",
        accessibilityPermission: "Accessibility so Thaw can read and move windows",
        screenRecordingPermission: "Screen Recording so Thaw can see window frames on screen",
        menuMasterCaption: "Loads the Thaw modules and this menu",
        menuEngineNotice: "Window snapping and tiling are not enabled in this build",
        menuPermissionsHeading: "Oprávnenia",
        menuOpenPrivacy: "Otvoriť Súkromie a zabezpečenie…",
        menuSettings: "Nastavenia…",
        menuQuit: "Ukončiť Sadoyo",
    )

    static let de = ThawFeatureStrings(
        title: "Thaw Window Manager",
        hubDescription: "Thaw’s window snapping, tiling and keyboard navigation, imported for study. The window-management engine is not enabled in this build.",
        toggleName: "Turn on Thaw Window Manager",
        caption: "Sadoyo loads the vendored Thaw modules and adds Thaw’s menu bar item and this page. It runs on every launch while this switch is on.",
        runningNow: "Thaw is loaded, engine not enabled",
        notRunning: "Turn this on to load the Thaw modules.",
        needsPermissions: "Thaw asks for Accessibility and Screen Recording for its window management. Grant them in Privacy & Security, then reopen this switch.",
        engineHeading: "Window-management engine",
        engineNotice: "Window snapping, tiling and Space switching are not enabled in this build. Thaw is vendored for study, and only its dependency-light modules are compiled: the engine needs helper services and macOS APIs this build does not ship.",
        engineStatusLabel: "Engine",
        engineUnavailable: "Not enabled in this build",
        configurationHeading: "Configuration",
        openConfiguration: "Open Thaw Configuration",
        permissionsHeading: "Berechtigungen",
        accessibilityPermission: "Accessibility so Thaw can read and move windows",
        screenRecordingPermission: "Screen Recording so Thaw can see window frames on screen",
        menuMasterCaption: "Loads the Thaw modules and this menu",
        menuEngineNotice: "Window snapping and tiling are not enabled in this build",
        menuPermissionsHeading: "Berechtigungen",
        menuOpenPrivacy: "Privatsphäre & Sicherheit öffnen…",
        menuSettings: "Einstellungen…",
        menuQuit: "Sadoyo beenden",
    )

    static let fr = ThawFeatureStrings(
        title: "Thaw Window Manager",
        hubDescription: "Thaw’s window snapping, tiling and keyboard navigation, imported for study. The window-management engine is not enabled in this build.",
        toggleName: "Turn on Thaw Window Manager",
        caption: "Sadoyo loads the vendored Thaw modules and adds Thaw’s menu bar item and this page. It runs on every launch while this switch is on.",
        runningNow: "Thaw is loaded, engine not enabled",
        notRunning: "Turn this on to load the Thaw modules.",
        needsPermissions: "Thaw asks for Accessibility and Screen Recording for its window management. Grant them in Privacy & Security, then reopen this switch.",
        engineHeading: "Window-management engine",
        engineNotice: "Window snapping, tiling and Space switching are not enabled in this build. Thaw is vendored for study, and only its dependency-light modules are compiled: the engine needs helper services and macOS APIs this build does not ship.",
        engineStatusLabel: "Engine",
        engineUnavailable: "Not enabled in this build",
        configurationHeading: "Configuration",
        openConfiguration: "Open Thaw Configuration",
        permissionsHeading: "Autorisations",
        accessibilityPermission: "Accessibility so Thaw can read and move windows",
        screenRecordingPermission: "Screen Recording so Thaw can see window frames on screen",
        menuMasterCaption: "Loads the Thaw modules and this menu",
        menuEngineNotice: "Window snapping and tiling are not enabled in this build",
        menuPermissionsHeading: "Autorisations",
        menuOpenPrivacy: "Ouvrir Confidentialité et sécurité…",
        menuSettings: "Réglages…",
        menuQuit: "Quitter Sadoyo",
    )

    static let it = ThawFeatureStrings(
        title: "Thaw Window Manager",
        hubDescription: "Thaw’s window snapping, tiling and keyboard navigation, imported for study. The window-management engine is not enabled in this build.",
        toggleName: "Turn on Thaw Window Manager",
        caption: "Sadoyo loads the vendored Thaw modules and adds Thaw’s menu bar item and this page. It runs on every launch while this switch is on.",
        runningNow: "Thaw is loaded, engine not enabled",
        notRunning: "Turn this on to load the Thaw modules.",
        needsPermissions: "Thaw asks for Accessibility and Screen Recording for its window management. Grant them in Privacy & Security, then reopen this switch.",
        engineHeading: "Window-management engine",
        engineNotice: "Window snapping, tiling and Space switching are not enabled in this build. Thaw is vendored for study, and only its dependency-light modules are compiled: the engine needs helper services and macOS APIs this build does not ship.",
        engineStatusLabel: "Engine",
        engineUnavailable: "Not enabled in this build",
        configurationHeading: "Configuration",
        openConfiguration: "Open Thaw Configuration",
        permissionsHeading: "Autorizzazioni",
        accessibilityPermission: "Accessibility so Thaw can read and move windows",
        screenRecordingPermission: "Screen Recording so Thaw can see window frames on screen",
        menuMasterCaption: "Loads the Thaw modules and this menu",
        menuEngineNotice: "Window snapping and tiling are not enabled in this build",
        menuPermissionsHeading: "Autorizzazioni",
        menuOpenPrivacy: "Apri Privacy e Sicurezza…",
        menuSettings: "Impostazioni…",
        menuQuit: "Esci da Sadoyo",
    )

    static let ja = ThawFeatureStrings(
        title: "Thaw Window Manager",
        hubDescription: "Thaw’s window snapping, tiling and keyboard navigation, imported for study. The window-management engine is not enabled in this build.",
        toggleName: "Turn on Thaw Window Manager",
        caption: "Sadoyo loads the vendored Thaw modules and adds Thaw’s menu bar item and this page. It runs on every launch while this switch is on.",
        runningNow: "Thaw is loaded, engine not enabled",
        notRunning: "Turn this on to load the Thaw modules.",
        needsPermissions: "Thaw asks for Accessibility and Screen Recording for its window management. Grant them in Privacy & Security, then reopen this switch.",
        engineHeading: "Window-management engine",
        engineNotice: "Window snapping, tiling and Space switching are not enabled in this build. Thaw is vendored for study, and only its dependency-light modules are compiled: the engine needs helper services and macOS APIs this build does not ship.",
        engineStatusLabel: "Engine",
        engineUnavailable: "Not enabled in this build",
        configurationHeading: "Configuration",
        openConfiguration: "Open Thaw Configuration",
        permissionsHeading: "権限",
        accessibilityPermission: "Accessibility so Thaw can read and move windows",
        screenRecordingPermission: "Screen Recording so Thaw can see window frames on screen",
        menuMasterCaption: "Loads the Thaw modules and this menu",
        menuEngineNotice: "Window snapping and tiling are not enabled in this build",
        menuPermissionsHeading: "権限",
        menuOpenPrivacy: "プライバシーとセキュリティを開く…",
        menuSettings: "設定…",
        menuQuit: "Sadoyoを終了",
    )

    static let ko = ThawFeatureStrings(
        title: "Thaw Window Manager",
        hubDescription: "Thaw’s window snapping, tiling and keyboard navigation, imported for study. The window-management engine is not enabled in this build.",
        toggleName: "Turn on Thaw Window Manager",
        caption: "Sadoyo loads the vendored Thaw modules and adds Thaw’s menu bar item and this page. It runs on every launch while this switch is on.",
        runningNow: "Thaw is loaded, engine not enabled",
        notRunning: "Turn this on to load the Thaw modules.",
        needsPermissions: "Thaw asks for Accessibility and Screen Recording for its window management. Grant them in Privacy & Security, then reopen this switch.",
        engineHeading: "Window-management engine",
        engineNotice: "Window snapping, tiling and Space switching are not enabled in this build. Thaw is vendored for study, and only its dependency-light modules are compiled: the engine needs helper services and macOS APIs this build does not ship.",
        engineStatusLabel: "Engine",
        engineUnavailable: "Not enabled in this build",
        configurationHeading: "Configuration",
        openConfiguration: "Open Thaw Configuration",
        permissionsHeading: "권한",
        accessibilityPermission: "Accessibility so Thaw can read and move windows",
        screenRecordingPermission: "Screen Recording so Thaw can see window frames on screen",
        menuMasterCaption: "Loads the Thaw modules and this menu",
        menuEngineNotice: "Window snapping and tiling are not enabled in this build",
        menuPermissionsHeading: "권한",
        menuOpenPrivacy: "프라이버시 및 보안 열기…",
        menuSettings: "설정…",
        menuQuit: "Sadoyo 종료",
    )

    static let uk = ThawFeatureStrings(
        title: "Thaw Window Manager",
        hubDescription: "Thaw’s window snapping, tiling and keyboard navigation, imported for study. The window-management engine is not enabled in this build.",
        toggleName: "Turn on Thaw Window Manager",
        caption: "Sadoyo loads the vendored Thaw modules and adds Thaw’s menu bar item and this page. It runs on every launch while this switch is on.",
        runningNow: "Thaw is loaded, engine not enabled",
        notRunning: "Turn this on to load the Thaw modules.",
        needsPermissions: "Thaw asks for Accessibility and Screen Recording for its window management. Grant them in Privacy & Security, then reopen this switch.",
        engineHeading: "Window-management engine",
        engineNotice: "Window snapping, tiling and Space switching are not enabled in this build. Thaw is vendored for study, and only its dependency-light modules are compiled: the engine needs helper services and macOS APIs this build does not ship.",
        engineStatusLabel: "Engine",
        engineUnavailable: "Not enabled in this build",
        configurationHeading: "Configuration",
        openConfiguration: "Open Thaw Configuration",
        permissionsHeading: "Дозволи",
        accessibilityPermission: "Accessibility so Thaw can read and move windows",
        screenRecordingPermission: "Screen Recording so Thaw can see window frames on screen",
        menuMasterCaption: "Loads the Thaw modules and this menu",
        menuEngineNotice: "Window snapping and tiling are not enabled in this build",
        menuPermissionsHeading: "Дозволи",
        menuOpenPrivacy: "Відкрити «Приватність і безпека»…",
        menuSettings: "Налаштування…",
        menuQuit: "Вийти з Sadoyo",
    )

    static let zhHans = ThawFeatureStrings(
        title: "Thaw Window Manager",
        hubDescription: "Thaw’s window snapping, tiling and keyboard navigation, imported for study. The window-management engine is not enabled in this build.",
        toggleName: "Turn on Thaw Window Manager",
        caption: "Sadoyo loads the vendored Thaw modules and adds Thaw’s menu bar item and this page. It runs on every launch while this switch is on.",
        runningNow: "Thaw is loaded, engine not enabled",
        notRunning: "Turn this on to load the Thaw modules.",
        needsPermissions: "Thaw asks for Accessibility and Screen Recording for its window management. Grant them in Privacy & Security, then reopen this switch.",
        engineHeading: "Window-management engine",
        engineNotice: "Window snapping, tiling and Space switching are not enabled in this build. Thaw is vendored for study, and only its dependency-light modules are compiled: the engine needs helper services and macOS APIs this build does not ship.",
        engineStatusLabel: "Engine",
        engineUnavailable: "Not enabled in this build",
        configurationHeading: "Configuration",
        openConfiguration: "Open Thaw Configuration",
        permissionsHeading: "权限",
        accessibilityPermission: "Accessibility so Thaw can read and move windows",
        screenRecordingPermission: "Screen Recording so Thaw can see window frames on screen",
        menuMasterCaption: "Loads the Thaw modules and this menu",
        menuEngineNotice: "Window snapping and tiling are not enabled in this build",
        menuPermissionsHeading: "权限",
        menuOpenPrivacy: "打开“隐私与安全性”…",
        menuSettings: "设置…",
        menuQuit: "退出 Sadoyo",
    )

    static let zhTW = ThawFeatureStrings(
        title: "Thaw Window Manager",
        hubDescription: "Thaw’s window snapping, tiling and keyboard navigation, imported for study. The window-management engine is not enabled in this build.",
        toggleName: "Turn on Thaw Window Manager",
        caption: "Sadoyo loads the vendored Thaw modules and adds Thaw’s menu bar item and this page. It runs on every launch while this switch is on.",
        runningNow: "Thaw is loaded, engine not enabled",
        notRunning: "Turn this on to load the Thaw modules.",
        needsPermissions: "Thaw asks for Accessibility and Screen Recording for its window management. Grant them in Privacy & Security, then reopen this switch.",
        engineHeading: "Window-management engine",
        engineNotice: "Window snapping, tiling and Space switching are not enabled in this build. Thaw is vendored for study, and only its dependency-light modules are compiled: the engine needs helper services and macOS APIs this build does not ship.",
        engineStatusLabel: "Engine",
        engineUnavailable: "Not enabled in this build",
        configurationHeading: "Configuration",
        openConfiguration: "Open Thaw Configuration",
        permissionsHeading: "權限",
        accessibilityPermission: "Accessibility so Thaw can read and move windows",
        screenRecordingPermission: "Screen Recording so Thaw can see window frames on screen",
        menuMasterCaption: "Loads the Thaw modules and this menu",
        menuEngineNotice: "Window snapping and tiling are not enabled in this build",
        menuPermissionsHeading: "權限",
        menuOpenPrivacy: "開啟「隱私與安全性」…",
        menuSettings: "設定…",
        menuQuit: "結束 Sadoyo",
    )

    static let zhHK = ThawFeatureStrings(
        title: "Thaw Window Manager",
        hubDescription: "Thaw’s window snapping, tiling and keyboard navigation, imported for study. The window-management engine is not enabled in this build.",
        toggleName: "Turn on Thaw Window Manager",
        caption: "Sadoyo loads the vendored Thaw modules and adds Thaw’s menu bar item and this page. It runs on every launch while this switch is on.",
        runningNow: "Thaw is loaded, engine not enabled",
        notRunning: "Turn this on to load the Thaw modules.",
        needsPermissions: "Thaw asks for Accessibility and Screen Recording for its window management. Grant them in Privacy & Security, then reopen this switch.",
        engineHeading: "Window-management engine",
        engineNotice: "Window snapping, tiling and Space switching are not enabled in this build. Thaw is vendored for study, and only its dependency-light modules are compiled: the engine needs helper services and macOS APIs this build does not ship.",
        engineStatusLabel: "Engine",
        engineUnavailable: "Not enabled in this build",
        configurationHeading: "Configuration",
        openConfiguration: "Open Thaw Configuration",
        permissionsHeading: "權限",
        accessibilityPermission: "Accessibility so Thaw can read and move windows",
        screenRecordingPermission: "Screen Recording so Thaw can see window frames on screen",
        menuMasterCaption: "Loads the Thaw modules and this menu",
        menuEngineNotice: "Window snapping and tiling are not enabled in this build",
        menuPermissionsHeading: "權限",
        menuOpenPrivacy: "開啟「隱私與安全性」…",
        menuSettings: "設定…",
        menuQuit: "結束 Sadoyo",
    )

}