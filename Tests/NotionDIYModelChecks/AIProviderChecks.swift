import Foundation
import NotionDIYCore

func runAIProviderChecks() async throws {
    checkSSEParserEmitsDeltasAndFinished()
    checkSSEParserSkipsBadChunks()
    checkSSEParserEmitsToolCallDeltas()
    checkSSEParserCapturesUsageOnDone()
    checkToolCallStreamAccumulatorBuildsCalls()
    checkToolCallStreamAccumulatorSkipsEmptyArguments()
    checkAIToolArgumentsJSONRepairTruncatedObject()
    try checkAIToolArgumentsJSONRepairDetachedFrameWrapper()
    try checkAIToolArgumentsJSONRepairOrphanTrailingProperties()
    checkAIToolArgumentsDumpIsOptIn()
    checkAIToolArgumentsParseReportsStrictInput()
    checkAIToolArgumentsParseReportsRecovery()
    checkAIToolArgumentsParseDoesNotRepairStringContents()
    checkSSEParserAcceptsDoubleToolCallIndex()
    checkAIJSONUUIDRepairStableMapping()
    checkAIJSONUUIDRepairAvoidsStableUUIDCollisions()
    checkAIJSONUUIDRepairNormalizesCornerRadiusObject()
    checkAIJSONUUIDRepairRejectsNonFiniteNumbers()
    checkAIExchangeConsoleLogHonorsExplicitDisable()
    checkMockProviderStreamsFullText()
    checkMockProviderRejectsEmptyAPIKey()
    checkMessageBuilderIncludesPageTitleAndRecentTurns()
    checkMessageBuilderOmitsTitleWhenNil()
    try await checkMockProviderCompleteWithToolsReturnsToolCall()
    try checkToolArgumentsDecodeToBlockChangeSet()
    try checkProposeDesignDocumentToolDefinition()
    try checkAIDesignRequestToolPolicy()
}

