// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import SwiftUI

/// The download window's content, ported from the standalone MediaDownloader
/// app's ContentView: the capsule input, the trim panel and the history
/// panel, with the same activation animation and the same keyboard routing
/// (Return copies, Command-Return opens trim, arrows walk the history, Tab
/// moves focus, the show-window shortcut refocuses the input).
struct MediaDownloaderRootView: View {
    @ObservedObject var service: MediaDownloaderService
    @ObservedObject private var l10n = L10n.shared

    @State private var inputAppeared = false
    @State private var trimAppeared = false
    @State private var historyAppeared = false
    @State private var displayedTrimSession: MediaDownloaderTrimSession?
    @State private var transitionGeneration = 0
    @State private var historySelectionIndex: Int?
    @State private var keyboardScrollIndex: Int?
    @State private var trimPlaybackCommand = 0
    @State private var copiedHistoryItemID: MediaDownloaderItem.ID?
    @State private var suppressHistoryHover = false

    private var text: MediaDownloaderFeatureStrings {
        FeatureStrings.mediaDownloader(l10n.language)
    }

    var body: some View {
        ZStack {
            Color.clear
            MediaDownloaderMouseMovementMonitor(
                isActive: suppressHistoryHover,
                onMouseMoved: restoreHistoryHover
            )
            .frame(width: 0, height: 0)

            VStack(spacing: 12) {
                MediaDownloaderInputView(
                    text: $service.inputText,
                    placeholder: text.inputPlaceholder,
                    isDownloading: service.isDownloading,
                    folderName: URL(fileURLWithPath: service.downloadFolderPath).lastPathComponent,
                    folderHelpTitle: text.folderHeading,
                    settingsTitle: text.menuSettings,
                    changeFolderTitle: text.menuChangeFolder,
                    clearHistoryTitle: text.menuClearHistory,
                    onSubmit: service.submitInput,
                    onPaste: service.handlePasteCandidate,
                    onChooseFolder: service.chooseDownloadFolder,
                    onClearHistory: service.clearHistory,
                    onOpenSettings: service.openSettings,
                    onFocusHistory: focusFirstHistoryItem
                )
                .opacity(inputAppeared ? 1 : 0)
                .blur(radius: inputAppeared ? 0 : 7)

                if let session = displayedTrimSession {
                    MediaDownloaderTrimPanelView(
                        session: session,
                        text: text,
                        playbackCommand: trimPlaybackCommand,
                        onClose: service.closeTrim,
                        onCopy: service.copyActiveTrim,
                        onSave: service.saveActiveTrim
                    )
                    .id(session.id)
                    .opacity(trimAppeared ? 1 : 0)
                    .scaleEffect(trimAppeared ? 1 : 0.985, anchor: .top)
                    .blur(radius: trimAppeared ? 0 : 7)
                    .offset(y: trimAppeared ? 0 : -8)
                }

                if !service.history.isEmpty {
                    MediaDownloaderHistoryListView(
                        items: service.history,
                        text: text,
                        onCopy: service.copyFile,
                        onReveal: service.revealInFinder,
                        onOpenSource: service.openSourceURL,
                        onDelete: service.deleteHistoryItem,
                        onEdit: service.editTrim,
                        selectedIndex: keyboardScrollIndex,
                        selectedItemID: selectedHistoryItem?.id,
                        copiedItemID: copiedHistoryItemID,
                        onMarkCopied: markHistoryItemCopied,
                        onHoverItem: selectHistoryItemFromHover,
                        suppressHoverHighlight: suppressHistoryHover
                    )
                    .opacity(historyAppeared ? 1 : 0)
                    .scaleEffect(historyAppeared ? 1 : 0.985, anchor: .top)
                    .blur(radius: historyAppeared ? 0 : 5)
                    .offset(y: historyAppeared ? 0 : -8)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .padding(.top, 56)
            .padding(.bottom, 56)
        }
        .onAppear {
            installKeyboardRouter()
            runActivationAnimation()
            focusInputField()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            installKeyboardRouter()
            runActivationAnimation()
            focusInputField()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in
            inputAppeared = false
            trimAppeared = false
            historyAppeared = false
            historySelectionIndex = nil
            keyboardScrollIndex = nil
            suppressHistoryHover = false
        }
        .onReceive(service.$activeTrimSession) { session in
            runTrimModeTransition(to: session)
        }
        .onChange(of: service.history.count) { _, _ in
            normalizeHistorySelection()
            installKeyboardRouter()
        }
        .onChange(of: historySelectionIndex) { _, _ in
            installKeyboardRouter()
        }
        .onChange(of: displayedTrimSession?.id) { _, _ in
            installKeyboardRouter()
        }
        .animation(.easeOut(duration: 0.16), value: service.history)
    }

    private var selectedHistoryItem: MediaDownloaderItem? {
        guard let historySelectionIndex, service.history.indices.contains(historySelectionIndex) else {
            return nil
        }

        return service.history[historySelectionIndex]
    }

    private func runActivationAnimation() {
        let generation = nextTransitionGeneration()
        var transaction = Transaction()
        transaction.disablesAnimations = true

        withTransaction(transaction) {
            inputAppeared = false
            trimAppeared = false
            historyAppeared = false
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.03) {
            guard transitionGeneration == generation else { return }
            withAnimation(.easeOut(duration: 0.18)) {
                inputAppeared = true
            }
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
            guard transitionGeneration == generation else { return }
            if displayedTrimSession != nil {
                withAnimation(.easeOut(duration: 0.22)) {
                    trimAppeared = true
                }
            }
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + (displayedTrimSession == nil ? 0.12 : 0.22)) {
            guard transitionGeneration == generation else { return }
            withAnimation(.easeOut(duration: 0.22)) {
                historyAppeared = true
            }
        }
    }

    private func runTrimModeTransition(to session: MediaDownloaderTrimSession?) {
        guard session != nil || displayedTrimSession != nil else {
            return
        }

        let generation = nextTransitionGeneration()

        if let session, displayedTrimSession != nil {
            var transaction = Transaction()
            transaction.disablesAnimations = true

            withTransaction(transaction) {
                displayedTrimSession = session
                trimAppeared = true
                historyAppeared = true
            }

            return
        }

        withAnimation(.easeOut(duration: 0.12)) {
            historyAppeared = false
        }

        if session == nil {
            withAnimation(.easeOut(duration: 0.14)) {
                trimAppeared = false
            }

            DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
                guard transitionGeneration == generation else { return }
                displayedTrimSession = nil

                withAnimation(.easeOut(duration: 0.22)) {
                    historyAppeared = true
                }
            }

            return
        }

        withAnimation(.easeOut(duration: 0.12)) {
            trimAppeared = false
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
            guard transitionGeneration == generation else { return }

            displayedTrimSession = session
            withAnimation(.easeOut(duration: 0.2)) {
                trimAppeared = true
            }
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) {
            guard transitionGeneration == generation else { return }

            withAnimation(.easeOut(duration: 0.22)) {
                historyAppeared = true
            }
        }
    }

    private func nextTransitionGeneration() -> Int {
        transitionGeneration += 1
        return transitionGeneration
    }

    private func focusFirstHistoryItem() {
        guard !service.history.isEmpty else { return }
        historySelectionIndex = 0
        keyboardScrollIndex = 0
        suppressHistoryHover = true
    }

    private func selectPreviousHistoryItem() {
        guard !service.history.isEmpty else {
            historySelectionIndex = nil
            keyboardScrollIndex = nil
            return
        }

        let index = max((historySelectionIndex ?? 0) - 1, 0)
        historySelectionIndex = index
        keyboardScrollIndex = index
        suppressHistoryHover = true
    }

    private func selectNextHistoryItem() {
        guard !service.history.isEmpty else {
            historySelectionIndex = nil
            keyboardScrollIndex = nil
            return
        }

        let index = min((historySelectionIndex ?? 0) + 1, service.history.count - 1)
        historySelectionIndex = index
        keyboardScrollIndex = index
        suppressHistoryHover = true
    }

    private func selectHistoryItemFromHover(_ id: MediaDownloaderItem.ID) {
        guard !suppressHistoryHover else { return }
        guard let index = service.history.firstIndex(where: { $0.id == id }) else { return }
        historySelectionIndex = index
    }

    private func copySelectedHistoryItem() {
        guard let selectedHistoryItem else { return }
        service.copyFile(selectedHistoryItem)
        markHistoryItemCopied(selectedHistoryItem.id)
    }

    private func editSelectedHistoryItem() {
        guard let selectedHistoryItem else { return }
        service.editTrim(selectedHistoryItem)
    }

    private func markHistoryItemCopied(_ id: MediaDownloaderItem.ID) {
        copiedHistoryItemID = id

        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            if copiedHistoryItemID == id {
                copiedHistoryItemID = nil
            }
        }
    }

