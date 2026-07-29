import Foundation

/// Tree mutations for design canvas editing (group / ungroup / delete).
public enum DesignTreeEditing {
    public enum EditError: Swift.Error, Equatable, Sendable {
        case rootNotRemovable
        case nodesNotFound
        case notSameParent
        case needAtLeastTwoNodes
        case notAGroupFrame
        case cannotUngroupRoot
    }

    public static func removeNodes(ids: Set<UUID>, from document: inout DesignDocument) -> Result<Void, EditError> {
        guard !ids.contains(document.root.id) else {
            return .failure(EditError.rootNotRemovable)
        }
        var removed = 0
        removed += removeNodes(ids: ids, from: &document.root)
        guard removed > 0 else {
            return .failure(EditError.nodesNotFound)
        }
        document.schemaVersion = DesignDocument.currentSchemaVersion
        return .success(())
    }

    @discardableResult
    private static func removeNodes(ids: Set<UUID>, from node: inout DesignNode) -> Int {
        let before = node.children.count
        node.children.removeAll { ids.contains($0.id) }
        var removed = before - node.children.count
        for index in node.children.indices {
            removed += removeNodes(ids: ids, from: &node.children[index])
        }
        return removed
    }

    public static func groupNodes(ids: Set<UUID>, in document: inout DesignDocument) -> Result<UUID, EditError> {
        guard ids.count >= 2 else {
            return .failure(EditError.needAtLeastTwoNodes)
        }
        guard !ids.contains(document.root.id) else {
            return .failure(EditError.rootNotRemovable)
        }

        guard let parentRef = commonParent(of: ids, in: document.root) else {
            return .failure(EditError.notSameParent)
        }

        var parent = parentRef.node
        let selected = parent.children.filter { ids.contains($0.id) }
        guard selected.count == ids.count else {
            return .failure(EditError.nodesNotFound)
        }

        let minX = selected.map(\.x).min() ?? 0
        let minY = selected.map(\.y).min() ?? 0
        let maxX = selected.map { $0.x + $0.width }.max() ?? minX
        let maxY = selected.map { $0.y + $0.height }.max() ?? minY

        let groupID = UUID()
        let groupedChildren = selected.map { child -> DesignNode in
            var copy = child
            copy.x -= minX
            copy.y -= minY
            return copy
        }

        let group = DesignNode(
            id: groupID,
            type: .frame,
            name: "Group",
            x: minX,
            y: minY,
            width: max(1, maxX - minX),
            height: max(1, maxY - minY),
            children: groupedChildren
        )

        var inserted = false
        var nextChildren: [DesignNode] = []
        for child in parent.children {
            if ids.contains(child.id) {
                if !inserted {
                    nextChildren.append(group)
                    inserted = true
                }
                continue
            }
            nextChildren.append(child)
        }
        parent.children = nextChildren

        if parentRef.parentID == nil {
            document.root = parent
        } else if let parentID = parentRef.parentID {
            guard DesignDocument.replaceNode(id: parentID, in: &document.root, mutate: { $0 = parent }) else {
                return .failure(EditError.nodesNotFound)
            }
        }
        document.schemaVersion = DesignDocument.currentSchemaVersion
        return .success(groupID)
    }

    public static func ungroupFrame(id: UUID, in document: inout DesignDocument) -> Result<Void, EditError> {
        guard id != document.root.id else {
            return .failure(EditError.cannotUngroupRoot)
        }
        guard let frame = DesignDocument.findNode(id: id, in: document.root),
              frame.type == .frame
        else {
            return .failure(EditError.notAGroupFrame)
        }
        guard let parentInfo = parentOf(id: id, in: document.root) else {
            return .failure(EditError.nodesNotFound)
        }

        var parent = parentInfo.node
        guard let index = parent.children.firstIndex(where: { $0.id == id }) else {
            return .failure(EditError.nodesNotFound)
        }

        let lifted = frame.children.map { child -> DesignNode in
            var copy = child
            copy.x += frame.x
            copy.y += frame.y
            return copy
        }
        parent.children.replaceSubrange(index ... index, with: lifted)

        if parentInfo.parentID == nil {
            document.root = parent
        } else if let parentID = parentInfo.parentID {
            guard DesignDocument.replaceNode(id: parentID, in: &document.root, mutate: { $0 = parent }) else {
                return .failure(EditError.nodesNotFound)
            }
        }
        document.schemaVersion = DesignDocument.currentSchemaVersion
        return .success(())
    }

    private struct ParentRef {
        var parentID: UUID?
        var node: DesignNode
    }

    private static func parentOf(id: UUID, in root: DesignNode) -> ParentRef? {
        if root.children.contains(where: { $0.id == id }) {
            return ParentRef(parentID: nil, node: root)
        }
        return parentOf(id: id, under: root, parentID: root.id)
    }

    private static func parentOf(id: UUID, under node: DesignNode, parentID: UUID) -> ParentRef? {
        if node.children.contains(where: { $0.id == id }) {
            return ParentRef(parentID: parentID, node: node)
        }
        for child in node.children {
            if let found = parentOf(id: id, under: child, parentID: child.id) {
                return found
            }
        }
        return nil
    }

    private static func commonParent(of ids: Set<UUID>, in root: DesignNode) -> ParentRef? {
        var parent: ParentRef?
        for id in ids {
            guard let found = parentOf(id: id, in: root) else {
                return nil
            }
            if let existing = parent {
                let sameParent: Bool
                if existing.parentID == nil && found.parentID == nil {
                    sameParent = true
                } else if let a = existing.parentID, let b = found.parentID {
                    sameParent = a == b
                } else {
                    sameParent = false
                }
                guard sameParent else { return nil }
            } else {
                parent = found
            }
        }
        return parent
    }
}
