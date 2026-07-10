import NotionDIYCore
import SwiftUI
import UniformTypeIdentifiers

struct BlockEditorDropDelegate: DropDelegate {
    let rows: [FlattenedEditorBlock]
    let documentBlocks: [Block]
    let controller: BlockEditorController

    func validateDrop(info: DropInfo) -> Bool {
        info.hasItemsConforming(to: [.text, .plainText, .utf8PlainText])
            || controller.draggingBlockID != nil
    }

    func dropEntered(info: DropInfo) {
        controller.cancelPendingDragAbandon()
        ensureDragging(from: info)
        updateProposal(info: info)
    }

    func dropUpdated(info: DropInfo) -> DropProposal {
        controller.cancelPendingDragAbandon()
        ensureDragging(from: info)
        updateProposal(info: info)
        return DropProposal(operation: controller.dropProposal == nil ? .cancel : .move)
    }

    func dropExited(info: DropInfo) {
        controller.updateDropProposal(nil)
        controller.scheduleDragCancelIfAbandoned()
    }

    func performDrop(info: DropInfo) -> Bool {
        controller.cancelPendingDragAbandon()
        ensureDragging(from: info)
        updateProposal(info: info)
        return controller.completeDrag()
    }

    private func ensureDragging(from info: DropInfo) {
        guard controller.draggingBlockID == nil else { return }
        // Rely on beginDrag from handle; if nil, leave nil and updateProposal will clear.
    }

    private func updateProposal(info: DropInfo) {
        guard let dragID = controller.draggingBlockID, !rows.isEmpty else {
            controller.updateDropProposal(nil)
            return
        }

        let point = info.location
        guard let hit = hitTest(point: point) else {
            controller.updateDropProposal(nil)
            return
        }

        let dropRows = BlockDropResolver.flatten(documentBlocks)
        guard let hitRowIndex = dropRows.firstIndex(where: { $0.blockID == hit.blockID }) else {
            controller.updateDropProposal(nil)
            return
        }

        let vertical: BlockDropVerticalSlot = hit.relativeY < 0.5 ? .upperHalf : .lowerHalf
        let contentOriginX = (controller.rowFrames[hit.blockID]?.minX ?? 0) + 16
        let delta = BlockDropResolver.horizontalLevelDelta(offsetX: Double(point.x - contentOriginX))

        let proposal = BlockDropResolver.resolve(
            rows: dropRows,
            draggingBlockID: dragID,
            hitRowIndex: hitRowIndex,
            vertical: vertical,
            horizontalLevelDelta: delta
        )
        controller.updateDropProposal(proposal)
    }

    private struct Hit {
        var blockID: UUID
        var depth: Int
        var relativeY: CGFloat
    }

    private func hitTest(point: CGPoint) -> Hit? {
        let rowFrames = controller.rowFrames
        if !rowFrames.isEmpty {
            for row in rows {
                guard let frame = rowFrames[row.block.id], frame.contains(point) else { continue }
                let relativeY = (point.y - frame.minY) / max(frame.height, 1)
                return Hit(blockID: row.block.id, depth: row.depth, relativeY: relativeY)
            }
            var best: (row: FlattenedEditorBlock, dist: CGFloat, relativeY: CGFloat)?
            for row in rows {
                guard let frame = rowFrames[row.block.id] else { continue }
                let mid = frame.midY
                let dist = abs(point.y - mid)
                let relativeY: CGFloat = point.y < mid ? 0.25 : 0.75
                if best == nil || dist < best!.dist {
                    best = (row, dist, relativeY)
                }
            }
            if let best {
                return Hit(blockID: best.row.block.id, depth: best.row.depth, relativeY: best.relativeY)
            }
            return nil
        }

        let approx: CGFloat = 40
        let index = min(rows.count - 1, max(0, Int(point.y / approx)))
        let row = rows[index]
        let relativeY = (point.y - CGFloat(index) * approx) / approx
        return Hit(blockID: row.block.id, depth: row.depth, relativeY: relativeY)
    }
}
