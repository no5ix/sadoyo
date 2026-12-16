// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sadoyo

import Foundation

/// Pure construction of the OpenAI-compatible chat/completions request.
/// Split from `AIEngine` so the URL and body contracts are testable without
/// AppKit, Keychain, or a listening server.
enum AIChatRequestBuilder {
    /// `<base>/chat/completions` from a base that may end with a slash.
    /// Nil when the base carries no scheme and host — the check that keeps
    /// the toolbar's "Invalid AI server URL." message honest.
    static func endpointURL(base: String) -> URL? {
        let trimmed = base.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed), url.scheme != nil, url.host != nil else { return nil }
        var components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        let path = components?.path.hasSuffix("/") == true
            ? components!.path
            : (components?.path ?? "") + "/"
        components?.path = path + "chat/completions"
        return components?.url
    }

    /// The request body every client sends: the endpoint's model, the low
    /// temperature the toolbar used, one system turn, one user turn, no
    /// streaming.
    static func body(model: String, system: String, user: String) -> [String: Any] {
        [
            "model": model,
            "temperature": 0.1,
            "stream": false,
            "messages": [
                ["role": "system", "content": system],
                ["role": "user", "content": user],
            ],
        ]
    }

    /// The content of the first choice, nil when the response has none.
    static func content(from data: Data) -> String? {
        let object = try? JSONSerialization.jsonObject(with: data)
        let choices = (object as? [String: Any])?["choices"] as? [[String: Any]]
        let message = choices?.first?["message"] as? [String: Any]
        let content = (message?["content"] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let content, !content.isEmpty else { return nil }
        return content
    }
}
