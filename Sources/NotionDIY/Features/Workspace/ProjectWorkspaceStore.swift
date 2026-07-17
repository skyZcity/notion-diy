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

    private let autosave: ProjectAutosaveController
    private var saveStatusMonitor: Task<Void, Never>?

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

    func addDatabaseRow() {
        guard let databaseID = selectedPageDatabaseID else { return }
        apply(
            { state in
                guard var document = state.databaseDocuments[databaseID] else {
                    return .failure(.targetNotFound)
                }
                let now = Date()
                document.rows.append(
                    DatabaseRow(position: document.rows.count, createdAt: now, updatedAt: now)
                )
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

    func addDatabaseProperty(name: String, type: DatabasePropertyType) {
        guard type != .title, let databaseID = selectedPageDatabaseID else { return }
        apply(
            { state in
                guard var document = state.databaseDocuments[databaseID] else {
                    return .failure(.targetNotFound)
                }
                let now = Date()
                let property: DatabaseProperty
                if type == .select {
                    property = DatabaseProperty.makeSelect(
                        name: name,
                        position: document.properties.count
                    )
                } else {
                    property = DatabaseProperty(
                        name: name,
                        type: type,
                        position: document.properties.count
                    )
                }
                document.properties.append(property)
                document.updatedAt = now
                state.databaseDocuments[databaseID] = document
                return .success(dirtyManifest: false)
            },
            dirtyDatabaseIDs: [databaseID]
        )
    }

    func setDatabaseFilters(_ filters: [DatabaseFilter]) {
        guard let databaseID = selectedPageDatabaseID else { return }
        apply(
            { state in
                guard var document = state.databaseDocuments[databaseID] else {
                    return .failure(.targetNotFound)
                }
                document.filters = filters
                document.updatedAt = Date()
                state.databaseDocuments[databaseID] = document
                return .success(dirtyManifest: false)
            },
            dirtyDatabaseIDs: [databaseID]
        )
    }

    func setDatabaseSort(_ sort: DatabaseSort?) {
        guard let databaseID = selectedPageDatabaseID else { return }
        apply(
            { state in
                guard var document = state.databaseDocuments[databaseID] else {
                    return .failure(.targetNotFound)
                }
                document.sort = sort
                document.updatedAt = Date()
                state.databaseDocuments[databaseID] = document
                return .success(dirtyManifest: false)
            },
            dirtyDatabaseIDs: [databaseID]
        )
    }

    func clearDatabaseQuery() {
        guard let databaseID = selectedPageDatabaseID else { return }
        apply(
            { state in
                guard var document = state.databaseDocuments[databaseID] else {
                    return .failure(.targetNotFound)
                }
                document.filters = []
                document.sort = nil
                document.updatedAt = Date()
                state.databaseDocuments[databaseID] = document
                return .success(dirtyManifest: false)
            },
            dirtyDatabaseIDs: [databaseID]
        )
    }

    func setDatabaseViewKind(_ viewKind: DatabaseViewKind) {
        guard let databaseID = selectedPageDatabaseID else { return }
        apply(
            { state in
                guard var document = state.databaseDocuments[databaseID] else {
                    return .failure(.targetNotFound)
                }
                document.viewKind = viewKind
                document.updatedAt = Date()
                state.databaseDocuments[databaseID] = document
                return .success(dirtyManifest: false)
            },
            dirtyDatabaseIDs: [databaseID]
        )
    }

    func setBoardGroupPropertyID(_ propertyID: UUID?) {
        guard let databaseID = selectedPageDatabaseID else { return }
        apply(
            { state in
                guard var document = state.databaseDocuments[databaseID] else {
                    return .failure(.targetNotFound)
                }
                if let propertyID {
                    guard document.properties.contains(where: {
                        $0.id == propertyID && ($0.type == .checkbox || $0.type == .select)
                    })
                    else {
                        return .failure(.targetNotFound)
                    }
                }
                document.boardGroupPropertyID = propertyID
                document.updatedAt = Date()
                state.databaseDocuments[databaseID] = document
                return .success(dirtyManifest: false)
            },
            dirtyDatabaseIDs: [databaseID]
        )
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

    func updateBlockRichText(_ blockID: UUID, richText: RichText) {
        guard let pageID = selectedPageID,
              let document = session.state.pageDocuments[pageID],
              let block = Self.findBlock(id: blockID, in: document.blocks)
        else {
            return
        }
        let content = Self.replacingRichText(in: block.content, with: richText)
        apply {
            BlockCommands.updateBlockContent(
                pageID: pageID,
                blockID: blockID,
                content: content,
                in: &$0
            )
        }
    }

    func updateBlockText(_ blockID: UUID, text: String) {
        updateBlockRichText(blockID, richText: .plain(text))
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
            pageIDs: pageIDs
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
        if let actualID = session.state.manifest.pages
            .first(where: { $0.id == changeSet.pageID })?.designID,
            actualID != boundID
        {
            session.markDesignsDirty([actualID])
        }
        return true
    }

    func undoDesignChange() {
        guard let entry = session.state.designUndoStack.last else { return }
        var dirtyDesignIDs: Set<UUID> = [entry.boundDesignID]
        if let previousID = entry.previous?.id {
            dirtyDesignIDs.insert(previousID)
        }
        apply(
            { DesignChangeSetApplier.undoLast(in: &$0) },
            dirtyDesignIDs: dirtyDesignIDs
        )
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

    /// Redo is deferred until a page-level redo stack exists; keep a no-op API for menu wiring.
    func redoBlockChange() {
        // Intentionally no-op for M1B-1. Redo stack lands in a later milestone.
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
        dirtyDatabaseIDs: Set<UUID> = []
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
        case .prototypeReference(let designDocumentID, let isResolved):
            return .prototypeReference(designDocumentID: designDocumentID, isResolved: isResolved)
        }
    }
}
