import Foundation

public enum BlockDropVerticalSlot: Equatable, Sendable {
    case upperHalf
    case lowerHalf
}

public struct BlockDropRow: Equatable, Sendable {
    public var blockID: UUID
    public var depth: Int
    public var parentID: UUID?
    public var indexAmongSiblings: Int
    public var childCount: Int

    public init(
        blockID: UUID,
        depth: Int,
        parentID: UUID?,
        indexAmongSiblings: Int,
        childCount: Int
    ) {
        self.blockID = blockID
        self.depth = depth
        self.parentID = parentID
        self.indexAmongSiblings = indexAmongSiblings
        self.childCount = childCount
    }
}

public struct BlockDropProposal: Equatable, Sendable {
    public var newParentID: UUID?
    public var newPosition: Int
    public var indicatorRowID: UUID
    public var indicatorSlot: BlockDropVerticalSlot
    public var indentDepth: Int

    public init(
        newParentID: UUID?,
        newPosition: Int,
        indicatorRowID: UUID,
        indicatorSlot: BlockDropVerticalSlot,
        indentDepth: Int
    ) {
        self.newParentID = newParentID
        self.newPosition = newPosition
        self.indicatorRowID = indicatorRowID
        self.indicatorSlot = indicatorSlot
        self.indentDepth = indentDepth
    }
}

public enum BlockDropResolver {
    public static let indentWidthPoints: Double = 18

    public static func flatten(_ blocks: [Block], parentID: UUID? = nil, depth: Int = 0) -> [BlockDropRow] {
        var rows: [BlockDropRow] = []
        for (index, block) in blocks.enumerated() {
            rows.append(
                BlockDropRow(
                    blockID: block.id,
                    depth: depth,
                    parentID: parentID,
                    indexAmongSiblings: index,
                    childCount: block.children.count
                )
            )
            rows.append(contentsOf: flatten(block.children, parentID: block.id, depth: depth + 1))
        }
        return rows
    }

    public static func horizontalLevelDelta(offsetX: Double, indentWidth: Double = indentWidthPoints) -> Int {
        let raw = Int((offsetX / indentWidth).rounded())
        return min(1, max(-1, raw))
    }

    public static func resolve(
        rows: [BlockDropRow],
        draggingBlockID: UUID,
        hitRowIndex: Int,
        vertical: BlockDropVerticalSlot,
        horizontalLevelDelta: Int
    ) -> BlockDropProposal? {
        guard rows.indices.contains(hitRowIndex),
              let dragRow = rows.first(where: { $0.blockID == draggingBlockID })
        else {
            return nil
        }

        let hit = rows[hitRowIndex]
        let level = min(1, max(-1, horizontalLevelDelta))

        let candidate: (parentID: UUID?, position: Int, indicatorDepth: Int)?
        switch level {
        case 1:
            guard !isSelfOrDescendant(hit.blockID, of: draggingBlockID, in: rows) else {
                return nil
            }
            var childCount = hit.childCount
            if dragRow.parentID == hit.blockID {
                childCount -= 1
            }
            candidate = (hit.blockID, childCount, hit.depth + 1)
        case -1:
            if hit.parentID == nil {
                candidate = siblingCandidate(
                    hit: hit,
                    vertical: vertical,
                    dragRow: dragRow,
                    rows: rows
                )
            } else if let parentRow = rows.first(where: { $0.blockID == hit.parentID }) {
                let rawPosition = parentRow.indexAmongSiblings + 1
                let adjusted = adjustPositionAfterRemoval(
                    newParentID: parentRow.parentID,
                    rawPosition: rawPosition,
                    dragRow: dragRow
                )
                candidate = (parentRow.parentID, adjusted, parentRow.depth)
            } else {
                return nil
            }
        default:
            candidate = siblingCandidate(
                hit: hit,
                vertical: vertical,
                dragRow: dragRow,
                rows: rows
            )
        }

        guard let candidate else { return nil }

        if let parentID = candidate.parentID,
           isSelfOrDescendant(parentID, of: draggingBlockID, in: rows) {
            return nil
        }

        if candidate.parentID == dragRow.parentID,
           candidate.position == dragRow.indexAmongSiblings {
            return nil
        }

        if candidate.parentID == dragRow.parentID,
           candidate.position == dragRow.indexAmongSiblings + 1 {
            return nil
        }

        return BlockDropProposal(
            newParentID: candidate.parentID,
            newPosition: candidate.position,
            indicatorRowID: hit.blockID,
            indicatorSlot: vertical,
            indentDepth: candidate.indicatorDepth
        )
    }

    private static func siblingCandidate(
        hit: BlockDropRow,
        vertical: BlockDropVerticalSlot,
        dragRow: BlockDropRow,
        rows: [BlockDropRow]
    ) -> (parentID: UUID?, position: Int, indicatorDepth: Int)? {
        let rawPosition = vertical == .upperHalf
            ? hit.indexAmongSiblings
            : hit.indexAmongSiblings + 1
        let adjusted = adjustPositionAfterRemoval(
            newParentID: hit.parentID,
            rawPosition: rawPosition,
            dragRow: dragRow
        )
        return (hit.parentID, adjusted, hit.depth)
    }

    private static func adjustPositionAfterRemoval(
        newParentID: UUID?,
        rawPosition: Int,
        dragRow: BlockDropRow
    ) -> Int {
        if dragRow.parentID == newParentID, dragRow.indexAmongSiblings < rawPosition {
            return rawPosition - 1
        }
        return rawPosition
    }

    private static func isSelfOrDescendant(
        _ candidateID: UUID,
        of ancestorID: UUID,
        in rows: [BlockDropRow]
    ) -> Bool {
        if candidateID == ancestorID { return true }
        var currentParent = rows.first(where: { $0.blockID == candidateID })?.parentID
        while let parentID = currentParent {
            if parentID == ancestorID { return true }
            currentParent = rows.first(where: { $0.blockID == parentID })?.parentID
        }
        return false
    }
}
