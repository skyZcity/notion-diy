import Foundation

public enum HeadingLevel: Int, CaseIterable, Codable, Equatable, Sendable {
    case one = 1
    case two = 2
    case three = 3
}

public enum BlockContent: Equatable, Sendable {
    case paragraph(text: RichText)
    case heading(level: HeadingLevel, text: RichText)
    case bulletedListItem(text: RichText)
    case numberedListItem(text: RichText)
    case task(text: RichText, isCompleted: Bool)
    case quote(text: RichText)
    case code(language: String?, text: String)
    case designTask(prompt: String)
    case designAnnotation(text: String, targetNodeID: UUID?)
    case prototypeReference(designDocumentID: UUID, isResolved: Bool)
}

extension BlockContent {
    public var supportsInlineRichText: Bool {
        switch self {
        case .paragraph, .heading, .bulletedListItem, .numberedListItem, .task, .quote:
            return true
        case .code, .designTask, .designAnnotation, .prototypeReference:
            return false
        }
    }

    public var richText: RichText? {
        switch self {
        case .paragraph(let text):
            return text
        case .heading(_, let text):
            return text
        case .bulletedListItem(let text):
            return text
        case .numberedListItem(let text):
            return text
        case .task(let text, _):
            return text
        case .quote(let text):
            return text
        case .code, .designTask, .designAnnotation, .prototypeReference:
            return nil
        }
    }

    public var plainString: String {
        switch self {
        case .paragraph(let text),
             .heading(_, let text),
             .bulletedListItem(let text),
             .numberedListItem(let text),
             .task(let text, _),
             .quote(let text):
            return text.plain
        case .code(_, let text):
            return text
        case .designTask(let prompt):
            return prompt
        case .designAnnotation(let text, _):
            return text
        case .prototypeReference:
            return ""
        }
    }
}

extension BlockContent: Codable {
    private enum CodingKeys: String, CodingKey {
        case paragraph
        case heading
        case bulletedListItem
        case numberedListItem
        case task
        case quote
        case code
        case designTask
        case designAnnotation
        case prototypeReference
    }

    private enum TextCodingKeys: String, CodingKey {
        case text
    }

    private enum HeadingCodingKeys: String, CodingKey {
        case level
        case text
    }

    private enum TaskCodingKeys: String, CodingKey {
        case text
        case isCompleted
    }

    private enum CodeCodingKeys: String, CodingKey {
        case language
        case text
    }

    private enum DesignTaskCodingKeys: String, CodingKey {
        case prompt
    }

    private enum DesignAnnotationCodingKeys: String, CodingKey {
        case text
        case targetNodeID
    }

    private enum PrototypeReferenceCodingKeys: String, CodingKey {
        case designDocumentID
        case isResolved
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)

        if container.contains(.paragraph) {
            let nested = try container.nestedContainer(keyedBy: TextCodingKeys.self, forKey: .paragraph)
            let text = try Self.decodeRichText(from: nested, forKey: .text)
            self = .paragraph(text: text)
            return
        }

        if container.contains(.heading) {
            let nested = try container.nestedContainer(keyedBy: HeadingCodingKeys.self, forKey: .heading)
            let level = try nested.decode(HeadingLevel.self, forKey: .level)
            let text = try Self.decodeRichText(from: nested, forKey: .text)
            self = .heading(level: level, text: text)
            return
        }

        if container.contains(.bulletedListItem) {
            let nested = try container.nestedContainer(keyedBy: TextCodingKeys.self, forKey: .bulletedListItem)
            let text = try Self.decodeRichText(from: nested, forKey: .text)
            self = .bulletedListItem(text: text)
            return
        }

        if container.contains(.numberedListItem) {
            let nested = try container.nestedContainer(keyedBy: TextCodingKeys.self, forKey: .numberedListItem)
            let text = try Self.decodeRichText(from: nested, forKey: .text)
            self = .numberedListItem(text: text)
            return
        }

