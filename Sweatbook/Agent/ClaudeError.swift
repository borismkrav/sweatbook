import Foundation

/// Everything that can go wrong talking to Claude, with copy a person can act on.
///
/// Descriptions never include the API key or request bodies.
nonisolated enum ClaudeError: Error, Hashable, Sendable {
    case missingAPIKey
    /// 401 or 403: the key is wrong, expired (short-term Bedrock keys last 12 hours at most),
    /// or has no access to the model.
    case unauthorized
    /// 404: the model ID is wrong or the model isn't enabled for the account.
    /// Bedrock's own message is kept because it is the only thing that tells these apart.
    case notFound(String?)
    case rateLimited(retryAfter: Duration?)
    case overloaded
    case invalidRequest(String)
    case server(statusCode: Int)
    case connection(URLError.Code)
    /// The stream broke or reported an error after it started.
    case streamInterrupted(String)
    case malformedResponse
    case busy
    case stepLimitReached

    /// Transient failures worth retrying before any part of a response has been consumed.
    var isRetryable: Bool {
        switch self {
        case .rateLimited, .overloaded:
            true
        case .server(let statusCode):
            statusCode >= 500
        case .connection(let code):
            [.timedOut, .networkConnectionLost, .cannotConnectToHost, .dnsLookupFailed].contains(code)
        default:
            false
        }
    }

    /// Maps an HTTP failure. `message` is the API's own explanation, if it sent one.
    init(statusCode: Int, message: String?, retryAfter: Duration?) {
        switch statusCode {
        case 400, 413, 422: self = .invalidRequest(message ?? "")
        case 401, 403: self = .unauthorized
        case 404: self = .notFound(message)
        case 429: self = .rateLimited(retryAfter: retryAfter)
        case 503, 529: self = .overloaded
        default: self = .server(statusCode: statusCode)
        }
    }

    /// Maps an `error` event sent inside an open stream.
    init(streamErrorType type: String, message: String) {
        switch type {
        case "overloaded_error": self = .overloaded
        case "rate_limit_error": self = .rateLimited(retryAfter: nil)
        default: self = .streamInterrupted(message)
        }
    }
}

// MARK: - LocalizedError

nonisolated extension ClaudeError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .missingAPIKey: String(localized: "No Bedrock API key is set.")
        case .unauthorized: String(localized: "The Bedrock API key was rejected.")
        case .notFound: String(localized: "This Claude model isn’t available to your key.")
        case .rateLimited: String(localized: "Too many requests right now.")
        case .overloaded: String(localized: "Claude is busy right now.")
        case .invalidRequest: String(localized: "Claude couldn’t process that request.")
        case .server: String(localized: "Claude had a problem on its end.")
        case .connection: String(localized: "Couldn’t reach Claude.")
        case .streamInterrupted: String(localized: "The reply was cut off.")
        case .malformedResponse: String(localized: "Claude sent a reply this app couldn’t read.")
        case .busy: String(localized: "A reply is already in progress.")
        case .stepLimitReached: String(localized: "Claude took too many steps to finish.")
        }
    }

    var recoverySuggestion: String? {
        switch self {
        case .missingAPIKey, .unauthorized:
            String(localized: "Check that the key hasn’t expired and can use this model.")
        case .notFound(let message?) where !message.isEmpty:
            message
        case .notFound:
            String(localized: "Check that model access is enabled for this account in Amazon Bedrock.")
        case .rateLimited(let retryAfter?):
            String(localized: "Try again in \(retryAfter.formatted(.units(allowed: [.minutes, .seconds], width: .wide))).")
        case .rateLimited, .overloaded, .server, .streamInterrupted, .malformedResponse:
            String(localized: "Try again in a moment.")
        case .connection:
            String(localized: "Check your connection and try again.")
        case .invalidRequest, .stepLimitReached:
            String(localized: "Try rephrasing or starting a new conversation.")
        case .busy:
            String(localized: "Wait for the current reply to finish.")
        }
    }
}
