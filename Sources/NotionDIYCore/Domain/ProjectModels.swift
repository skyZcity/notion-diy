import Foundation

public struct ProjectManifest: Codable, Equatable, Sendable {
    public static let currentSchemaVersion = 2

    public var schemaVersion: Int
    public let id: UUID
    public var title: String
    public let createdAt: Date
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
    public let id: UUID
    public var title: String
    public var parentID: UUID?
    public var position: Int
    public var designID: UUID?
    public var designKind: PageDesignKind
    public var databaseID: UUID?
    public let createdAt: Date
    public var updatedAt: Date

    public init(
        id: UUID,
        title: String,
        parentID: UUID?,
        position: Int,
        designID: UUID? = nil,
        designKind: PageDesignKind? = nil,
        databaseID: UUID? = nil,
        createdAt: Date,
        updatedAt: Date
    ) {
        self.id = id
        self.title = title
        self.parentID = parentID
        self.position = position
        self.designID = designID
        if let designKind {
            self.designKind = designKind
        } else if designID != nil {
            self.designKind = .structured
        } else {
            self.designKind = .none
        }
        self.databaseID = databaseID
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    private enum CodingKeys: String, CodingKey {
        case id, title, parentID, position, designID, designKind, databaseID, createdAt, updatedAt
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        title = try container.decode(String.self, forKey: .title)
        parentID = try container.decodeIfPresent(UUID.self, forKey: .parentID)
        position = try container.decode(Int.self, forKey: .position)
        designID = try container.decodeIfPresent(UUID.self, forKey: .designID)
        databaseID = try container.decodeIfPresent(UUID.self, forKey: .databaseID)
        createdAt = try container.decode(Date.self, forKey: .createdAt)
        updatedAt = try container.decode(Date.self, forKey: .updatedAt)
        if let kind = try container.decodeIfPresent(PageDesignKind.self, forKey: .designKind) {
            designKind = kind
        } else if designID != nil {
            designKind = .structured
        } else {
            designKind = .none
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(title, forKey: .title)
        try container.encodeIfPresent(parentID, forKey: .parentID)
        try container.encode(position, forKey: .position)
        try container.encodeIfPresent(designID, forKey: .designID)
        try container.encode(designKind, forKey: .designKind)
        try container.encodeIfPresent(databaseID, forKey: .databaseID)
        try container.encode(createdAt, forKey: .createdAt)
        try container.encode(updatedAt, forKey: .updatedAt)
    }
}

public struct TrashedPageRecord: Identifiable, Codable, Equatable, Sendable {
    public var page: PageRecord
    public var originalParentID: UUID?
    public var originalPosition: Int
    public let deletedAt: Date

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

public struct ProjectSnapshot: Equatable, Sendable {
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

public enum ProjectIssue: Error, Equatable, Sendable {
    case missingDocument
    case decodeFailed(String)
    case validationFailed(ProjectDomainError)
}

public enum ProjectDomainError: Error, Equatable, Hashable, Sendable {
    case targetNotFound
    case duplicateID
    case cycleDetected
    case invalidPosition
    case emptyTitle
}

public struct CommandResult: Equatable, Sendable {
    public var dirtyManifest: Bool
    public var dirtyPageIDs: Set<UUID>
    public var movedToTrash: Set<UUID>
    public var restoredFromTrash: Set<UUID>
    public var error: ProjectDomainError?

    public var isFailure: Bool { error != nil }
    public var succeeded: Bool { error == nil }

    public init(
        dirtyManifest: Bool = false,
        dirtyPageIDs: Set<UUID> = [],
        movedToTrash: Set<UUID> = [],
        restoredFromTrash: Set<UUID> = [],
        error: ProjectDomainError? = nil
    ) {
        self.dirtyManifest = dirtyManifest
        self.dirtyPageIDs = dirtyPageIDs
        self.movedToTrash = movedToTrash
        self.restoredFromTrash = restoredFromTrash
        self.error = error
    }

    public static func failure(_ error: ProjectDomainError) -> CommandResult {
        CommandResult(error: error)
    }

    public static func success(
        dirtyManifest: Bool = true,
        dirtyPageIDs: Set<UUID> = [],
        movedToTrash: Set<UUID> = [],
        restoredFromTrash: Set<UUID> = []
    ) -> CommandResult {
        CommandResult(
            dirtyManifest: dirtyManifest,
            dirtyPageIDs: dirtyPageIDs,
            movedToTrash: movedToTrash,
            restoredFromTrash: restoredFromTrash
        )
    }
}

public enum LastMutationKind: Equatable, Sendable {
    case block
    case design
}

public struct DesignUndoEntry: Equatable, Sendable {
    public var pageID: UUID
    /// `nil` = 应用前该页无设计（undo 时应清除绑定并删除 `boundDesignID` 文档）
    public var previous: DesignDocument?
    public var previousHTML: DesignHTMLDocument?
    public var previousKind: PageDesignKind
    /// 应用后页上的 designID（新建或覆盖后的 id）
    public var boundDesignID: UUID

    public init(
        pageID: UUID,
        previous: DesignDocument?,
        previousHTML: DesignHTMLDocument? = nil,
        previousKind: PageDesignKind = .none,
        boundDesignID: UUID
    ) {
        self.pageID = pageID
        self.previous = previous
        self.previousHTML = previousHTML
        self.previousKind = previousKind
        self.boundDesignID = boundDesignID
    }
}

public struct DesignRedoEntry: Equatable, Sendable {
    public var pageID: UUID
    /// 被撤销掉的那一版；`nil` = 撤销后页曾无设计，redo 应再次清除绑定
    public var document: DesignDocument?
    public var htmlDocument: DesignHTMLDocument?
    public var kind: PageDesignKind
    public var boundDesignID: UUID

    public init(
        pageID: UUID,
        document: DesignDocument?,
        htmlDocument: DesignHTMLDocument? = nil,
        kind: PageDesignKind = .structured,
        boundDesignID: UUID
    ) {
        self.pageID = pageID
        self.document = document
        self.htmlDocument = htmlDocument
        self.kind = kind
        self.boundDesignID = boundDesignID
    }
}

/// Mutable working copy for domain commands. `pageDocuments` holds both active and
/// trashed page bodies; `manifest.pages` / `manifest.trash` are the source of truth
/// for membership. Convert to `ProjectSnapshot` when a read-only split view is needed.
public struct ProjectState: Equatable, Sendable {
    public static let maxDesignUndoEntries = 20

    public var manifest: ProjectManifest
    public var pageDocuments: [UUID: PageDocument]
    public var designDocuments: [UUID: DesignDocument]
    public var htmlDesignDocuments: [UUID: DesignHTMLDocument]
    public var databaseDocuments: [UUID: DatabaseDocument]
    public var templateDocuments: [UUID: TemplateDocument]
    public var pluginManifests: [String: PluginManifest]
    public var componentLibraryDocuments: [UUID: DesignComponentDocument]
    public var pageIssues: [UUID: ProjectIssue]
    public var designIssues: [UUID: ProjectIssue]
    public var databaseIssues: [UUID: ProjectIssue]
    public var templateIssues: [UUID: ProjectIssue]
    public var pluginIssues: [String: ProjectIssue]
    public var componentLibraryIssues: [UUID: ProjectIssue]
    /// Page IDs upgraded from schema v1→v2 during load; not persisted.
    public var schemaMigratedPageIDs: Set<UUID>
    /// Manifest upgraded from schema v1→v2 during load; not persisted.
    public var schemaMigratedManifest: Bool
    /// Design IDs upgraded from schema v1→v2 during load; not persisted.
    public var schemaMigratedDesignIDs: Set<UUID>
    /// Database IDs upgraded during load; not persisted.
    public var schemaMigratedDatabaseIDs: Set<UUID>
    /// Template IDs upgraded during load; not persisted.
    public var schemaMigratedTemplateIDs: Set<UUID>
    /// Plugin IDs upgraded during load; not persisted.
    public var schemaMigratedPluginIDs: Set<String>
    /// Component library IDs upgraded during load; not persisted.
    public var schemaMigratedComponentLibraryIDs: Set<UUID>
    /// Design undo stack; not persisted.
    public var designUndoStack: [DesignUndoEntry]
    /// Design redo stack; not persisted.
    public var designRedoStack: [DesignRedoEntry]
    /// Last mutation kind for undo routing; not persisted.
    public var lastMutationKind: LastMutationKind

    public init(
        manifest: ProjectManifest,
        pageDocuments: [UUID: PageDocument] = [:],
        designDocuments: [UUID: DesignDocument] = [:],
        htmlDesignDocuments: [UUID: DesignHTMLDocument] = [:],
        databaseDocuments: [UUID: DatabaseDocument] = [:],
        templateDocuments: [UUID: TemplateDocument] = [:],
        pluginManifests: [String: PluginManifest] = [:],
        componentLibraryDocuments: [UUID: DesignComponentDocument] = [:],
        pageIssues: [UUID: ProjectIssue] = [:],
        designIssues: [UUID: ProjectIssue] = [:],
        databaseIssues: [UUID: ProjectIssue] = [:],
        templateIssues: [UUID: ProjectIssue] = [:],
        pluginIssues: [String: ProjectIssue] = [:],
        componentLibraryIssues: [UUID: ProjectIssue] = [:],
        schemaMigratedPageIDs: Set<UUID> = [],
        schemaMigratedManifest: Bool = false,
        schemaMigratedDesignIDs: Set<UUID> = [],
        schemaMigratedDatabaseIDs: Set<UUID> = [],
        schemaMigratedTemplateIDs: Set<UUID> = [],
        schemaMigratedPluginIDs: Set<String> = [],
        schemaMigratedComponentLibraryIDs: Set<UUID> = [],
        designUndoStack: [DesignUndoEntry] = [],
        designRedoStack: [DesignRedoEntry] = [],
        lastMutationKind: LastMutationKind = .block
    ) {
        self.manifest = manifest
        self.pageDocuments = pageDocuments
        self.designDocuments = designDocuments
        self.htmlDesignDocuments = htmlDesignDocuments
        self.databaseDocuments = databaseDocuments
        self.templateDocuments = templateDocuments
        self.pluginManifests = pluginManifests
        self.componentLibraryDocuments = componentLibraryDocuments
        self.pageIssues = pageIssues
        self.designIssues = designIssues
        self.databaseIssues = databaseIssues
        self.templateIssues = templateIssues
        self.pluginIssues = pluginIssues
        self.componentLibraryIssues = componentLibraryIssues
        self.schemaMigratedPageIDs = schemaMigratedPageIDs
        self.schemaMigratedManifest = schemaMigratedManifest
        self.schemaMigratedDesignIDs = schemaMigratedDesignIDs
        self.schemaMigratedDatabaseIDs = schemaMigratedDatabaseIDs
        self.schemaMigratedTemplateIDs = schemaMigratedTemplateIDs
        self.schemaMigratedPluginIDs = schemaMigratedPluginIDs
        self.schemaMigratedComponentLibraryIDs = schemaMigratedComponentLibraryIDs
        self.designUndoStack = designUndoStack
        self.designRedoStack = designRedoStack
        self.lastMutationKind = lastMutationKind
    }

    public init(snapshot: ProjectSnapshot, pageIssues: [UUID: ProjectIssue] = [:]) {
        self.manifest = snapshot.manifest
        self.pageDocuments = snapshot.pages.merging(snapshot.trashedPages) { active, _ in active }
        self.designDocuments = [:]
        self.htmlDesignDocuments = [:]
        self.databaseDocuments = [:]
        self.templateDocuments = [:]
        self.pluginManifests = [:]
        self.componentLibraryDocuments = [:]
        self.pageIssues = pageIssues
        self.designIssues = [:]
        self.databaseIssues = [:]
        self.templateIssues = [:]
        self.pluginIssues = [:]
        self.componentLibraryIssues = [:]
        self.schemaMigratedPageIDs = []
        self.schemaMigratedManifest = false
        self.schemaMigratedDesignIDs = []
        self.schemaMigratedDatabaseIDs = []
        self.schemaMigratedTemplateIDs = []
        self.schemaMigratedPluginIDs = []
        self.schemaMigratedComponentLibraryIDs = []
        self.designUndoStack = []
        self.designRedoStack = []
        self.lastMutationKind = .block
    }

    public var snapshot: ProjectSnapshot {
        let activeIDs = Set(manifest.pages.map(\.id))
        let trashIDs = Set(manifest.trash.map(\.id))
        return ProjectSnapshot(
            manifest: manifest,
            pages: pageDocuments.filter { activeIDs.contains($0.key) },
            trashedPages: pageDocuments.filter { trashIDs.contains($0.key) }
        )
    }

    public static func sample(
        pages: [(UUID, UUID?, String)],
        now: Date = Date(timeIntervalSince1970: 1_700_000_000),
        projectID: UUID = UUID(uuidString: "00000000-0000-0000-0000-000000000200")!
    ) -> ProjectState {
        var positionCounters: [UUID?: Int] = [:]
        var records: [PageRecord] = []
        var documents: [UUID: PageDocument] = [:]

        for (id, parentID, title) in pages {
            let position = positionCounters[parentID, default: 0]
            positionCounters[parentID] = position + 1
            records.append(
                PageRecord(
                    id: id,
                    title: title,
                    parentID: parentID,
                    position: position,
                    createdAt: now,
                    updatedAt: now
                )
            )
            documents[id] = PageDocument(pageID: id, contentVersion: 1, blocks: [])
        }

        return ProjectState(
            manifest: ProjectManifest(
                id: projectID,
                title: "Sample Project",
                createdAt: now,
                updatedAt: now,
                pages: records,
                trash: []
            ),
            pageDocuments: documents
        )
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
