import Foundation

public enum AIDesignRequestMode: Equatable, Sendable {
    case standard
    case explicitHTML
    case existingHTML
    case dualComparison
    case rejectedHTMLFallback
}

public enum AIDesignRequestPolicy {
    private enum HTMLIntent {
        case request
        case reject
    }

    public static func mode(
        userText: String,
        pageDesignKind: PageDesignKind,
        dualDesignCompare: Bool
    ) -> AIDesignRequestMode {
        if dualDesignCompare {
            return .dualComparison
        }
        switch htmlIntent(userText) {
        case .reject:
            return .standard
        case .request:
            return .explicitHTML
        case nil:
            break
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
        htmlIntent(userText) == .request
    }

    private static func containsHTMLRequest(spaced: String, compact: String) -> Bool {
        let englishPatterns = [
            #"\b(?:use|using|generate|create|build|make|want|need|prefer|choose)\s+(?:an?\s+)?html(?:/css)?\b"#,
            #"\b(?:switch|convert)\s+to\s+(?:an?\s+)?html(?:/css)?\b"#,
            #"\b(?:give|show)\s+me\s+(?:an?\s+)?html(?:/css)?\b"#,
            #"\bhtml(?:/css|\s+css)?\s+(?:preview|version|mockup)\s+please\b"#,
        ]
        if englishPatterns.contains(where: { matches($0, in: spaced) }) {
            return true
        }

        guard compact.contains("html") else { return false }
        let chineseActions = [
            "用html",
            "改用html",
            "切换到html",
            "转换为html",
            "转成html",
            "改成html",
            "生成html",
            "创建html",
            "制作html",
            "给我一个html",
            "给我html",
            "要html",
        ]
        return chineseActions.contains(where: compact.contains)
    }

    private static func normalizedText(_ userText: String) -> (spaced: String, compact: String) {
        let spaced = userText
            .replacingOccurrences(of: "’", with: "'")
            .lowercased()
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        return (spaced, spaced.filter { !$0.isWhitespace })
    }

    private static func htmlIntent(_ userText: String) -> HTMLIntent? {
        let separators = CharacterSet(charactersIn: ".,，。:：;；!?！？\n")
        let clauses = userText.components(separatedBy: separators)
        var resolvedIntent: HTMLIntent?

        for clause in clauses {
            let (spaced, compact) = normalizedText(clause)
            guard spaced.contains("html") else { continue }
            if containsHTMLNegation(spaced: spaced, compact: compact) {
                resolvedIntent = .reject
            } else if containsHTMLRequest(spaced: spaced, compact: compact) {
                resolvedIntent = .request
            }
        }
        return resolvedIntent
    }

    private static func containsHTMLNegation(spaced: String, compact: String) -> Bool {
        let englishPatterns = [
            #"\b(?:do\s+not|don't|dont|never)\s+(?:[a-z]+\s+){0,3}html(?:/css)?\b"#,
            #"\b(?:avoid|without|no|not)\s+(?:[a-z]+\s+){0,2}html(?:/css)?\b"#,
        ]
        if englishPatterns.contains(where: { matches($0, in: spaced) }) {
            return true
        }

        if compact.contains("无需html")
            || compact.contains("避免html")
            || compact.contains("禁止html")
            || compact.contains("拒绝html")
            || compact.contains("不要html")
        {
            return true
        }

        let prefixes = ["不要", "别", "不", "无需", "避免", "禁止", "拒绝"]
        let modifiers = ["", "再", "继续", "再继续"]
        let actions = [
            "用", "使用", "生成", "创建", "制作",
            "切换到", "转换为", "转成", "做", "要", "需要",
            "想用", "想使用",
        ]
        return prefixes.contains { prefix in
            modifiers.contains { modifier in
                actions.contains { action in
                    compact.contains("\(prefix)\(modifier)\(action)html")
                }
            }
        }
    }

    private static func matches(_ pattern: String, in text: String) -> Bool {
        text.range(of: pattern, options: .regularExpression) != nil
    }

    private static func structuredDesignIRGuidance(pageID: String) -> String {
        " Call \(AIToolDefinition.proposeDesignDocument.name) with editable Design IR v1 for pageID \(pageID)." +
            " node.kind must be frame, text, rect, or instance; approximate arcs/circles/pies as rect with cornerRadius." +
            " Every node needs kind; any node with visible copy must use kind text with a text string and typography.* (fontSize, fontWeight, textAlign, fontFamily)." +
            " Use kind instance only with instance.component matching a components[].key; optional instance.variant matches a variant key from that component's variants[].key; otherwise use frame or rect." +
            " Use readable unique keys, flat nodes. Do not generate UUIDs or schemaVersion."
    }
}
