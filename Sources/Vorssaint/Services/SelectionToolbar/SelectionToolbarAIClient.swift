// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// One OpenAI-compatible chat completion request at a time, over `URLSession`.
///
/// The spoon shelled out to `curl`; this app owns its connections, so the
/// request carries the provider's own timeout, and the one in flight is
/// cancelled the moment the panel closes, the feature is switched off, or a
/// newer request starts. Nothing is logged on this path: a key travels in a
/// header of the request, and an endpoint string the user typed can carry one
/// in its query, so the client hands back an enum reason and the words shown
/// to the user come from `SelectionToolbarSupport.failureReason(_:)`, which
/// quotes no part of a request.
final class SelectionToolbarAIClient {
    private var task: URLSessionTask?
    /// Bumped by every request and every cancel. A reply that arrives after
    /// its own generation is dropped, which is what makes a cancel win a race
    /// with a reply already on its way.
    private var generation = 0
    private var session: URLSession?
    private var sessionTimeout: Int = 0

    /// True while one request is in flight.
    var isInFlight: Bool { task != nil }

    /// Sends `prompt` to `provider` and reports one `Outcome` exactly once.
    /// An older request is cancelled first: two answers landing on one panel
    /// would show whichever server answered last.
    func request(provider: SelectionToolbarSupport.Provider,
                 prompt: String,
                 completion: @escaping (SelectionToolbarSupport.Outcome) -> Void) {
        cancel()
        generation &+= 1
        let started = generation

        let clean = SelectionToolbarSupport.sanitized(provider: provider)
        guard let url = SelectionToolbarSupport.chatCompletionsURL(endpoint: clean.endpoint) else {
            completion(.failure(.invalidEndpoint))
            return
        }
        guard clean.timeoutSeconds >= SelectionToolbarSupport.minTimeoutSeconds,
              let promptData = SelectionToolbarSupport.chatRequestBody(model: clean.model, prompt: prompt),
              !promptData.isEmpty else {
            completion(.failure(.invalidRequest))
            return
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        // The key goes nowhere else: not into the body, the URL, the state the
        // UI reads, or any string this client can produce.
        if !clean.key.isEmpty {
            request.setValue("Bearer \(clean.key)", forHTTPHeaderField: "Authorization")
        }
        request.httpBody = promptData

        let session = sessionFor(timeout: clean.timeoutSeconds)
        let work = session.dataTask(with: request) { [weak self] data, response, error in
            DispatchQueue.main.async {
                guard let self, self.generation == started else { return }
                self.task = nil
                if let error {
                    completion(.failure(SelectionToolbarSupport.failure(for: error)))
                    return
                }
                guard let http = response as? HTTPURLResponse else {
                    completion(.failure(.invalidJSON))
                    return
                }
                guard (200...299).contains(http.statusCode) else {
                    completion(.failure(.status(http.statusCode)))
                    return
                }
                completion(SelectionToolbarSupport.chatCompletionText(from: data))
            }
        }
        work.resume()
        task = work
    }

    /// A short round trip to the provider, for the settings page's test
    /// button. It is an ordinary request with a fixed prompt, so it exercises
    /// the endpoint, the model name, the key and the timeout in one go.
    func test(provider: SelectionToolbarSupport.Provider,
              completion: @escaping (SelectionToolbarSupport.Outcome) -> Void) {
        request(provider: provider,
                prompt: SelectionToolbarSupport.testPrompt,
                completion: completion)
    }

    /// Ends the request in flight and refuses its reply. Called when the
    /// panel closes, the feature is switched off, and before a newer request.
    func cancel() {
        generation &+= 1
        task?.cancel()
        task = nil
    }

    /// Drops the connection and everything queued on it. Called on teardown,
    /// where a session left standing would outlive the feature that made it.
    func invalidate() {
        cancel()
        session?.finishTasksAndInvalidate()
        session = nil
        sessionTimeout = 0
    }

    /// One ephemeral session per timeout value. A request's timeout is a
    /// property of the session, so a provider with its own seconds needs a
    /// session of its own; a cache is rebuilt on the first change.
    private func sessionFor(timeout: Int) -> URLSession {
        if let session, sessionTimeout == timeout { return session }
        session?.finishTasksAndInvalidate()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = TimeInterval(timeout)
        // A model that starts answering and stops gets cut off a period of its
        // own timeout after that, never at the system default of a week.
        configuration.timeoutIntervalForResource = TimeInterval(timeout) * 2
        configuration.waitsForConnectivity = false
        configuration.shouldUseExtendedBackgroundIdleMode = false
        configuration.httpCookieStorage = nil
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        let built = URLSession(configuration: configuration)
        session = built
        sessionTimeout = timeout
        return built
    }
}