        if container.contains(.task) {
            let nested = try container.nestedContainer(keyedBy: TaskCodingKeys.self, forKey: .task)
            let text = try Self.decodeRichText(from: nested, forKey: .text)
            let isCompleted = try nested.decode(Bool.self, forKey: .isCompleted)
            self = .task(text: text, isCompleted: isCompleted)
            return
        }

        if container.contains(.quote) {
            let nested = try container.nestedContainer(keyedBy: TextCodingKeys.self, forKey: .quote)
            let text = try Self.decodeRichText(from: nested, forKey: .text)
            self = .quote(text: text)
            return
        }

        if container.contains(.code) {
            let nested = try container.nestedContainer(keyedBy: CodeCodingKeys.self, forKey: .code)
            let language = try nested.decodeIfPresent(String.self, forKey: .language)
            let text = try nested.decode(String.self, forKey: .text)
            self = .code(language: language, text: text)
            return
        }

        if container.contains(.designTask) {
            let nested = try container.nestedContainer(keyedBy: DesignTaskCodingKeys.self, forKey: .designTask)
            let prompt = try nested.decode(String.self, forKey: .prompt)
            self = .designTask(prompt: prompt)
            return
        }

        if container.contains(.designAnnotation) {
            let nested = try container.nestedContainer(
                keyedBy: DesignAnnotationCodingKeys.self,
                forKey: .designAnnotation
            )
            let text = try nested.decode(String.self, forKey: .text)
            let targetNodeID = try nested.decodeIfPresent(UUID.self, forKey: .targetNodeID)
            self = .designAnnotation(text: text, targetNodeID: targetNodeID)
            return
        }

        if container.contains(.prototypeReference) {
            let nested = try container.nestedContainer(
                keyedBy: PrototypeReferenceCodingKeys.self,
                forKey: .prototypeReference
            )
            let designDocumentID = try nested.decode(UUID.self, forKey: .designDocumentID)
            let isResolved = try nested.decode(Bool.self, forKey: .isResolved)
            self = .prototypeReference(designDocumentID: designDocumentID, isResolved: isResolved)
            return
        }

        throw DecodingError.dataCorrupted(
            DecodingError.Context(codingPath: decoder.codingPath, debugDescription: "Unknown BlockContent case")
        )
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)

        switch self {
        case .paragraph(let text):
            var nested = container.nestedContainer(keyedBy: TextCodingKeys.self, forKey: .paragraph)
            try nested.encode(text, forKey: .text)
        case .heading(let level, let text):
            var nested = container.nestedContainer(keyedBy: HeadingCodingKeys.self, forKey: .heading)
            try nested.encode(level, forKey: .level)
            try nested.encode(text, forKey: .text)
        case .bulletedListItem(let text):
            var nested = container.nestedContainer(keyedBy: TextCodingKeys.self, forKey: .bulletedListItem)
            try nested.encode(text, forKey: .text)
        case .numberedListItem(let text):
            var nested = container.nestedContainer(keyedBy: TextCodingKeys.self, forKey: .numberedListItem)
            try nested.encode(text, forKey: .text)
        case .task(let text, let isCompleted):
            var nested = container.nestedContainer(keyedBy: TaskCodingKeys.self, forKey: .task)
            try nested.encode(text, forKey: .text)
            try nested.encode(isCompleted, forKey: .isCompleted)
        case .quote(let text):
            var nested = container.nestedContainer(keyedBy: TextCodingKeys.self, forKey: .quote)
            try nested.encode(text, forKey: .text)
        case .code(let language, let text):
            var nested = container.nestedContainer(keyedBy: CodeCodingKeys.self, forKey: .code)
            try nested.encodeIfPresent(language, forKey: .language)
            try nested.encode(text, forKey: .text)
        case .designTask(let prompt):
            var nested = container.nestedContainer(keyedBy: DesignTaskCodingKeys.self, forKey: .designTask)
            try nested.encode(prompt, forKey: .prompt)
        case .designAnnotation(let text, let targetNodeID):
            var nested = container.nestedContainer(
                keyedBy: DesignAnnotationCodingKeys.self,
                forKey: .designAnnotation
            )
            try nested.encode(text, forKey: .text)
            try nested.encodeIfPresent(targetNodeID, forKey: .targetNodeID)
        case .prototypeReference(let designDocumentID, let isResolved):
            var nested = container.nestedContainer(
                keyedBy: PrototypeReferenceCodingKeys.self,
                forKey: .prototypeReference
            )
            try nested.encode(designDocumentID, forKey: .designDocumentID)
            try nested.encode(isResolved, forKey: .isResolved)
        }
    }

    private static func decodeRichText<K: CodingKey>(
        from container: KeyedDecodingContainer<K>,
        forKey key: K
    ) throws -> RichText {
        if let string = try? container.decode(String.self, forKey: key) {
            return RichTextEditing.normalize(.plain(string))
        }
        let rich = try container.decode(RichText.self, forKey: key)
        return RichTextEditing.normalize(rich)
    }
}

