// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// User-facing strings for the vendored Defi feature. English and
/// Simplified Chinese are translated; other locales fall back to English
/// until translated (the helper's own settings UI carries Defi's own
/// localization).
struct DefiFeatureStrings {
    let title: String
    let hubDescription: String
    let pageDescription: String
    let enableLabel: String
    let runningLabel: String
    let stoppedLabel: String
    let configPathLabel: String
    let revealConfig: String
    let openDefiMenuBar: String
    let permissionNote: String
    let layoutSection: String
    let inputSection: String
    let animationSection: String
    let gapsLabel: String
    let defaultColumnWidthLabel: String
    let animationEnabledLabel: String
    let focusFollowsMouseLabel: String
    let mouseFollowsFocusLabel: String
    let scrollGesturesLabel: String
    let modKeyLabel: String
    let rawConfigLabel: String
    let saveRawConfig: String
    let invalidConfig: String
    let configSaved: String
}

extension FeatureStrings {
    static func defi(_ language: AppLanguage) -> DefiFeatureStrings {
        switch language {
        case .enUS: return .enUS
        case .zhHans: return .zhHans
        default: return .enUS
        }
    }
}

extension DefiFeatureStrings {
    static let enUS = DefiFeatureStrings(
        title: "Defi",
        hubDescription: "Scrolling tiling window manager: columns of windows that scroll sideways, with workspaces, pinned columns and app rules.",
        pageDescription: "Defi lays out your windows as columns on a scrolling strip, the way Niri does on Linux. Sadoyo starts and stops the Defi helper app and edits its shared config file; the helper's own menu bar item opens Defi's full settings.",
        enableLabel: "Enable Defi",
        runningLabel: "Defi helper is running",
        stoppedLabel: "Defi helper is stopped",
        configPathLabel: "Config file",
        revealConfig: "Reveal in Finder",
        openDefiMenuBar: "Open Defi menu bar item",
        permissionNote: "On first start the Defi helper asks for Accessibility (and Input Monitoring for shortcuts) under its own name, Defi. Grant those to the helper, not to Sadoyo.",
        layoutSection: "Layout",
        inputSection: "Input",
        animationSection: "Animation",
        gapsLabel: "Gaps (pt)",
        defaultColumnWidthLabel: "Default column width",
        animationEnabledLabel: "Animate window movement",
        focusFollowsMouseLabel: "Focus follows mouse",
        mouseFollowsFocusLabel: "Mouse follows focus",
        scrollGesturesLabel: "Trackpad scroll gestures",
        modKeyLabel: "Modifier key (mod)",
        rawConfigLabel: "Raw config.toml",
        saveRawConfig: "Save config",
        invalidConfig: "The config does not parse. It was not saved.",
        configSaved: "Config saved. The running helper picks it up automatically."
    )

    static let zhHans = DefiFeatureStrings(
        title: "Defi",
        hubDescription: "滚动平铺窗口管理器：窗口按列排布并横向滚动，支持工作区、置顶列和应用规则。",
        pageDescription: "Defi 会把窗口排成一列列的滚动条带，就像 Linux 上的 Niri。Sadoyo 负责启动和停止 Defi 辅助应用并编辑其共享配置文件；Defi 菜单栏图标可以打开 Defi 自己的完整设置。",
        enableLabel: "启用 Defi",
        runningLabel: "Defi 辅助应用正在运行",
        stoppedLabel: "Defi 辅助应用已停止",
        configPathLabel: "配置文件",
        revealConfig: "在访达中显示",
        openDefiMenuBar: "打开 Defi 菜单栏图标",
        permissionNote: "首次启动时，Defi 辅助应用会以 Defi 的名义申请辅助功能（快捷键还需要输入监控）。请授予辅助应用，而不是 Sadoyo。",
        layoutSection: "布局",
        inputSection: "输入",
        animationSection: "动画",
        gapsLabel: "间距（pt）",
        defaultColumnWidthLabel: "默认列宽",
        animationEnabledLabel: "动画化窗口移动",
        focusFollowsMouseLabel: "焦点跟随鼠标",
        mouseFollowsFocusLabel: "鼠标跟随焦点",
        scrollGesturesLabel: "触控板滚动手势",
        modKeyLabel: "修饰键（mod）",
        rawConfigLabel: "原始 config.toml",
        saveRawConfig: "保存配置",
        invalidConfig: "配置文件无法解析，未保存。",
        configSaved: "配置已保存，正在运行的辅助应用会自动读取。"
    )
}
