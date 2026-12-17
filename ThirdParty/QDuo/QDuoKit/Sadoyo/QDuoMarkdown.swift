// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

// Markdown rendering for the vendored QDuo popup, without a package dependency.
//
// Upstream QDuo draws a result with MarkdownUI (swift-markdown-ui over cmark)
// and exports the same text with cmark's own renderers. Sadoyo builds the app
// from sources it compiles itself, with no package checkouts, so this file
// supplies the two seams QDuo needs: a SwiftUI view that draws the same block
// structure and inline marks, and the plain text / HTML pair the copy and
// replace actions put on the pasteboard.
//
// The security property upstream added is kept: the popup shows untrusted model
// output, so image markup is drawn as its alt text and is never fetched.

import AppKit
import Foundation
import SwiftUI

/// Markdown drawn inside the QDuo popup.
///
/// `text` is the (possibly partial, streaming) Markdown; `baseSize` is the
/// user's result font size, which headings and code scale off.
struct QDuoMarkdownView: View {
    let text: String
    let baseSize: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: baseSize * 0.30) {
            ForEach(Array(QDuoMarkdown.blocks(in: text).enumerated()), id: \.offset) { _, block in
                QDuoMarkdownView.body(for: block, baseSize: baseSize)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// One block, styled the way QDuo's compact popup theme styled it: tight
    /// margins, modest headings, monospaced code on a tinted plate, a rule
    /// beside a quote.
    private static func body(for block: QDuoMarkdown.Block, baseSize: CGFloat) -> AnyView {
        let ink = Color.primary.opacity(ResultTextStyle.inkOpacity)
        switch block {
        case .heading(let level, let content):
            let scale: CGFloat = level == 1 ? 1.25 : (level == 2 ? 1.12 : 1.04)
            let weight: Font.Weight = level == 1 ? .bold : .semibold
            return AnyView(
                inlineText(content)
                    .font(.system(size: baseSize * scale, weight: weight))
                    .foregroundStyle(ink)
                    .fixedSize(horizontal: false, vertical: true)
            )
        case .paragraph(let lines):
            return AnyView(
                inlineText(lines.joined(separator: "\n"))
                    .font(.system(size: baseSize))
                    .foregroundStyle(ink)
                    .lineSpacing(baseSize * ResultTextStyle.lineSpacingEm)
                    .fixedSize(horizontal: false, vertical: true)
            )
        case .quote(let lines):
            return AnyView(
                HStack(spacing: 0) {
                    Rectangle().fill(Color.secondary.opacity(0.4)).frame(width: 3)
                    inlineText(lines.joined(separator: "\n"))
                        .font(.system(size: baseSize))
                        .foregroundStyle(.secondary)
                        .padding(.leading, 8)
                }
            )
        case .code(let content):
            return AnyView(
                ScrollView(.horizontal, showsIndicators: false) {
                    Text(content)
                        .font(.system(size: baseSize * 0.85, design: .monospaced))
                        .foregroundStyle(ink)
                        .padding(8)
                }
                .background(Color.primary.opacity(0.06))
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            )
        case .list(let ordered, let start, let items):
            return AnyView(
                VStack(alignment: .leading, spacing: baseSize * ResultTextStyle.listItemSpacingEm) {
                    ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                        HStack(alignment: .top, spacing: 6) {
                            Text(ordered ? String(start + index) + "." : "\u{2022}")
                                .font(.system(size: baseSize))
                                .foregroundStyle(ink)
                            inlineText(item)
                                .font(.system(size: baseSize))
                                .foregroundStyle(ink)
                        }
                    }
                }
            )
        case .rule:
            return AnyView(Divider())
        }
    }

    /// Inline marks through Foundation's own Markdown parser. Links stay links;
    /// images were reduced to their alt text during block parsing.
    private static func inlineText(_ content: String) -> Text {
        let stripped = QDuoMarkdown.imageAltText(in: content)
        var options = AttributedString.MarkdownParsingOptions()
        options.interpretedSyntax = .inlineOnlyPreservingWhitespace
        if let attributed = try? AttributedString(markdown: stripped, options: options) {
            return Text(attributed)
        }
        return Text(stripped)
    }
}

/// The CommonMark subset a model answer is made of.
public enum QDuoMarkdown {

    public enum Block: Equatable {
        case heading(level: Int, content: String)
        case paragraph(lines: [String])
        case quote(lines: [String])
        case code(String)
        case list(ordered: Bool, start: Int, items: [String])
        case rule
    }

