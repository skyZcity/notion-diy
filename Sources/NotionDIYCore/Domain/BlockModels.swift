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

public enum BlockHistoryEntry: Codable, Equatable, Sendable {
    case inserted(blockID: UUID)
    case deleted(block: Block, parentID: UUID?, position: Int)
    case moved(blockID: UUID, previousParentID: UUID?, previousPosition: Int)
    case updated(blockID: UUID, previousContent: BlockContent)
}

public struct PageDocument: Codable, Equatable, Sendable {
    public static let currentSchemaVersion = 1

    public var schemaVersion: Int
    public let pageID: UUID
    public var contentVersion: Int
    public var blocks: [Block]
    public var undoStack: [BlockHistoryEntry]

    public init(
        schemaVersion: Int = PageDocument.currentSchemaVersion,
        pageID: UUID,
        contentVersion: Int,
        blocks: [Block],
        undoStack: [BlockHistoryEntry] = []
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
}

private extension Block {
    var depthFirstBlocks: [Block] {
        [self] + children.flatMap(\.depthFirstBlocks)
    }
}