    private func normalizeHistorySelection() {
        guard let historySelectionIndex else { return }

        if service.history.isEmpty {
            self.historySelectionIndex = nil
            keyboardScrollIndex = nil
        } else if historySelectionIndex >= service.history.count {
            self.historySelectionIndex = service.history.count - 1
            keyboardScrollIndex = min(keyboardScrollIndex ?? service.history.count - 1, service.history.count - 1)
        } else if let keyboardScrollIndex, keyboardScrollIndex >= service.history.count {
            self.keyboardScrollIndex = service.history.count - 1
        }
    }

    private func focusInputField() {
        historySelectionIndex = nil
        keyboardScrollIndex = nil
        suppressHistoryHover = false

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.04) {
            guard let contentView = NSApp.keyWindow?.contentView,
                  let input = findInputField(in: contentView) else {
                return
            }

            NSApp.keyWindow?.makeFirstResponder(input)
        }
    }

    private func findInputField(in view: NSView) -> MediaDownloaderPastingField? {
        if let field = view as? MediaDownloaderPastingField {
            return field
        }

        for subview in view.subviews {
            if let field = findInputField(in: subview) {
                return field
            }
        }

        return nil
    }

    private func restoreHistoryHover() {
        suppressHistoryHover = false
    }

    private func installKeyboardRouter() {
        service.keyboardRouter.handler = { event in
            handleKeyboardEvent(event)
        }
    }

    private func handleKeyboardEvent(_ event: NSEvent) -> Bool {
        if event.keyCode == 49, displayedTrimSession != nil {
            trimPlaybackCommand += 1
            return true
        }

        if event.keyCode == 48 {
            if historySelectionIndex == nil {
                guard !service.history.isEmpty else { return false }
                focusFirstHistoryItem()
            } else {
                focusInputField()
            }
            return true
        }

        if service.showShortcut.matches(nsevent: event) {
            focusInputField()
            return true
        }

        guard historySelectionIndex != nil else { return false }

        if service.windowShortcut(for: .copy).matches(event) {
            copySelectedHistoryItem()
            return true
        }

        if service.windowShortcut(for: .openTrim).matches(event) {
            editSelectedHistoryItem()
            return true
        }

        switch event.keyCode {
        case 126 where event.modifierFlags.shortcutModifiers.isEmpty:
            selectPreviousHistoryItem()
        case 125 where event.modifierFlags.shortcutModifiers.isEmpty:
            selectNextHistoryItem()
        default:
            return false
        }

        return true
    }
}

private struct MediaDownloaderMouseMovementMonitor: NSViewRepresentable {
    let isActive: Bool
    let onMouseMoved: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> NSView {
        context.coordinator.update(isActive: isActive, onMouseMoved: onMouseMoved)
        context.coordinator.installMonitorIfNeeded()
        return NSView(frame: .zero)
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        context.coordinator.update(isActive: isActive, onMouseMoved: onMouseMoved)
    }

    static func dismantleNSView(_ nsView: NSView, coordinator: Coordinator) {
        coordinator.removeMonitor()
    }

    final class Coordinator {
        private var monitor: Any?
        private var isActive = false
        private var onMouseMoved: () -> Void = {}

        deinit {
            removeMonitor()
        }

        func update(isActive: Bool, onMouseMoved: @escaping () -> Void) {
            self.isActive = isActive
            self.onMouseMoved = onMouseMoved
        }

        func installMonitorIfNeeded() {
            guard monitor == nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .mouseMoved) { [weak self] event in
                guard let self else { return event }
                if isActive {
                    onMouseMoved()
                }
                return event
            }
        }

        func removeMonitor() {
            if let monitor {
                NSEvent.removeMonitor(monitor)
                self.monitor = nil
            }
        }
    }
}
