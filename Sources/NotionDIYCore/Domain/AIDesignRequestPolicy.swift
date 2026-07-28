import Foundation

public enum AIDesignRequestMode: Equatable, Sendable {
    case standard
    case explicitHTML
    case existingHTML
    case dualComparison
    case rejectedHTMLFallback
}

public enum AIDesignRequestPolicy {
    public static func mode(
        userText: String,
        pageDesignKind: PageDesignKind,
        dualDesignCompare: Bool
    ) -> AIDesignRequestMode {
        if dualDesignCompare {
            return .dualComparison
        }
        if explicitlyRejectsHTML(userText) {
            return .standard
        }
        if explicitlyRequestsHTML(userText) {
            return .explicitHTML
        }
        if pageDesignKind == .html {
            return .existingHTML
        }
        return .standard
    }

    public static func tools(for mode: AIDesignRequestMode) -> [AIToolDefinition] {
        switch mode {
        case .standard:
            return [.proposeBlockChangeSet, .proposeDesignDocument]
        case .explicitHTML:
            return [.proposeBlockChangeSet, .proposeDesignHTML]
        case .existingHTML:
            return [.proposeBlockChangeSet, .proposeDesignHTML, .proposeDesignDocument]
        case .dualComparison:
            return [.proposeDesignDocument, .proposeDesignHTML]
        case .rejectedHTMLFallback:
            return [.proposeDesignHTML]
        }
    }

    public static func allows(toolName: String, in mode: AIDesignRequestMode) -> Bool {
        tools(for: mode).contains { $0.name == toolName }
    }

    public static func systemGuidance(
        for mode: AIDesignRequestMode,
        pageID: String
    ) -> String {
        switch mode {
        case .dualComparison:
            return " The user wants a side-by-side JSON vs HTML design comparison." +
                " You MUST call BOTH tools in this turn:" +
                " 1)\(structuredDesignIRGuidance(pageID: pageID));" +
                " 2) \(AIToolDefinition.proposeDesignHTML.name) with standalone HTML/CSS for pageID \(pageID) and the same visual intent." +
                " Keep layout, copy, and colors aligned so the previews can be compared." +
                " Do not call \(AIToolDefinition.proposeBlockChangeSet.name)." +
                " Do not reply with text only — emit both tool calls."
        case .standard:
            return " When the user asks to edit page blocks, call \(AIToolDefinition.proposeBlockChangeSet.name) with a ChangeSet for pageID \(pageID)." +
                " When the user asks to edit the design canvas,\(structuredDesignIRGuidance(pageID: pageID))" +
                " Prefer \(AIToolDefinition.proposeDesignDocument.name) so the design stays editable in the inspector." +
                " For general questions, reply with text only."
        case .explicitHTML:
            return " When the user asks to edit page blocks, call \(AIToolDefinition.proposeBlockChangeSet.name) with a ChangeSet for pageID \(pageID)." +
                " The user explicitly requested an HTML preview." +
                " For design work, you MUST call \(AIToolDefinition.proposeDesignHTML.name) with standalone HTML/CSS for pageID \(pageID)." +
                " Do not call \(AIToolDefinition.proposeDesignDocument.name)." +
                " For general questions, reply with text only."
        case .existingHTML:
            return " When the user asks to edit page blocks, call \(AIToolDefinition.proposeBlockChangeSet.name) with a ChangeSet for pageID \(pageID)." +
                " The current page already uses an HTML design. Prefer \(AIToolDefinition.proposeDesignHTML.name) with standalone HTML/CSS for pageID \(pageID)." +
                " Only if the user explicitly asks to convert back to structured JSON:\(structuredDesignIRGuidance(pageID: pageID))" +
                " For general questions, reply with text only."
        case .rejectedHTMLFallback:
            return " The previous structured design was rejected." +
                " You MUST call \(AIToolDefinition.proposeDesignHTML.name) with standalone HTML/CSS for pageID \(pageID)." +
                " Do not call \(AIToolDefinition.proposeDesignDocument.name) or \(AIToolDefinition.proposeBlockChangeSet.name)."
        }
    }

    public static func explicitlyRequestsHTML(_ userText: String) -> Bool {
        let (spaced, compact) = normalizedText(userText)
        guard !containsHTMLNegation(spaced: spaced, compact: compact) else {
            return false
        }

        let englishInstructions = [
            "use html",
            "using html",
            "switch to html",
            "convert to html",
            "generate html",
            "generate an html",
            "create html",
            "create an html",
            "build html",
            "build an html",
            "make html",
            "make an html",
            "want html",
            "want an html",
            "give me html",
            "give me an html",
            "html preview please",
            "html version please",
            "html mockup please",
            "html/css",
            "html css",
        ]
        if englishInstructions.contains(where: spaced.contains) {
            return true
        }

        let chineseInstructions = [
            "用html",
            "切换到html",
            "转换为html",
            "转成html",
            "生成html",
            "创建html",
            "制作html",
            "给我一个html",
            "给我html",
            "要html",
            "html预览",
            "html版本",
        ]
        return chineseInstructions.contains(where: compact.contains)
    }

    private static func explicitlyRejectsHTML(_ userText: String) -> Bool {
        let (spaced, compact) = normalizedText(userText)
        return containsHTMLNegation(spaced: spaced, compact: compact)
    }

    private static func normalizedText(_ userText: String) -> (spaced: String, compact: String) {
        let spaced = userText
            .lowercased()
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        return (spaced, spaced.filter { !$0.isWhitespace })
    }

    private static func containsHTMLNegation(spaced: String, compact: String) -> Bool {
        let englishNegations = [
            "do not use html",
            "don't use html",
            "dont use html",
            "do not generate html",
            "don't generate html",
            "do not create an html",
            "don't create an html",
            "without html",
            "avoid html",
            "no html",
            "not html",
        ]
        let chineseNegations = [
            "不要html",
            "不要用html",
            "别用html",
            "不用html",
            "不使用html",
            "不要生成html",
            "别生成html",
            "不要创建html",
            "无需html",
        ]
        return englishNegations.contains(where: spaced.contains)
            || chineseNegations.contains(where: compact.contains)
    }

    private static func structuredDesignIRGuidance(pageID: String) -> String {
        " Call \(AIToolDefinition.proposeDesignDocument.name) with editable Design IR v1 for pageID \(pageID)." +
            " node.kind must be frame, text, rect, or instance; approximate arcs/circles/pies as rect with cornerRadius." +
            " Every node needs kind; any node with visible copy must use kind text with a text string and typography.* (fontSize, fontWeight, textAlign, fontFamily)." +
            " Use kind instance only with instance.component matching a components[].key; optional instance.variant matches a variant key from that component's variants[].key; otherwise use frame or rect." +
            " Use readable unique keys, flat nodes. Do not generate UUIDs or schemaVersion."
    }
}
