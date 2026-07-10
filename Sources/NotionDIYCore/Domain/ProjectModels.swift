import Foundation

public struct ProjectManifest: Codable, Equatable, Sendable {
    public static let currentSchemaVersion = 1

    public var schemaVersion: Int
    public var id: UUID
    public var title: String
    public var createdAt: Date
    public var updatedAt: Date
    public var pages: [PageRecord]
    public var trash: [TrashedPageRecord]

    public init(
        schemaVersion: Int = ProjectManifest.currentSchemaVersion,
        id: UUID,
        title: String,
        createdAt: Date,
        updatedAt: Date,
        pages: [PageRecord],
        trash: [TrashedPageRecord]
    ) {
        self.schemaVersion = schemaVersion
        self.id = id
        self.title = title
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.pages = pages
        self.trash = trash
    }
}

public struct PageRecord: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var title: String
    public var parentID: UUID?
    public var position: Int
    public var createdAt: Date
    public var updatedAt: Date

    public init(
        id: UUID,
        title: String,
        parentID: UUID?,
        position: Int,
        createdAt: Date,
        updatedAt: Date
    ) {
        self.id = id
        self.title = title
        self.parentID = parentID
        self.position = position
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

public struct TrashedPageRecord: Identifiable, Codable, Equatable, Sendable {
    public var page: PageRecord
    public var originalParentID: UUID?
    public var originalPosition: Int
    public var deletedAt: Date

    public var id: UUID {
        page.id
    }

    public init(
        page: PageRecord,
        originalParentID: UUID?,
        originalPosition: Int,
        deletedAt: Date
    ) {
        self.page = page
        self.originalParentID = originalParentID
        self.originalPosition = originalPosition
        self.deletedAt = deletedAt
    }
}

public struct ProjectSnapshot: Codable, Equatable, Sendable {
    public var manifest: ProjectManifest
    public var pages: [UUID: PageDocument]
    public var trashedPages: [UUID: PageDocument]

    public init(
        manifest: ProjectManifest,
        pages: [UUID: PageDocument],
        trashedPages: [UUID: PageDocument]
    ) {
        self.manifest = manifest
        self.pages = pages
        self.trashedPages = trashedPages
    }
}

public extension JSONEncoder {
    static var projectEncoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }
}

public extension JSONDecoder {
    static var projectDecoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
