import Foundation

public enum DatabasePropertyType: String, Codable, Equatable, Sendable, CaseIterable {
    case title
    case text
    case number
    case checkbox
    case select
    case date
    case relation
    case formula
    case rollup
}

public struct DatabaseSelectOption: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public var name: String
    public var position: Int

    public init(id: UUID = UUID(), name: String, position: Int) {
        self.id = id
        self.name = name
        self.position = position
    }
}

public struct DatabaseProperty: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public var name: String
    public var type: DatabasePropertyType
    public var position: Int
    /// Used when `type == .select`; ignored otherwise.
    public var options: [DatabaseSelectOption]
    /// Target database for `.relation`. `nil` means the owning database (self-relation).
    public var relatedDatabaseID: UUID?
    /// Expression for `.formula` properties (e.g. `prop("Done")`).
    public var formulaExpression: String?
    /// Relation property on this database that feeds a `.rollup`.
    public var rollupRelationPropertyID: UUID?
    /// Property on the relation target database (optional for `.count`).
    public var rollupTargetPropertyID: UUID?
    public var rollupAggregation: DatabaseRollupAggregation?

    public init(
        id: UUID = UUID(),
        name: String,
        type: DatabasePropertyType,
        position: Int,
        options: [DatabaseSelectOption] = [],
        relatedDatabaseID: UUID? = nil,
        formulaExpression: String? = nil,
        rollupRelationPropertyID: UUID? = nil,
        rollupTargetPropertyID: UUID? = nil,
        rollupAggregation: DatabaseRollupAggregation? = nil
    ) {
        self.id = id
        self.name = name
        self.type = type
        self.position = position
        self.options = options
        self.relatedDatabaseID = relatedDatabaseID
        self.formulaExpression = formulaExpression
        self.rollupRelationPropertyID = rollupRelationPropertyID
        self.rollupTargetPropertyID = rollupTargetPropertyID
        self.rollupAggregation = rollupAggregation
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, type, position, options, relatedDatabaseID, formulaExpression
        case rollupRelationPropertyID, rollupTargetPropertyID, rollupAggregation
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        type = try container.decode(DatabasePropertyType.self, forKey: .type)
        position = try container.decode(Int.self, forKey: .position)
        options = try container.decodeIfPresent([DatabaseSelectOption].self, forKey: .options) ?? []
        relatedDatabaseID = try container.decodeIfPresent(UUID.self, forKey: .relatedDatabaseID)
        formulaExpression = try container.decodeIfPresent(String.self, forKey: .formulaExpression)
        rollupRelationPropertyID = try container.decodeIfPresent(UUID.self, forKey: .rollupRelationPropertyID)
        rollupTargetPropertyID = try container.decodeIfPresent(UUID.self, forKey: .rollupTargetPropertyID)
        rollupAggregation = try container.decodeIfPresent(
            DatabaseRollupAggregation.self,
            forKey: .rollupAggregation
        )
    }

    public var sortedOptions: [DatabaseSelectOption] {
        options.sorted {
            if $0.position != $1.position { return $0.position < $1.position }
            return $0.id.uuidString < $1.id.uuidString
        }
    }

    public static func makeSelect(
        id: UUID = UUID(),
        name: String,
        position: Int,
        optionNames: [String] = ["Todo", "Doing", "Done"]
    ) -> DatabaseProperty {
        let options = optionNames.enumerated().map { index, optionName in
            DatabaseSelectOption(name: optionName, position: index)
        }
        return DatabaseProperty(id: id, name: name, type: .select, position: position, options: options)
    }

    public static func makeRelation(
        id: UUID = UUID(),
        name: String,
        position: Int,
        relatedDatabaseID: UUID?
    ) -> DatabaseProperty {
        DatabaseProperty(
            id: id,
            name: name,
            type: .relation,
            position: position,
            relatedDatabaseID: relatedDatabaseID
        )
    }

    public static func makeFormula(
        id: UUID = UUID(),
        name: String,
        position: Int,
        expression: String
    ) -> DatabaseProperty {
        DatabaseProperty(
            id: id,
            name: name,
            type: .formula,
            position: position,
            formulaExpression: expression
        )
    }

    public static func makeRollup(
        id: UUID = UUID(),
        name: String,
        position: Int,
        relationPropertyID: UUID,
        aggregation: DatabaseRollupAggregation = .count,
        targetPropertyID: UUID? = nil
    ) -> DatabaseProperty {
        DatabaseProperty(
            id: id,
            name: name,
            type: .rollup,
            position: position,
            rollupRelationPropertyID: relationPropertyID,
            rollupTargetPropertyID: targetPropertyID,
            rollupAggregation: aggregation
        )
    }
}

