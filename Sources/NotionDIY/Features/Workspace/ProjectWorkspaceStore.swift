import Combine
import Foundation
import NotionDIYCore

/// Main-thread workspace state for an open project: selection, expansion, and page commands.
@MainActor
final class ProjectWorkspaceStore: ObservableObject {
    let session: ProjectSession

    @Published var selectedPageID: UUID?
    @Published var expandedPageIDs: Set<UUID> = []
    @Published private(set) var saveStatus: ProjectSession.SaveStatus = .saved
    @Published private(set) var lastCommandError: ProjectDomainError?
    @Published private(set) var backlinksByTarget: [UUID: [BacklinkRef]] = [:]
    @Published private(set) var searchIndex = SearchIndex.build(pages: [])
    @Published var isSearchPalettePresented = false
    @Published var pendingFocusBlockID: UUID?
    @Published var isPageOverviewPresented = false
    @Published var canvasSelectedNodeID: UUID?
    @Published var designAnnotationHighlights: [DesignAnnotationHighlight] = []

    private let autosave: ProjectAutosaveController
    private var saveStatusMonitor: Task<Void, Never>?
    private var designUndoCoalesce = DesignUndoCoalesceState()

    struct DesignAnnotationHighlight: Equatable, Identifiable {
        var id: UUID { nodeID }
        let nodeID: UUID
        let label: String
    }

    var projectTitle: String {
        session.state.manifest.title
    }

    var selectedPageTitle: String? {
        guard let selectedPageID else { return nil }
        return session.state.manifest.pages.first(where: { $0.id == selectedPageID })?.title
            ?? session.state.manifest.trash.first(where: { $0.id == selectedPageID })?.page.title
    }

    var selectedPageDocument: PageDocument? {
        guard let selectedPageID else { return nil }
        if session.state.pageIssues[selectedPageID] != nil {
            return nil
        }
        return session.state.pageDocuments[selectedPageID]
    }

    var selectedPageIssue: ProjectIssue? {
        guard let selectedPageID else { return nil }
        return session.state.pageIssues[selectedPageID]
    }

    var selectedPageDesignIssue: ProjectIssue? {
        guard let designID = selectedPageDesignID else { return nil }
        return session.state.designIssues[designID]
    }

    var selectedPageIsDatabase: Bool {
        selectedPageDatabaseID != nil
    }

    var selectedDatabaseDocument: DatabaseDocument? {
        guard let databaseID = selectedPageDatabaseID else { return nil }
        if session.state.databaseIssues[databaseID] != nil {
            return nil
        }
        return session.state.databaseDocuments[databaseID]
    }

    struct RelationTargetDatabase: Identifiable {
        var id: UUID { databaseID }
        let databaseID: UUID
        let title: String
    }

    /// Other databases in the project (excludes the selected one) for cross-DB relation columns.
    var relationTargetDatabases: [RelationTargetDatabase] {
        guard let selectedID = selectedPageDatabaseID else { return [] }
        return session.state.manifest.pages.compactMap { page in
            guard let databaseID = page.databaseID, databaseID != selectedID else { return nil }
            guard session.state.databaseDocuments[databaseID] != nil else { return nil }
            return RelationTargetDatabase(databaseID: databaseID, title: page.title)
        }
        .sorted {
            if $0.title != $1.title {
                return $0.title.localizedStandardCompare($1.title) == .orderedAscending
            }
            return $0.databaseID.uuidString < $1.databaseID.uuidString
        }
    }

    func relationTargetDocument(for property: DatabaseProperty) -> DatabaseDocument? {
        guard let document = selectedDatabaseDocument else { return nil }
        let targetID = DatabaseRelation.resolvedTargetDatabaseID(for: property, in: document)
        return session.state.databaseDocuments[targetID]
    }

    var selectedDatabaseIssue: ProjectIssue? {
        guard let selectedPageID, let databaseID = selectedPageDatabaseID else { return nil }
        return session.state.databaseIssues[databaseID] ?? session.state.pageIssues[selectedPageID]
    }

    var backlinksForSelectedPage: [BacklinkRef] {
        guard let id = selectedPageID else { return [] }
        return backlinksByTarget[id] ?? []
    }

    init(
        session: ProjectSession,
        debounceNanoseconds: UInt64 = ProjectAutosaveController.defaultDebounceNanoseconds
    ) {
        self.session = session
        self.autosave = ProjectAutosaveController(
            session: session,
            debounceNanoseconds: debounceNanoseconds
        )
        self.selectedPageID = session.homePageID
        self.saveStatus = session.saveStatus
        self.expandedPageIDs = Set(
            session.state.manifest.pages.compactMap(\.parentID)
        )
        rebuildBacklinkIndex()
        rebuildSearchIndex()
    }

    func pageTitle(for id: UUID) -> String? {
        session.state.manifest.pages.first { $0.id == id }?.title
            ?? session.state.manifest.trash.first { $0.page.id == id }?.page.title
    }

    func isActivePage(_ id: UUID) -> Bool {
        session.state.manifest.pages.contains { $0.id == id }
    }

    func rebuildBacklinkIndex() {
        let active = session.state.manifest.pages
        let activeIDs = Set(active.map(\.id))
        let pages: [(id: UUID, title: String, blocks: [Block])] = active.compactMap { record in
            guard let document = session.state.pageDocuments[record.id] else { return nil }
            return (record.id, record.title, document.blocks)
        }
        backlinksByTarget = BacklinkIndex.build(pages: pages, activePageIDs: activeIDs)
    }

    func rebuildSearchIndex() {
        let active = session.state.manifest.pages
        let pages: [(id: UUID, title: String, blocks: [Block])] = active.compactMap { record in
            guard let document = session.state.pageDocuments[record.id] else { return nil }
            return (record.id, record.title, document.blocks)
        }
        searchIndex = SearchIndex.build(pages: pages)
    }

    func search(query: String, limit: Int = 50) -> [SearchHit] {
        searchIndex.search(query: query, limit: limit)
    }

    func openSearchPalette() {
        isSearchPalettePresented = true
    }

    func closeSearchPalette() {
        isSearchPalettePresented = false
    }

    func openPageOverview() {
        isPageOverviewPresented = true
    }

    func closePageOverview() {
        isPageOverviewPresented = false
    }

    func selectPageFromOverview(_ id: UUID) {
        selectPage(id)
        closePageOverview()
    }

    var pageOverviewItems: [PageOverviewItem] {
        PageOverviewProjection.items(from: session.state)
    }

    func pageAnnotations(for pageID: UUID) -> [(text: String, targetNodeID: UUID?)] {
        guard let document = session.state.pageDocuments[pageID] else { return [] }
        return Self.collectAnnotations(from: document.blocks)
    }

    func setCanvasSelectedNodeID(_ nodeID: UUID?) {
        canvasSelectedNodeID = nodeID
    }

    func syncAnnotationHighlights(focusedBlockID: UUID?) {
        guard let focusedBlockID,
              let document = selectedPageDocument,
              let block = Self.findBlock(id: focusedBlockID, in: document.blocks),
              case let .designAnnotation(text, targetNodeID) = block.content,
              let targetNodeID
        else {
            designAnnotationHighlights = []
            return
        }
        designAnnotationHighlights = [
            DesignAnnotationHighlight(nodeID: targetNodeID, label: text)
        ]
    }