private func checkAIDesignRequestToolPolicy() throws {
    let standard = AIDesignRequestPolicy.mode(
        userText: "Create an editable dashboard",
        pageDesignKind: .structured,
        dualDesignCompare: false
    )
    try check(
        AIDesignRequestPolicy.tools(for: standard).map(\.name)
            == ["propose_block_changeset", "propose_design_document"],
        "Ordinary structured requests must not expose the HTML tool"
    )

    let explicitEnglishHTML = AIDesignRequestPolicy.mode(
        userText: "Use HTML preview for this design",
        pageDesignKind: .structured,
        dualDesignCompare: false
    )
    try check(
        AIDesignRequestPolicy.tools(for: explicitEnglishHTML).map(\.name)
            == ["propose_block_changeset", "propose_design_html"],
        "Explicit English HTML requests should expose only the HTML design format"
    )

    let explicitChineseHTML = AIDesignRequestPolicy.mode(
        userText: "请改用 HTML 预览",
        pageDesignKind: .none,
        dualDesignCompare: false
    )
    try check(
        AIDesignRequestPolicy.tools(for: explicitChineseHTML).map(\.name)
            == ["propose_block_changeset", "propose_design_html"],
        "Explicit Chinese HTML requests should expose only the HTML design format"
    )

    let existingHTML = AIDesignRequestPolicy.mode(
        userText: "Polish the current design",
        pageDesignKind: .html,
        dualDesignCompare: false
    )
    try check(
        AIDesignRequestPolicy.tools(for: existingHTML).map(\.name)
            == [
                "propose_block_changeset",
                "propose_design_html",
                "propose_design_document",
            ],
        "Existing HTML pages should retain HTML editing and explicit structured conversion"
    )

    let dual = AIDesignRequestPolicy.mode(
        userText: "Compare both versions",
        pageDesignKind: .structured,
        dualDesignCompare: true
    )
    try check(
        AIDesignRequestPolicy.tools(for: dual).map(\.name)
            == ["propose_design_document", "propose_design_html"],
        "Dual comparison should expose exactly structured and HTML design tools"
    )

    try check(
        AIDesignRequestPolicy.tools(for: .rejectedHTMLFallback).map(\.name)
            == ["propose_design_html"],
        "Rejected-card HTML fallback should expose only the HTML tool"
    )

    for text in [
        "Create an HTML preview",
        "Use an HTML preview",
        "I want an HTML preview",
        "HTML preview please",
        "请给我一个 HTML 版本",
    ] {
        try check(
            AIDesignRequestPolicy.mode(
                userText: text,
                pageDesignKind: .structured,
                dualDesignCompare: false
            ) == .explicitHTML,
            "Explicit HTML request should be recognized: \(text)"
        )
    }

    try check(
        AIDesignRequestPolicy.mode(
            userText: "Do not use HTML; keep it editable",
            pageDesignKind: .html,
            dualDesignCompare: false
        ) == .standard,
        "Explicit HTML rejection should override the existing-page HTML preference"
    )

    for text in [
        "Do not use HTML",
        "Do not create HTML",
        "Don't build HTML",
        "Don’t build HTML",
        "Don't create an HTML preview",
        "不要用 HTML",
        "请不要生成 HTML",
        "不要制作 HTML",
        "不要切换到 HTML",
    ] {
        try check(
            AIDesignRequestPolicy.mode(
                userText: text,
                pageDesignKind: .structured,
                dualDesignCompare: false
            ) == .standard,
            "Negated HTML request must not be reversed: \(text)"
        )
    }

    for text in [
        "不要改文案，请用 HTML 重做",
        "不需要动画，请用 HTML",
    ] {
        try check(
            AIDesignRequestPolicy.mode(
                userText: text,
                pageDesignKind: .structured,
                dualDesignCompare: false
            ) == .explicitHTML,
            "Negation in another clause must not suppress an HTML request: \(text)"
        )
    }

    try check(
        AIDesignRequestPolicy.mode(
            userText: "HTML 当前已使用，但不要再用 HTML",
            pageDesignKind: .html,
            dualDesignCompare: false
        ) == .standard,
        "The last explicit HTML instruction should control conflicting clauses"
    )

    try check(
        AIDesignRequestPolicy.mode(
            userText: "Do not use HTML. Actually use HTML.",
            pageDesignKind: .structured,
            dualDesignCompare: false
        ) == .explicitHTML,
        "ASCII sentence boundaries should preserve the last explicit HTML instruction"
    )

    for text in [
        "避免使用 HTML",
        "无需使用 HTML",
        "不想用 HTML",
    ] {
        try check(
            AIDesignRequestPolicy.mode(
                userText: text,
                pageDesignKind: .html,
                dualDesignCompare: false
            ) == .standard,
            "Chinese HTML rejection must not be reversed: \(text)"
        )
    }

    try check(
        AIDesignRequestPolicy.allows(
            toolName: AIToolDefinition.proposeDesignDocument.name,
            in: .standard
        ),
        "Standard mode should accept its declared Design IR tool"
    )
    try check(
        !AIDesignRequestPolicy.allows(
            toolName: AIToolDefinition.proposeDesignHTML.name,
            in: .standard
        ),
        "Standard mode must reject an undeclared HTML tool call"
    )
    try check(
        !AIDesignRequestPolicy.allows(
            toolName: AIToolDefinition.proposeBlockChangeSet.name,
            in: .dualComparison
        ),
        "Dual mode must reject an undeclared block tool call"
    )

    let pageID = "00000000-0000-0000-0000-00000000D201"
    let standardGuidance = AIDesignRequestPolicy.systemGuidance(
        for: .standard,
        pageID: pageID
    )
    try check(
        !standardGuidance.contains(AIToolDefinition.proposeDesignHTML.name),
        "Standard prompt must not advertise the HTML tool"
    )
    let explicitHTMLGuidance = AIDesignRequestPolicy.systemGuidance(
        for: .explicitHTML,
        pageID: pageID
    )
    try check(
        explicitHTMLGuidance.contains("MUST call \(AIToolDefinition.proposeDesignHTML.name)"),
        "Explicit HTML prompt should require the HTML tool"
    )
}

func checkAIToolArgumentsDumpIsOptIn() {
    precondition(!AIToolArgumentsJSONRepair.isFailureDumpEnabled(environment: [:]))
    precondition(!AIToolArgumentsJSONRepair.isFailureDumpEnabled(
        environment: ["NOTIONDIY_DUMP_TOOL_ARGS": "0"]
    ))
    precondition(AIToolArgumentsJSONRepair.isFailureDumpEnabled(
        environment: ["NOTIONDIY_DUMP_TOOL_ARGS": "1"]
    ))
}

func checkAIToolArgumentsParseReportsStrictInput() {
    let json = #"{"pageID":"00000000-0000-0000-0000-00000000d201","operations":[]}"#
    let result = AIToolArgumentsJSONRepair.parse(json)
    precondition(result?.disposition == .strict)
    precondition(result?.appliedRepairs.isEmpty == true)
}

func checkAIToolArgumentsParseReportsRecovery() {
    let json = #"{"pageID":"00000000-0000-0000-0000-00000000d201","operations":[],}"#
    let result = AIToolArgumentsJSONRepair.parse(json)
    precondition(result?.disposition == .recovered)
    precondition(result?.appliedRepairs.contains(.trailingComma) == true)
}

