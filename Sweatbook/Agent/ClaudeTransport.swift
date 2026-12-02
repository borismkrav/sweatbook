import Foundation

/// An HTTP response whose body is read line by line as it arrives.
nonisolated struct ClaudeHTTPResponse: Sendable {
    let statusCode: Int
    /// Header names lowercased.
    let headers: [String: String]
    let lines: AsyncThrowingStream<String, any Error>
}

/// Sends a request and streams back the body. A seam so tests can replay recorded streams.
nonisolated protocol ClaudeTransport: Sendable {
    func send(_ request: URLRequest) async throws -> ClaudeHTTPResponse
}

nonisolated struct URLSessionClaudeTransport: ClaudeTransport {
    private let session: URLSession

    init(session: URLSession = .shared) {
        self.session = session
    }

    func send(_ request: URLRequest) async throws -> ClaudeHTTPResponse {
        let (bytes, response) = try await session.bytes(for: request)
        guard let http = response as? HTTPURLResponse else { throw ClaudeError.malformedResponse }

        var headers: [String: String] = [:]
        for case let (name as String, value as String) in http.allHeaderFields {
            headers[name.lowercased()] = value
        }

        // The reading task bridges URLSession's byte sequence into a sendable stream. It is
        // cancelled as soon as the consumer stops iterating, which also cancels the request.
        let lines = AsyncThrowingStream<String, any Error> { continuation in
            let reader = Task {
                do {
                    for try await line in bytes.lines {
                        continuation.yield(line)
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in reader.cancel() }
        }
        return ClaudeHTTPResponse(statusCode: http.statusCode, headers: headers, lines: lines)
    }
}
