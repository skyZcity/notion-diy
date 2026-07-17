import Foundation

public enum TemplateKind: String, Codable, Equatable, Sendable {
    case page
    case database
}

public enum TemplateValidationError: Error, Equatable, Sendable {
    case unsupportedSchemaVersion(Int)
    case emptyName
    case pageTemplateMissingBlocks
    case databaseTemplateMissingDatabase
}

public struct TemplateDocument: Identifiable, Codable, Equatable, Sendable {
    public static let currentSchemaVersion = 1

    public var schemaVersion: Int
    public let id: UUID
    public var name: String
    public var kind: TemplateKind
    /// Block tree for `.page` templates.
    public var blocks: [Block]
    /// Schema snapshot for `.database` templates (rows should be empty).
    public var database: DatabaseDocument?
    public let createdAt: Date
    public var updatedAt: Date

    public init(
        schemaVersion: Int = TemplateDocument.currentSchemaVersion,
        id: UUID = UUID(),
        name: String,
        kind: TemplateKind,
        blocks: [Block] = [],
        database: DatabaseDocument? = nil,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.schemaVersion = schemaVersion
        self.id = id
        self.name = name
        self.kind = kind
        self.blocks = blocks
        self.database = database
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    public func validate() -> Result<Void, TemplateValidationError> {
        guard (1...TemplateDocument.currentSchemaVersion).contains(schemaVersion) else {
            return .failure(.unsupportedSchemaVersion(schemaVersion))
        }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return .failure(.emptyName)
        }
        switch kind {
        case .page:
            break
        case .database:
            guard database != nil else {
                return .failure(.databaseTemplateMissingDatabase)
            }
        }
        return .success(())
    }
}

/// Remaps IDs when materializing templates into live pages/databases.
public enum TemplateMaterializer {
    public static func remapBlocks(_ blocks: [Block], now: Date = Date()) -> [Block] {
        blocks.map { remapBlock($0, now: now) }
    }

    public static func remapBlock(_ block: Block, now: Date = Date()) -> Block {
        Block(
            id: UUID(),
            content: block.content,
            children: block.children.map { remapBlock($0, now: now) },
            createdAt: now,
            updatedAt: now
        )
    }

    /// Returns a database document bound to `pageID` with fresh property/option/view IDs.
    public static func remapDatabase(
        _ source: DatabaseDocument,
        id: UUID,
        pageID: UUID,
        now: Date = Date()
    ) -> DatabaseDocument {
        var propertyIDMap: [UUID: UUID] = [:]
        var optionIDMap: [UUID: UUID] = [:]
        var viewIDMap: [UUID: UUID] = [:]

        var properties: [DatabaseProperty] = []
        for property in source.sortedProperties {
            let newPropertyID = UUID()
            propertyIDMap[property.id] = newPropertyID
            var options: [DatabaseSelectOption] = []
            for option in property.sortedOptions {
                let newOptionID = UUID()
                optionIDMap[option.id] = newOptionID
                options.append(
                    DatabaseSelectOption(id: newOptionID, name: option.name, position: option.position)
                )
            }
            properties.append(
                DatabaseProperty(
                    id: newPropertyID,
                    name: property.name,
                    type: property.type,
                    position: property.position,
                    options: options,
                    relatedDatabaseID: property.relatedDatabaseID.map { oldTarget in
                        oldTarget == source.id ? id : oldTarget
                    },
                    formulaExpression: property.formulaExpression,
                    rollupRelationPropertyID: property.rollupRelationPropertyID.flatMap { propertyIDMap[$0] },
                    rollupTargetPropertyID: property.rollupTargetPropertyID,
                    rollupAggregation: property.rollupAggregation
                )
            )
        }

        var views: [DatabaseSavedView] = []
        for view in source.views {
            let newViewID = UUID()
            viewIDMap[view.id] = newViewID
            views.append(
                DatabaseSavedView(
                    id: newViewID,
                    name: view.name,
                    viewKind: view.viewKind,
                    filters: remapFilters(view.filters, propertyIDMap: propertyIDMap, optionIDMap: optionIDMap),
                    sort: view.sort.map {
                        DatabaseSort(
                            propertyID: propertyIDMap[$0.propertyID] ?? $0.propertyID,
                            ascending: $0.ascending
                        )
                    },
                    boardGroupPropertyID: view.boardGroupPropertyID.flatMap { propertyIDMap[$0] },
                    calendarDatePropertyID: view.calendarDatePropertyID.flatMap { propertyIDMap[$0] }
                )
            )
        }

        let activeViewID = source.activeViewID.flatMap { viewIDMap[$0] } ?? views.first?.id

        return DatabaseDocument(
            schemaVersion: DatabaseDocument.currentSchemaVersion,
            id: id,
            pageID: pageID,
            properties: properties,
            rows: [],
            filters: remapFilters(source.filters, propertyIDMap: propertyIDMap, optionIDMap: optionIDMap),
            sort: source.sort.map {
                DatabaseSort(
                    propertyID: propertyIDMap[$0.propertyID] ?? $0.propertyID,
                    ascending: $0.ascending
                )
            },
            viewKind: source.viewKind,
            boardGroupPropertyID: source.boardGroupPropertyID.flatMap { propertyIDMap[$0] },
            calendarDatePropertyID: source.calendarDatePropertyID.flatMap { propertyIDMap[$0] },
            views: views,
            activeViewID: activeViewID,
            createdAt: now,
            updatedAt: now
        )
    }

    private static func remapFilters(
        _ filters: [DatabaseFilter],
        propertyIDMap: [UUID: UUID],
        optionIDMap: [UUID: UUID]
    ) -> [DatabaseFilter] {
        filters.map { filter in
            DatabaseFilter(
                id: UUID(),
                propertyID: propertyIDMap[filter.propertyID] ?? filter.propertyID,
                op: filter.op,
                textValue: filter.textValue,
                numberValue: filter.numberValue,
                selectOptionID: filter.selectOptionID.flatMap { optionIDMap[$0] },
                dateValue: filter.dateValue
            )
        }
    }
}
