// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

// The two pasteboard forms of a QDuo result, without cmark.
//
// Upstream `PopBar/Window/ResultExport.swift` parsed the result with cmark
// (through MarkdownUI's cmark fork) and asked cmark for HTML plus a hand-written
// tree walk for the plain form. Sadoyo compiles no C dependency into this module,
// so the same two forms come from `QDuoMarkdown`'s block parser here. The
// contract the popup relies on is unchanged:
//
//  - `plain` is what a text field, a terminal or a code editor should receive,
//    and what the Replace action writes back: paragraphs separated by a blank
//    line, list items as `- ` / `1. ` lines, a link as its words.
//  - `html` is the rich form Notes, Pages, Word and Notion keep: bold, italics,
//    code, lists and links. Raw HTML inside model output is dropped, as upstream
//    dropped it (`CMARK_OPT_DEFAULT` without `CMARK_OPT_UNSAFE`): the result is
//    untrusted text that is pasted into other apps.

import Foundation

/// A QDuo result made ready to leave the popup.
public struct ResultExport {
    public let plain: String
    public let html: String

    public init(markdown: String) {
        let source = ResultParagraphs.splittingLines(markdown)
        plain = QDuoMarkdownExport.plainText(source)
        html = QDuoMarkdownExport.htmlFragment(source)
    }
}

/// Markdown blocks → the plain and the HTML form.
public enum QDuoMarkdownExport {

    public static func plainText(_ markdown: String) -> String {
        var pieces: [String] = []
        for block in QDuoMarkdown.blocks(in: markdown) {
            switch block {
            case .heading(_, let content):
                pieces.append(QDuoInline.plainText(content))
            case .paragraph(let lines):
                pieces.append(lines.map { QDuoInline.plainText($0) }.joined(separator: "\n"))
            case .quote(let lines):
                pieces.append(lines.map { QDuoInline.plainText($0) }.joined(separator: "\n"))
            case .code(let content):
                pieces.append(content)
            case .list(let ordered, let start, let items):
                let rendered = items.enumerated().map { index, item in
                    (ordered ? "\(start + index). " : "- ") + QDuoInline.plainText(item)
                }
                pieces.append(rendered.joined(separator: "\n"))
            case .rule:
                continue
            }
        }
        return pieces.filter { !$0.isEmpty }.joined(separator: "\n\n")
    }

    public static func htmlFragment(_ markdown: String) -> String {
        var body = ""
        for block in QDuoMarkdown.blocks(in: markdown) {
            switch block {
            case .heading(let level, let content):
                let clamped = min(max(level, 1), 6)
                body += "<h\(clamped)>" + QDuoInline.html(content) + "</h\(clamped)>"
            case .paragraph(let lines):
                body += "<p>" + lines.map { QDuoInline.html($0) }.joined(separator: "<br/>") + "</p>"
            case .quote(let lines):
                body += "<blockquote><p>" + lines.map { QDuoInline.html($0) }.joined(separator: "<br/>") + "</p></blockquote>"
            case .code(let content):
                body += "<pre><code>" + QDuoInline.escape(content) + "</code></pre>"
            case .list(let ordered, let start, let items):
                let tag = ordered ? "ol" : "ul"
                let open = ordered ? "<\(tag) start=\"\(start)\">" : "<\(tag)>"
                body += open + items.map { "<li>" + QDuoInline.html($0) + "</li>" }.joined() + "</\(tag)>"
            case .rule:
                body += "<hr/>"
            }
        }
        return "<meta charset=\"utf-8\">" + body
    }
}

/// Inline Markdown → plain text, and → an HTML fragment.
enum QDuoInline {

    static func plainText(_ inline: String) -> String {
        String(render(Array(inline), html: false))
    }

    static func html(_ inline: String) -> String {
        String(render(Array(inline), html: true))
    }

