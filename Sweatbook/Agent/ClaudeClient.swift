import Foundation
import os

/// Streams Claude replies from the Anthropic API or Claude in Amazon Bedrock.
///
/// Both serve the same Messages API with the key in `x-api-key`: Anthropic at `api.anthropic.com`,
/// Bedrock under `/anthropic` on its `bedrock-runtime` endpoint with a Bedrock API key. That
/// endpoint, not `bedrock-mantle`, serves every model Coach offers (Mantle lacks Sonnet and Haiku
/// 5.5). There is no official Swift SDK, so this is the one place that knows the wire format. Transient failures
/// (429, 5xx, dropped connections) are retried before any of the reply has been read; once
/// events are flowing, a failure is reported rather than retried so no text is shown twice.
nonisolated struct ClaudeClient: Sendable {
    static let apiVersion = "2026-10-21"

    private static let logger = Logger(subsystem: "Sweatbook", category: "Claude")
    private static let requestTimeout: TimeInterval = 120
    private static let maxErrorBodyLines = 200
    private static let maxRetryDelay: Duration = .seconds(5)

    private let apiKey: String
    private let endpoint: URL
    private let transport: any ClaudeTransport
    private let maxRetries: Int

    /// - Parameters:
    ///   - apiKey: An Anthropic API key, or a Bedrock API key (bearer token). It is sent only in
    ///     the `x-api-key` header.
    ///   - provider: Where requests go.
    init(
        apiKey: String,
        provider: CoachProvider = .bedrock,
        transport: any ClaudeTransport = URLSessionClaudeTransport(),
        maxRetries: Int = 2
    ) throws(ClaudeError) {
        let apiKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !apiKey.isEmpty else { throw .missingAPIKey }

        self.apiKey = apiKey
        self.endpoint = Self.endpoint(for: provider)
        self.transport = transport
        self.maxRetries = maxRetries
    }

    private static func endpoint(for provider: CoachProvider) -> URL {
        switch provider {
        case .anthropic:
            URL(string: "https://api.anthropic.com/v1/messages")!
        case .bedrock:
            URL(string: "https://bedrock-runtime.\(CoachProvider.bedrockEndpointRegion).amazonaws.com")!
                .appending(path: "anthropic/v1/messages")
        }
    }

    // MARK: Streaming

    /// Sends `request` and yields text as it arrives, then the complete response.
    ///
    /// Stopping iteration (or cancelling the iterating task) cancels the network request.
    func stream(_ request: ClaudeMessageRequest) -> AsyncThrowingStream<ClaudeStreamEvent, any Error> {
        AsyncThrowingStream { continuation in
            // Bridges the network read into the stream; cancelled when the consumer goes away.
            let work = Task {
                do {
                    let response = try await open(request)
                    var accumulator = ClaudeStreamAccumulator()
                    for try await line in response.lines {
                        let reported = accumulator.usage
                        if let text = try accumulator.consume(line: line) {
                            continuation.yield(.textDelta(text))
                        }
                        if accumulator.usage != reported {
                            continuation.yield(.usage(accumulator.usage))
                        }
                        if accumulator.isComplete { break }
                    }
                    continuation.yield(.completed(try accumulator.response()))
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: Self.normalized(error))
                }
            }
            continuation.onTermination = { _ in work.cancel() }
        }
    }

    // MARK: Request

    func makeURLRequest(for request: ClaudeMessageRequest) throws(ClaudeError) -> URLRequest {
        var urlRequest = URLRequest(url: endpoint, timeoutInterval: Self.requestTimeout)
        urlRequest.httpMethod = "POST"
        urlRequest.setValue("application/json", forHTTPHeaderField: "content-type")
        urlRequest.setValue("text/event-stream", forHTTPHeaderField: "accept")
        urlRequest.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        urlRequest.setValue(Self.apiVersion, forHTTPHeaderField: "anthropic-version")
        do {
            urlRequest.httpBody = try JSONValue.makeEncoder().encode(request)
        } catch {
            throw .invalidRequest(error.localizedDescription)
        }
        return urlRequest
    }

    private func open(_ request: ClaudeMessageRequest) async throws -> ClaudeHTTPResponse {
        let urlRequest = try makeURLRequest(for: request)
        var attempt = 0
        while true {
            do {
                return try await openOnce(urlRequest)
            } catch let error as ClaudeError where error.isRetryable && attempt < maxRetries {
                attempt += 1
                guard let delay = Self.backoff(after: error, attempt: attempt) else { throw error }
                try await Task.sleep(for: delay)
            }
        }
    }

    private func openOnce(_ urlRequest: URLRequest) async throws -> ClaudeHTTPResponse {
        let response: ClaudeHTTPResponse
        do {
            response = try await transport.send(urlRequest)
        } catch {
            throw Self.normalized(error)
        }
        guard !(200..<300).contains(response.statusCode) else { return response }

        let message = await Self.errorMessage(from: response.lines)
        let requestID = response.headers["request-id"] ?? response.headers["x-amzn-requestid"] ?? "none"
        Self.logger.error(
            "Claude request failed: HTTP \(response.statusCode, privacy: .public), request-id \(requestID, privacy: .public)"
        )
        let retryAfter = response.headers["retry-after"].flatMap(Double.init).map { Duration.seconds($0) }
        throw ClaudeError(statusCode: response.statusCode, message: message, retryAfter: retryAfter)
    }

    // MARK: Helpers

    /// How long to wait before retrying, or `nil` when the server asks for a longer wait than a
    /// person should sit through silently; that error is surfaced with its retry time instead.
    private static func backoff(after error: ClaudeError, attempt: Int) -> Duration? {
        if case .rateLimited(let retryAfter?) = error {
            return retryAfter <= maxRetryDelay ? retryAfter : nil
        }
        return .milliseconds(500 * (1 << (attempt - 1)))
    }

    /// Reads the error body, which may be the Messages API shape (`error.message`)
    /// or an AWS shape (`message` / `Message`).
    private static func errorMessage(from lines: AsyncThrowingStream<String, any Error>) async -> String? {
        var body: [String] = []
        do {
            for try await line in lines {
                body.append(line)
                if body.count >= maxErrorBodyLines { break }
            }
        } catch {
            return nil
        }
        guard let json = try? JSONValue.decode(Data(body.joined(separator: "\n").utf8)) else { return nil }
        return json["error"]?["message"]?.stringValue ?? json["message"]?.stringValue ?? json["Message"]?.stringValue
    }

    private static func normalized(_ error: any Error) -> any Error {
        switch error {
        case let error as URLError where error.code == .cancelled: CancellationError()
        case let error as URLError: ClaudeError.connection(error.code)
        default: error
        }
    }
}
