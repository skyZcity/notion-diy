import Foundation

public enum PageContextBuilder {
    public static let defaultBudget = 10_000

    public static func build(
        pageID: UUID,
        title: String,
        blocks: [Block],
        budget: Int = defaultBudget
    ) -> (text: String, truncated: Bool) {
        var lines: [String] = []
        var used = 0
        var truncated = false

        func appendLine(_ line: String) {
            let addition = lines.isEmpty ? line.count : line.count + 1
            if used + addition > budget {
                truncated = true
                return
            }
            lines.append(line)
            used += addition
        }

        appendLine("\(pageID.uuidString)|page|\(title)")
        if truncated {
            return (lines.joined(separator: "\n"), truncated)
        }

        func visit(_ block: Block) {
            guard !truncated else { return }
            let line = "\(block.id.uuidString)|\(kindString(for: block.content))|\(block.content.plainString)"
            appendLine(line)
            guard !truncated else { return }
            for child in block.children {
                visit(child)
            }
        }

        for block in blocks {
            visit(block)
        }

        return (lines.joined(separator: "\n"), truncated)
    }

    private static func kindString(for content: BlockContent) -> String {
        switch content {
        case .paragraph:
            return "paragraph"
        case .heading(let level, _):
            return "heading\(level.rawValue)"
        case .bulletedListItem:
            return "bulletedListItem"
        case .numberedListItem:
            return "numberedListItem"
        case .task:
            return "task"
        case .quote:
            return "quote"
        case .code:
            return "code"
        case .designTask:
            return "designTask"
        case .designAnnotation:
            return "designAnnotation"
        case .prototypeReference:
            return "prototypeReference"
        }
    }
}