    func linkFocusedAnnotationToSelectedCanvasNode(_ blockID: UUID) {
        guard let nodeID = canvasSelectedNodeID,
              let pageID = selectedPageID,
              let document = selectedPageDocument,
              let block = Self.findBlock(id: blockID, in: document.blocks),
              case let .designAnnotation(text, _) = block.content
        else {
            return
        }
        apply {
            BlockCommands.updateBlockContent(
                pageID: pageID,
                blockID: blockID,
                content: .designAnnotation(text: text, targetNodeID: nodeID),
                in: &$0
            )
        }
        syncAnnotationHighlights(focusedBlockID: blockID)
    }

    func selectSearchHit(_ hit: SearchHit) {
        pendingFocusBlockID = hit.blockID
        selectPage(hit.pageID)
        closeSearchPalette()
    }

    func consumePendingFocusBlockID() -> UUID? {
        let id = pendingFocusBlockID
        pendingFocusBlockID = nil
        return id
    }

    func selectPage(_ id: UUID?) {
        selectedPageID = id
        designAnnotationHighlights = []
        canvasSelectedNodeID = nil
    }

    func createSiblingPage(title: String = "未命名页面") {
        let parentID: UUID?
        if let selectedPageID,
           let selected = session.state.manifest.pages.first(where: { $0.id == selectedPageID })
        {
            parentID = selected.parentID
        } else {
            parentID = nil
        }
        createPage(title: title, parentID: parentID)
    }

    func createChildPage(title: String = "未命名页面") {
        guard let selectedPageID,
              session.state.manifest.pages.contains(where: { $0.id == selectedPageID })
        else {
            createSiblingPage(title: title)
            return
        }
        expandedPageIDs.insert(selectedPageID)
        createPage(title: title, parentID: selectedPageID)
    }

    func createDatabasePage(title: String = "未命名数据库", parentID explicitParentID: UUID? = nil) {
        let parentID: UUID?
        if let explicitParentID {
            guard session.state.manifest.pages.contains(where: { $0.id == explicitParentID }) else {
                return
            }
            parentID = explicitParentID
            expandedPageIDs.insert(explicitParentID)
        } else if let selectedPageID,
                  let selected = session.state.manifest.pages.first(where: { $0.id == selectedPageID })
        {
            parentID = selected.parentID
        } else {
            parentID = nil
        }

        let newPageID = UUID()
        let newDatabaseID = UUID()
        let result = apply(
            {
                ProjectCommands.createDatabasePage(
                    title: title,
                    parentID: parentID,
                    pageID: newPageID,
                    databaseID: newDatabaseID,
                    in: &$0
                )
            },
            dirtyDatabaseIDs: [newDatabaseID]
        )
        if result.succeeded {
            selectedPageID = newPageID
        }
    }

    var sortedTemplates: [TemplateDocument] {
        session.state.templateDocuments.values.sorted {
            if $0.name != $1.name {
                return $0.name.localizedStandardCompare($1.name) == .orderedAscending
            }
            return $0.id.uuidString < $1.id.uuidString
        }
    }

    var sortedPlugins: [PluginManifest] {
        session.state.pluginManifests.values.sorted {
            if $0.name != $1.name {
                return $0.name.localizedStandardCompare($1.name) == .orderedAscending
            }
            return $0.id < $1.id
        }
    }

    var sortedProjectComponents: [DesignComponentDocument] {
        session.state.componentLibraryDocuments.values.sorted {
            if $0.name != $1.name {
                return $0.name.localizedStandardCompare($1.name) == .orderedAscending
            }
            return $0.id.uuidString < $1.id.uuidString
        }
    }

    var projectComponentLibrary: [DesignComponent] {
        sortedProjectComponents.map(\.asComponent)
    }

    func savePageAsTemplate(pageID: UUID, name: String) {
        let templateID = UUID()
        apply(
            {
                TemplateCommands.savePageAsTemplate(
                    pageID: pageID,
                    name: name,
                    templateID: templateID,
                    in: &$0
                )
            },
            dirtyTemplateIDs: [templateID]
        )
    }

    func saveDatabaseAsTemplate(pageID: UUID, name: String) {
        let templateID = UUID()
        apply(
            {
                TemplateCommands.saveDatabaseAsTemplate(
                    pageID: pageID,
                    name: name,
                    templateID: templateID,
                    in: &$0
                )
            },
            dirtyTemplateIDs: [templateID]
        )
    }

    func createFromTemplate(templateID: UUID, parentID explicitParentID: UUID? = nil) {
        let parentID: UUID?
        if let explicitParentID {
            guard session.state.manifest.pages.contains(where: { $0.id == explicitParentID }) else {
                return
            }
            parentID = explicitParentID
            expandedPageIDs.insert(explicitParentID)
        } else if let selectedPageID,
                  let selected = session.state.manifest.pages.first(where: { $0.id == selectedPageID })
        {
            parentID = selected.parentID
        } else {
            parentID = nil
        }

        guard let template = session.state.templateDocuments[templateID] else { return }
        let newPageID = UUID()
        let newDatabaseID = UUID()
        let result = apply(
            {
                TemplateCommands.createFromTemplate(
                    templateID: templateID,
                    parentID: parentID,
                    pageID: newPageID,
                    databaseID: newDatabaseID,
                    in: &$0
                )
            },
            dirtyDatabaseIDs: template.kind == .database ? [newDatabaseID] : []
        )
        if result.succeeded {
            selectedPageID = newPageID
        }
    }

    @discardableResult
    func exportAllTemplates(to url: URL, packName: String = "templates") -> Result<Int, TemplatePackError> {
        let templates = sortedTemplates
        switch TemplatePackIO.makePack(name: packName, templates: templates) {
        case .failure(let error):
            return .failure(error)
        case .success(let pack):
            do {
                try TemplatePackIO.write(pack, to: url)
                return .success(pack.templates.count)
            } catch let error as TemplatePackError {
                return .failure(error)
            } catch {
                return .failure(.writeFailed(String(describing: error)))
            }
        }
    }

    @discardableResult
    func importTemplates(from url: URL) -> Result<Int, TemplatePackError> {
        do {
            let pack = try TemplatePackIO.read(from: url)
            let prepared = TemplatePackIO.templatesPreparedForImport(from: pack)
            let ids = Set(prepared.map(\.id))
            let result = apply(
                { TemplateCommands.importTemplates(prepared, in: &$0) },
                dirtyTemplateIDs: ids
            )
            guard result.succeeded else {
                return .failure(.emptyTemplates)
            }
            return .success(prepared.count)
        } catch let error as TemplatePackError {
            return .failure(error)
        } catch {
            return .failure(.readFailed(String(describing: error)))
        }
    }

    func addDatabaseRow(datePropertyID: UUID? = nil, date: Date? = nil) {
        guard let databaseID = selectedPageDatabaseID else { return }
        apply(
            { state in
                guard var document = state.databaseDocuments[databaseID] else {
                    return .failure(.targetNotFound)
                }
                let now = Date()
                var row = DatabaseRow(position: document.rows.count, createdAt: now, updatedAt: now)
                if let datePropertyID, let date,
                   document.properties.contains(where: { $0.id == datePropertyID && $0.type == .date })
                {
                    row.setCell(.date(date), for: datePropertyID, now: now)
                }
                document.rows.append(row)
                document.updatedAt = now
                state.databaseDocuments[databaseID] = document
                return .success(dirtyManifest: false)
            },
            dirtyDatabaseIDs: [databaseID]
        )
    }

