import Foundation

public struct AIChatMessage: Equatable, Sendable {
    public enum Role: String, Equatable, Sendable {
        case system, user, assistant
    }

    public var role: Role
    public var content: String

    public init(role: Role, content: String) {
        self.role = role
        self.content = content
    }
}

public enum AIStreamEvent: Equatable, Sendable {
    case delta(String)
    case finished
}

public struct AIProviderConfiguration: Equatable, Sendable {
    public var baseURL: URL
    public var model: String

    public init(baseURL: URL, model: String) {
        self.baseURL = baseURL
        self.model = model
    }
}

public enum AIProviderError: Error, Equatable, Sendable {
    case missingAPIKey
    case invalidConfiguration
    case httpStatus(Int, body: String?)
    case decoding
    case cancelled
    case transport(String)
}

public protocol AIProvider: Sendable {
    func streamChat(
        messages: [AIChatMessage],
        configuration: AIProviderConfiguration,
        apiKey: String
    ) -> AsyncThrowingStream<AIStreamEvent, Error>
}
