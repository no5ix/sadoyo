// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Combine
import CoreGraphics
import Foundation

/// The spoon's Ctrl+V replacement mode: the whole text of the field you are
/// writing in, rewritten by every prompt at once, and pasted back over the
/// field when one answer is chosen.
///
/// The mode is separate from the pill on purpose. It takes over a field, not a
/// selection: Cmd+A and Cmd+C read the field, and Cmd+A and Cmd+V write it
/// back. That is destructive, so the mode is behind its own switch, is off by
/// default, and never starts while another mode is running.
///
/// The clipboard is protected the way the capture protects it: the field's
/// text is snapshotted around the synthetic copy, the user's clipboard is put
/// back once the copy is read, and the app's clipboard history is told to skip
/// both writes. The paste of the chosen answer goes through
/// `TransientPaste`, which owns the same snapshot, restore and history
/// suppression the text snippets use, so a replaced field leaves nothing of
/// itself in the clipboard.
final class SelectionToolbarReplacement: ObservableObject {
    struct Card: Identifiable, Equatable {
        enum Status: Equatable {
            case working
            case ready(String)
            case failed(String)
        }

        let id: String
        let label: String
        var status: Status = .working
    }

    struct Model: Equatable {
        var cards: [Card] = []
        var selectedIndex = 0
        /// The first characters of what the field held, so the user can see
        /// this is their text before pasting anything over it.
        var sourcePreview = ""
        var providerName = ""
        var applying = false
        var message = ""

        var isActive: Bool { !cards.isEmpty }
        var selectedCard: Card? {
            guard cards.indices.contains(selectedIndex) else { return nil }
            return cards[selectedIndex]
        }
    }

    @Published private(set) var model = Model()

    private let client = SelectionToolbarAIClient()
    private var generation = 0
    private var work: [DispatchWorkItem] = []
    private var originPID: pid_t = 0
    private var session: Session?
    private var applying = false

    private struct Session {
        let snapshot: [NSPasteboardItem]?
        let originalChangeCount: Int
        var sourceText = ""
    }

    /// True between a Ctrl+V that started a session and its close, on any
    /// path: applied, cancelled, failed, or superseded.
    var isActive: Bool { session != nil }

    // MARK: - Capture

    /// Starts one session: Cmd+A, then Cmd+C, then one request per prompt.
    /// `prompts` is capped at the four columns the panel shows.
    func begin(originPID: pid_t, provider: SelectionToolbarSupport.Provider, prompts: [SelectionToolbarSupport.Prompt]) {
        cancel()
        guard originPID > 0, originPID != ProcessInfo.processInfo.processIdentifier else {
            model = Model(message: Lines.noField)
            return
        }
        guard SelectionToolbarKeystrokes.canPost() else {
            model = Model(message: Lines.noKeystroke)
            return
        }
        let clean = SelectionToolbarSupport.sanitized(provider: provider)
        let chosen = prompts.prefix(SelectionToolbarSupport.replacementColumns)
        guard !chosen.isEmpty else {
            model = Model(message: Lines.noPrompts)
            return
        }
        generation &+= 1
        let started = generation
        self.originPID = originPID
        self.providerForPrefetch = clean
        model = Model(cards: chosen.map { Card(id: $0.id, label: $0.label) },
                      providerName: clean.name)

        GeneralPasteboardAccess.shared.async { () -> (snapshot: [NSPasteboardItem]?, count: Int) in
            let pasteboard = NSPasteboard.general
            return (Self.snapshot(of: pasteboard), pasteboard.changeCount)
        } then: { [weak self] snapshot, originalCount in
            guard let self, self.generation == started else { return }
            self.session = Session(snapshot: snapshot, originalChangeCount: originalCount)
            ClipboardHistoryService.shared.ignoreNextChange(upTo: originalCount)
            guard SelectionToolbarKeystrokes.command(SelectionToolbarKeystrokes.selectAllKey, duration: 0.05) else {
                self.close(Lines.noKeystroke)
                return
            }
            self.schedule(SelectionToolbarSupport.replaceSelectDelay, started) { [weak self] in
                guard SelectionToolbarKeystrokes.command(SelectionToolbarKeystrokes.copyKey, duration: 0.05) else {
                    self?.close(Lines.noKeystroke)
                    return
                }
                self?.schedule(SelectionToolbarSupport.replaceCopyReadDelay, started) { [weak self] in
                    self?.readCapture(started: started)
                }
            }
        }
    }

