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
        let previousHTML: DesignHTMLDocument? = existingID.flatMap { state.htmlDesignDocuments[$0] }
        let previousKind = Self.resolvedDesignKind(
            recorded: state.manifest.pages[pageIndex].designKind,
            existingID: existingID,
            structured: previous,
            html: previousHTML
        )
        let boundID = existingID ?? changeSet.document.id

        var document = changeSet.document
        document.id = boundID
        document.pageID = changeSet.pageID

        state.designRedoStack = []
        state.designUndoStack.append(
            DesignUndoEntry(
                pageID: changeSet.pageID,
                previous: previous,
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

        state.htmlDesignDocuments.removeValue(forKey: boundID)
        state.designDocuments[boundID] = document
        state.manifest.pages[pageIndex].designID = boundID
        state.manifest.pages[pageIndex].designKind = .structured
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
        let currentHTML = currentID.flatMap { state.htmlDesignDocuments[$0] }
        let currentKind = resolvedDesignKind(
            recorded: state.manifest.pages[pageIndex].designKind,
            existingID: currentID,
            structured: current,
            html: currentHTML
        )
        state.designRedoStack.append(
            DesignRedoEntry(
                pageID: entry.pageID,
                document: current,
                htmlDocument: currentHTML,
                kind: currentKind,
                boundDesignID: entry.boundDesignID
            )
        )
        if state.designRedoStack.count > ProjectState.maxDesignUndoEntries {
            state.designRedoStack.removeFirst(
                state.designRedoStack.count - ProjectState.maxDesignUndoEntries
            )
        }

        state.designDocuments.removeValue(forKey: entry.boundDesignID)
        state.htmlDesignDocuments.removeValue(forKey: entry.boundDesignID)

        switch entry.previousKind {
        case .structured:
            if let previous = entry.previous {
                state.designDocuments[previous.id] = previous
                state.manifest.pages[pageIndex].designID = previous.id
                state.manifest.pages[pageIndex].designKind = .structured
            } else {
                state.manifest.pages[pageIndex].designID = nil
                state.manifest.pages[pageIndex].designKind = .none
            }
        case .html:
            if let previousHTML = entry.previousHTML {
                state.htmlDesignDocuments[previousHTML.id] = previousHTML
                state.manifest.pages[pageIndex].designID = previousHTML.id
                state.manifest.pages[pageIndex].designKind = .html
            } else {
                state.manifest.pages[pageIndex].designID = nil
                state.manifest.pages[pageIndex].designKind = .none
            }
        case .none:
            if let previous = entry.previous {
                state.designDocuments[previous.id] = previous
                state.manifest.pages[pageIndex].designID = previous.id
                state.manifest.pages[pageIndex].designKind = .structured
            } else if let previousHTML = entry.previousHTML {
                state.htmlDesignDocuments[previousHTML.id] = previousHTML
                state.manifest.pages[pageIndex].designID = previousHTML.id
                state.manifest.pages[pageIndex].designKind = .html
            } else {
                state.manifest.pages[pageIndex].designID = nil
                state.manifest.pages[pageIndex].designKind = .none
            }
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
        let currentKind = state.manifest.pages[pageIndex].designKind
        let current = currentID.flatMap { state.designDocuments[$0] }
        let currentHTML = currentID.flatMap { state.htmlDesignDocuments[$0] }
        state.designUndoStack.append(
            DesignUndoEntry(
                pageID: entry.pageID,
                previous: current,
                previousHTML: currentHTML,
                previousKind: currentKind,
                boundDesignID: entry.boundDesignID
            )
        )
        if state.designUndoStack.count > ProjectState.maxDesignUndoEntries {
            state.designUndoStack.removeFirst(
                state.designUndoStack.count - ProjectState.maxDesignUndoEntries
            )
        }

        state.designDocuments.removeValue(forKey: entry.boundDesignID)
        state.htmlDesignDocuments.removeValue(forKey: entry.boundDesignID)

        switch entry.kind {
        case .structured:
            if var document = entry.document {
                document.id = entry.boundDesignID
                document.pageID = entry.pageID
                state.designDocuments[entry.boundDesignID] = document
                state.manifest.pages[pageIndex].designID = entry.boundDesignID
                state.manifest.pages[pageIndex].designKind = .structured
            } else {
                state.manifest.pages[pageIndex].designID = nil
                state.manifest.pages[pageIndex].designKind = .none
            }
        case .html:
            if var html = entry.htmlDocument {
                html.id = entry.boundDesignID
                html.pageID = entry.pageID
                state.htmlDesignDocuments[entry.boundDesignID] = html
                state.manifest.pages[pageIndex].designID = entry.boundDesignID
                state.manifest.pages[pageIndex].designKind = .html
            } else {
                state.manifest.pages[pageIndex].designID = nil
                state.manifest.pages[pageIndex].designKind = .none
            }
        case .none:
            if var document = entry.document {
                document.id = entry.boundDesignID
                document.pageID = entry.pageID
                state.designDocuments[entry.boundDesignID] = document
                state.manifest.pages[pageIndex].designID = entry.boundDesignID
                state.manifest.pages[pageIndex].designKind = .structured
            } else if var html = entry.htmlDocument {
                html.id = entry.boundDesignID
                html.pageID = entry.pageID
                state.htmlDesignDocuments[entry.boundDesignID] = html
                state.manifest.pages[pageIndex].designID = entry.boundDesignID
                state.manifest.pages[pageIndex].designKind = .html
            } else {
                state.manifest.pages[pageIndex].designID = nil
                state.manifest.pages[pageIndex].designKind = .none
            }
        }

        state.manifest.pages[pageIndex].updatedAt = now
        state.manifest.updatedAt = now
        state.lastMutationKind = .design
        return .success(dirtyManifest: true)
    }

    public static func resolvedDesignKind(
        recorded: PageDesignKind,
        existingID: UUID?,
        structured: DesignDocument?,
        html: DesignHTMLDocument?
    ) -> PageDesignKind {
        if recorded != .none {
            return recorded
        }
        guard existingID != nil else { return .none }
        if html != nil { return .html }
        if structured != nil { return .structured }
        return .none
    }
}
