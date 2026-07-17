import Foundation

public enum ProjectCommands {
    public static func createPage(
        title: String,
        parentID: UUID?,
        position: Int? = nil,
        now: Date = Date(),
        id: UUID? = nil,
        idGenerator: () -> UUID = { UUID() },
        in state: inout ProjectState
    ) -> CommandResult {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return .failure(.emptyTitle)
        }

        if let parentID, !state.manifest.pages.contains(where: { $0.id == parentID }) {
            return .failure(.targetNotFound)
        }

        let pageID = id ?? idGenerator()
        let knownIDs = Set(state.manifest.pages.map(\.id)).union(state.manifest.trash.map(\.id))
        if knownIDs.contains(pageID) {
            return .failure(.duplicateID)
        }

        let siblings = state.manifest.pages.filter { $0.parentID == parentID }
        let insertPosition = position ?? siblings.count
        guard (0...siblings.count).contains(insertPosition) else {
            return .failure(.invalidPosition)
        }

        for index in state.manifest.pages.indices
        where state.manifest.pages[index].parentID == parentID
            && state.manifest.pages[index].position >= insertPosition
        {
            state.manifest.pages[index].position += 1
            state.manifest.pages[index].updatedAt = now
        }

        let record = PageRecord(
            id: pageID,
            title: trimmed,
            parentID: parentID,
            position: insertPosition,
            createdAt: now,
            updatedAt: now
        )
        state.manifest.pages.append(record)
        state.pageDocuments[pageID] = PageDocument(pageID: pageID, contentVersion: 1, blocks: [])
        state.manifest.updatedAt = now
        normalizePositions(parentID: parentID, in: &state.manifest.pages, now: now)