    func updateDatabaseCell(rowID: UUID, propertyID: UUID, value: DatabaseCellValue) {
        guard let databaseID = selectedPageDatabaseID else { return }
        apply(
            { state in
                guard var document = state.databaseDocuments[databaseID],
                      let rowIndex = document.rows.firstIndex(where: { $0.id == rowID })
                else {
                    return .failure(.targetNotFound)
                }
                let now = Date()
                document.rows[rowIndex].setCell(value, for: propertyID, now: now)
                document.updatedAt = now
                state.databaseDocuments[databaseID] = document
                return .success(dirtyManifest: false)
            },
            dirtyDatabaseIDs: [databaseID]
        )
    }

    func moveBoardCard(
        rowID: UUID,
        groupPropertyID: UUID,
        destinationValue: DatabaseCellValue
    ) {
        guard let databaseID = selectedPageDatabaseID else { return }
        apply(
            { state in
                guard var document = state.databaseDocuments[databaseID] else {
                    return .failure(.targetNotFound)
                }
                guard DatabaseBoard.moveRow(
                    rowID,
                    to: destinationValue,
                    groupPropertyID: groupPropertyID,
                    in: &document
                ) else {
                    return .failure(.targetNotFound)
                }
                state.databaseDocuments[databaseID] = document
                return .success(dirtyManifest: false)
            },
            dirtyDatabaseIDs: [databaseID]
        )
    }

    func addDatabaseProperty(
        name: String,
        type: DatabasePropertyType,
        relatedDatabaseID: UUID? = nil,
        formulaExpression: String? = nil,
        rollupRelationPropertyID: UUID? = nil,
        rollupAggregation: DatabaseRollupAggregation = .count,
        rollupTargetPropertyID: UUID? = nil
    ) {
        guard type != .title, let databaseID = selectedPageDatabaseID else { return }
        apply(
            { state in
                guard var document = state.databaseDocuments[databaseID] else {
                    return .failure(.targetNotFound)
                }
                let now = Date()
                let property: DatabaseProperty
                switch type {
                case .select:
                    property = DatabaseProperty.makeSelect(
                        name: name,
                        position: document.properties.count
                    )
                case .date:
                    property = DatabaseProperty(
                        name: name,
                        type: .date,
                        position: document.properties.count
                    )
                    if document.calendarDatePropertyID == nil {
                        document.calendarDatePropertyID = property.id
                    }
                case .relation:
                    property = DatabaseProperty.makeRelation(
                        name: name,
                        position: document.properties.count,
                        relatedDatabaseID: relatedDatabaseID ?? databaseID
                    )
                case .formula:
                    property = DatabaseProperty.makeFormula(
                        name: name,
                        position: document.properties.count,
                        expression: formulaExpression ?? #"prop("Name")"#
                    )
                case .rollup:
                    guard let relationPropertyID = rollupRelationPropertyID,
                          document.properties.contains(where: {
                              $0.id == relationPropertyID && $0.type == .relation
                          })
                    else {
                        return .failure(.targetNotFound)
                    }
                    property = DatabaseProperty.makeRollup(
                        name: name,
                        position: document.properties.count,
                        relationPropertyID: relationPropertyID,
                        aggregation: rollupAggregation,
                        targetPropertyID: rollupTargetPropertyID
                    )
                default:
                    property = DatabaseProperty(
                        name: name,
                        type: type,
                        position: document.properties.count
                    )
                }
                document.properties.append(property)
                document.updatedAt = now
                document.syncWorkingStateToActiveView()
                state.databaseDocuments[databaseID] = document
                return .success(dirtyManifest: false)
            },
            dirtyDatabaseIDs: [databaseID]
        )
    }

    func toggleDatabaseRelation(
        rowID: UUID,
        propertyID: UUID,
        relatedRowID: UUID
    ) {
        guard let databaseID = selectedPageDatabaseID else { return }
        apply(
            { state in
                guard var document = state.databaseDocuments[databaseID],
                      let property = document.properties.first(where: {
                          $0.id == propertyID && $0.type == .relation
                      }),
                      let rowIndex = document.rows.firstIndex(where: { $0.id == rowID })
                else {
                    return .failure(.targetNotFound)
                }
                let targetID = DatabaseRelation.resolvedTargetDatabaseID(for: property, in: document)
                guard state.databaseDocuments[targetID] != nil else {
                    return .failure(.targetNotFound)
                }
                // Disallow linking a row to itself in self-relations.
                if targetID == databaseID, relatedRowID == rowID {
                    return .failure(.targetNotFound)
                }
                let now = Date()
                let current = document.rows[rowIndex].cell(for: propertyID).relatedRowIDs
                let updated = DatabaseRelation.toggle(rowID: relatedRowID, in: current)
                document.rows[rowIndex].setCell(.relation(updated), for: propertyID, now: now)
                document.updatedAt = now
                state.databaseDocuments[databaseID] = document
                return .success(dirtyManifest: false)
            },
            dirtyDatabaseIDs: [databaseID]
        )
    }

    func updateFormulaExpression(propertyID: UUID, expression: String) {
        guard let databaseID = selectedPageDatabaseID else { return }
        apply(
            { state in
                guard var document = state.databaseDocuments[databaseID],
                      let index = document.properties.firstIndex(where: {
                          $0.id == propertyID && $0.type == .formula
                      })
                else {
                    return .failure(.targetNotFound)
                }
                let trimmed = expression.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty else {
                    return .failure(.emptyTitle)
                }
                document.properties[index].formulaExpression = trimmed
                document.updatedAt = Date()
                document.syncWorkingStateToActiveView()
                state.databaseDocuments[databaseID] = document
                return .success(dirtyManifest: false)
            },
            dirtyDatabaseIDs: [databaseID]
        )
    }

    func updateRollupConfiguration(
        propertyID: UUID,
        relationPropertyID: UUID,
        aggregation: DatabaseRollupAggregation,
        targetPropertyID: UUID?
    ) {
        guard let databaseID = selectedPageDatabaseID else { return }
        apply(
            { state in
                guard var document = state.databaseDocuments[databaseID],
                      let index = document.properties.firstIndex(where: {
                          $0.id == propertyID && $0.type == .rollup
                      }),
                      document.properties.contains(where: {
                          $0.id == relationPropertyID && $0.type == .relation
                      })
                else {
                    return .failure(.targetNotFound)
                }
                document.properties[index].rollupRelationPropertyID = relationPropertyID
                document.properties[index].rollupAggregation = aggregation
                document.properties[index].rollupTargetPropertyID = targetPropertyID
                document.updatedAt = Date()
                document.syncWorkingStateToActiveView()
                state.databaseDocuments[databaseID] = document
                return .success(dirtyManifest: false)
            },
            dirtyDatabaseIDs: [databaseID]
        )
    }

    func setDatabaseFilters(_ filters: [DatabaseFilter]) {
        _ = mutateSelectedDatabase { document in
            document.filters = filters
            document.syncWorkingStateToActiveView()
            return true
        }
    }

