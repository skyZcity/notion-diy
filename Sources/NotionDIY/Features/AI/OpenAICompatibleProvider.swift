import Foundation
import NotionDIYCore

struct OpenAICompatibleProvider: AIProvider {
    var session: URLSession = .shared
    var timeoutInterval: TimeInterval = 120

    func streamChat(
        messages: [AIChatMessage],
        configuration: AIProviderConfiguration,
        apiKey: String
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

            let body: [String: Any] = [
                "model": configuration.model,
                "stream": true,
                "messages": messages.map { ["role": $0.role.rawValue, "content": $0.content] }
            ]
            do {
                request.httpBody = try JSONSerialization.data(withJSONObject: body)
            } catch {
                continuation.finish(throwing: AIProviderError.decoding)
                return
            }

            let work = Task {
                do {
                    let (bytes, response) = try await session.bytes(for: request)
                    if let http = response as? HTTPURLResponse, !(200 ... 299).contains(http.statusCode) {
                        var errBody = ""
                        for try await line in bytes.lines {
                            errBody += line
                        }
                        continuation.finish(
                            throwing: AIProviderError.httpStatus(
                                http.statusCode,
                                body: String(errBody.prefix(500))
                            )
                        )
                        return
                    }
                    for try await line in bytes.lines {
                        try Task.checkCancellation()
                        for event in OpenAICompatibleSSEParser.events(fromLine: line) {
                            continuation.yield(event)
                        }
                    }
                    continuation.finish()
                } catch is CancellationError {
                    continuation.finish(throwing: AIProviderError.cancelled)
                } catch let error as AIProviderError {
                    continuation.finish(throwing: error)
                } catch {
                    continuation.finish(throwing: AIProviderError.transport(error.localizedDescription))
                }
            }
            continuation.onTermination = { @Sendable _ in
                work.cancel()
            }
        }
    }

    private func chatCompletionsURL(from baseURL: URL) -> URL? {
        let trimmed = baseURL.absoluteString.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        return URL(string: trimmed + "/chat/completions")
    }
}