func checkAIToolArgumentsParseDoesNotRepairStringContents() {
    let json = #"{"text":"value,}","operations":[]}"#
    let result = AIToolArgumentsJSONRepair.parse(json)
    precondition(result?.disposition == .strict)
    precondition(result?.object["text"] as? String == "value,}")
}

func checkSSEParserEmitsDeltasAndFinished() {
    let lines = [
        "data: {\"choices\":[{\"delta\":{\"content\":\"Hel\"}}]}",
        "data: {\"choices\":[{\"delta\":{\"content\":\"lo\"}}]}",
        "data: [DONE]"
    ]
    var state = SSEParseState()
    var events: [AIStreamEvent] = []
    for line in lines {
        events.append(contentsOf: OpenAICompatibleSSEParser.events(fromLine: line, state: &state))
    }
    precondition(
        events == [
            .contentDelta("Hel"),
            .contentDelta("lo"),
            .finished(StreamFinishInfo())
        ]
    )
}

func checkSSEParserSkipsBadChunks() {
    let lines = [
        "data: {not-json",
        "data: {\"choices\":[{\"delta\":{\"content\":\"OK\"}}]}",
        "data: [DONE]"
    ]
    var state = SSEParseState()
    var events: [AIStreamEvent] = []
    for line in lines {
        events.append(contentsOf: OpenAICompatibleSSEParser.events(fromLine: line, state: &state))
    }
    precondition(
        events == [
            .contentDelta("OK"),
            .finished(StreamFinishInfo())
        ]
    )
}

func checkSSEParserEmitsToolCallDeltas() {
    let lines = [
        "data: {\"choices\":[{\"delta\":{\"tool_calls\":[{\"index\":0,\"id\":\"call_1\",\"function\":{\"name\":\"propose_block_changeset\",\"arguments\":\"{\\\"page\"}}]}}]}",
        "data: {\"choices\":[{\"delta\":{\"tool_calls\":[{\"index\":0,\"function\":{\"arguments\":\"ID\\\":\\\"x\\\"}\"}}]}}]}",
        "data: [DONE]"
    ]
    var state = SSEParseState()
    var events: [AIStreamEvent] = []
    for line in lines {
        events.append(contentsOf: OpenAICompatibleSSEParser.events(fromLine: line, state: &state))
    }
    precondition(events.count == 3)
    guard case .toolCallDelta(let first) = events[0] else {
        preconditionFailure("Expected first tool delta")
    }
    precondition(first.index == 0)
    precondition(first.id == "call_1")
    precondition(first.name == "propose_block_changeset")
    precondition(first.argumentsFragment == "{\"page")

    var accumulator = ToolCallStreamAccumulator()
    for event in events {
        if case .toolCallDelta(let delta) = event {
            accumulator.apply(delta)
        }
    }
    let calls = accumulator.buildToolCalls()
    precondition(calls.count == 1)
    precondition(calls[0].name == "propose_block_changeset")
    precondition(calls[0].argumentsJSON == "{\"pageID\":\"x\"}")
}

func checkSSEParserCapturesUsageOnDone() {
    let lines = [
        "data: {\"choices\":[{\"delta\":{},\"finish_reason\":\"stop\"}],\"usage\":{\"prompt_tokens\":10,\"completion_tokens\":5,\"total_tokens\":15}}",
        "data: [DONE]"
    ]
    var state = SSEParseState()
    var events: [AIStreamEvent] = []
    for line in lines {
        events.append(contentsOf: OpenAICompatibleSSEParser.events(fromLine: line, state: &state))
    }
    guard case .finished(let info) = events.last else {
        preconditionFailure("Expected finished event")
    }
    precondition(info.finishReason == "stop")
    precondition(info.usage == TokenUsage(prompt: 10, completion: 5, total: 15))
}

func checkToolCallStreamAccumulatorBuildsCalls() {
    var accumulator = ToolCallStreamAccumulator()
    accumulator.apply(ToolCallStreamDelta(index: 0, id: "call_a", name: "tool_a"))
    accumulator.apply(ToolCallStreamDelta(index: 0, argumentsFragment: "{\"a\":1}"))
    accumulator.apply(ToolCallStreamDelta(index: 1, id: "call_b", name: "tool_b", argumentsFragment: "{}"))
    let calls = accumulator.buildToolCalls()
    precondition(calls.count == 2)
    precondition(calls[0].id == "call_a")
    precondition(calls[1].id == "call_b")
    precondition(accumulator.assembledResponseJSON()?.contains("tool_a") == true)
}