    /// The field's whole text, and what the copy did to the pasteboard.
    private func readCapture(started: Int) {
        guard let session else { return }
        GeneralPasteboardAccess.shared.async { () -> (count: Int, text: String, concealed: Bool) in
            let pasteboard = NSPasteboard.general
            return (pasteboard.changeCount,
                    pasteboard.string(forType: .string) ?? "",
                    ClipboardHistorySensitiveText.isConcealed(pasteboard.types?.map { $0.rawValue } ?? []))
        } then: { [weak self] count, text, concealed in
            guard let self, self.generation == started, self.session != nil else { return }
            ClipboardHistoryService.shared.ignoreNextChange(upTo: count)
            let clean = SelectionToolbarSupport.sanitizedSelectedText(text)
            guard !concealed,
                  count != session.originalChangeCount, !clean.isEmpty,
                  SelectionToolbarSupport.isPlainTextCapture(clean),
                  !SelectionToolbarSupport.textTooLong(clean) else {
                self.restore(snapshot: session.snapshot, ownedBy: count)
                self.close(Lines.emptyCapture)
                return
            }
            self.session?.sourceText = clean
            self.model.sourcePreview = String(clean.prefix(160))
            self.restore(snapshot: session.snapshot, ownedBy: count)
            self.prefetch(started: started, sourceText: clean)
        }
    }

    /// One request per prompt, all at once, as the spoon prefetched them.
    private func prefetch(started: Int, sourceText: String) {
        let cards = model.cards
        let provider = providerForPrefetch
        for card in cards {
            guard let prompt = SelectionToolbarSupport.prompt(id: card.id) else { continue }
            let rendered = SelectionToolbarSupport.renderPrompt(template: prompt.template, text: sourceText)
            guard !rendered.isEmpty else {
                mark(card.id, .failed(SelectionToolbarSupport.failureReason(.invalidRequest)))
                continue
            }
            client.request(provider: provider, prompt: rendered) { [weak self] outcome in
                guard let self, self.generation == started else { return }
                switch outcome {
                case .text(let answer):
                    self.mark(card.id, .ready(answer))
                case .failure(let failure):
                    self.mark(card.id, .failed(SelectionToolbarSupport.failureReason(failure)))
                }
            }
        }
    }

    /// The provider the panel asked for, kept for the apply path's name line.
    private var providerForPrefetch = SelectionToolbarSupport.defaultProvider()

    // MARK: - Choosing and applying

    /// Moves the selection with the panel's arrows. Wraps, as the spoon did.
    func select(index: Int) {
        guard !model.cards.isEmpty else { return }
        let count = model.cards.count
        model.selectedIndex = ((index % count) + count) % count
    }

    func selectNext() { select(index: model.selectedIndex + 1) }
    func selectPrevious() { select(index: model.selectedIndex - 1) }

    /// Pastes the chosen answer over the field. A card that is still working
    /// is remembered, and applied when its answer arrives; a failed card is
    /// reported and leaves the field alone.
    func applySelected() {
        guard let card = model.selectedCard, !applying else { return }
        switch card.status {
        case .ready(let answer):
            apply(answer: answer)
        case .working:
            model.message = Lines.waiting
        case .failed(let reason):
            model.message = reason
        }
    }

