import Foundation

public enum DesignChangeSetApplier {
    public static func apply(
        _ changeSet: DesignChangeSet,
        in state: inout ProjectState,
        now: Date = Date()
    ) -> CommandResult {
        guard case .success = DesignChangeSetValidator.validate(
            changeSet,
            selectedPageID: changeSet.pageID
        ) else {
            return .failure(.targetNotFound)
        }
        guard let pageIndex = state.manifest.pages.firstIndex(where: { $0.id == changeSet.pageID }) else {
            return .failure(.targetNotFound)
        }

        let existingID = state.manifest.pages[pageIndex].designID
        let previous: DesignDocument? = existingID.flatMap { state.designDocuments[$0] }
        let boundID = existingID ?? changeSet.document.id

        var document = changeSet.document
        document.id = boundID
        document.pageID = changeSet.pageID

        state.designRedoStack = []
        state.designUndoStack.append(
            DesignUndoEntry(pageID: changeSet.pageID, previous: previous, boundDesignID: boundID)
        )
        if state.designUndoStack.count > ProjectState.maxDesignUndoEntries {
            state.designUndoStack.removeFirst(
                state.designUndoStack.count - ProjectState.maxDesignUndoEntries
            )
        }

        state.designDocuments[boundID] = document
        state.manifest.pages[pageIndex].designID = boundID
        state.designIssues.removeValue(forKey: boundID)
        state.manifest.pages[pageIndex].updatedAt = now
        state.manifest.updatedAt = now
        state.lastMutationKind = .design

        return .success(dirtyManifest: true)
    }

    public static func undoLast(in state: inout ProjectState, now: Date = Date()) -> CommandResult {
        guard let entry = state.designUndoStack.popLast() else {
            return .failure(.targetNotFound)
        }
        guard let pageIndex = state.manifest.pages.firstIndex(where: { $0.id == entry.pageID }) else {
            return .failure(.targetNotFound)
        }

        let currentID = state.manifest.pages[pageIndex].designID
        let current = currentID.flatMap { state.designDocuments[$0] }
        state.designRedoStack.append(
            DesignRedoEntry(pageID: entry.pageID, document: current, boundDesignID: entry.boundDesignID)
        )
        if state.designRedoStack.count > ProjectState.maxDesignUndoEntries {
            state.designRedoStack.removeFirst(
                state.designRedoStack.count - ProjectState.maxDesignUndoEntries
            )
        }

        if let previous = entry.previous {
            state.designDocuments[previous.id] = previous
            state.manifest.pages[pageIndex].designID = previous.id
        } else {
            state.designDocuments.removeValue(forKey: entry.boundDesignID)
            state.manifest.pages[pageIndex].designID = nil
        }
        state.manifest.pages[pageIndex].updatedAt = now
        state.manifest.updatedAt = now
        state.lastMutationKind = .design
        return .success(dirtyManifest: true)
    }

    public static func redoLast(in state: inout ProjectState, now: Date = Date()) -> CommandResult {
        guard let entry = state.designRedoStack.popLast() else {
            return .failure(.targetNotFound)
        }
        guard let pageIndex = state.manifest.pages.firstIndex(where: { $0.id == entry.pageID }) else {
            return .failure(.targetNotFound)
        }

        let currentID = state.manifest.pages[pageIndex].designID
        let current = currentID.flatMap { state.designDocuments[$0] }
        state.designUndoStack.append(
            DesignUndoEntry(pageID: entry.pageID, previous: current, boundDesignID: entry.boundDesignID)
        )
        if state.designUndoStack.count > ProjectState.maxDesignUndoEntries {
            state.designUndoStack.removeFirst(
                state.designUndoStack.count - ProjectState.maxDesignUndoEntries
            )
        }

        if let document = entry.document {
            var doc = document
            doc.id = entry.boundDesignID
            doc.pageID = entry.pageID
            state.designDocuments[entry.boundDesignID] = doc
            state.manifest.pages[pageIndex].designID = entry.boundDesignID
        } else {
            state.designDocuments.removeValue(forKey: entry.boundDesignID)
            state.manifest.pages[pageIndex].designID = nil
        }
        state.manifest.pages[pageIndex].updatedAt = now
        state.manifest.updatedAt = now
        state.lastMutationKind = .design
        return .success(dirtyManifest: true)
    }
}