func checkToolCallStreamAccumulatorSkipsEmptyArguments() {
    var accumulator = ToolCallStreamAccumulator()
    accumulator.apply(ToolCallStreamDelta(index: 0, id: "call_a", name: "propose_design_document"))
    precondition(accumulator.buildToolCalls().isEmpty)
}

func checkAIToolArgumentsJSONRepairTruncatedObject() {
    let truncated = """
    {"pageID":"00000000-0000-0000-0000-00000000d201","document":{"schemaVersion":12,"id":"B0A45A5D-6A9B-4A13-9F82-17FB11D224B5","pageID":"00000000-0000-0000-0000-00000000d201","name":"home","root":{"id":"F24D8F05-9F66-4A54-B298-41943A498D8B","type":"frame","name":"Screen","x":0,"y":0,"width":390,"height":844,"children":[
    """
    guard let object = AIToolArgumentsJSONRepair.parseObject(truncated) else {
        preconditionFailure("Truncated tool arguments should repair")
    }
    precondition(object["pageID"] as? String == "00000000-0000-0000-0000-00000000d201")
}

func checkAIToolArgumentsJSONRepairDetachedFrameWrapper() throws {
    let fixtureURL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .appendingPathComponent("Fixtures/deepseek-design-args.json")
    guard FileManager.default.fileExists(atPath: fixtureURL.path) else { return }
    guard let json = try? String(contentsOf: fixtureURL, encoding: .utf8) else { return }
    guard AIToolArgumentsJSONRepair.parseObject(json) != nil else {
        throw CheckFailure(
            description: "Detached frame wrapper repair should parse DeepSeek fixture: \(AIToolArgumentsJSONRepair.failureHint(json))"
        )
    }

    // Same structural bug, but frame metadata key order differs (type before height).
    let reordered = json.replacingOccurrences(
        of: #"],"height":260,"id":"5061F553-E3AF-4BC2-8CB1-6CF929AFCE98","name":"CardsContainer","type":"frame","width":390,"x":0,"y":110},"#,
        with: #"],"type":"frame","width":390,"height":260,"id":"5061F553-E3AF-4BC2-8CB1-6CF929AFCE98","name":"CardsContainer","x":0,"y":110},"#
    )
    guard reordered != json else {
        throw CheckFailure(description: "Expected to synthesize reordered-keys DeepSeek fixture variant")
    }
    guard AIToolArgumentsJSONRepair.parseObject(reordered) != nil else {
        throw CheckFailure(
            description: "Detached frame repair should tolerate reordered frame keys: \(AIToolArgumentsJSONRepair.failureHint(reordered))"
        )
    }
}

func checkAIToolArgumentsJSONRepairOrphanTrailingProperties() throws {
    let fixtureURL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .appendingPathComponent("Fixtures/failed-orphan-y-design-args.json")
    guard FileManager.default.fileExists(atPath: fixtureURL.path) else { return }
    let json = try String(contentsOf: fixtureURL, encoding: .utf8)
    guard let object = AIToolArgumentsJSONRepair.parseObject(json) else {
        throw CheckFailure(
            description: "Orphan trailing property JSON should repair: \(AIToolArgumentsJSONRepair.failureHint(json))"
        )
    }
    guard let document = object["document"] as? [String: Any],
          let root = document["root"] as? [String: Any],
          let children = root["children"] as? [Any]
    else {
        throw CheckFailure(description: "Repaired orphan-y args should expose document.root.children")
    }
    try check(children.count >= 2, "Repaired chat design should keep multiple root children")
}

func checkSSEParserAcceptsDoubleToolCallIndex() {
    let line = #"data: {"choices":[{"delta":{"tool_calls":[{"index":0.0,"function":{"arguments":"{\"a\":1}"}}]}}]}"#
    var state = SSEParseState()
    let events = OpenAICompatibleSSEParser.events(fromLine: line, state: &state)
    guard case .toolCallDelta(let delta) = events.first else {
        preconditionFailure("Expected tool call delta")
    }
    precondition(delta.index == 0)
    precondition(delta.argumentsFragment == "{\"a\":1}")
}

func checkAIJSONUUIDRepairStableMapping() {
    let first = AIJSONUUIDRepair.stableUUID(from: "BG_001")
    let second = AIJSONUUIDRepair.stableUUID(from: "BG_001")
    let third = AIJSONUUIDRepair.stableUUID(from: "BG_002")
    precondition(first == second)
    precondition(first != third)
    precondition(UUID(uuidString: "A1B2C3D4-1234-5678-9ABC-DEF012345678") == AIJSONUUIDRepair.stableUUID(from: "A1B2C3D4-1234-5678-9ABC-DEF012345678"))
}