    static func escape(_ text: String) -> String {
        text.reduce(into: "") { running, character in
            switch character {
            case "&": running += "&amp;"
            case "<": running += "&lt;"
            case ">": running += "&gt;"
            case "\"": running += "&quot;"
            case "'": running += "&#39;"
            default: running.append(character)
            }
        }
    }

    /// One pass over the characters, strongest marks first. Unclosed marks are
    /// kept as literal text, which is what a streamed, half-written answer needs.
    private static func render(_ characters: [Character], html: Bool) -> [Character] {
        var output: [Character] = []
        var index = 0
        let codeMark: Character = "`"

        func closingRun(_ marker: [Character], from start: Int) -> Int? {
            let length = marker.count
            var probe = start
            while probe + length <= characters.count {
                if Array(characters[probe..<(probe + length)]) == marker { return probe }
                probe += 1
            }
            return nil
        }

        func emit(_ text: [Character]) {
            output.append(contentsOf: html ? Array(escape(String(text))) : text)
        }

        while index < characters.count {
            let character = characters[index]
            let next = index + 1 < characters.count ? characters[index + 1] : nil

            // A code span: its content is literal.
            if character == codeMark {
                if let close = closingRun([codeMark], from: index + 1) {
                    let inner = Array(characters[(index + 1)..<close])
                    if html { output.append(contentsOf: Array("<code>" + escape(String(inner)) + "</code>")) }
                    else { output.append(contentsOf: inner) }
                    index = close + 1
                    continue
                }
            }

            // A link: [words](address); an image keeps its alt text.
            if character == "[" || (character == "!" && next == "[") {
                let isImage = character == "!"
                let labelStart = isImage ? index + 2 : index + 1
                if let closeBracket = closingRun(["]"], from: labelStart),
                   closeBracket + 1 < characters.count, characters[closeBracket + 1] == "(",
                   let closeParen = closingRun([")"], from: closeBracket + 2) {
                    let label = Array(characters[labelStart..<closeBracket])
                    let target = Array(characters[(closeBracket + 2)..<closeParen])
                    let renderedLabel = render(label, html: html)
                    if isImage {
                        output.append(contentsOf: renderedLabel)
                    } else if html {
                        output.append(contentsOf: Array("<a href=\""+escape(String(target))+"\">"))
                        output.append(contentsOf: renderedLabel)
                        output.append(contentsOf: Array("</a>"))
                    } else {
                        output.append(contentsOf: renderedLabel)
                    }
                    index = closeParen + 1
                    continue
                }
            }

            // An autolink: <https://example.com>.
            if character == "<", let close = closingRun([">"], from: index + 1) {
                let target = Array(characters[(index + 1)..<close])
                if target.contains("://") || target.first == "." {
                    if html {
                        output.append(contentsOf: Array("<a href=\""+escape(String(target))+"\">"))
                        output.append(contentsOf: target)
                        output.append(contentsOf: Array("</a>"))
                    } else {
                        output.append(contentsOf: target)
                    }
                    index = close + 1
                    continue
                }
            }

            // Emphasis: the two-character marks before the one-character ones.
            var matched = false
            for marker in [["**", "strong"], ["__", "strong"], ["~~", "del"], ["*", "em"], ["_", "em"]] {
                let charactersOfMark = Array(marker[0])
                let tag = marker[1]
                guard index + charactersOfMark.count <= characters.count,
                      Array(characters[index..<(index + charactersOfMark.count)]) == charactersOfMark else { continue }
                guard let close = closingRun(charactersOfMark, from: index + charactersOfMark.count) else { continue }
                let inner = Array(characters[(index + charactersOfMark.count)..<close])
                let renderedInner = render(inner, html: html)
                if html {
                    output.append(contentsOf: Array("<" + tag + ">"))
                    output.append(contentsOf: renderedInner)
                    output.append(contentsOf: Array("</" + tag + ">"))
                } else {
                    output.append(contentsOf: renderedInner)
                }
                index = close + charactersOfMark.count
                matched = true
                break
            }
            if matched { continue }

            emit([character])
            index += 1
        }
        return output
    }
}
