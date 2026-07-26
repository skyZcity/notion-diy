import Foundation

public enum DesignUndoCoalesceKey: Equatable, Sendable {
    case fill(nodeID: UUID)
    case text(nodeID: UUID)
    case geometry(nodeID: UUID)
    case style(nodeID: UUID)
    case typography(nodeID: UUID)
    case cornerRadius(nodeID: UUID)
    case interaction(nodeID: UUID)
}

public struct DesignUndoCoalesceState: Equatable, Sendable {
    public var lastKey: DesignUndoCoalesceKey?
    public var lastPushAt: Date?

    public init(lastKey: DesignUndoCoalesceKey? = nil, lastPushAt: Date? = nil) {
        self.lastKey = lastKey
        self.lastPushAt = lastPushAt
    }

    public mutating func clear() {
        lastKey = nil
        lastPushAt = nil
    }
}

public enum DesignLocalEditor {
    public static let coalesceWindow: TimeInterval = 0.4

    public static func shouldCoalesce(
        key: DesignUndoCoalesceKey?,
        lastKey: DesignUndoCoalesceKey?,
        lastPushAt: Date?,
        now: Date,
        stackIsEmpty: Bool
    ) -> Bool {
        guard let key, let lastKey, let lastPushAt, !stackIsEmpty else { return false }
        guard key == lastKey else { return false }
        return now.timeIntervalSince(lastPushAt) < coalesceWindow
    }

    public static func updateNode(
        designID: UUID,
        pageID: UUID,
        nodeID: UUID,
        coalesceKey: DesignUndoCoalesceKey?,
        coalesce: inout DesignUndoCoalesceState,
        now: Date = Date(),
        library: [DesignComponent] = [],
        in state: inout ProjectState,
        mutate: (inout DesignNode) -> Void
    ) -> CommandResult {
        guard let document = state.designDocuments[designID] else {
            return .failure(.targetNotFound)
        }

        var next = document
        guard DesignDocument.replaceNode(id: nodeID, in: &next.root, mutate: mutate) else {
            return .failure(.targetNotFound)
        }
        next.schemaVersion = DesignDocument.currentSchemaVersion
        switch next.validate(library: library) {
        case .success:
            break
        case .failure:
            return .failure(.emptyTitle)
        }

        let coalesceHit = shouldCoalesce(
            key: coalesceKey,
            lastKey: coalesce.lastKey,
            lastPushAt: coalesce.lastPushAt,
            now: now,
            stackIsEmpty: state.designUndoStack.isEmpty
        )
        if !coalesceHit {
            state.designRedoStack = []
            state.designUndoStack.append(
                DesignUndoEntry(
                    pageID: pageID,
                    previous: document,
                    previousKind: .structured,
                    boundDesignID: designID
                )
            )
            if state.designUndoStack.count > ProjectState.maxDesignUndoEntries {
                state.designUndoStack.removeFirst(
                    state.designUndoStack.count - ProjectState.maxDesignUndoEntries
                )
            }
            if let coalesceKey {
                coalesce.lastKey = coalesceKey
                coalesce.lastPushAt = now
            } else {
                coalesce.clear()
            }
        }

        state.designDocuments[designID] = next
        state.lastMutationKind = .design
        return .success(dirtyManifest: false)
    }

    public static func replaceDocument(
        designID: UUID,
        pageID: UUID,
        coalesce: inout DesignUndoCoalesceState,
        now: Date = Date(),
        library: [DesignComponent] = [],
        in state: inout ProjectState,
        mutate: (inout DesignDocument) -> Bool
    ) -> CommandResult {
        guard let document = state.designDocuments[designID] else {
            return .failure(.targetNotFound)
        }
        var next = document
        guard mutate(&next) else {
            return .failure(.emptyTitle)
        }
        next.schemaVersion = DesignDocument.currentSchemaVersion
        switch next.validate(library: library) {
        case .success:
            break
        case .failure:
            return .failure(.emptyTitle)
        }

        state.designRedoStack = []
        state.designUndoStack.append(
            DesignUndoEntry(
                pageID: pageID,
                previous: document,
                previousKind: .structured,
                boundDesignID: designID
            )
        )
        if state.designUndoStack.count > ProjectState.maxDesignUndoEntries {
            state.designUndoStack.removeFirst(
                state.designUndoStack.count - ProjectState.maxDesignUndoEntries
            )
        }
        coalesce.clear()
        state.designDocuments[designID] = next
        state.lastMutationKind = .design
        return .success(dirtyManifest: false)
    }
}
