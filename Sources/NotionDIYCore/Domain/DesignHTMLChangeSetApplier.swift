import Foundation

public enum DesignHTMLChangeSetApplier {
    public static func apply(
        _ changeSet: DesignHTMLChangeSet,
        in state: inout ProjectState,
        now: Date = Date()
    ) -> CommandResult {
        guard let pageIndex = state.manifest.pages.firstIndex(where: { $0.id == changeSet.pageID }) else {
            return .failure(.targetNotFound)
        }

        let existingID = state.manifest.pages[pageIndex].designID
        let previousStructured: DesignDocument? = existingID.flatMap { state.designDocuments[$0] }
        let previousHTML: DesignHTMLDocument? = existingID.flatMap { state.htmlDesignDocuments[$0] }
        let previousKind = DesignChangeSetApplier.resolvedDesignKind(
            recorded: state.manifest.pages[pageIndex].designKind,
            existingID: existingID,
            structured: previousStructured,
            html: previousHTML
        )
        let boundID = existingID ?? UUID()

        let document = DesignHTMLDocument(
            id: boundID,
            pageID: changeSet.pageID,
            name: changeSet.name,
            html: changeSet.html
        )

        state.designRedoStack = []
        state.designUndoStack.append(
            DesignUndoEntry(
                pageID: changeSet.pageID,
                previous: previousStructured,
                previousHTML: previousHTML,
                previousKind: previousKind,
                boundDesignID: boundID
            )
        )
        if state.designUndoStack.count > ProjectState.maxDesignUndoEntries {
            state.designUndoStack.removeFirst(
                state.designUndoStack.count - ProjectState.maxDesignUndoEntries
            )
        }

        state.designDocuments.removeValue(forKey: boundID)
        state.htmlDesignDocuments[boundID] = document
        state.manifest.pages[pageIndex].designID = boundID
        state.manifest.pages[pageIndex].designKind = .html
        state.designIssues.removeValue(forKey: boundID)
        state.manifest.pages[pageIndex].updatedAt = now
        state.manifest.updatedAt = now
        state.lastMutationKind = .design
        return .success(dirtyManifest: true)
    }
}
