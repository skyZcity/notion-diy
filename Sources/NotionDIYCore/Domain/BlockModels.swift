import Foundation

public enum HeadingLevel: Int, CaseIterable, Codable, Equatable, Sendable {
    case one = 1
    case two = 2
    case three = 3
}

public enum BlockContent: Codable, Equatable, Sendable {
    case paragraph(text: String)
    case heading(level: HeadingLevel, text: String)
    case bulletedListItem(text: String)
    case numberedListItem(text: String)
    case task(text: String, isCompleted: Bool)
    case quote(text: String)
    case code(language: String?, text: String)
    case designTask(prompt: String)
    case prototypeReference(designDocumentID: UUID, isResolved: Bool)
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

public struct PageDocument: Codable, Equatable, Sendable {
    public static let currentSchemaVersion = 1
    public static let maxUndoEntries = 20

    public var schemaVersion: Int
    public let pageID: UUID
    public var contentVersion: Int
    public var blocks: [Block]
    public var undoStack: [PageUndoEntry]

    public init(
        schemaVersion: Int = PageDocument.currentSchemaVersion,
        pageID: UUID,
        contentVersion: Int,
        blocks: [Block],
        undoStack: [PageUndoEntry] = []
    ) {
        self.schemaVersion = schemaVersion
        self.pageID = pageID
        self.contentVersion = contentVersion
        self.blocks = blocks
        self.undoStack = undoStack
    }

    public var flattenedBlocks: [Block] {
        blocks.flatMap(\.depthFirstBlocks)
    }

    mutating func pushUndoSnapshot() {
        undoStack.append(PageUndoEntry(blocks: blocks))
        if undoStack.count > Self.maxUndoEntries {
            undoStack.removeFirst(undoStack.count - Self.maxUndoEntries)
        }
    }
}

extension Block {
    var depthFirstBlocks: [Block] {
        [self] + children.flatMap(\.depthFirstBlocks)
    }
}
