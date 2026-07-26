import Foundation

public struct MockAIProvider: AIProvider {
    public var deltas: [String]
    public var delayNanoseconds: UInt64
    public var errorToThrow: AIProviderError?
    public var toolCompletionResult: AIToolCompletionResult?
    public var streamToolCallDeltas: [ToolCallStreamDelta]
    public var streamFinishInfo: StreamFinishInfo

    public init(
        deltas: [String],
        delayNanoseconds: UInt64 = 0,
        errorToThrow: AIProviderError? = nil,
        toolCompletionResult: AIToolCompletionResult? = nil,
        streamToolCallDeltas: [ToolCallStreamDelta] = [],
        streamFinishInfo: StreamFinishInfo = StreamFinishInfo()
    ) {
        self.deltas = deltas
        self.delayNanoseconds = delayNanoseconds
        self.errorToThrow = errorToThrow
        self.toolCompletionResult = toolCompletionResult
        self.streamToolCallDeltas = streamToolCallDeltas
        self.streamFinishInfo = streamFinishInfo
    }

    public func streamChat(
        messages: [AIChatMessage],
        configuration: AIProviderConfiguration,
        apiKey: String,
        tools: [AIToolDefinition]?,
        sessionLog: AIStreamSessionLog?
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
                    continuation.yield(.contentDelta(delta))
                    sessionLog?.appendRawLine("data: {\"choices\":[{\"delta\":{\"content\":\"\(delta)\"}}]}")
                }

                if tools != nil, !streamToolCallDeltas.isEmpty {
                    for toolDelta in streamToolCallDeltas {
                        continuation.yield(.toolCallDelta(toolDelta))
                    }
                } else if tools != nil, let toolCompletionResult {
                    switch toolCompletionResult {
                    case .message:
                        break
                    case .toolCalls(let calls):
                        for (index, call) in calls.enumerated() {
                            continuation.yield(
                                .toolCallDelta(
                                    ToolCallStreamDelta(index: index, id: call.id, name: call.name)
                                )
                            )
                            continuation.yield(
                                .toolCallDelta(
                                    ToolCallStreamDelta(index: index, argumentsFragment: call.argumentsJSON)
                                )
                            )
                        }
                    }
                }

                sessionLog?.appendRawLine("data: [DONE]")
                continuation.yield(.finished(streamFinishInfo))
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
