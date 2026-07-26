import Foundation

public struct ToolCallStreamDelta: Equatable, Sendable {
    public var index: Int
    public var id: String?
    public var name: String?
    public var argumentsFragment: String?

    public init(index: Int, id: String? = nil, name: String? = nil, argumentsFragment: String? = nil) {
        self.index = index
        self.id = id
        self.name = name
        self.argumentsFragment = argumentsFragment
    }
}

public struct StreamFinishInfo: Equatable, Sendable {
    public var finishReason: String?
    public var usage: TokenUsage?

    public init(finishReason: String? = nil, usage: TokenUsage? = nil) {
        self.finishReason = finishReason
        self.usage = usage
    }
}

public struct ToolCallStreamAccumulator: Sendable {
    private struct Entry: Sendable {
        var id: String?
        var name: String?
        var arguments = ""
    }

    private var entries: [Int: Entry] = [:]

    public init() {}

    public mutating func apply(_ delta: ToolCallStreamDelta) {
        var entry = entries[delta.index] ?? Entry()
        if let id = delta.id { entry.id = id }
        if let name = delta.name { entry.name = name }
        if let fragment = delta.argumentsFragment { entry.arguments += fragment }
        entries[delta.index] = entry
    }

    public func buildToolCalls() -> [AIToolCall] {
        entries.keys.sorted().compactMap { index in
            guard let entry = entries[index],
                  let id = entry.id,
                  let name = entry.name
            else { return nil }
            let arguments = entry.arguments.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !arguments.isEmpty else { return nil }
            return AIToolCall(id: id, name: name, argumentsJSON: arguments)
        }
    }

    public func assembledResponseJSON() -> String? {
        let calls = buildToolCalls()
        guard !calls.isEmpty else { return nil }
        let toolCalls: [[String: Any]] = calls.map { call in
            [
                "id": call.id,
                "type": "function",
                "function": [
                    "name": call.name,
                    "arguments": call.argumentsJSON
                ] as [String: Any]
            ]
        }
        let message: [String: Any] = ["role": "assistant", "tool_calls": toolCalls]
        guard let data = try? JSONSerialization.data(withJSONObject: message, options: [.sortedKeys]),
              let text = String(data: data, encoding: .utf8)
        else { return nil }
        return text
    }
}
