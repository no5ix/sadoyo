import Foundation

/// Why a call to a model service failed, sorted into the few causes a user can
/// act on. Apps word these in their own language; `description` is a plain
/// English fallback.
public enum ConnectionProblem: Error, Equatable, Sendable {
    /// The address cannot be read as one.
    case badAddress(String)
    /// Nothing answered: the service is not running, the host does not exist,
    /// or this Mac is offline. Carries the system's message.
    case cannotConnect(String)
    /// The service did not answer in time.
    case timedOut
    /// 401 / 403: the key is wrong, expired, or not allowed this.
    case keyRejected(String)
    /// 404: the address or the standard is wrong for this service, or the model
    /// does not exist there.
    case notFound(String)
    /// The check needs a model and none is set.
    case noModel
    /// Any other error status, with the service's own message.
    case service(status: Int, message: String)
    /// The service answered, but not in the shape the standard promises (often
    /// an address of a different standard, or a web page instead of an API).
    case badResponse(String)

    /// Sorts any error from `ModelClient` into a problem.
    public init(_ error: Error) {
        if let problem = error as? ConnectionProblem { self = problem; return }
        switch error {
        case ModelServiceError.badURL(let url):
            self = .badAddress(url)
        case ModelServiceError.http(let status, let message):
            switch status {
            case 401, 403: self = .keyRejected(message)
            case 404:      self = .notFound(message)
            case 408, 504: self = .timedOut
            default:       self = .service(status: status, message: message)
            }
        case ModelServiceError.badResponse(let message):
            self = .badResponse(message)
        case let urlError as URLError:
            switch urlError.code {
            case .timedOut:
                self = .timedOut
            case .badURL, .unsupportedURL:
                self = .badAddress(urlError.localizedDescription)
            default:
                self = .cannotConnect(urlError.localizedDescription)
            }
        default:
            self = .badResponse(error.localizedDescription)
        }
    }

    public var description: String {
        switch self {
        case .badAddress(let url):          return "Not a usable address: \(url)"
        case .cannotConnect(let message):   return "Could not reach the service: \(message)"
        case .timedOut:                     return "The service did not answer in time."
        case .keyRejected(let message):     return "The key was refused: \(message)"
        case .notFound(let message):        return "Not found (wrong address, standard or model?): \(message)"
        case .noModel:                      return "No model is set."
        case .service(let status, let msg): return "HTTP \(status): \(msg)"
        case .badResponse(let message):     return "Unexpected reply: \(message)"
        }
    }
}

/// What `ModelClient.testConnection()` found, step by step.
public struct ConnectionTestResult: Equatable, Sendable {

    public enum Step: Equatable, Sendable {
        case passed
        case failed(ConnectionProblem)
        /// Not tried, because an earlier finding made it pointless.
        case skipped
    }

    /// Step 1: fetching the model list. A failure here alone does not fail the
    /// test: some services have no list endpoint and still answer.
    public var modelList: Step
    /// How many models the list had, when it was fetched.
    public var modelCount: Int?
    /// Whether the connection's model is among them. nil when the list was not
    /// fetched or no model is set. `false` is a warning, not a failure: services
    /// accept names their list leaves out.
    public var modelListed: Bool?

    /// Step 2: one very short request to the model.
    public var answer: Step
    /// What the model said, when it answered.
    public var reply: String?
    /// How long the complete answer took.
    public var latency: TimeInterval?
    /// Time from request start until the first visible answer character arrived
    /// (streaming only; nil when the server did not stream).
    public var firstTokenLatency: TimeInterval?
    /// Output token count reported by the server (or estimated from streamed
    /// chunks when usage is omitted).
    public var outputTokens: Int?
    /// Decode throughput in tokens per second during streaming.
    public var tokensPerSecond: Double?

    public init(modelList: Step, modelCount: Int?, modelListed: Bool?, answer: Step,
                reply: String?, latency: TimeInterval?, firstTokenLatency: TimeInterval? = nil,
                outputTokens: Int? = nil, tokensPerSecond: Double? = nil) {
        self.modelList = modelList
        self.modelCount = modelCount
        self.modelListed = modelListed
        self.answer = answer
        self.reply = reply
        self.latency = latency
        self.firstTokenLatency = firstTokenLatency
        self.outputTokens = outputTokens
        self.tokensPerSecond = tokensPerSecond
    }

