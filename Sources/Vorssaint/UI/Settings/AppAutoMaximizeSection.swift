// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

/// The "Maximize on launch" section of the Window Management page: the switch
/// and the app list.
///
/// It is a section, not a page. The placement it runs is this page's own
/// Maximize, with this page's gaps, margins and Stage Manager rules, so the
/// control for "which apps" belongs where the rules for what "maximized" means
/// on this Mac already are.
struct AppAutoMaximizeSection: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var permissions = Permissions.shared
    @ObservedObject private var apps = AppAutoMaximizeApps.shared

    @AppStorage(DefaultsKey.appAutoMaximizeEnabled) private var enabled = false

    private var text: AppAutoMaximizeStrings { FeatureStrings.appAutoMaximize(l10n.language) }

    var body: some View {
        Toggle(isOn: $enabled) {
            Text(text.enable)
        }
        .onChange(of: enabled) { _, value in
            AppAutoMaximizeService.shared.syncWithPreferences()
            if value, !permissions.accessibility {
                permissions.requestAccessibility()
            }
        }

        Text(text.caption)
            .font(.caption)
            .foregroundStyle(.secondary)

        AppBundleList(title: text.listTitle,
                      caption: text.caption,
                      addTitle: text.addButton,
                      removeLabel: text.removeButton,
                      bundleIDs: apps.apps,
                      onAdd: {
                          apps.add($0)
                          AppAutoMaximizeService.shared.syncWithPreferences()
                      },
                      onRemove: {
                          apps.remove($0)
                          AppAutoMaximizeService.shared.syncWithPreferences()
                      }) { bundleID in
            Button(role: .destructive) {
                apps.remove(bundleID)
                AppAutoMaximizeService.shared.syncWithPreferences()
            } label: {
                Text(text.removeButton)
            }
        }
    }
}