/// Cell payload; interpret fields according to the property's `DatabasePropertyType`.
public struct DatabaseCellValue: Codable, Equatable, Sendable {
    public var text: String?
    public var number: Double?
    public var checkbox: Bool?
    public var selectOptionID: UUID?
    public var date: Date?
    /// Used when property type is `.relation`.
    public var relatedRowIDs: [UUID]

    public init(
        text: String? = nil,
        number: Double? = nil,
        checkbox: Bool? = nil,
        selectOptionID: UUID? = nil,
        date: Date? = nil,
        relatedRowIDs: [UUID] = []
    ) {
        self.text = text
        self.number = number
        self.checkbox = checkbox
        self.selectOptionID = selectOptionID
        self.date = date
        self.relatedRowIDs = relatedRowIDs
    }

    private enum CodingKeys: String, CodingKey {
        case text, number, checkbox, selectOptionID, date, relatedRowIDs
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        text = try container.decodeIfPresent(String.self, forKey: .text)
        number = try container.decodeIfPresent(Double.self, forKey: .number)
        checkbox = try container.decodeIfPresent(Bool.self, forKey: .checkbox)
        selectOptionID = try container.decodeIfPresent(UUID.self, forKey: .selectOptionID)
        date = try container.decodeIfPresent(Date.self, forKey: .date)
        relatedRowIDs = try container.decodeIfPresent([UUID].self, forKey: .relatedRowIDs) ?? []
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

    public static func select(_ optionID: UUID?) -> DatabaseCellValue {
        DatabaseCellValue(selectOptionID: optionID)
    }

    public static func date(_ value: Date?) -> DatabaseCellValue {
        DatabaseCellValue(date: value)
    }

    public static func relation(_ rowIDs: [UUID]) -> DatabaseCellValue {
        DatabaseCellValue(relatedRowIDs: DatabaseRelation.normalizedRowIDs(rowIDs))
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

public struct DatabaseSavedView: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public var name: String
    public var viewKind: DatabaseViewKind
    public var filters: [DatabaseFilter]
    public var sort: DatabaseSort?
    public var boardGroupPropertyID: UUID?
    public var calendarDatePropertyID: UUID?

    public init(
        id: UUID = UUID(),
        name: String,
        viewKind: DatabaseViewKind = .table,
        filters: [DatabaseFilter] = [],
        sort: DatabaseSort? = nil,
        boardGroupPropertyID: UUID? = nil,
        calendarDatePropertyID: UUID? = nil
    ) {
        self.id = id
        self.name = name
        self.viewKind = viewKind
        self.filters = filters
        self.sort = sort
        self.boardGroupPropertyID = boardGroupPropertyID
        self.calendarDatePropertyID = calendarDatePropertyID
    }
}

public enum DatabaseValidationError: Error, Equatable, Sendable {
    case unsupportedSchemaVersion(Int)
    case emptyProperties
    case missingTitleProperty
    case duplicatePropertyID(UUID)
    case duplicateRowID(UUID)
    case selectMissingOptions(UUID)
    case duplicateSelectOptionID(UUID)
    case duplicateViewID(UUID)
    case formulaMissingExpression(UUID)
    case rollupMissingRelation(UUID)
}

public struct DatabaseDocument: Codable, Equatable, Sendable {
    public static let currentSchemaVersion = 11