    static func computeThroughput(usageTokens: Int?, visibleChunks: Int, totalLatency: TimeInterval,
                                  firstAnyLatency: TimeInterval?,
                                  firstTokenLatency: TimeInterval?) -> (outputTokens: Int?, tokensPerSecond: Double?) {
        if let tokens = usageTokens, tokens > 0 {
            let decodeSeconds = totalLatency - (firstAnyLatency ?? firstTokenLatency ?? 0)
            let tps = (tokens >= 2 && decodeSeconds >= 0.05) ? Double(tokens) / decodeSeconds : nil
            return (tokens, tps)
        }
        if visibleChunks >= 4, let ttft = firstTokenLatency {
            let decodeSeconds = totalLatency - ttft
            let tps = decodeSeconds >= 0.05 ? Double(visibleChunks) / decodeSeconds : nil
            return (visibleChunks, tps)
        }
        return (nil, nil)
    }

    /// Whether the model answered: the connection can be used.
    public var succeeded: Bool { answer == .passed }

    /// Why the test failed. nil exactly when it succeeded.
    public var problem: ConnectionProblem? {
        guard !succeeded else { return nil }
        if case .failed(let p) = answer { return p }
        if case .failed(let p) = modelList { return p }
        return nil
    }

    /// Why the model list could not be fetched, whether or not the model then
    /// answered: a warning worth showing beside a success.
    public var listProblem: ConnectionProblem? {
        if case .failed(let p) = modelList { return p }
        return nil
    }
}

extension ModelClient {

    /// Checks that this connection works, the way a Test button needs: fetches
    /// the model list, then asks the model for one word. Never throws; every
    /// failure comes back sorted into a `ConnectionProblem`.
    ///
    /// The second step is a real request, so it costs the user a few tokens.
    public func testConnection() async -> ConnectionTestResult {
        var result = ConnectionTestResult(modelList: .skipped, modelCount: nil, modelListed: nil,
                                          answer: .skipped, reply: nil, latency: nil)
        let model = connection.model.trimmingCharacters(in: .whitespaces)
        guard connection.endpoint != nil else {
            let problem = ConnectionProblem.badAddress(connection.url)
            result.modelList = .failed(problem)
            result.answer = .failed(problem)
            return result
        }

        do {
            let models = try await listModels()
            result.modelList = .passed
            result.modelCount = models.count
            if !model.isEmpty {
                result.modelListed = models.contains { $0.id == model }
            }
        } catch {
            if Task.isCancelled { return result }
            result.modelList = .failed(ConnectionProblem(error))
            // Nobody there, nobody answering in time, or the key refused:
            // asking for an answer would only fail the same way, after a wait.
            switch result.modelList {
            case .failed(.cannotConnect), .failed(.badAddress), .failed(.timedOut), .failed(.keyRejected):
                result.answer = result.modelList
                return result
            default:
                break
            }
        }
        // Cancelled while listing: do not send the request that costs tokens.
        if Task.isCancelled { return result }

        guard !model.isEmpty else {
            result.answer = .failed(.noModel)
            return result
        }
        do {
            let probe = try await ModelClient(connection, timeout: min(timeout, 30), session: session)
                .probeConnection(system: "Reply directly and concisely.",
                                 user: "Write one short sentence (about 20 words) explaining why the sky is blue.")
            result.answer = .passed
            result.reply = probe.reply
            result.latency = probe.latency
            result.firstTokenLatency = probe.firstTokenLatency
            result.outputTokens = probe.outputTokens
            result.tokensPerSecond = probe.tokensPerSecond
        } catch {
            if Task.isCancelled { return result }
            result.answer = .failed(ConnectionProblem(error))
        }
        return result
    }

    private struct ConnectionProbe {
        let reply: String
        let latency: TimeInterval
        let firstTokenLatency: TimeInterval?
        let outputTokens: Int?
        let tokensPerSecond: Double?
    }

