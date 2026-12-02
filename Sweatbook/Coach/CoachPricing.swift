import Foundation

/// Cost of Coach requests from Anthropic's list prices, for the usage panel. Bedrock bills
/// through AWS at its own rates, so the panel labels this an estimate.
///
/// The rate card here is only read when a request is recorded: each `CoachUsageRecord` keeps
/// the four prices it was billed at, so editing this card when prices change never reprices
/// past usage.
nonisolated enum CoachPricing {
    /// One model's rate card, in dollars per million tokens.
    struct Rates: Equatable, Sendable {
        let input: Double
        let output: Double
        let cacheRead: Double
        /// Coach caches with the default 5-minute TTL, so this is the 5-minute write rate.
        let cacheWrite: Double
    }

    /// Haiku 5.5 switches to its long-prompt rate card above this many prompt tokens.
    static let haikuLongPromptThreshold = 100_000

    /// Rates for one request; `promptTokens` covers input plus cache reads and writes.
    static func rates(for model: String, promptTokens: Int) -> Rates {
        let id = CoachModelChoice.baseModelID(model)
        if id.hasPrefix("claude-haiku-5-5") {
            return promptTokens > haikuLongPromptThreshold
                ? Rates(input: 0.50, output: 2.50, cacheRead: 0.05, cacheWrite: 0.625)
                : Rates(input: 0.10, output: 0.50, cacheRead: 0.01, cacheWrite: 0.125)
        }
        if id.hasPrefix("claude-haiku") { return Rates(input: 1, output: 5, cacheRead: 0.10, cacheWrite: 1.25) }
        if id.hasPrefix("claude-opus-5-5") { return Rates(input: 4, output: 20, cacheRead: 0.20, cacheWrite: 5) }
        if id.hasPrefix("claude-opus") { return Rates(input: 5, output: 25, cacheRead: 0.50, cacheWrite: 6.25) }
        if id.hasPrefix("claude-sonnet-5-5") { return Rates(input: 2, output: 10, cacheRead: 0.10, cacheWrite: 2.50) }
        if id.hasPrefix("claude-sonnet-4") { return Rates(input: 3, output: 15, cacheRead: 0.30, cacheWrite: 3.75) }
        return Rates(input: 2, output: 10, cacheRead: 0.20, cacheWrite: 2.50)
    }

    /// Rates for a request's usage. Each usage is one model request, so its prompt size picks
    /// the right Haiku tier.
    static func rates(for model: String, usage: ClaudeUsage) -> Rates {
        rates(for: model, promptTokens: usage.inputTokens + usage.cacheReadInputTokens + usage.cacheCreationInputTokens)
    }

    /// The record's cost at the prices stored with it.
    @MainActor
    static func dollars(for record: CoachUsageRecord) -> Double {
        let rates = record.rates
        let dollarsPerMillion = Double(record.inputTokens) * rates.input
            + Double(record.outputTokens) * rates.output
            + Double(record.cacheReadTokens) * rates.cacheRead
            + Double(record.cacheWriteTokens) * rates.cacheWrite
        return dollarsPerMillion / 1_000_000
    }
}
