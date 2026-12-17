import Foundation

/// Calls one model through whichever of the three standards its connection
/// names. The same three calls work for every service: list the models, ask for
/// one answer, or ask for it streamed.
public struct ModelClient: Sendable {

    public let connection: ModelConnection
    public let timeout: TimeInterval
    let session: URLSession

    public init(_ connection: ModelConnection, timeout: TimeInterval = 30, session: URLSession = .shared) {
        self.connection = connection
        self.timeout = timeout
        self.session = session
    }

    // MARK: - Model list

    /// The models the service serves, for a picker. Throws the service's own
    /// message when it refuses (a wrong key, an address that is not this
    /// format), so the caller can show it and fall back to typing the name.
    public func listModels() async throws -> [ModelInfo] {
        guard let endpoint = connection.endpoint, let url = endpoint.modelsURL else {
            throw ModelServiceError.badURL(connection.url)
        }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = min(timeout, 15)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        for (field, value) in endpoint.authHeaders(apiKey: connection.apiKey) {
            request.setValue(value, forHTTPHeaderField: field)
        }
        let (data, response) = try await session.data(for: request)
        try Self.check(response, body: data)
        let models = try ModelListParser.parse(data, format: connection.format)
        if connection.provider == .ollama, let showURL = endpoint.ollamaShowURL, !models.isEmpty {
            return await enrichOllamaModels(models, showURL: showURL, headers: endpoint.authHeaders(apiKey: connection.apiKey))
        }
        return models
    }

    // MARK: - One answer

    /// System + user in, the answer out: trimmed, without reasoning or inline
    /// `<think>` blocks. `jsonObject`: see `ChatRequestBuilder.request`.
    public func complete(system: String, user: String, jsonObject: Bool = false) async throws -> String {
        let request = try ChatRequestBuilder.request(connection, system: system, user: user,
                                                     stream: false, timeout: timeout, jsonObject: jsonObject)
        var (data, response) = try await session.data(for: request)
        if let http = response as? HTTPURLResponse, shouldRetryWithoutEffort(status: http.statusCode) {
            let fallback = try ChatRequestBuilder.request(connectionWithoutEffort, system: system, user: user,
                                                          stream: false, timeout: timeout, jsonObject: jsonObject)
            (data, response) = try await session.data(for: fallback)
        }
        try Self.check(response, body: data)
        let text = try ChatResponseParser.text(in: data, format: connection.format)
        return ChatResponseParser.stripThinkTags(text).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The answer streamed as it arrives: each element is the next piece of
    /// text, exactly as the service sent it (inline `<think>` blocks included;
    /// reasoning sent separately is not). Finishing the loop early, or
    /// cancelling the task that runs it, closes the connection.
    ///
    /// When the task running the loop is cancelled, the loop simply ends, like
    /// a finished answer: check `Task.isCancelled` (or call
    /// `Task.checkCancellation()`) after it before treating the text as whole.
    /// `stream(onDelta:)` does that for you and throws `CancellationError`.
    ///
    /// A 200 reply with no `data:` line at all is a service that ignored the
    /// request to stream; that throws, so the caller can fall back to `complete`.
    public func textStream(system: String, user: String, jsonObject: Bool = false) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let request = try ChatRequestBuilder.request(connection, system: system, user: user,
                                                                 stream: true, timeout: timeout, jsonObject: jsonObject)
                    var (bytes, response) = try await session.bytes(for: request)
                    if let http = response as? HTTPURLResponse, shouldRetryWithoutEffort(status: http.statusCode) {
                        let fallback = try ChatRequestBuilder.request(connectionWithoutEffort, system: system, user: user,
                                                                      stream: true, timeout: timeout, jsonObject: jsonObject)
                        (bytes, response) = try await session.bytes(for: fallback)
                    }
                    if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                        var body = Data()
                        for try await byte in bytes {
                            body.append(byte)
                            if body.count > 65_536 { break }
                        }
                        throw ModelServiceError.from(status: http.statusCode, body: body)
                    }
                    var sawData = false
                    lines: for try await line in bytes.lines {
                        try Task.checkCancellation()
                        if line.hasPrefix("data:") { sawData = true }
                        switch ChatResponseParser.streamEvent(line, format: connection.format) {
                        case .text(let chunk): continuation.yield(chunk)
                        case .done:            break lines
                        case .error(let msg):  throw ModelServiceError.badResponse(msg)
                        case .other:           continue
                        }
                    }
                    guard sawData else { throw ModelServiceError.badResponse("Response was not a stream") }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// The answer streamed for display: `onDelta` gets the whole text shown so
    /// far (complete `<think>` blocks removed, never a half-arrived `<think>`),
    /// at most every 50 ms plus once at the end. Returns the final text, shaped
    /// as `complete` shapes it. Throws as `textStream` does.
    public func stream(system: String, user: String, jsonObject: Bool = false,
                       onDelta: @escaping (String) -> Void) async throws -> String {
        var raw = ""
        var lastShown = ""
        var lastFlush = Date.distantPast
        func flush(force: Bool) {
            let shown = ChatResponseParser.dropTrailingPartial(of: "<think>", in: ChatResponseParser.visibleSoFar(raw))
            guard shown != lastShown else { return }
            if !force && Date().timeIntervalSince(lastFlush) < 0.05 { return }
            lastShown = shown
            lastFlush = Date()
            onDelta(shown)
        }
        for try await chunk in textStream(system: system, user: user, jsonObject: jsonObject) {
            raw += chunk
            flush(force: false)
        }
        try Task.checkCancellation()
        flush(force: true)
        return ChatResponseParser.visibleSoFar(raw).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: -

    static func check(_ response: URLResponse, body: Data) throws {
        guard let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) else { return }
        throw ModelServiceError.from(status: http.statusCode, body: body)
    }

    private var shouldCheckEffortFallback: Bool {
        connection.provider == .ollama && !connection.clampedEffort.isEmpty
    }

    private func shouldRetryWithoutEffort(status: Int) -> Bool {
        status == 400 && shouldCheckEffortFallback
    }

    private var connectionWithoutEffort: ModelConnection {
        var copy = connection
        copy.effort = ""
        return copy
    }

    private func enrichOllamaModels(_ models: [ModelInfo], showURL: URL,
                                    headers: [String: String]) async -> [ModelInfo] {
        var enriched = models
        let showTimeout = min(timeout, 5)
        await withTaskGroup(of: (Int, [String]?).self) { group in
            for (index, model) in models.enumerated() {
                group.addTask {
                    guard let body = try? JSONSerialization.data(withJSONObject: ["model": model.id]) else {
                        return (index, nil)
                    }
                    var req = URLRequest(url: showURL)
                    req.httpMethod = "POST"
                    req.timeoutInterval = showTimeout
                    req.setValue("application/json", forHTTPHeaderField: "Content-Type")
                    for (field, value) in headers {
                        req.setValue(value, forHTTPHeaderField: field)
                    }
                    req.httpBody = body
                    guard let (data, resp) = try? await session.data(for: req),
                          let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                        return (index, nil)
                    }
                    return (index, ModelListParser.ollamaReasoningLevels(inShowData: data))
                }
            }
            for await (index, levels) in group {
                if let levels {
                    let old = enriched[index]
                    enriched[index] = ModelInfo(id: old.id, displayName: old.displayName, reasoningLevels: levels)
                }
            }
        }
        return enriched
    }
}
