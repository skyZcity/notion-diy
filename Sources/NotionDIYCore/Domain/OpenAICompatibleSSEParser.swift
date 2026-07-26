import Foundation

public struct SSEParseState: Sendable {
    public var finishReason: String?
    public var usage: TokenUsage?

    public init(finishReason: String? = nil, usage: TokenUsage? = nil) {
        self.finishReason = finishReason
        self.usage = usage
    }
}

public enum OpenAICompatibleSSEParser {
    public static func events(fromLine line: String, state: inout SSEParseState) -> [AIStreamEvent] {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("data:") else { return [] }
        let payload = trimmed.dropFirst(5).trimmingCharacters(in: .whitespaces)
        if payload == "[DONE]" {
            return [.finished(StreamFinishInfo(finishReason: state.finishReason, usage: state.usage))]
        }
        guard let data = payload.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return [] }

        if let usageObject = object["usage"] as? [String: Any] {
            state.usage = parseUsage(usageObject)
        }

        guard let choices = object["choices"] as? [[String: Any]] else { return [] }
        guard let first = choices.first else { return [] }

        if let finishReason = first["finish_reason"] as? String, finishReason != "null" {
            state.finishReason = finishReason
        }

        guard let delta = first["delta"] as? [String: Any] else { return [] }

        var events: [AIStreamEvent] = []

        if let content = delta["content"] as? String, !content.isEmpty {
            events.append(.contentDelta(content))
        }

        if let toolCalls = delta["tool_calls"] as? [[String: Any]] {
            for toolCall in toolCalls {
                let index = intValue(toolCall["index"]) ?? 0
                let id = toolCall["id"] as? String
                let function = toolCall["function"] as? [String: Any]
                let name = function?["name"] as? String
                let argumentsFragment = argumentsFragment(from: function)
                if id != nil || name != nil || argumentsFragment != nil {
                    events.append(
                        .toolCallDelta(
                            ToolCallStreamDelta(
                                index: index,
                                id: id,
                                name: name,
                                argumentsFragment: argumentsFragment
                            )
                        )
                    )
                }
            }
        }

        return events
    }

    private static func argumentsFragment(from function: [String: Any]?) -> String? {
        guard let function else { return nil }
        if let string = function["arguments"] as? String {
            return string
        }
        if let object = function["arguments"] as? [String: Any],
           let data = try? JSONSerialization.data(withJSONObject: object),
           let text = String(data: data, encoding: .utf8) {
            return text
        }
        return nil
    }

    private static func parseUsage(_ object: [String: Any]) -> TokenUsage? {
        guard let prompt = intValue(object["prompt_tokens"]),
              let completion = intValue(object["completion_tokens"]),
              let total = intValue(object["total_tokens"])
        else { return nil }
        return TokenUsage(prompt: prompt, completion: completion, total: total)
    }

    private static func intValue(_ value: Any?) -> Int? {
        if let intValue = value as? Int { return intValue }
        if let doubleValue = value as? Double { return Int(doubleValue) }
        return nil
    }
}