    func setDatabaseSort(_ sort: DatabaseSort?) {
        _ = mutateSelectedDatabase { document in
            document.sort = sort
            document.syncWorkingStateToActiveView()
            return true
        }
    }

    func clearDatabaseQuery() {
        _ = mutateSelectedDatabase { document in
            document.filters = []
            document.sort = nil
            document.syncWorkingStateToActiveView()
            return true
        }
    }

    func setDatabaseViewKind(_ viewKind: DatabaseViewKind) {
        _ = mutateSelectedDatabase { document in
            document.viewKind = viewKind
            document.syncWorkingStateToActiveView()
            return true
        }
    }

    func setBoardGroupPropertyID(_ propertyID: UUID?) {
        mutateSelectedDatabase { document in
            if let propertyID {
                guard document.properties.contains(where: {
                    $0.id == propertyID && ($0.type == .checkbox || $0.type == .select)
                }) else {
                    return false
                }
            }
            document.boardGroupPropertyID = propertyID
            document.syncWorkingStateToActiveView()
            return true
        }
    }

    func setCalendarDatePropertyID(_ propertyID: UUID?) {
        mutateSelectedDatabase { document in
            if let propertyID {
                guard document.properties.contains(where: { $0.id == propertyID && $0.type == .date })
                else {
                    return false
                }
            }
            document.calendarDatePropertyID = propertyID
            document.syncWorkingStateToActiveView()
            return true
        }
    }

    func addSelectOption(propertyID: UUID, name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        mutateSelectedDatabase { document in
            guard let index = document.properties.firstIndex(where: {
                $0.id == propertyID && $0.type == .select
            }) else {
                return false
            }
            let position = document.properties[index].options.count
            document.properties[index].options.append(
                DatabaseSelectOption(name: trimmed, position: position)
            )
            return true
        }
    }

    func renameSelectOption(propertyID: UUID, optionID: UUID, name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        mutateSelectedDatabase { document in
            guard let propertyIndex = document.properties.firstIndex(where: {
                $0.id == propertyID && $0.type == .select
            }),
                let optionIndex = document.properties[propertyIndex].options.firstIndex(where: {
                    $0.id == optionID
                })
            else {
                return false
            }
            document.properties[propertyIndex].options[optionIndex].name = trimmed
            return true
        }
    }

    func deleteSelectOption(propertyID: UUID, optionID: UUID) {
        mutateSelectedDatabase { document in
            guard let propertyIndex = document.properties.firstIndex(where: {
                $0.id == propertyID && $0.type == .select
            }) else {
                return false
            }
            guard document.properties[propertyIndex].options.count > 1 else {
                return false
            }
            document.properties[propertyIndex].options.removeAll { $0.id == optionID }
            for rowIndex in document.rows.indices {
                if document.rows[rowIndex].cell(for: propertyID).selectOptionID == optionID {
                    document.rows[rowIndex].setCell(.select(nil), for: propertyID)
                }
            }
            return true
        }
    }