    public var schemaVersion: Int
    public let id: UUID
    public var pageID: UUID
    public var properties: [DatabaseProperty]
    public var rows: [DatabaseRow]
    /// Working filters (mirrored from active view when present).
    public var filters: [DatabaseFilter]
    public var sort: DatabaseSort?
    public var viewKind: DatabaseViewKind
    public var boardGroupPropertyID: UUID?
    public var calendarDatePropertyID: UUID?
    public var views: [DatabaseSavedView]
    public var activeViewID: UUID?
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
        calendarDatePropertyID: UUID? = nil,
        views: [DatabaseSavedView] = [],
        activeViewID: UUID? = nil,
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
        self.calendarDatePropertyID = calendarDatePropertyID
        self.views = views
        self.activeViewID = activeViewID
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
        case calendarDatePropertyID
        case views
        case activeViewID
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
        calendarDatePropertyID = try container.decodeIfPresent(UUID.self, forKey: .calendarDatePropertyID)
        views = try container.decodeIfPresent([DatabaseSavedView].self, forKey: .views) ?? []
        activeViewID = try container.decodeIfPresent(UUID.self, forKey: .activeViewID)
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
        let statusID = UUID()
        let doneID = UUID()
        let dueID = UUID()
        let status = DatabaseProperty.makeSelect(id: statusID, name: "Status", position: 1)
        let defaultViewID = UUID()
        return DatabaseDocument(
            id: id,
            pageID: pageID,
            properties: [
                DatabaseProperty(id: titleID, name: "Name", type: .title, position: 0),
                status,
                DatabaseProperty(id: dueID, name: "Due", type: .date, position: 2),
                DatabaseProperty(id: notesID, name: "Notes", type: .text, position: 3),
                DatabaseProperty(id: doneID, name: "Done", type: .checkbox, position: 4)
            ],
            rows: [],
            filters: [],
            sort: nil,
            viewKind: .table,
            boardGroupPropertyID: statusID,
            calendarDatePropertyID: dueID,
            views: [
                DatabaseSavedView(
                    id: defaultViewID,
                    name: "默认",
                    viewKind: .table,
                    boardGroupPropertyID: statusID,
                    calendarDatePropertyID: dueID
                )
            ],
            activeViewID: defaultViewID,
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

    public var sortedRows: [DatabaseRow] {
        rows.sorted {
            if $0.position != $1.position { return $0.position < $1.position }
            return $0.id.uuidString < $1.id.uuidString
        }
    }

    /// Ensures at least one saved view exists and mirrors working query state into it.
    public mutating func normalizeViewsAndWorkingState() {
        if views.isEmpty {
            let viewID = activeViewID ?? UUID()
            views = [
                DatabaseSavedView(
                    id: viewID,
                    name: "默认",
                    viewKind: viewKind,
                    filters: filters,
                    sort: sort,
                    boardGroupPropertyID: boardGroupPropertyID,
                    calendarDatePropertyID: calendarDatePropertyID
                )
            ]
            activeViewID = viewID
            return
        }
        if activeViewID == nil || !views.contains(where: { $0.id == activeViewID }) {
            activeViewID = views[0].id
            applyActiveViewToWorkingState()
        }
    }

    public mutating func applyActiveViewToWorkingState() {
        guard let activeViewID,
              let view = views.first(where: { $0.id == activeViewID })
        else { return }
        viewKind = view.viewKind
        filters = view.filters
        sort = view.sort
        boardGroupPropertyID = view.boardGroupPropertyID
        calendarDatePropertyID = view.calendarDatePropertyID
    }

    public mutating func syncWorkingStateToActiveView() {
        guard let activeViewID,
              let index = views.firstIndex(where: { $0.id == activeViewID })
        else { return }
        views[index].viewKind = viewKind
        views[index].filters = filters
        views[index].sort = sort
        views[index].boardGroupPropertyID = boardGroupPropertyID
        views[index].calendarDatePropertyID = calendarDatePropertyID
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
            if property.type == .select {
                guard !property.options.isEmpty else {
                    return .failure(.selectMissingOptions(property.id))
                }
                var seenOptionIDs = Set<UUID>()
                for option in property.options {
                    if !seenOptionIDs.insert(option.id).inserted {
                        return .failure(.duplicateSelectOptionID(option.id))
                    }
                }
            }
            if property.type == .formula {
                let expression = property.formulaExpression?
                    .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                guard !expression.isEmpty else {
                    return .failure(.formulaMissingExpression(property.id))
                }
            }
            if property.type == .rollup {
                guard let relationID = property.rollupRelationPropertyID,
                      properties.contains(where: { $0.id == relationID && $0.type == .relation })
                else {
                    return .failure(.rollupMissingRelation(property.id))
                }
            }
        }

        var seenRowIDs = Set<UUID>()
        for row in rows {
            if !seenRowIDs.insert(row.id).inserted {
                return .failure(.duplicateRowID(row.id))
            }
        }

        var seenViewIDs = Set<UUID>()
        for view in views {
            if !seenViewIDs.insert(view.id).inserted {
                return .failure(.duplicateViewID(view.id))
            }
        }

        return .success(())
    }
}