public struct Block: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public var content: BlockContent
    public var children: [Block]
    public let createdAt: Date
    public var updatedAt: Date

    public init(
        id: UUID,
        content: BlockContent,
        children: [Block] = [],
        createdAt: Date,
        updatedAt: Date
    ) {
        self.id = id
        self.content = content
        self.children = children
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

/// Full-page blocks snapshot used by the compact page-level undo stack.
public struct PageUndoEntry: Codable, Equatable, Sendable {
    public var blocks: [Block]

    public init(blocks: [Block]) {
        self.blocks = blocks
    }
}

public struct PageDocument: Equatable, Sendable {
    public static let currentSchemaVersion = 3
    public static let maxUndoEntries = 20

    public var schemaVersion: Int
    public let pageID: UUID
    public var contentVersion: Int
    public var blocks: [Block]
    public var undoStack: [PageUndoEntry]
    /// In-memory only; never encoded. Decode always yields `[]`.
    public var redoStack: [PageUndoEntry]

    public init(
        schemaVersion: Int = PageDocument.currentSchemaVersion,
        pageID: UUID,
        contentVersion: Int,
        blocks: [Block],
        undoStack: [PageUndoEntry] = [],
        redoStack: [PageUndoEntry] = []
    ) {
        self.schemaVersion = schemaVersion
        self.pageID = pageID
        self.contentVersion = contentVersion
        self.blocks = blocks
        self.undoStack = undoStack
        self.redoStack = redoStack
    }

    public var flattenedBlocks: [Block] {
        blocks.flatMap(\.depthFirstBlocks)
    }

    mutating func pushUndoSnapshot() {
        redoStack = []
        undoStack.append(PageUndoEntry(blocks: blocks))
        if undoStack.count > Self.maxUndoEntries {
            undoStack.removeFirst(undoStack.count - Self.maxUndoEntries)
        }
    }
}

extension PageDocument: Codable {
    private enum CodingKeys: String, CodingKey {
        case schemaVersion, pageID, contentVersion, blocks, undoStack
        // intentionally omit redoStack
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try c.decode(Int.self, forKey: .schemaVersion)
        pageID = try c.decode(UUID.self, forKey: .pageID)
        contentVersion = try c.decode(Int.self, forKey: .contentVersion)
        blocks = try c.decode([Block].self, forKey: .blocks)
        undoStack = try c.decodeIfPresent([PageUndoEntry].self, forKey: .undoStack) ?? []
        redoStack = []
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(schemaVersion, forKey: .schemaVersion)
        try c.encode(pageID, forKey: .pageID)
        try c.encode(contentVersion, forKey: .contentVersion)
        try c.encode(blocks, forKey: .blocks)
        try c.encode(undoStack, forKey: .undoStack)
    }
}

extension Block {
    var depthFirstBlocks: [Block] {
        [self] + children.flatMap(\.depthFirstBlocks)
    }
}
