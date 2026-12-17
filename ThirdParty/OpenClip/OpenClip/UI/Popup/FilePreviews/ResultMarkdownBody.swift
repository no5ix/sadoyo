// ResultMarkdownBody.swift
// OpenClip
//
// Markdown-rendered body for AI result cards. Display-only: copy, paste and drag keep using
// payload.text, so the Markdown source is what leaves the card. The theme keeps the card's
// 13.5pt body size and tones the stock heading scale down to popup proportions.
//
// Sadoyo patch: the MarkdownUI package is not vendored, so this renders the card's
// text in a plain selectable text view. The view's public shape is unchanged.
import Foundation
import SwiftUI

struct ResultMarkdownBody: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 13.5))
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .textSelection(.enabled)
    }
}
