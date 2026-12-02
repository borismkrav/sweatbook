import Foundation

/// Where Coach's requests go. Both speak the same Messages API with an `x-api-key` header;
/// only the endpoint and the model IDs differ.
nonisolated enum CoachProvider: String, CaseIterable, Hashable, Sendable, Codable {
    case anthropic
    case bedrock

    /// The Bedrock endpoint Coach calls. Model IDs use the `global.` inference profile, which
    /// routes across every region that serves Claude whichever endpoint receives the request,
    /// so this isn't a setting.
    static let bedrockEndpointRegion = "us-east-1"

    var label: String {
        switch self {
        case .anthropic: String(localized: "Anthropic API")
        case .bedrock: String(localized: "Amazon Bedrock")
        }
    }

    var keyLabel: String {
        switch self {
        case .anthropic: String(localized: "Anthropic API key")
        case .bedrock: String(localized: "Bedrock API key")
        }
    }
}

/// The Claude model Coach uses, independent of provider.
nonisolated enum CoachModelChoice: String, CaseIterable, Hashable, Sendable, Codable {
    case haiku, sonnet, opus

    var label: String {
        switch self {
        case .haiku: String(localized: "Claude Haiku 5.5")
        case .sonnet: String(localized: "Claude Sonnet 5.5")
        case .opus: String(localized: "Claude Opus 5.5")
        }
    }

    /// Short name for compact rows ("SONNET 5.5").
    var shortLabel: String {
        switch self {
        case .haiku: String(localized: "Haiku 5.5")
        case .sonnet: String(localized: "Sonnet 5.5")
        case .opus: String(localized: "Opus 5.5")
        }
    }

    var note: String {
        switch self {
        case .haiku: String(localized: "Fastest · lightest")
        case .sonnet: String(localized: "Balanced · default")
        case .opus: String(localized: "Most capable · slower")
        }
    }

    func modelID(for provider: CoachProvider) -> String {
        Self.qualified(baseID, for: provider)
    }

    /// The model that takes over when this one declines a request. Neither provider offers
    /// server-side fallback for every model, so the agent retries on this model itself.
    /// Haiku has no fallback partner.
    func fallbackModelID(for provider: CoachProvider) -> String? {
        switch self {
        case .haiku: nil
        case .sonnet: Self.qualified("claude-sonnet-5", for: provider)
        case .opus: Self.qualified("claude-opus-4-8", for: provider)
        }
    }

    private var baseID: String {
        switch self {
        case .haiku: "claude-haiku-5-5"
        case .sonnet: "claude-sonnet-5-5"
        case .opus: "claude-opus-5-5"
        }
    }

    /// The Anthropic model ID inside any provider's form, e.g. `claude-sonnet-5-5` from
    /// `global.anthropic.claude-sonnet-5-5`. Saved conversations and usage records may hold IDs
    /// from either provider or an older prefix, so comparisons go through this.
    static func baseModelID(_ id: String) -> String {
        guard let prefix = id.firstRange(of: "anthropic.") else { return id }
        return String(id[prefix.upperBound...])
    }

    /// Bedrock IDs use the `global.` inference profile: routing across all regions with Claude,
    /// with no regional pricing premium.
    private static func qualified(_ id: String, for provider: CoachProvider) -> String {
        provider == .bedrock ? "global.anthropic.\(id)" : id
    }
}

/// Everything about how Coach calls Claude, as set in Settings.
nonisolated struct CoachSettings: Hashable, Sendable {
    static let defaultMaxTokens = 4096
    static let maxTokenOptions = [2048, 4096, 8192, 16384]
    static let effortOptions: [ClaudeEffort] = [.low, .medium, .high]

    var provider: CoachProvider = .bedrock
    var model: CoachModelChoice = .sonnet
    var effort: ClaudeEffort = .medium
    var maxTokens: Int = defaultMaxTokens

    var agentOptions: ClaudeAgent.Options {
        var options = ClaudeAgent.Options()
        options.model = model.modelID(for: provider)
        options.fallbackModel = model.fallbackModelID(for: provider)
        options.effort = effort
        options.maxTokens = maxTokens
        return options
    }

    static func maxTokensNote(_ tokens: Int) -> String {
        switch tokens {
        case ..<4096: String(localized: "Quick answers")
        case 4096: String(localized: "Workouts & chat · default")
        case 8192: String(localized: "Weekly plans")
        default: String(localized: "Multi-week programs")
        }
    }
}
