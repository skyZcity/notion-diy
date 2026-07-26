import Foundation
import NotionDIYCore

struct OpenAICompatibleProvider: AIProvider {
    var session: URLSession = .shared
    var timeoutInterval: TimeInterval = 120

    func streamChat(
        messages: [AIChatMessage],
        configuration: AIProviderConfiguration,
        apiKey: String,
        tools: [AIToolDefinition]?,
        sessionLog: AIStreamSessionLog?
    ) -> AsyncThrowingStream<AIStreamEvent, Error> {
        AsyncThrowingStream { continuation in
            guard !apiKey.isEmpty else {
                continuation.finish(throwing: AIProviderError.missingAPIKey)
                return
            }
            guard let url = chatCompletionsURL(from: configuration.baseURL) else {
                continuation.finish(throwing: AIProviderError.invalidConfiguration)
                return
            }

            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.timeoutInterval = timeoutInterval
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")

            var body: [String: Any] = [
                "model": configuration.model,
                "stream": true,
                "messages": messages.map { ["role": $0.role.rawValue, "content": $0.content] }
            ]
            if let tools, !tools.isEmpty {
                body["tools"] = tools.map { toolPayload(from: $0) }
            }

            let requestBodyData: Data
            do {
                requestBodyData = try JSONSerialization.data(withJSONObject: body, options: [.sortedKeys])
                request.httpBody = requestBodyData
            } catch {
                continuation.finish(throwing: AIProviderError.decoding)
                return
            }

            let work = Task {
                do {
                    let (bytes, response) = try await session.bytes(for: request)
                    if let http = response as? HTTPURLResponse, !(200 ... 299).contains(http.statusCode) {
                        sessionLog?.setHTTPStatus(http.statusCode)
                        var errBody = ""
                        for try await line in bytes.lines {
                            errBody += line
                            sessionLog?.appendRawLine(line)
                        }
                        let clipped = String(errBody.prefix(500))
                        sessionLog?.setErrorSummary("HTTP \(http.statusCode)")
                        continuation.finish(
                            throwing: AIProviderError.httpStatus(
                                http.statusCode,
                                body: clipped.isEmpty ? nil : clipped
                            )
                        )
                        return
                    }

                    var parseState = SSEParseState()
                    for try await line in bytes.lines {
                        try Task.checkCancellation()
                        sessionLog?.appendRawLine(line)
                        for event in OpenAICompatibleSSEParser.events(fromLine: line, state: &parseState) {
                            continuation.yield(event)
                        }
                    }
                    continuation.finish()
                } catch is CancellationError {
                    sessionLog?.setErrorSummary("cancelled")
                    continuation.finish(throwing: AIProviderError.cancelled)
                } catch let error as AIProviderError {
                    if case .cancelled = error {
                        sessionLog?.setErrorSummary("cancelled")
                    }
                    continuation.finish(throwing: error)
                } catch {
                    sessionLog?.setErrorSummary(error.localizedDescription)
                    continuation.finish(throwing: AIProviderError.transport(error.localizedDescription))
                }
            }
            continuation.onTermination = { @Sendable _ in
                work.cancel()
            }
        }
    }

    func completeWithTools(
        messages: [AIChatMessage],
        configuration: AIProviderConfiguration,
        apiKey: String,
        tools: [AIToolDefinition]
    ) async throws -> AIToolCompletionResult {
        guard !apiKey.isEmpty else {
            throw AIProviderError.missingAPIKey
        }
        guard let url = chatCompletionsURL(from: configuration.baseURL) else {
            throw AIProviderError.invalidConfiguration
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = timeoutInterval
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")

        let body: [String: Any] = [
            "model": configuration.model,
            "stream": false,
            "messages": messages.map { ["role": $0.role.rawValue, "content": $0.content] },
            "tools": tools.map { toolPayload(from: $0) }
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await session.data(for: request)
        if let http = response as? HTTPURLResponse, !(200 ... 299).contains(http.statusCode) {
            let bodyText = String(data: data, encoding: .utf8)
            throw AIProviderError.httpStatus(http.statusCode, body: bodyText.map { String($0.prefix(500)) })
        }

        return try parseToolCompletionResponse(data: data)
    }

    private func toolPayload(from tool: AIToolDefinition) -> [String: Any] {
        let parameters: Any
        if let schemaData = tool.parametersJSONSchema.data(using: .utf8),
           let schemaObject = try? JSONSerialization.jsonObject(with: schemaData) {
            parameters = schemaObject
        } else {
            parameters = [String: Any]()
        }
        return [
            "type": "function",
            "function": [
                "name": tool.name,
                "description": tool.description,
                "parameters": parameters
            ] as [String: Any]
        ]
    }

    private func parseToolCompletionResponse(data: Data) throws -> AIToolCompletionResult {
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = object["choices"] as? [[String: Any]],
              let first = choices.first,
              let message = first["message"] as? [String: Any]
        else {
            throw AIProviderError.decoding
        }

        if let toolCalls = message["tool_calls"] as? [[String: Any]], !toolCalls.isEmpty {
            let parsed = try toolCalls.map { try parseToolCall($0) }
            return .toolCalls(parsed)
        }

        let content = message["content"] as? String ?? ""
        return .message(content)
    }

    private func parseToolCall(_ object: [String: Any]) throws -> AIToolCall {
        guard let id = object["id"] as? String,
              let function = object["function"] as? [String: Any],
              let name = function["name"] as? String
        else {
            throw AIProviderError.decoding
        }
        let arguments = function["arguments"] as? String ?? ""
        return AIToolCall(id: id, name: name, argumentsJSON: arguments)
    }

    private func chatCompletionsURL(from baseURL: URL) -> URL? {
        let trimmed = baseURL.absoluteString.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        return URL(string: trimmed + "/chat/completions")
    }
}
