import Foundation

public struct MockAIProvider: AIProvider {
    public var deltas: [String]
    public var delayNanoseconds: UInt64
    public var errorToThrow: AIProviderError?
    public var toolCompletionResult: AIToolCompletionResult?

    public init(
        deltas: [String],
        delayNanoseconds: UInt64 = 0,
        errorToThrow: AIProviderError? = nil,
        toolCompletionResult: AIToolCompletionResult? = nil
    ) {
        self.deltas = deltas
        self.delayNanoseconds = delayNanoseconds
        self.errorToThrow = errorToThrow
        self.toolCompletionResult = toolCompletionResult
    }

    public func streamChat(
        messages: [AIChatMessage],
        configuration: AIProviderConfiguration,
        apiKey: String
    ) -> AsyncThrowingStream<AIStreamEvent, Error> {
        AsyncThrowingStream { continuation in
            if apiKey.isEmpty {
                continuation.finish(throwing: AIProviderError.missingAPIKey)
                return
            }
            if let errorToThrow {
                continuation.finish(throwing: errorToThrow)
                return
            }
            Task {
                for delta in deltas {
                    if delayNanoseconds > 0 {
                        try? await Task.sleep(nanoseconds: delayNanoseconds)
                    }
                    continuation.yield(.delta(delta))
                }
                continuation.yield(.finished)
                continuation.finish()
            }
        }
    }

    public func collectAllDeltasSync(apiKey: String = "test") throws -> String {
        if apiKey.isEmpty { throw AIProviderError.missingAPIKey }
        if let errorToThrow { throw errorToThrow }
        return deltas.joined()
    }

    public func completeWithTools(
        messages: [AIChatMessage],
        configuration: AIProviderConfiguration,
        apiKey: String,
        tools: [AIToolDefinition]
    ) async throws -> AIToolCompletionResult {
        if apiKey.isEmpty { throw AIProviderError.missingAPIKey }
        if let errorToThrow { throw errorToThrow }
        if delayNanoseconds > 0 {
            try await Task.sleep(nanoseconds: delayNanoseconds)
        }
        return toolCompletionResult ?? .message("")
    }
}
