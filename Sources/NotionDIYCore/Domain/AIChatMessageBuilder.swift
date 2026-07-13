import Foundation

public enum AIChatMessageBuilder {
    public static let defaultSystemPrompt =
        "You are a helpful assistant embedded in a local-first notes app on macOS. Reply concisely."

    public static func build(
        pageTitle: String?,
        history: [AIChatMessage],
        userText: String,
        maxHistoryMessages: Int = 20
    ) -> [AIChatMessage] {
        var system = defaultSystemPrompt
        if let pageTitle, !pageTitle.isEmpty {
            system += " Current page title: \(pageTitle)."
        }
        let recent: [AIChatMessage]
        if history.count > maxHistoryMessages {
            recent = Array(history.suffix(maxHistoryMessages))
        } else {
            recent = history
        }
        return [AIChatMessage(role: .system, content: system)]
            + recent
            + [AIChatMessage(role: .user, content: userText)]
    }
}