    /// Split Markdown into blocks. One line break inside a paragraph is kept,
    /// because the QDuo panel shows it as a line break (upstream
    /// `markdownSoftBreakMode(.lineBreak)`); a blank line ends the paragraph.
    public static func blocks(in markdown: String) -> [Block] {
        var blocks: [Block] = []
        var paragraph: [String] = []
        var quote: [String] = []
        var items: [String] = []
        var ordered = false
        var startIndex = 1
        var codeLines: [String]?

        func flushParagraph() {
            if !paragraph.isEmpty { blocks.append(.paragraph(lines: paragraph)); paragraph = [] }
        }
        func flushQuote() {
            if !quote.isEmpty { blocks.append(.quote(lines: quote)); quote = [] }
        }
        func flushList() {
            if !items.isEmpty { blocks.append(.list(ordered: ordered, start: startIndex, items: items)); items = [] }
        }
        func flushAll() { flushParagraph(); flushQuote(); flushList() }

        let fence = String(repeating: "`", count: 3)
        let lines = markdown.components(separatedBy: "\n")
        var index = 0
        while index < lines.count {
            let line = lines[index].replacingOccurrences(of: "\r", with: "")

            if codeLines != nil {
                if line.trimmingCharacters(in: .whitespaces).hasPrefix(fence) {
                    blocks.append(.code(codeLines!.joined(separator: "\n")))
                    codeLines = nil
                } else {
                    codeLines!.append(line)
                }
                index += 1
                continue
            }
            if line.trimmingCharacters(in: .whitespaces).hasPrefix(fence) {
                flushAll()
                codeLines = []
                index += 1
                continue
            }

            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty {
                flushAll()
                index += 1
                continue
            }
            if trimmed == "---" || trimmed == "***" || trimmed == "___" {
                flushAll()
                blocks.append(.rule)
                index += 1
                continue
            }
            if let heading = headingParts(of: trimmed) {
                flushAll()
                blocks.append(.heading(level: heading.level, content: heading.content))
                index += 1
                continue
            }
            if trimmed.hasPrefix(">") {
                flushParagraph()
                flushList()
                let marks = trimmed.prefix(while: { $0 == ">" || $0 == " " }).count
                quote.append(String(trimmed.dropFirst(marks)).trimmingCharacters(in: .whitespaces))
                index += 1
                continue
            }
            flushQuote()
            if let bullet = bulletParts(of: trimmed) {
                flushParagraph()
                if items.isEmpty { ordered = false; startIndex = 1 }
                if !items.isEmpty && ordered { ordered = false; flushList() }
                items.append(bullet)
                index += 1
                continue
            }
            if let numbered = orderedParts(of: trimmed) {
                flushParagraph()
                if items.isEmpty { ordered = true; startIndex = numbered.number }
                if !items.isEmpty && !ordered { flushList() }
                items.append(numbered.content)
                index += 1
                continue
            }
            flushList()
            paragraph.append(trimmed)
            index += 1
        }
        flushAll()
        if let codeLines { blocks.append(.code(codeLines.joined(separator: "\n"))) }
        return blocks
    }

    static func headingParts(of line: String) -> (level: Int, content: String)? {
        guard line.hasPrefix("#") else { return nil }
        let hashes = line.prefix(while: { $0 == "#" }).count
        guard hashes <= 6, line.count > hashes else { return nil }
        let marker = line[line.index(line.startIndex, offsetBy: hashes)]
        guard marker == " " else { return nil }
        let content = String(line.dropFirst(hashes)).trimmingCharacters(in: .whitespaces)
        return (hashes, content)
    }

    static func bulletParts(of line: String) -> String? {
        for marker in ["- ", "* ", "+ "] where line.hasPrefix(marker) {
            return String(line.dropFirst(marker.count))
        }
        return line == "-" || line == "*" || line == "+" ? "" : nil
    }

    static func orderedParts(of line: String) -> (number: Int, content: String)? {
        let digits = line.prefix(while: { $0.isNumber })
        guard !digits.isEmpty else { return nil }
        let rest = line.dropFirst(digits.count)
        guard rest.hasPrefix(". ") || rest.hasPrefix(".\t") else { return nil }
        guard let number = Int(digits) else { return nil }
        return (number, String(rest.dropFirst(2)))
    }

    /// `![alt](url)` becomes `alt`: the popup never fetches a remote image.
    static func imageAltText(in content: String) -> String {
        var output = ""
        var rest = Substring(content)
        while let mark = rest.firstIndex(of: "!") {
            let after = rest.index(after: mark)
            guard after < rest.endIndex, rest[after] == "[" else {
                output += String(rest[...mark]); rest = rest[after...]; continue
            }
            guard let closeBracket = rest[after...].firstIndex(of: "]"),
                  closeBracket < rest.endIndex, rest[rest.index(after: closeBracket)] == "(" else {
                output += String(rest[...mark]); rest = rest[after...]; continue
            }
            guard let closeParen = rest[closeBracket...].firstIndex(of: ")") else {
                output += String(rest[...mark]); rest = rest[after...]; continue
            }
            let alt = rest[rest.index(after: after)..<closeBracket]
            output += String(rest[..<mark]) + String(alt)
            rest = rest[rest.index(after: closeParen)...]
        }
        output += String(rest)
        return output
    }
}