func checkAIJSONUUIDRepairAvoidsStableUUIDCollisions() {
    precondition(
        AIJSONUUIDRepair.stableUUID(from: "TAB_ENGLISH")
            != AIJSONUUIDRepair.stableUUID(from: "FEATURED_CN")
    )

    let payload: [String: Any] = [
        "root": [
            "id": "TAB_ENGLISH",
            "children": [
                ["id": "FEATURED_CN"]
            ]
        ] as [String: Any]
    ]
    let repaired = AIJSONUUIDRepair.repair(payload) as? [String: Any]
    let root = repaired?["root"] as? [String: Any]
    let rootID = root?["id"] as? String
    let childID = (root?["children"] as? [[String: Any]])?.first?["id"] as? String
    precondition(rootID != childID, "Repair should assign distinct UUIDs for colliding string IDs")
}

func checkAIJSONUUIDRepairNormalizesCornerRadiusObject() {
    let cornerRadiusObject: [String: Any] = [
        "cornerRadius": ["topLeft": 12, "topRight": 8, "bottomLeft": 4, "bottomRight": 0] as [String: Any]
    ]
    let repaired = AIJSONUUIDRepair.repair(cornerRadiusObject) as? [String: Any]
    precondition(repaired?["cornerRadius"] as? Double == 12)
}

func checkAIJSONUUIDRepairRejectsNonFiniteNumbers() {
    let payload: [String: Any] = [
        "width": "nan",
        "cornerRadius": ["topLeft": "1e309"] as [String: Any],
    ]
    guard let repaired = AIJSONUUIDRepair.repair(payload) as? [String: Any] else {
        preconditionFailure("Repair should preserve a dictionary payload")
    }
    if let width = repaired["width"] as? Double {
        precondition(width.isFinite, "Repair must not emit non-finite width")
    }
    if let cornerRadius = repaired["cornerRadius"] as? Double {
        precondition(cornerRadius.isFinite, "Repair must not emit non-finite corner radius")
    }
    precondition(
        JSONSerialization.isValidJSONObject(repaired),
        "Repair output with non-finite numeric strings must remain valid JSON"
    )
}

func checkAIExchangeConsoleLogHonorsExplicitDisable() {
    setenv("NOTIONDIY_AI_LOG", "0", 1)
    defer { unsetenv("NOTIONDIY_AI_LOG") }
    precondition(!AIExchangeConsoleLog.isEnabled())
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

func checkMockProviderCompleteWithToolsReturnsToolCall() async throws {
    let pageID = fixedUUID("00000000-0000-0000-0000-00000000c201")
    let blockID = fixedUUID("00000000-0000-0000-0000-00000000c202")
    let argumentsJSON = """
    {"pageID":"\(pageID.uuidString)","operations":[{"type":"updateBlockPlain","blockID":"\(blockID.uuidString)","plain":"Revised"}]}
    """
    let mock = MockAIProvider(
        deltas: [],
        toolCompletionResult: .toolCalls([
            AIToolCall(id: "call_1", name: "propose_block_changeset", argumentsJSON: argumentsJSON)
        ])
    )
    let result = try await mock.completeWithTools(
        messages: [AIChatMessage(role: .user, content: "update the block")],
        configuration: AIProviderConfiguration(
            baseURL: URL(string: "https://api.openai.com/v1")!,
            model: "gpt-4o-mini"
        ),
        apiKey: "test",
        tools: [.proposeBlockChangeSet]
    )
    guard case .toolCalls(let calls) = result else {
        preconditionFailure("Expected toolCalls from mock completeWithTools")
    }
    precondition(calls.count == 1)
    precondition(calls[0].name == "propose_block_changeset")
    precondition(calls[0].argumentsJSON == argumentsJSON)
}

func checkToolArgumentsDecodeToBlockChangeSet() throws {
    let pageID = fixedUUID("00000000-0000-0000-0000-00000000c201")
    let blockID = fixedUUID("00000000-0000-0000-0000-00000000c202")
    let argumentsJSON = """
    {"pageID":"\(pageID.uuidString)","operations":[{"type":"insertParagraph","afterBlockID":"\(blockID.uuidString)","plain":"New paragraph"}]}
    """
    let decoded = try BlockChangeSetDecoding.decode(fromArgumentsJSON: argumentsJSON)
    precondition(decoded.pageID == pageID)
    precondition(decoded.operations.count == 1)
    guard case .insertParagraph(let afterBlockID, let plain) = decoded.operations[0] else {
        preconditionFailure("Expected insertParagraph operation")
    }
    precondition(afterBlockID == blockID)
    precondition(plain == "New paragraph")
}
