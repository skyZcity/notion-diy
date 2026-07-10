import AppKit
import SwiftUI

struct BlockDragPayload: Equatable {
    var blockID: UUID
}

/// Six-dot grip for initiating block drag without stealing text focus.
struct BlockDragHandle: View {
    let blockID: UUID
    @ObservedObject var controller: BlockEditorController

    private var isHighlighted: Bool {
        controller.focusedBlockID == blockID || controller.draggingBlockID == blockID
    }

    var body: some View {
        Image(systemName: "circle.grid.2x1.fill")
            .font(.system(size: 9, weight: .bold))
            .foregroundStyle(.secondary)
            .frame(width: 16, height: 24)
            .contentShape(Rectangle())
            .opacity(isHighlighted ? 1 : 0.45)
            .onDrag {
                controller.beginDrag(blockID: blockID)
                return NSItemProvider(object: blockID.uuidString as NSString)
            }
            .accessibilityLabel(L10n.tr("editor.dragHandle"))
            .padding(.top, 4)
    }
}
