import Foundation

public enum SlashBlockKind: String, Sendable, CaseIterable, Equatable {
    case paragraph
    case heading1
    case heading2
    case heading3
    case bulleted
    case numbered
    case task
    case quote
    case code
    case designTask
    case designAnnotation
    case prototypeReference
}

public struct SlashCatalogItem: Sendable, Equatable {
    public var kind: SlashBlockKind
    public var titleKey: String
    public var aliases: [String]

    public init(kind: SlashBlockKind, titleKey: String, aliases: [String]) {
        self.kind = kind
        self.titleKey = titleKey
        self.aliases = aliases
    }
}

public enum SlashCatalog {
    public static let all: [SlashCatalogItem] = [
        SlashCatalogItem(
            kind: .paragraph,
            titleKey: "slash.paragraph",
            aliases: ["paragraph", "text", "正文", "段落"]
        ),
        SlashCatalogItem(
            kind: .heading1,
            titleKey: "slash.heading1",
            aliases: ["h1", "heading 1", "heading1", "标题1", "标题 1"]
        ),
        SlashCatalogItem(
            kind: .heading2,
            titleKey: "slash.heading2",
            aliases: ["h2", "heading 2", "heading2", "标题2", "标题 2"]
        ),
        SlashCatalogItem(
            kind: .heading3,
            titleKey: "slash.heading3",
            aliases: ["h3", "heading 3", "heading3", "标题3", "标题 3"]
        ),
        SlashCatalogItem(
            kind: .bulleted,
            titleKey: "slash.bulleted",
            aliases: ["bullet", "bulleted", "list", "无序", "列表"]
        ),
        SlashCatalogItem(
            kind: .numbered,
            titleKey: "slash.numbered",
            aliases: ["numbered", "number", "ordered", "有序", "编号"]
        ),
        SlashCatalogItem(
            kind: .task,
            titleKey: "slash.task",
            aliases: ["task", "todo", "checkbox", "任务", "待办"]
        ),
        SlashCatalogItem(
            kind: .quote,
            titleKey: "slash.quote",
            aliases: ["quote", "blockquote", "引用"]
        ),
        SlashCatalogItem(
            kind: .code,
            titleKey: "slash.code",
            aliases: ["code", "代码"]
        ),
        SlashCatalogItem(
            kind: .designTask,
            titleKey: "slash.designTask",
            aliases: ["design", "design task", "ai", "设计任务"]
        ),
        SlashCatalogItem(
            kind: .designAnnotation,
            titleKey: "slash.designAnnotation",
            aliases: ["annotation", "annotate", "note", "标注", "红线"]
        ),
        SlashCatalogItem(
            kind: .prototypeReference,
            titleKey: "slash.prototypeReference",
            aliases: ["prototype", "reference", "原型", "引用原型"]
        )
    ]

    public static func filtered(query: String, languageCode: String) -> [SlashCatalogItem] {
        let normalized = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !normalized.isEmpty else { return all }

        return all.filter { item in
            let localized = localizedTitle(for: item, languageCode: languageCode).lowercased()
            if localized.contains(normalized) {
                return true
            }
            return item.aliases.contains { alias in
                alias.lowercased().contains(normalized)
            }
        }
    }

    private static func localizedTitle(for item: SlashCatalogItem, languageCode: String) -> String {
        let isChinese = languageCode.lowercased().hasPrefix("zh")
        switch item.kind {
        case .paragraph:
            return isChinese ? "段落" : "Paragraph"
        case .heading1:
            return isChinese ? "标题 1" : "Heading 1"
        case .heading2:
            return isChinese ? "标题 2" : "Heading 2"
        case .heading3:
            return isChinese ? "标题 3" : "Heading 3"
        case .bulleted:
            return isChinese ? "无序列表" : "Bulleted list"
        case .numbered:
            return isChinese ? "有序列表" : "Numbered list"
        case .task:
            return isChinese ? "任务" : "Task"
        case .quote:
            return isChinese ? "引用" : "Quote"
        case .code:
            return isChinese ? "代码" : "Code"
        case .designTask:
            return isChinese ? "设计任务" : "Design task"
        case .designAnnotation:
            return isChinese ? "设计标注" : "Design annotation"
        case .prototypeReference:
            return isChinese ? "原型引用" : "Prototype reference"
        }
    }
}

public enum BlockEditorActions {
    public static func indentTarget(
        for blockID: UUID,
        in blocks: [Block]
    ) -> (newParentID: UUID, newPosition: Int)? {
        guard let location = locate(blockID, in: blocks),
              location.index > 0
        else {
            return nil
        }

        let previousSibling = location.siblings[location.index - 1]
        return (previousSibling.id, previousSibling.children.count)
    }

    public static func outdentTarget(
        for blockID: UUID,
        in blocks: [Block]
    ) -> (newParentID: UUID?, newPosition: Int)? {
        guard let location = locate(blockID, in: blocks),
              let parentID = location.parentID,
              let parentLocation = locate(parentID, in: blocks)
        else {
            return nil
        }

        return (parentLocation.parentID, parentLocation.index + 1)
    }

    public static func mergeText(_ left: String, with right: String) -> String {
        left + right
    }

    public static func mergeRichText(_ left: RichText, with right: RichText) -> RichText {
        RichTextEditing.concat(left, right)
    }

    public static func kindSupportsInlineRichText(_ kind: SlashBlockKind) -> Bool {
        switch kind {
        case .paragraph, .heading1, .heading2, .heading3, .bulleted, .numbered, .task, .quote:
            return true
        case .code, .designTask, .designAnnotation, .prototypeReference:
            return false
        }
    }

    public static func content(
        for kind: SlashBlockKind,
        text: String,
        prototypeID: UUID = UUID()
    ) -> BlockContent {
        content(for: kind, richText: .plain(text), prototypeID: prototypeID)
    }

    public static func content(
        for kind: SlashBlockKind,
        richText: RichText,
        prototypeID: UUID = UUID()
    ) -> BlockContent {
        switch kind {
        case .paragraph:
            return .paragraph(text: richText)
        case .heading1:
            return .heading(level: .one, text: richText)
        case .heading2:
            return .heading(level: .two, text: richText)
        case .heading3:
            return .heading(level: .three, text: richText)
        case .bulleted:
            return .bulletedListItem(text: richText)
        case .numbered:
            return .numberedListItem(text: richText)
        case .task:
            return .task(text: richText, isCompleted: false)
        case .quote:
            return .quote(text: richText)
        case .code:
            return .code(language: nil, text: richText.plain)
        case .designTask:
            return .designTask(prompt: richText.plain)
        case .designAnnotation:
            return .designAnnotation(text: richText.plain, targetNodeID: nil)
        case .prototypeReference:
            return .prototypeReference(designDocumentID: prototypeID, isResolved: false)
        }
    }

    private struct BlockLocation {
        var parentID: UUID?
        var siblings: [Block]
        var index: Int
    }

    private static func locate(_ blockID: UUID, in blocks: [Block]) -> BlockLocation? {
        locate(blockID, parentID: nil, in: blocks)
    }

    private static func locate(
        _ blockID: UUID,
        parentID: UUID?,
        in blocks: [Block]
    ) -> BlockLocation? {
        if let index = blocks.firstIndex(where: { $0.id == blockID }) {
            return BlockLocation(parentID: parentID, siblings: blocks, index: index)
        }
        for block in blocks {
            if let nested = locate(blockID, parentID: block.id, in: block.children) {
                return nested
            }
        }
        return nil
    }
}
