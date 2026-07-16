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
}
