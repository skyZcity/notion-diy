import Foundation
import NotionDIYCore

func runAIProviderChecks() throws {
    checkSSEParserEmitsDeltasAndFinished()
    checkSSEParserSkipsBadChunks()
    checkMockProviderStreamsFullText()
    checkMockProviderRejectsEmptyAPIKey()
    checkMessageBuilderIncludesPageTitleAndRecentTurns()
    checkMessageBuilderOmitsTitleWhenNil()
}

func checkSSEParserEmitsDeltasAndFinished() {
    let lines = [
        "data: {\"choices\":[{\"delta\":{\"content\":\"Hel\"}}]}",
        "data: {\"choices\":[{\"delta\":{\"content\":\"lo\"}}]}",
        "data: [DONE]"
    ]
    var events: [AIStreamEvent] = []
    for line in lines {
        events.append(contentsOf: OpenAICompatibleSSEParser.events(fromLine: line))
    }
    precondition(events == [.delta("Hel"), .delta("lo"), .finished])
}

func checkSSEParserSkipsBadChunks() {
    let lines = [
        "data: {not-json",
        "data: {\"choices\":[{\"delta\":{\"content\":\"OK\"}}]}",
        "data: [DONE]"
    ]
    var events: [AIStreamEvent] = []
    for line in lines {
        events.append(contentsOf: OpenAICompatibleSSEParser.events(fromLine: line))
    }
    precondition(events == [.delta("OK"), .finished])
}

func checkMockProviderStreamsFullText() {
    let mock = MockAIProvider(deltas: ["A", "B"], delayNanoseconds: 0)
    let text = try! mock.collectAllDeltasSync(apiKey: "test")
    precondition(text == "AB")
}

func checkMockProviderRejectsEmptyAPIKey() {
    let mock = MockAIProvider(deltas: ["A"], delayNanoseconds: 0)
    do {
        _ = try mock.collectAllDeltasSync(apiKey: "")
        preconditionFailure("Expected missingAPIKey for empty apiKey")
    } catch let error as AIProviderError {
        precondition(error == .missingAPIKey)
    } catch {
        preconditionFailure("Unexpected error: \(error)")
    }
}

func checkMessageBuilderIncludesPageTitleAndRecentTurns() {
    let history: [AIChatMessage] = [
        AIChatMessage(role: .user, content: "u1"),
        AIChatMessage(role: .assistant, content: "a1"),
        AIChatMessage(role: .user, content: "u2"),
        AIChatMessage(role: .assistant, content: "a2")
    ]
    let built = AIChatMessageBuilder.build(
        pageTitle: "首页",
        history: history,
        userText: "现在呢",
        maxHistoryMessages: 2
    )
    precondition(built.first?.role == .system)
    precondition(built.first?.content.contains("首页") == true)
    precondition(built.count == 4)
    precondition(built[1].content == "u2")
    precondition(built[2].content == "a2")
    precondition(built[3].role == .user && built[3].content == "现在呢")
}

func checkMessageBuilderOmitsTitleWhenNil() {
    let built = AIChatMessageBuilder.build(
        pageTitle: nil,
        history: [],
        userText: "hi",
        maxHistoryMessages: 10
    )
    precondition(built.count == 2)
    precondition(built[0].role == .system)
    precondition(built[0].content.contains("首页") == false)
    precondition(built[1].content == "hi")
}