        return .success(dirtyManifest: true, dirtyPageIDs: [pageID])
    }

    /// Creates a page bound to a new `DatabaseDocument` (table view instead of block editor).
    public static func createDatabasePage(
        title: String,
        parentID: UUID?,
        position: Int? = nil,
        now: Date = Date(),
        pageID: UUID? = nil,
        databaseID: UUID? = nil,
        idGenerator: () -> UUID = { UUID() },
        in state: inout ProjectState
    ) -> CommandResult {
        let resolvedPageID = pageID ?? idGenerator()
        let resolvedDatabaseID = databaseID ?? idGenerator()
        let knownIDs = Set(state.manifest.pages.map(\.id)).union(state.manifest.trash.map(\.id))
        if knownIDs.contains(resolvedPageID) {
            return .failure(.duplicateID)
        }
        if state.databaseDocuments[resolvedDatabaseID] != nil {
            return .failure(.duplicateID)
        }

        let createResult = createPage(
            title: title,
            parentID: parentID,
            position: position,
            now: now,
            id: resolvedPageID,
            idGenerator: idGenerator,
            in: &state
        )
        guard createResult.succeeded else {
            return createResult
        }

        guard let index = state.manifest.pages.firstIndex(where: { $0.id == resolvedPageID }) else {
            return .failure(.targetNotFound)
        }

        let document = DatabaseDocument.makeDefault(
            id: resolvedDatabaseID,
            pageID: resolvedPageID,
            now: now
        )
        switch document.validate() {
        case .success:
            break
        case .failure:
            return .failure(.targetNotFound)
        }

        state.manifest.pages[index].databaseID = resolvedDatabaseID
        state.manifest.pages[index].updatedAt = now
        state.databaseDocuments[resolvedDatabaseID] = document
        state.manifest.updatedAt = now
        return .success(dirtyManifest: true, dirtyPageIDs: [resolvedPageID])
    }

    public static func renamePage(
        id: UUID,
        newTitle: String,
        now: Date = Date(),
        in state: inout ProjectState
    ) -> CommandResult {
        let trimmed = newTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return .failure(.emptyTitle)
        }
        guard let index = state.manifest.pages.firstIndex(where: { $0.id == id }) else {
            return .failure(.targetNotFound)
        }

        state.manifest.pages[index].title = trimmed
        state.manifest.pages[index].updatedAt = now
        state.manifest.updatedAt = now
        return .success(dirtyManifest: true)
    }

    public static func movePage(
        id: UUID,
        newParentID: UUID?,
        newPosition: Int,
        now: Date = Date(),
        in state: inout ProjectState
    ) -> CommandResult {
        guard let index = state.manifest.pages.firstIndex(where: { $0.id == id }) else {
            return .failure(.targetNotFound)
        }

        if let newParentID {
            guard state.manifest.pages.contains(where: { $0.id == newParentID }) else {
                return .failure(.targetNotFound)
            }
            if newParentID == id
                || ProjectValidation.isDescendant(newParentID, of: id, in: state.manifest.pages)
            {
                return .failure(.cycleDetected)
            }
        }

        let siblingCountAfterRemoval = state.manifest.pages
            .filter { $0.parentID == newParentID && $0.id != id }
            .count
        guard (0...siblingCountAfterRemoval).contains(newPosition) else {
            return .failure(.invalidPosition)
        }

        var page = state.manifest.pages.remove(at: index)
        let oldParentID = page.parentID
        normalizePositions(parentID: oldParentID, in: &state.manifest.pages, now: now)

        var orderedSiblings = state.manifest.pages
            .filter { $0.parentID == newParentID }
            .sorted { $0.position < $1.position }
        page.parentID = newParentID
        page.updatedAt = now
        orderedSiblings.insert(page, at: newPosition)

        state.manifest.pages.removeAll { $0.parentID == newParentID }
        for (offset, sibling) in orderedSiblings.enumerated() {
            var updated = sibling
            updated.position = offset
            updated.updatedAt = now
            state.manifest.pages.append(updated)
        }

        if oldParentID != newParentID {
            normalizePositions(parentID: oldParentID, in: &state.manifest.pages, now: now)
        }
        state.manifest.updatedAt = now
        return .success(dirtyManifest: true)
    }

    public static func trashPage(
        id: UUID,
        now: Date = Date(),
        in state: inout ProjectState
    ) -> CommandResult {
        guard state.manifest.pages.contains(where: { $0.id == id }) else {
            return .failure(.targetNotFound)
        }

        let subtree = ProjectValidation.descendantIDs(of: id, in: state.manifest.pages)
        let affectedParents = Set(
            state.manifest.pages
                .filter { subtree.contains($0.id) }
                .map(\.parentID)
        ).subtracting(subtree.map { Optional($0) })

        var moved: Set<UUID> = []
        for page in state.manifest.pages where subtree.contains(page.id) {
            state.manifest.trash.append(
                TrashedPageRecord(
                    page: page,
                    originalParentID: page.parentID,
                    originalPosition: page.position,
                    deletedAt: now
                )
            )
            moved.insert(page.id)
        }

        state.manifest.pages.removeAll { subtree.contains($0.id) }
        for parentID in affectedParents {
            normalizePositions(parentID: parentID, in: &state.manifest.pages, now: now)
        }
        state.manifest.updatedAt = now

        return .success(dirtyManifest: true, movedToTrash: moved)
    }

    public static func restorePage(
        id: UUID,
        now: Date = Date(),
        in state: inout ProjectState
    ) -> CommandResult {
        guard state.manifest.trash.contains(where: { $0.id == id }) else {
            return .failure(.targetNotFound)
        }

        let subtree = ProjectValidation.trashSubtreeIDs(of: id, in: state.manifest.trash)
        let records = state.manifest.trash.filter { subtree.contains($0.id) }
        guard let rootRecord = records.first(where: { $0.id == id }) else {
            return .failure(.targetNotFound)
        }

        let activeIDs = Set(state.manifest.pages.map(\.id))
        let originalParentExists = rootRecord.originalParentID.map(activeIDs.contains) ?? false
        let restoreParentID: UUID? = originalParentExists ? rootRecord.originalParentID : nil

        var restoredPages: [PageRecord] = []
        for record in records {
            var page = record.page
            if page.id == id {
                page.parentID = restoreParentID
                if originalParentExists {
                    let siblingCount = state.manifest.pages.filter { $0.parentID == restoreParentID }.count
                    page.position = min(max(record.originalPosition, 0), siblingCount)
                } else {
                    page.position = state.manifest.pages.filter { $0.parentID == nil }.count
                }
            }
            page.updatedAt = now
            restoredPages.append(page)
        }

        if let restoreParentID {
            let insertPosition = restoredPages.first { $0.id == id }!.position
            for index in state.manifest.pages.indices
            where state.manifest.pages[index].parentID == restoreParentID
                && state.manifest.pages[index].position >= insertPosition
            {
                state.manifest.pages[index].position += 1
                state.manifest.pages[index].updatedAt = now
            }
        }

        state.manifest.pages.append(contentsOf: restoredPages)
        state.manifest.trash.removeAll { subtree.contains($0.id) }
        normalizePositions(parentID: restoreParentID, in: &state.manifest.pages, now: now)
        state.manifest.updatedAt = now

        return .success(dirtyManifest: true, restoredFromTrash: subtree)
    }

    private static func normalizePositions(
        parentID: UUID?,
        in pages: inout [PageRecord],
        now: Date
    ) {
        let indices = pages.indices
            .filter { pages[$0].parentID == parentID }
            .sorted {
                if pages[$0].position != pages[$1].position {
                    return pages[$0].position < pages[$1].position
                }
                return pages[$0].id.uuidString < pages[$1].id.uuidString
            }

        for (offset, index) in indices.enumerated() {
            if pages[index].position != offset {
                pages[index].position = offset
                pages[index].updatedAt = now
            }
        }
    }
}
