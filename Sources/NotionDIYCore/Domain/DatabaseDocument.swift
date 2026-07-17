import Foundation

public enum DatabasePropertyType: String, Codable, Equatable, Sendable, CaseIterable {
    case title
    case text
    case number
    case checkbox
}

public struct DatabaseProperty: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public var name: String
    public var type: DatabasePropertyType
    public var position: Int

    public init(
        id: UUID = UUID(),
        name: String,
        type: DatabasePropertyType,
        position: Int
    ) {
        self.id = id
        self.name = name
        self.type = type
        self.position = position
    }
}

/// Cell payload; interpret fields according to the property's `DatabasePropertyType`.
public struct DatabaseCellValue: Codable, Equatable, Sendable {
    public var text: String?
    public var number: Double?
    public var checkbox: Bool?

    public init(text: String? = nil, number: Double? = nil, checkbox: Bool? = nil) {
        self.text = text
        self.number = number
        self.checkbox = checkbox
    }

    public static let empty = DatabaseCellValue()

    public static func title(_ value: String) -> DatabaseCellValue {
        DatabaseCellValue(text: value)
    }

    public static func text(_ value: String) -> DatabaseCellValue {
        DatabaseCellValue(text: value)
    }

    public static func number(_ value: Double?) -> DatabaseCellValue {
        DatabaseCellValue(number: value)
    }

    public static func checkbox(_ value: Bool) -> DatabaseCellValue {
        DatabaseCellValue(checkbox: value)
    }
}

public struct DatabaseRow: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    /// Keys are `DatabaseProperty.id.uuidString.lowercased()`.
    public var cells: [String: DatabaseCellValue]
    public var position: Int
    public let createdAt: Date
    public var updatedAt: Date

    public init(
        id: UUID = UUID(),
        cells: [String: DatabaseCellValue] = [:],
        position: Int,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.cells = cells
        self.position = position
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    public func cell(for propertyID: UUID) -> DatabaseCellValue {
        cells[propertyID.uuidString.lowercased()] ?? .empty
    }

    public mutating func setCell(_ value: DatabaseCellValue, for propertyID: UUID, now: Date = Date()) {
        cells[propertyID.uuidString.lowercased()] = value
        updatedAt = now
    }
}

public enum DatabaseValidationError: Error, Equatable, Sendable {
    case unsupportedSchemaVersion(Int)
    case emptyProperties
    case missingTitleProperty
    case duplicatePropertyID(UUID)
    case duplicateRowID(UUID)
}

public struct DatabaseDocument: Codable, Equatable, Sendable {
    public static let currentSchemaVersion = 3

    public var schemaVersion: Int
    public let id: UUID
    public var pageID: UUID
    public var properties: [DatabaseProperty]
    public var rows: [DatabaseRow]
    /// AND-combined filters for the default table/board view.
    public var filters: [DatabaseFilter]
    /// Optional single-column sort for the default table/board view.
    public var sort: DatabaseSort?
    /// Persisted presentation mode.
    public var viewKind: DatabaseViewKind
    /// Preferred checkbox property for board columns; falls back to first checkbox.
    public var boardGroupPropertyID: UUID?
    public let createdAt: Date
    public var updatedAt: Date

    public init(
        schemaVersion: Int = DatabaseDocument.currentSchemaVersion,
        id: UUID,
        pageID: UUID,
        properties: [DatabaseProperty],
        rows: [DatabaseRow] = [],
        filters: [DatabaseFilter] = [],
        sort: DatabaseSort? = nil,
        viewKind: DatabaseViewKind = .table,
        boardGroupPropertyID: UUID? = nil,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.schemaVersion = schemaVersion
        self.id = id
        self.pageID = pageID
        self.properties = properties
        self.rows = rows
        self.filters = filters
        self.sort = sort
        self.viewKind = viewKind
        self.boardGroupPropertyID = boardGroupPropertyID
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    private enum CodingKeys: String, CodingKey {
        case schemaVersion
        case id
        case pageID
        case properties
        case rows
        case filters
        case sort
        case viewKind
        case boardGroupPropertyID
        case createdAt
        case updatedAt
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try container.decode(Int.self, forKey: .schemaVersion)
        id = try container.decode(UUID.self, forKey: .id)
        pageID = try container.decode(UUID.self, forKey: .pageID)
        properties = try container.decode([DatabaseProperty].self, forKey: .properties)
        rows = try container.decode([DatabaseRow].self, forKey: .rows)
        filters = try container.decodeIfPresent([DatabaseFilter].self, forKey: .filters) ?? []
        sort = try container.decodeIfPresent(DatabaseSort.self, forKey: .sort)
        viewKind = try container.decodeIfPresent(DatabaseViewKind.self, forKey: .viewKind) ?? .table
        boardGroupPropertyID = try container.decodeIfPresent(UUID.self, forKey: .boardGroupPropertyID)
        createdAt = try container.decode(Date.self, forKey: .createdAt)
        updatedAt = try container.decode(Date.self, forKey: .updatedAt)
    }

    public static func makeDefault(
        id: UUID = UUID(),
        pageID: UUID,
        now: Date = Date()
    ) -> DatabaseDocument {
        let titleID = UUID()
        let notesID = UUID()
        let doneID = UUID()
        return DatabaseDocument(
            id: id,
            pageID: pageID,
            properties: [
                DatabaseProperty(id: titleID, name: "Name", type: .title, position: 0),
                DatabaseProperty(id: notesID, name: "Notes", type: .text, position: 1),
                DatabaseProperty(id: doneID, name: "Done", type: .checkbox, position: 2)
            ],
            rows: [],
            filters: [],
            sort: nil,
            viewKind: .table,
            boardGroupPropertyID: doneID,
            createdAt: now,
            updatedAt: now
        )
    }

    public var sortedProperties: [DatabaseProperty] {
        properties.sorted {
            if $0.position != $1.position { return $0.position < $1.position }
            return $0.id.uuidString < $1.id.uuidString
        }
    }

    /// Raw row order by `position` (ignores filters/sort). Prefer `DatabaseQuery.visibleRows`.
    public var sortedRows: [DatabaseRow] {
        rows.sorted {
            if $0.position != $1.position { return $0.position < $1.position }
            return $0.id.uuidString < $1.id.uuidString
        }
    }

    public func validate() -> Result<Void, DatabaseValidationError> {
        guard (1...DatabaseDocument.currentSchemaVersion).contains(schemaVersion) else {
            return .failure(.unsupportedSchemaVersion(schemaVersion))
        }
        guard !properties.isEmpty else {
            return .failure(.emptyProperties)
        }
        guard properties.contains(where: { $0.type == .title }) else {
            return .failure(.missingTitleProperty)
        }

        var seenPropertyIDs = Set<UUID>()
        for property in properties {
            if !seenPropertyIDs.insert(property.id).inserted {
                return .failure(.duplicatePropertyID(property.id))
            }
        }

        var seenRowIDs = Set<UUID>()
        for row in rows {
            if !seenRowIDs.insert(row.id).inserted {
                return .failure(.duplicateRowID(row.id))
            }
        }

        return .success(())
    }
}