    private func probeConnection(system: String, user: String) async throws -> ConnectionProbe {
        let start = Date()
        var active = connection
        var addedStreamOptions = false
        if active.format == .openAI {
            active = Self.withIncludeUsage(active)
            addedStreamOptions = true
        }
        var request = try ChatRequestBuilder.request(active, system: system, user: user,
                                                     stream: true, timeout: timeout)
        var (bytes, response) = try await session.bytes(for: request)
        if let http = response as? HTTPURLResponse, http.statusCode == 400, addedStreamOptions {
            active = connection
            request = try ChatRequestBuilder.request(active, system: system, user: user,
                                                     stream: true, timeout: timeout)
            (bytes, response) = try await session.bytes(for: request)
        }
        if let http = response as? HTTPURLResponse, http.statusCode == 400,
           active.provider == .ollama, !active.clampedEffort.isEmpty {
            active.effort = ""
            request = try ChatRequestBuilder.request(active, system: system, user: user,
                                                     stream: true, timeout: timeout)
            (bytes, response) = try await session.bytes(for: request)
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
        var firstAnyLatency: TimeInterval?
        var firstTokenLatency: TimeInterval?
        var raw = ""
        var visibleChunks = 0
        var usageTokens: Int?

        lines: for try await line in bytes.lines {
            try Task.checkCancellation()
            if line.hasPrefix("data:") { sawData = true }
            if ChatResponseParser.hasReasoningDelta(line, format: active.format), firstAnyLatency == nil {
                firstAnyLatency = Date().timeIntervalSince(start)
            }
            if let tokens = ChatResponseParser.streamUsageOutputTokens(line, format: active.format) {
                usageTokens = tokens
            }
            switch ChatResponseParser.streamEvent(line, format: active.format) {
            case .text(let chunk):
                let elapsed = Date().timeIntervalSince(start)
                if firstAnyLatency == nil { firstAnyLatency = elapsed }
                raw += chunk
                let visible = ChatResponseParser.visibleSoFar(raw)
                if firstTokenLatency == nil && !visible.isEmpty {
                    firstTokenLatency = elapsed
                }
                if firstTokenLatency != nil {
                    visibleChunks += 1
                }
            case .done:
                break lines
            case .error(let msg):
                throw ModelServiceError.badResponse(msg)
            case .other:
                continue
            }
        }

        guard sawData else {
            return try await probeOneShot(system: system, user: user, start: start)
        }

        let total = Date().timeIntervalSince(start)
        let reply = ChatResponseParser.visibleSoFar(raw).trimmingCharacters(in: .whitespacesAndNewlines)
        let throughput = ConnectionTestResult.computeThroughput(
            usageTokens: usageTokens, visibleChunks: visibleChunks,
            totalLatency: total, firstAnyLatency: firstAnyLatency,
            firstTokenLatency: firstTokenLatency)
        return ConnectionProbe(reply: reply, latency: total,
                               firstTokenLatency: firstTokenLatency,
                               outputTokens: throughput.outputTokens,
                               tokensPerSecond: throughput.tokensPerSecond)
    }

    private func probeOneShot(system: String, user: String, start: Date) async throws -> ConnectionProbe {
        let req = try ChatRequestBuilder.request(connection, system: system, user: user,
                                                 stream: false, timeout: timeout)
        var (data, response) = try await session.data(for: req)
        if let http = response as? HTTPURLResponse, http.statusCode == 400,
           connection.provider == .ollama, !connection.clampedEffort.isEmpty {
            var copy = connection
            copy.effort = ""
            let fallback = try ChatRequestBuilder.request(copy, system: system, user: user,
                                                          stream: false, timeout: timeout)
            (data, response) = try await session.data(for: fallback)
        }
        try Self.check(response, body: data)
        let text = try ChatResponseParser.text(in: data, format: connection.format)
        let reply = ChatResponseParser.stripThinkTags(text).trimmingCharacters(in: .whitespacesAndNewlines)
        let tokens = ChatResponseParser.oneShotOutputTokens(in: data, format: connection.format)
        return ConnectionProbe(reply: reply, latency: Date().timeIntervalSince(start),
                               firstTokenLatency: nil, outputTokens: tokens, tokensPerSecond: nil)
    }

    private static func withIncludeUsage(_ connection: ModelConnection) -> ModelConnection {
        var base: [String: Any] = [:]
        if let data = connection.extraBody.data(using: .utf8),
           let parsed = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            base = parsed
        }
        let merged = ChatRequestBuilder.merged(base, ["stream_options": ["include_usage": true]])
        guard let out = try? JSONSerialization.data(withJSONObject: merged),
              let jsonString = String(data: out, encoding: .utf8) else {
            return connection
        }
        var copy = connection
        copy.extraBody = jsonString
        return copy
    }
}