    private func apply(answer: String) {
        guard !answer.isEmpty, !applying else { return }
        guard let app = NSRunningApplication(processIdentifier: originPID) else {
            close(Lines.appGone)
            return
        }
        applying = true
        model.applying = true
        model.message = ""
        generation &+= 1
        let started = generation
        app.activate(options: [])
        schedule(SelectionToolbarSupport.replaceActivateDelay, started) { [weak self] in
            guard let self, self.generation == started else { return }
            guard NSWorkspace.shared.frontmostApplication?.processIdentifier == self.originPID else {
                self.applying = false
                self.model.applying = false
                self.close(Lines.focusLost)
                return
            }
            // The field's contents are replaced, not appended to: select all
            // first, then let the transient paste put the answer, paste it and
            // put the user's clipboard back.
            guard SelectionToolbarKeystrokes.command(SelectionToolbarKeystrokes.selectAllKey, duration: 0.04) else {
                self.applying = false
                self.model.applying = false
                self.close(Lines.noKeystroke)
                return
            }
            self.schedule(SelectionToolbarSupport.replaceSelectAllDelay, started) { [weak self] in
                guard let self, self.generation == started else { return }
                let posted = TransientPaste.shared.paste(
                    answer,
                    didFail: { [weak self] in
                        self?.applying = false
                        self?.model.applying = false
                        self?.close(Lines.pasteFailed)
                    }
                )
                if posted {
                    self.schedule(SelectionToolbarSupport.replacePasteSettle, self.generation) { [weak self] in
                        self?.close(Lines.applied)
                    }
                } else {
                    self.applying = false
                    self.model.applying = false
                    self.close(Lines.pasteFailed)
                }
            }
        }
    }

    // MARK: - Teardown

    /// Ends the session, its requests and its timers. Called on the panel's
    /// close, on the feature's switch off, on Cleaning Mode, and when a new
    /// Ctrl+V supersedes this one.
    func cancel() {
        generation &+= 1
        for item in work { item.cancel() }
        work.removeAll()
        client.cancel()
        session = nil
        applying = false
        originPID = 0
        model = Model()
    }

    /// Ends the session and says what happened.
    private func close(_ message: String) {
        generation &+= 1
        for item in work { item.cancel() }
        work.removeAll()
        client.cancel()
        session = nil
        applying = false
        model = Model(message: message)
    }

    private func mark(_ id: String, _ status: Card.Status) {
        guard let index = model.cards.firstIndex(where: { $0.id == id }) else { return }
        model.cards[index].status = status
    }

    // MARK: - Pasteboard

    /// Puts the user's clipboard back while the pasteboard still holds this
    /// session's copy, and tells the history to skip that write too.
    private func restore(snapshot: [NSPasteboardItem]?, ownedBy count: Int) {
        guard let snapshot, !snapshot.isEmpty else { return }
        GeneralPasteboardAccess.shared.async { () -> (written: Bool, count: Int)? in
            let pasteboard = NSPasteboard.general
            guard pasteboard.changeCount == count else { return nil }
            pasteboard.clearContents()
            let written = pasteboard.writeObjects(snapshot)
            return (written, pasteboard.changeCount)
        } then: { result in
            if let result, result.written {
                ClipboardHistoryService.shared.ignoreNextChange(upTo: result.count)
            }
        }
    }

    private static func snapshot(of pasteboard: NSPasteboard) -> [NSPasteboardItem]? {
        guard let items = pasteboard.pasteboardItems else {
            return pasteboard.types?.isEmpty == false ? nil : []
        }
        var snapshot: [NSPasteboardItem] = []
        for item in items {
            let copy = NSPasteboardItem()
            for type in item.types {
                guard let data = item.data(forType: type) else { return nil }
                copy.setData(data, forType: type)
            }
            snapshot.append(copy)
        }
        return snapshot
    }

    private func schedule(_ delay: TimeInterval, _ started: Int, _ action: @escaping () -> Void) {
        let item = DispatchWorkItem { [weak self] in
            guard let self, self.generation == started else { return }
            action()
        }
        work.append(item)
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
    }

    /// The state lines the panel shows, in the panel's own words. They are
    /// English on purpose: the panel is a strip of text over the user's own
    /// document, and the settings page carries the same sentences translated in
    /// `SelectionToolbarStrings`.
    private enum Lines {
        static let noField = "No editable field was found."
        static let noKeystroke = "Accessibility is off, or secure input is on."
        static let noPrompts = "No prompt is enabled."
        static let emptyCapture = "Nothing was copied. Click inside a field and try again."
        static let waiting = "That answer is still arriving."
        static let appGone = "The application is no longer running."
        static let focusLost = "The application did not come back; nothing was pasted."
        static let pasteFailed = "The paste was refused; nothing was pasted."
        static let applied = "Replaced."
    }
}
