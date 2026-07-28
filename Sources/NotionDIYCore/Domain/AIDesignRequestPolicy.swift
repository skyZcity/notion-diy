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

    public static func explicitlyRequestsHTML(_ userText: String) -> Bool {
        let lowercase = userText.lowercased()
        let spaced = lowercase
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        let compact = spaced.filter { !$0.isWhitespace }

        let englishInstructions = [
            "use html",
            "using html",
            "switch to html",
            "convert to html",
            "generate html",
            "create html",
            "build html",
            "make html",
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
        ]
        return chineseInstructions.contains(where: compact.contains)
    }
}
