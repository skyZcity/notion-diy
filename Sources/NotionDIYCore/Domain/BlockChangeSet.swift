import Foundation

public struct BlockChangeSet: Equatable, Sendable, Codable {
    public var pageID: UUID
    public var operations: [BlockChangeOperation]

    public init(pageID: UUID, operations: [BlockChangeOperation]) {
        self.pageID = pageID
        self.operations = operations
    }
}

public enum BlockChangeOperation: Equatable, Sendable, Codable {
    case insertParagraph(afterBlockID: UUID?, plain: String)
    case insertHeading(level: Int, afterBlockID: UUID?, plain: String)
    case updateBlockPlain(blockID: UUID, plain: String)
}

public enum ChangeSetValidationError: Error, Equatable, Sendable {
    case emptyOperations
    case pageMismatch
    case unknownBlockID(UUID)
    case unsupportedHeadingLevel(Int)
    case emptyPlain
}

extension BlockChangeOperation {
    private enum OperationType: String, Codable {
        case insertParagraph
        case insertHeading
        case updateBlockPlain
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case afterBlockID
        case plain
        case level
        case blockID
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let type = try container.decode(OperationType.self, forKey: .type)

        switch type {
        case .insertParagraph:
            let afterBlockID = try container.decodeIfPresent(UUID.self, forKey: .afterBlockID)
            let plain = try container.decode(String.self, forKey: .plain)
            self = .insertParagraph(afterBlockID: afterBlockID, plain: plain)
        case .insertHeading:
            let level = try container.decode(Int.self, forKey: .level)
            let afterBlockID = try container.decodeIfPresent(UUID.self, forKey: .afterBlockID)
            let plain = try container.decode(String.self, forKey: .plain)
            self = .insertHeading(level: level, afterBlockID: afterBlockID, plain: plain)
        case .updateBlockPlain:
            let blockID = try container.decode(UUID.self, forKey: .blockID)
            let plain = try container.decode(String.self, forKey: .plain)
            self = .updateBlockPlain(blockID: blockID, plain: plain)
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)

        switch self {
        case .insertParagraph(let afterBlockID, let plain):
            try container.encode(OperationType.insertParagraph, forKey: .type)
            try container.encodeIfPresent(afterBlockID, forKey: .afterBlockID)
            try container.encode(plain, forKey: .plain)
        case .insertHeading(let level, let afterBlockID, let plain):
            try container.encode(OperationType.insertHeading, forKey: .type)
            try container.encode(level, forKey: .level)
            try container.encodeIfPresent(afterBlockID, forKey: .afterBlockID)
            try container.encode(plain, forKey: .plain)
        case .updateBlockPlain(let blockID, let plain):
            try container.encode(OperationType.updateBlockPlain, forKey: .type)
            try container.encode(blockID, forKey: .blockID)
            try container.encode(plain, forKey: .plain)
        }
    }
}