    func createDatabaseView(name: String = "新视图") {
        mutateSelectedDatabase { document in
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return false }
            let view = DatabaseSavedView(
                name: trimmed,
                viewKind: document.viewKind,
                filters: document.filters,
                sort: document.sort,
                boardGroupPropertyID: document.boardGroupPropertyID,
                calendarDatePropertyID: document.calendarDatePropertyID
            )
            document.views.append(view)
            document.activeViewID = view.id
            document.applyActiveViewToWorkingState()
            return true
        }
    }

    func renameDatabaseView(viewID: UUID, name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        mutateSelectedDatabase { document in
            guard let index = document.views.firstIndex(where: { $0.id == viewID }) else {
                return false
            }
            document.views[index].name = trimmed
            return true
        }
    }

    func deleteDatabaseView(viewID: UUID) {
        mutateSelectedDatabase { document in
            guard document.views.count > 1,
                  document.views.contains(where: { $0.id == viewID })
            else {
                return false
            }
            document.views.removeAll { $0.id == viewID }
            if document.activeViewID == viewID {
                document.activeViewID = document.views[0].id
                document.applyActiveViewToWorkingState()
            }
            return true
        }
    }

    func activateDatabaseView(viewID: UUID) {
        mutateSelectedDatabase { document in
            guard document.views.contains(where: { $0.id == viewID }) else {
                return false
            }
            document.syncWorkingStateToActiveView()
            document.activeViewID = viewID
            document.applyActiveViewToWorkingState()
            return true
        }
    }

    /// Shared mutate helper for selected database document.
    @discardableResult
    private func mutateSelectedDatabase(
        _ body: (inout DatabaseDocument) -> Bool
    ) -> Bool {
        guard let databaseID = selectedPageDatabaseID else { return false }
        var succeeded = false
        apply(
            { state in
                guard var document = state.databaseDocuments[databaseID] else {
                    return .failure(.targetNotFound)
                }
                let ok = body(&document)
                guard ok else {
                    return .failure(.targetNotFound)
                }
                document.updatedAt = Date()
                state.databaseDocuments[databaseID] = document
                succeeded = true
                return .success(dirtyManifest: false)
            },
            dirtyDatabaseIDs: [databaseID]
        )
        return succeeded
    }

    func renamePage(id: UUID, newTitle: String) {
        apply {
            ProjectCommands.renamePage(id: id, newTitle: newTitle, in: &$0)
        }
    }

    func movePage(id: UUID, newParentID: UUID?, newPosition: Int) {
        apply {
            ProjectCommands.movePage(
                id: id,
                newParentID: newParentID,
                newPosition: newPosition,
                in: &$0
            )
        }
    }

    func trashPage(id: UUID) {
        let result = apply {
            ProjectCommands.trashPage(id: id, in: &$0)
        }
        guard result.succeeded else { return }
        if let selected = selectedPageID, result.movedToTrash.contains(selected) {
            selectedPageID = session.state.manifest.pages.first?.id
        }
        expandedPageIDs.subtract(result.movedToTrash)
    }

    func restorePage(id: UUID) {
        let result = apply {
            ProjectCommands.restorePage(id: id, in: &$0)
        }
        guard result.succeeded else { return }
        selectedPageID = id
    }

    @discardableResult
    func flush() async -> Bool {
        let succeeded = await autosave.flush()
        saveStatus = session.saveStatus
        return succeeded
    }

    // MARK: - Block editing

    @discardableResult
    func applyBlockCommand(
        _ mutate: (inout ProjectState) -> CommandResult
    ) -> CommandResult {
        apply(mutate)
    }

    @discardableResult
    func insertParagraph(after blockID: UUID) -> UUID? {
        guard let pageID = selectedPageID,
              let document = session.state.pageDocuments[pageID],
              let location = Self.locate(blockID, in: document.blocks)
        else {
            return nil
        }

        let newID = UUID()
        let now = Date()
        let block = Block(
            id: newID,
            content: .paragraph(text: .plain("")),
            createdAt: now,
            updatedAt: now
        )
        let result = apply {
            BlockCommands.insertBlock(
                pageID: pageID,
                block: block,
                parentID: location.parentID,
                position: location.index + 1,
                now: now,
                in: &$0
            )
        }
        return result.succeeded ? newID : nil
    }

    func deleteBlock(_ blockID: UUID) {
        guard let pageID = selectedPageID else { return }
        apply {
            BlockCommands.deleteBlock(pageID: pageID, blockID: blockID, in: &$0)
        }
    }

    func mergeWithPrevious(_ blockID: UUID) {
        guard let pageID = selectedPageID else { return }
        apply {
            BlockCommands.mergeWithPreviousBlock(pageID: pageID, blockID: blockID, in: &$0)
        }
    }

    func indentBlock(_ blockID: UUID) {
        guard let pageID = selectedPageID,
              let document = session.state.pageDocuments[pageID],
              let target = BlockEditorActions.indentTarget(for: blockID, in: document.blocks)
        else {
            return
        }
        apply {
            BlockCommands.moveBlock(
                pageID: pageID,
                blockID: blockID,
                newParentID: target.newParentID,
                newPosition: target.newPosition,
                in: &$0
            )
        }
    }

    func outdentBlock(_ blockID: UUID) {
        guard let pageID = selectedPageID,
              let document = session.state.pageDocuments[pageID],
              let target = BlockEditorActions.outdentTarget(for: blockID, in: document.blocks)
        else {
            return
        }
        apply {
            BlockCommands.moveBlock(
                pageID: pageID,
                blockID: blockID,
                newParentID: target.newParentID,
                newPosition: target.newPosition,
                in: &$0
            )
        }
    }

    func moveBlock(_ blockID: UUID, newParentID: UUID?, newPosition: Int) {
        guard let pageID = selectedPageID else { return }
        apply {
            BlockCommands.moveBlock(
                pageID: pageID,
                blockID: blockID,
                newParentID: newParentID,
                newPosition: newPosition,
                in: &$0
            )
        }
    }

    func convertBlock(_ blockID: UUID, to kind: SlashBlockKind) {
        guard let pageID = selectedPageID,
              let document = session.state.pageDocuments[pageID],
              let block = Self.findBlock(id: blockID, in: document.blocks)
        else {
            return
        }
        let preservedRichText = block.content.richText ?? .plain(Self.plainText(from: block.content))
        apply {
            BlockCommands.convertBlockType(
                pageID: pageID,
                blockID: blockID,
                kind: kind,
                preservedRichText: preservedRichText,
                in: &$0
            )
        }
    }

    @discardableResult
    func updateBlockRichText(_ blockID: UUID, richText: RichText) -> Bool {
        guard let pageID = selectedPageID else { return false }
        return updateBlockRichText(pageID: pageID, blockID: blockID, richText: richText)
    }

    @discardableResult
    func updateBlockRichText(
        pageID: UUID,
        blockID: UUID,
        richText: RichText
    ) -> Bool {
        guard let document = session.state.pageDocuments[pageID],
              let block = Self.findBlock(id: blockID, in: document.blocks)
        else {
            return false
        }
        let content = Self.replacingRichText(in: block.content, with: richText)
        let result = apply {
            BlockCommands.updateBlockContent(
                pageID: pageID,
                blockID: blockID,
                content: content,
                in: &$0
            )
        }
        return result.succeeded
    }

    @discardableResult
    func updateBlockText(_ blockID: UUID, text: String) -> Bool {
        updateBlockRichText(blockID, richText: .plain(text))
    }

    @discardableResult
    func updateBlockText(pageID: UUID, blockID: UUID, text: String) -> Bool {
        updateBlockRichText(
            pageID: pageID,
            blockID: blockID,
            richText: .plain(text)
        )
    }

    func toggleTask(_ blockID: UUID) {
        guard let pageID = selectedPageID,
              let document = session.state.pageDocuments[pageID],
              let block = Self.findBlock(id: blockID, in: document.blocks),
              case let .task(text, isCompleted) = block.content
        else {
            return
        }
        apply {
            BlockCommands.updateBlockContent(
                pageID: pageID,
                blockID: blockID,
                content: .task(text: text, isCompleted: !isCompleted),
                in: &$0
            )
        }
    }

    func undoBlockChange() {
        guard let pageID = selectedPageID else { return }
        apply {
            BlockCommands.undoLastBlockChange(pageID: pageID, in: &$0)
        }
    }

    func designForSelectedPage() -> DesignDocument? {
        guard let designID = selectedPageDesignID else { return nil }
        if session.state.designIssues[designID] != nil {
            return nil
        }
        return session.state.designDocuments[designID]
    }

    func designNode(id: UUID) -> DesignNode? {
        designForSelectedPage()?.node(id: id)
    }

    func updateDesignNode(
        id: UUID,
        coalesceKey: DesignUndoCoalesceKey? = nil,
        mutate: (inout DesignNode) -> Void
    ) {
        guard let designID = selectedPageDesignID,
              let pageID = selectedPageID
        else { return }
        var coalesce = designUndoCoalesce
        let library = session.state.componentLibraryDocuments.values.map(\.asComponent)
        let result = apply(
            { state in
                DesignLocalEditor.updateNode(
                    designID: designID,
                    pageID: pageID,
                    nodeID: id,
                    coalesceKey: coalesceKey,
                    coalesce: &coalesce,
                    library: library,
                    in: &state,
                    mutate: mutate
                )
            },
            dirtyDesignIDs: [designID]
        )
        if result.succeeded {
            designUndoCoalesce = coalesce
        }
    }

    @discardableResult
    func groupDesignNodes(ids: Set<UUID>) -> UUID? {
        guard let designID = selectedPageDesignID,
              let pageID = selectedPageID
        else { return nil }
        var coalesce = designUndoCoalesce
        var groupID: UUID?
        let library = session.state.componentLibraryDocuments.values.map(\.asComponent)
        let result = apply(
            { state in
                DesignLocalEditor.replaceDocument(
                    designID: designID,
                    pageID: pageID,
                    coalesce: &coalesce,
                    library: library,
                    in: &state
                ) { document in
                    switch DesignTreeEditing.groupNodes(ids: ids, in: &document) {
                    case .success(let id):
                        groupID = id
                        return true
                    case .failure:
                        return false
                    }
                }
            },
            dirtyDesignIDs: [designID]
        )
        if result.succeeded {
            designUndoCoalesce = coalesce
        }
        return result.succeeded ? groupID : nil
    }

    @discardableResult
    func ungroupDesignNode(id: UUID) -> Bool {
        guard let designID = selectedPageDesignID,
              let pageID = selectedPageID
        else { return false }
        var coalesce = designUndoCoalesce
        let library = session.state.componentLibraryDocuments.values.map(\.asComponent)
        let result = apply(
            { state in
                DesignLocalEditor.replaceDocument(
                    designID: designID,
                    pageID: pageID,
                    coalesce: &coalesce,
                    library: library,
                    in: &state
                ) { document in
                    if case .success = DesignTreeEditing.ungroupFrame(id: id, in: &document) {
                        return true
                    }
                    return false
                }
            },
            dirtyDesignIDs: [designID]
        )
        if result.succeeded {
            designUndoCoalesce = coalesce
        }
        return result.succeeded
    }

    @discardableResult
    func deleteDesignNodes(ids: Set<UUID>) -> Bool {
        guard let designID = selectedPageDesignID,
              let pageID = selectedPageID
        else { return false }
        var coalesce = designUndoCoalesce
        let library = session.state.componentLibraryDocuments.values.map(\.asComponent)
        let result = apply(
            { state in
                DesignLocalEditor.replaceDocument(
                    designID: designID,
                    pageID: pageID,
                    coalesce: &coalesce,
                    library: library,
                    in: &state
                ) { document in
                    if case .success = DesignTreeEditing.removeNodes(ids: ids, from: &document) {
                        return true
                    }
                    return false
                }
            },
            dirtyDesignIDs: [designID]
        )
        if result.succeeded {
            designUndoCoalesce = coalesce
        }
        return result.succeeded
    }

    func upsertDesignToken(name: String, color: String, tokenID: UUID? = nil) {
        guard let designID = selectedPageDesignID else { return }
        apply(
            { state in
                guard var document = state.designDocuments[designID] else {
                    return .failure(.targetNotFound)
                }
                let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
                let trimmedColor = color.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmedName.isEmpty, !trimmedColor.isEmpty else {
                    return .failure(.emptyTitle)
                }
                if let tokenID,
                   let index = document.tokens.firstIndex(where: { $0.id == tokenID })
                {
                    document.tokens[index].name = trimmedName
                    document.tokens[index].color = trimmedColor
                } else if let index = document.tokens.firstIndex(where: { $0.name == trimmedName }) {
                    document.tokens[index].color = trimmedColor
                } else {
                    document.tokens.append(DesignToken(name: trimmedName, color: trimmedColor))
                }
                document.schemaVersion = DesignDocument.currentSchemaVersion
                switch document.validate(library: state.componentLibraryDocuments.values.map(\.asComponent)) {
                case .success:
                    break
                case .failure:
                    return .failure(.emptyTitle)
                }
                state.designDocuments[designID] = document
                return .success(dirtyManifest: false)
            },
            dirtyDesignIDs: [designID]
        )
    }

    func deleteDesignToken(tokenID: UUID) {
        guard let designID = selectedPageDesignID else { return }
        apply(
            { state in
                guard var document = state.designDocuments[designID] else {
                    return .failure(.targetNotFound)
                }
                document.tokens.removeAll { $0.id == tokenID }
                document.schemaVersion = DesignDocument.currentSchemaVersion
                state.designDocuments[designID] = document
                return .success(dirtyManifest: false)
            },
            dirtyDesignIDs: [designID]
        )
    }

    func upsertDesignNumberToken(name: String, value: Double, tokenID: UUID? = nil) {
        guard let designID = selectedPageDesignID else { return }
        apply(
            { state in
                guard var document = state.designDocuments[designID] else {
                    return .failure(.targetNotFound)
                }
                let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmedName.isEmpty else {
                    return .failure(.emptyTitle)
                }
                if let tokenID,
                   let index = document.numberTokens.firstIndex(where: { $0.id == tokenID })
                {
                    document.numberTokens[index].name = trimmedName
                    document.numberTokens[index].value = value
                } else if let index = document.numberTokens.firstIndex(where: { $0.name == trimmedName }) {
                    document.numberTokens[index].value = value
                } else {
                    document.numberTokens.append(DesignNumberToken(name: trimmedName, value: value))
                }
                document.schemaVersion = DesignDocument.currentSchemaVersion
                switch document.validate(library: state.componentLibraryDocuments.values.map(\.asComponent)) {
                case .success:
                    break
                case .failure:
                    return .failure(.emptyTitle)
                }
                state.designDocuments[designID] = document
                return .success(dirtyManifest: false)
            },
            dirtyDesignIDs: [designID]
        )
    }

    func deleteDesignNumberToken(tokenID: UUID) {
        guard let designID = selectedPageDesignID else { return }
        apply(
            { state in
                guard var document = state.designDocuments[designID] else {
                    return .failure(.targetNotFound)
                }
                document.numberTokens.removeAll { $0.id == tokenID }
                document.schemaVersion = DesignDocument.currentSchemaVersion
                state.designDocuments[designID] = document
                return .success(dirtyManifest: false)
            },
            dirtyDesignIDs: [designID]
        )
    }

    func upsertDesignComponent(name: String, root: DesignNode, componentID: UUID? = nil) {
        guard let designID = selectedPageDesignID else { return }
        apply(
            { state in
                guard var document = state.designDocuments[designID] else {
                    return .failure(.targetNotFound)
                }
                let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmedName.isEmpty, root.type == .frame else {
                    return .failure(.emptyTitle)
                }
                if let componentID,
                   let index = document.components.firstIndex(where: { $0.id == componentID })
                {
                    document.components[index].name = trimmedName
                    document.components[index].root = root
                } else if let index = document.components.firstIndex(where: { $0.name == trimmedName }) {
                    document.components[index].root = root
                } else {
                    document.components.append(DesignComponent(name: trimmedName, root: root))
                }
                document.schemaVersion = DesignDocument.currentSchemaVersion
                switch document.validate(library: state.componentLibraryDocuments.values.map(\.asComponent)) {
                case .success:
                    break
                case .failure:
                    return .failure(.emptyTitle)
                }
                state.designDocuments[designID] = document
                return .success(dirtyManifest: false)
            },
            dirtyDesignIDs: [designID]
        )
    }

    func deleteDesignComponent(componentID: UUID) {
        guard let designID = selectedPageDesignID else { return }
        apply(
            { state in
                guard var document = state.designDocuments[designID] else {
                    return .failure(.targetNotFound)
                }
                document.components.removeAll { $0.id == componentID }
                document.root = removeInstances(of: componentID, in: document.root)
                document.schemaVersion = DesignDocument.currentSchemaVersion
                state.designDocuments[designID] = document
                return .success(dirtyManifest: false)
            },
            dirtyDesignIDs: [designID]
        )
    }

    private func removeInstances(of componentID: UUID, in node: DesignNode) -> DesignNode {
        var copy = node
        copy.children = node.children.compactMap { child in
            if child.type == .instance, child.componentID == componentID {
                return nil
            }
            return removeInstances(of: componentID, in: child)
        }
        return copy
    }

    func insertDesignComponentInstance(componentID: UUID, variantID: UUID? = nil) {
        guard let designID = selectedPageDesignID else { return }
        apply(
            { state in
                guard var document = state.designDocuments[designID] else {
                    return .failure(.targetNotFound)
                }
                let library = state.componentLibraryDocuments.values.map(\.asComponent)
                let merged = DesignComponentResolver.mergedComponents(
                    documentComponents: document.components,
                    library: library
                )
                guard let component = merged.first(where: { $0.id == componentID }) else {
                    return .failure(.targetNotFound)
                }
                if let variantID {
                    guard component.variants.contains(where: { $0.id == variantID }) else {
                        return .failure(.targetNotFound)
                    }
                }
                let sourceRoot = component.root(forVariantID: variantID) ?? component.root
                let instanceName: String
                if let variantID,
                   let variant = component.variants.first(where: { $0.id == variantID })
                {
                    instanceName = "\(component.name)/\(variant.name)"
                } else {
                    instanceName = component.name
                }
                let instance = DesignNode(
                    id: UUID(),
                    type: .instance,
                    name: instanceName,
                    x: 24,
                    y: Double(24 + document.root.children.count * 56),
                    width: sourceRoot.width,
                    height: sourceRoot.height,
                    componentID: component.id,
                    variantID: variantID
                )
                document.root.children.append(instance)
                document.schemaVersion = DesignDocument.currentSchemaVersion
                switch document.validate(library: library) {
                case .success:
                    break
                case .failure:
                    return .failure(.emptyTitle)
                }
                state.designDocuments[designID] = document
                return .success(dirtyManifest: false)
            },
            dirtyDesignIDs: [designID]
        )
    }

    func publishDesignComponentToLibrary(componentID: UUID) {
        guard let designID = selectedPageDesignID else { return }
        apply(
            { state in
                guard let document = state.designDocuments[designID],
                      let component = document.components.first(where: { $0.id == componentID })
                else {
                    return .failure(.targetNotFound)
                }
                var libraryDoc = DesignComponentDocument(from: component)
                if let existing = state.componentLibraryDocuments[componentID] {
                    libraryDoc = DesignComponentDocument(
                        schemaVersion: DesignComponentDocument.currentSchemaVersion,
                        id: component.id,
                        name: component.name,
                        root: component.root,
                        variants: component.variants,
                        createdAt: existing.createdAt,
                        updatedAt: Date()
                    )
                }
                switch libraryDoc.validate() {
                case .success:
                    break
                case .failure:
                    return .failure(.emptyTitle)
                }
                state.componentLibraryDocuments[componentID] = libraryDoc
                return .success(dirtyManifest: false)
            },
            dirtyComponentLibraryIDs: [componentID]
        )
    }

    func deleteProjectComponent(componentID: UUID) {
        apply(
            { state in
                guard state.componentLibraryDocuments[componentID] != nil else {
                    return .failure(.targetNotFound)
                }
                state.componentLibraryDocuments.removeValue(forKey: componentID)
                return .success(dirtyManifest: false)
            },
            dirtyComponentLibraryIDs: [componentID]
        )
    }

    func ensureSamplePrimaryButtonComponent() {
        guard let designID = selectedPageDesignID else { return }
        apply(
            { state in
                guard var document = state.designDocuments[designID] else {
                    return .failure(.targetNotFound)
                }
                if document.components.contains(where: { $0.name == "PrimaryButton" }) {
                    return .success(dirtyManifest: false)
                }
                let sample = DesignDocument.sample(pageID: document.pageID, name: document.name)
                if let button = sample.components.first(where: { $0.name == "PrimaryButton" }) {
                    func remap(_ node: DesignNode) -> DesignNode {
                        var copy = node
                        copy.id = UUID()
                        copy.children = node.children.map(remap)
                        return copy
                    }
                    let remappedVariants = button.variants.map { variant in
                        DesignComponentVariant(
                            id: UUID(),
                            name: variant.name,
                            root: remap(variant.root)
                        )
                    }
                    document.components.append(
                        DesignComponent(
                            id: UUID(),
                            name: button.name,
                            root: remap(button.root),
                            variants: remappedVariants
                        )
                    )
                    for token in sample.tokens where !document.tokens.contains(where: { $0.name == token.name }) {
                        document.tokens.append(DesignToken(name: token.name, color: token.color))
                    }
                    for token in sample.numberTokens where !document.numberTokens.contains(where: { $0.name == token.name }) {
                        document.numberTokens.append(DesignNumberToken(name: token.name, value: token.value))
                    }
                }
                document.schemaVersion = DesignDocument.currentSchemaVersion
                switch document.validate(library: state.componentLibraryDocuments.values.map(\.asComponent)) {
                case .success:
                    break
                case .failure:
                    return .failure(.emptyTitle)
                }
                state.designDocuments[designID] = document
                return .success(dirtyManifest: false)
            },
            dirtyDesignIDs: [designID]
        )
    }

    func reachableDesignExportPages() -> [DesignHTMLExportPage]? {
        guard let startPageID = selectedPageID,
              designForSelectedPage() != nil
        else {
            return nil
        }

        let pageIDs = Set(session.state.manifest.pages.map(\.id))
        let validDesigns = session.state.designDocuments.filter { session.state.designIssues[$0.key] == nil }

        let orderedPageIDs = DesignExportGraph.collect(
            startPageID: startPageID,
            designDocuments: validDesigns,
            pageIDs: pageIDs,
            library: projectComponentLibrary
        )

        let pages = orderedPageIDs.compactMap { pageID -> DesignHTMLExportPage? in
            guard let document = validDesigns.values.first(where: { $0.pageID == pageID }) else {
                return nil
            }
            return DesignHTMLExportPage(pageID: pageID, document: document)
        }

        return pages.isEmpty ? nil : pages
    }

    func createSampleDesignForSelectedPage() {
        guard let pageID = selectedPageID,
              let pageTitle = selectedPageTitle
        else {
            return
        }

        let design = DesignDocument.sample(pageID: pageID, name: pageTitle)
        apply(
            { state in
                guard let index = state.manifest.pages.firstIndex(where: { $0.id == pageID }) else {
                    return .failure(.targetNotFound)
                }
                state.designDocuments[design.id] = design
                state.manifest.pages[index].designID = design.id
                state.designIssues.removeValue(forKey: design.id)
                let now = Date()
                state.manifest.pages[index].updatedAt = now
                state.manifest.updatedAt = now
                return .success(dirtyManifest: true)
            },
            dirtyDesignIDs: [design.id]
        )
    }

    func selectedPageContext() -> (pageID: UUID, title: String, blocks: [Block])? {
        guard let pageID = selectedPageID,
              let title = selectedPageTitle,
              let document = selectedPageDocument
        else {
            return nil
        }
        return (pageID, title, document.blocks)
    }

    @discardableResult
    func applyDesignChangeSet(_ changeSet: DesignChangeSet) -> Bool {
        guard selectedPageID == changeSet.pageID else { return false }
        let boundID = selectedPageDesignID ?? changeSet.document.id
        let result = apply(
            { DesignChangeSetApplier.apply(changeSet, in: &$0) },
            dirtyDesignIDs: [boundID]
        )
        guard result.succeeded else { return false }
        // ChangeSet appends outside DesignLocalEditor; clear so inspector edits
        // do not coalesce across this undo-stack boundary.
        designUndoCoalesce.clear()
        if let actualID = session.state.manifest.pages
            .first(where: { $0.id == changeSet.pageID })?.designID,
            actualID != boundID
        {
            session.markDesignsDirty([actualID])
        }
        return true
    }

    @discardableResult
    func applyDesignHTMLChangeSet(_ changeSet: DesignHTMLChangeSet) -> Bool {
        guard selectedPageID == changeSet.pageID else { return false }
        let previousID = selectedPageDesignID
        let result = apply(
            { DesignHTMLChangeSetApplier.apply(changeSet, in: &$0) },
            dirtyDesignIDs: []
        )
        guard result.succeeded else { return false }
        designUndoCoalesce.clear()
        var dirty: Set<UUID> = []
        if let previousID { dirty.insert(previousID) }
        if let actualID = session.state.manifest.pages
            .first(where: { $0.id == changeSet.pageID })?.designID
        {
            dirty.insert(actualID)
        }
        if !dirty.isEmpty {
            session.markDesignsDirty(dirty)
        }
        return true
    }

    func htmlDesignForSelectedPage() -> DesignHTMLDocument? {
        guard let page = session.state.manifest.pages.first(where: { $0.id == selectedPageID }),
              page.designKind == .html,
              let designID = page.designID
        else { return nil }
        return session.state.htmlDesignDocuments[designID]
    }

    func selectedPageDesignKind() -> PageDesignKind {
        session.state.manifest.pages.first(where: { $0.id == selectedPageID })?.designKind ?? .none
    }

    func undoDesignChange() {
        guard let entry = session.state.designUndoStack.last else { return }
        var dirtyDesignIDs: Set<UUID> = [entry.boundDesignID]
        if let previousID = entry.previous?.id {
            dirtyDesignIDs.insert(previousID)
        }
        let result = apply(
            { DesignChangeSetApplier.undoLast(in: &$0) },
            dirtyDesignIDs: dirtyDesignIDs
        )
        if result.succeeded {
            designUndoCoalesce.clear()
        }
    }

    func undoLastMutation() {
        switch session.state.lastMutationKind {
        case .design:
            if session.state.designUndoStack.isEmpty {
                undoBlockChange()
            } else {
                undoDesignChange()
            }
        case .block:
            undoBlockChange()
        }
    }

    @discardableResult
    func applyBlockChangeSet(_ changeSet: BlockChangeSet) -> Bool {
        guard selectedPageID == changeSet.pageID else { return false }
        let result = apply {
            ChangeSetApplier.apply(changeSet, in: &$0)
        }
        return result.succeeded
    }

    func redoDesignChange() {
        guard let entry = session.state.designRedoStack.last else { return }
        var dirty: Set<UUID> = [entry.boundDesignID]
        if let docID = entry.document?.id { dirty.insert(docID) }
        if let currentID = selectedPageDesignID { dirty.insert(currentID) }
        let result = apply(
            { DesignChangeSetApplier.redoLast(in: &$0) },
            dirtyDesignIDs: dirty
        )
        if result.succeeded {
            designUndoCoalesce.clear()
        }
    }

    func redoBlockChangeForSelectedPage() {
        guard let pageID = selectedPageID else { return }
        apply({ BlockCommands.redoLastBlockChange(pageID: pageID, in: &$0) })
    }

    func redoLastMutation() {
        switch session.state.lastMutationKind {
        case .design:
            if !session.state.designRedoStack.isEmpty {
                redoDesignChange()
            } else if selectedPageHasBlockRedo {
                redoBlockChangeForSelectedPage()
            }
        case .block:
            if selectedPageHasBlockRedo {
                redoBlockChangeForSelectedPage()
            } else if !session.state.designRedoStack.isEmpty {
                redoDesignChange()
            }
        }
    }

    private var selectedPageHasBlockRedo: Bool {
        guard let pageID = selectedPageID else { return false }
        return !(session.state.pageDocuments[pageID]?.redoStack.isEmpty ?? true)
    }

    func redoBlockChange() {
        redoLastMutation()
    }

    @discardableResult
    private func createPage(title: String, parentID: UUID?) -> CommandResult {
        let newID = UUID()
        let result = apply {
            ProjectCommands.createPage(
                title: title,
                parentID: parentID,
                id: newID,
                in: &$0
            )
        }
        if result.succeeded {
            selectedPageID = newID
        }
        return result
    }

    private var selectedPageDesignID: UUID? {
        guard let selectedPageID else { return nil }
        return session.state.manifest.pages.first(where: { $0.id == selectedPageID })?.designID
    }

    private var selectedPageDatabaseID: UUID? {
        guard let selectedPageID else { return nil }
        return session.state.manifest.pages.first(where: { $0.id == selectedPageID })?.databaseID
            ?? session.state.manifest.trash.first(where: { $0.id == selectedPageID })?.page.databaseID
    }

    @discardableResult
    private func apply(
        _ mutate: (inout ProjectState) -> CommandResult,
        dirtyDesignIDs: Set<UUID> = [],
        dirtyDatabaseIDs: Set<UUID> = [],
        dirtyTemplateIDs: Set<UUID> = [],
        dirtyComponentLibraryIDs: Set<UUID> = []
    ) -> CommandResult {
        let result = mutate(&session.state)
        guard result.succeeded else {
            lastCommandError = result.error
            return result
        }
        lastCommandError = nil
        session.markDirty(from: result)
        if !result.dirtyPageIDs.isEmpty {
            session.state.lastMutationKind = .block
        }
        session.markDesignsDirty(dirtyDesignIDs)
        session.markDatabasesDirty(dirtyDatabaseIDs)
        session.markTemplatesDirty(dirtyTemplateIDs)
        session.markComponentLibraryDirty(dirtyComponentLibraryIDs)
        rebuildBacklinkIndex()
        rebuildSearchIndex()
        objectWillChange.send()
        autosave.scheduleSave()
        beginMonitoringSaveStatus()
        return result
    }

    private func beginMonitoringSaveStatus() {
        saveStatusMonitor?.cancel()
        saveStatusMonitor = Task { @MainActor [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                let status = self.session.saveStatus
                if self.saveStatus != status {
                    self.saveStatus = status
                }
                switch status {
                case .saved where !self.session.isDirty:
                    return
                case .failed:
                    return
                default:
                    break
                }
                try? await Task.sleep(nanoseconds: 50_000_000)
            }
        }
    }

    // MARK: - Block tree helpers

    private struct BlockLocation {
        var parentID: UUID?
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
            return BlockLocation(parentID: parentID, index: index)
        }
        for block in blocks {
            if let nested = locate(blockID, parentID: block.id, in: block.children) {
                return nested
            }
        }
        return nil
    }

    private static func findBlock(id: UUID, in blocks: [Block]) -> Block? {
        for block in blocks {
            if block.id == id {
                return block
            }
            if let nested = findBlock(id: id, in: block.children) {
                return nested
            }
        }
        return nil
    }

    private static func plainText(from content: BlockContent) -> String {
        content.plainString
    }

    private static func collectAnnotations(
        from blocks: [Block]
    ) -> [(text: String, targetNodeID: UUID?)] {
        var result: [(text: String, targetNodeID: UUID?)] = []
        for block in blocks {
            if case let .designAnnotation(text, targetNodeID) = block.content {
                result.append((text, targetNodeID))
            }
            result.append(contentsOf: collectAnnotations(from: block.children))
        }
        return result
    }

    private static func replacingRichText(in content: BlockContent, with richText: RichText) -> BlockContent {
        switch content {
        case .paragraph:
            return .paragraph(text: richText)
        case .heading(let level, _):
            return .heading(level: level, text: richText)
        case .bulletedListItem:
            return .bulletedListItem(text: richText)
        case .numberedListItem:
            return .numberedListItem(text: richText)
        case .task(_, let isCompleted):
            return .task(text: richText, isCompleted: isCompleted)
        case .quote:
            return .quote(text: richText)
        case .code(let language, _):
            return .code(language: language, text: richText.plain)
        case .designTask:
            return .designTask(prompt: richText.plain)
        case .designAnnotation(_, let targetNodeID):
            return .designAnnotation(text: richText.plain, targetNodeID: targetNodeID)
        case .prototypeReference(let designDocumentID, let isResolved):
            return .prototypeReference(designDocumentID: designDocumentID, isResolved: isResolved)
        }
    }
}
