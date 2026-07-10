import Foundation
import NotionDIYCore

func runBlockDropChecks() throws {
    checkFlattenRowsExposeParentAndIndex()
    checkSiblingReorderBeforeAndAfter()
    checkIndentBecomesLastChild()
    checkOutdentPromotesAfterParent()
    checkRejectDropOntoSelfOrDescendant()
    checkSamePositionReturnsNil()
    checkSiblingMoveDownPastNextSibling()
    checkMoveBlockViaResolvedTargetUpdatesTreeAndUndo()
    checkHorizontalLevelClamped()
}

func checkFlattenRowsExposeParentAndIndex() {
    let parent = UUID(uuidString: "00000000-0000-0000-0000-000000000601")!
    let child = UUID(uuidString: "00000000-0000-0000-0000-000000000602")!
    let uncle = UUID(uuidString: "00000000-0000-0000-0000-000000000603")!
    let now = Date.distantPast
    let blocks = [
        Block(
            id: parent,
            content: .paragraph(text: .plain("P")),
            children: [
                Block(id: child, content: .paragraph(text: .plain("C")), createdAt: now, updatedAt: now)
            ],
            createdAt: now,
            updatedAt: now
        ),
        Block(id: uncle, content: .paragraph(text: .plain("U")), createdAt: now, updatedAt: now)
    ]
    let rows = BlockDropResolver.flatten(blocks)
    precondition(rows.count == 3)
    precondition(rows[0].blockID == parent && rows[0].parentID == nil && rows[0].indexAmongSiblings == 0)
    precondition(rows[1].blockID == child && rows[1].parentID == parent && rows[1].depth == 1)
    precondition(rows[2].blockID == uncle && rows[2].indexAmongSiblings == 1)
}

func checkSiblingReorderBeforeAndAfter() {
    let a = UUID(uuidString: "00000000-0000-0000-0000-000000000610")!
    let b = UUID(uuidString: "00000000-0000-0000-0000-000000000611")!
    let c = UUID(uuidString: "00000000-0000-0000-0000-000000000612")!
    let now = Date.distantPast
    let blocks = [
        Block(id: a, content: .paragraph(text: .plain("A")), createdAt: now, updatedAt: now),
        Block(id: b, content: .paragraph(text: .plain("B")), createdAt: now, updatedAt: now),
        Block(id: c, content: .paragraph(text: .plain("C")), createdAt: now, updatedAt: now)
    ]
    let rows = BlockDropResolver.flatten(blocks)

    let beforeA = BlockDropResolver.resolve(
        rows: rows,
        draggingBlockID: c,
        hitRowIndex: 0,
        vertical: .upperHalf,
        horizontalLevelDelta: 0
    )
    precondition(beforeA?.newParentID == nil)
    precondition(beforeA?.newPosition == 0)

    let afterC = BlockDropResolver.resolve(
        rows: rows,
        draggingBlockID: a,
        hitRowIndex: 2,
        vertical: .lowerHalf,
        horizontalLevelDelta: 0
    )
    precondition(afterC?.newParentID == nil)
    precondition(afterC?.newPosition == 2)
}

func checkIndentBecomesLastChild() {
    let a = UUID(uuidString: "00000000-0000-0000-0000-000000000620")!
    let b = UUID(uuidString: "00000000-0000-0000-0000-000000000621")!
    let now = Date.distantPast
    let blocks = [
        Block(id: a, content: .paragraph(text: .plain("A")), createdAt: now, updatedAt: now),
        Block(id: b, content: .paragraph(text: .plain("B")), createdAt: now, updatedAt: now)
    ]
    let rows = BlockDropResolver.flatten(blocks)
    let indent = BlockDropResolver.resolve(
        rows: rows,
        draggingBlockID: b,
        hitRowIndex: 0,
        vertical: .lowerHalf,
        horizontalLevelDelta: 1
    )
    precondition(indent?.newParentID == a)
    precondition(indent?.newPosition == 0)
}

func checkOutdentPromotesAfterParent() {
    let parent = UUID(uuidString: "00000000-0000-0000-0000-000000000630")!
    let child = UUID(uuidString: "00000000-0000-0000-0000-000000000631")!
    let uncle = UUID(uuidString: "00000000-0000-0000-0000-000000000632")!
    let now = Date.distantPast
    let blocks = [
        Block(
            id: parent,
            content: .paragraph(text: .plain("P")),
            children: [
                Block(id: child, content: .paragraph(text: .plain("C")), createdAt: now, updatedAt: now)
            ],
            createdAt: now,
            updatedAt: now
        ),
        Block(id: uncle, content: .paragraph(text: .plain("U")), createdAt: now, updatedAt: now)
    ]
    let rows = BlockDropResolver.flatten(blocks)
    let outdent = BlockDropResolver.resolve(
        rows: rows,
        draggingBlockID: child,
        hitRowIndex: 1,
        vertical: .lowerHalf,
        horizontalLevelDelta: -1
    )
    precondition(outdent?.newParentID == nil)
    precondition(outdent?.newPosition == 1)
}

func checkRejectDropOntoSelfOrDescendant() {
    let parent = UUID(uuidString: "00000000-0000-0000-0000-000000000640")!
    let child = UUID(uuidString: "00000000-0000-0000-0000-000000000641")!
    let now = Date.distantPast
    let blocks = [
        Block(
            id: parent,
            content: .paragraph(text: .plain("P")),
            children: [
                Block(id: child, content: .paragraph(text: .plain("C")), createdAt: now, updatedAt: now)
            ],
            createdAt: now,
            updatedAt: now
        )
    ]
    let rows = BlockDropResolver.flatten(blocks)
    let ontoSelf = BlockDropResolver.resolve(
        rows: rows,
        draggingBlockID: parent,
        hitRowIndex: 0,
        vertical: .lowerHalf,
        horizontalLevelDelta: 1
    )
    precondition(ontoSelf == nil)

    let ontoChild = BlockDropResolver.resolve(
        rows: rows,
        draggingBlockID: parent,
        hitRowIndex: 1,
        vertical: .lowerHalf,
        horizontalLevelDelta: 1
    )
    precondition(ontoChild == nil)
}

func checkSiblingMoveDownPastNextSibling() {
    let a = UUID(uuidString: "00000000-0000-0000-0000-000000000655")!
    let b = UUID(uuidString: "00000000-0000-0000-0000-000000000656")!
    let c = UUID(uuidString: "00000000-0000-0000-0000-000000000657")!
    let now = Date.distantPast
    let blocks = [
        Block(id: a, content: .paragraph(text: .plain("A")), createdAt: now, updatedAt: now),
        Block(id: b, content: .paragraph(text: .plain("B")), createdAt: now, updatedAt: now),
        Block(id: c, content: .paragraph(text: .plain("C")), createdAt: now, updatedAt: now)
    ]
    let rows = BlockDropResolver.flatten(blocks)

    let moveBPastC = BlockDropResolver.resolve(
        rows: rows,
        draggingBlockID: b,
        hitRowIndex: 2,
        vertical: .lowerHalf,
        horizontalLevelDelta: 0
    )
    precondition(moveBPastC?.newParentID == nil)
    precondition(moveBPastC?.newPosition == 2)

    let moveAPastB = BlockDropResolver.resolve(
        rows: rows,
        draggingBlockID: a,
        hitRowIndex: 1,
        vertical: .lowerHalf,
        horizontalLevelDelta: 0
    )
    precondition(moveAPastB?.newParentID == nil)
    precondition(moveAPastB?.newPosition == 1)
}

func checkSamePositionReturnsNil() {
    let a = UUID(uuidString: "00000000-0000-0000-0000-000000000650")!
    let b = UUID(uuidString: "00000000-0000-0000-0000-000000000651")!
    let now = Date.distantPast
    let blocks = [
        Block(id: a, content: .paragraph(text: .plain("A")), createdAt: now, updatedAt: now),
        Block(id: b, content: .paragraph(text: .plain("B")), createdAt: now, updatedAt: now)
    ]
    let rows = BlockDropResolver.flatten(blocks)
    let same = BlockDropResolver.resolve(
        rows: rows,
        draggingBlockID: b,
        hitRowIndex: 1,
        vertical: .lowerHalf,
        horizontalLevelDelta: 0
    )
    precondition(same == nil)
}

func checkMoveBlockViaResolvedTargetUpdatesTreeAndUndo() {
    let pageID = UUID(uuidString: "00000000-0000-0000-0000-000000000660")!
    let a = UUID(uuidString: "00000000-0000-0000-0000-000000000661")!
    let b = UUID(uuidString: "00000000-0000-0000-0000-000000000662")!
    let now = Date(timeIntervalSince1970: 1_700_000_600)
    var state = ProjectState.sample(pages: [(pageID, nil, "Home")])
    state.pageDocuments[pageID] = PageDocument(
        pageID: pageID,
        contentVersion: 1,
        blocks: [
            Block(id: a, content: .paragraph(text: .plain("A")), createdAt: now, updatedAt: now),
            Block(id: b, content: .paragraph(text: .plain("B")), createdAt: now, updatedAt: now)
        ]
    )
    let rows = BlockDropResolver.flatten(state.pageDocuments[pageID]!.blocks)
    let target = BlockDropResolver.resolve(
        rows: rows,
        draggingBlockID: b,
        hitRowIndex: 0,
        vertical: .lowerHalf,
        horizontalLevelDelta: 1
    )!
    let versionBefore = state.pageDocuments[pageID]!.contentVersion
    let result = BlockCommands.moveBlock(
        pageID: pageID,
        blockID: b,
        newParentID: target.newParentID,
        newPosition: target.newPosition,
        now: now,
        in: &state
    )
    precondition(result.succeeded)
    precondition(state.pageDocuments[pageID]!.blocks[0].children.map(\.id) == [b])
    precondition(state.pageDocuments[pageID]!.contentVersion == versionBefore + 1)
    let undo = BlockCommands.undoLastBlockChange(pageID: pageID, in: &state)
    precondition(undo.succeeded)
    precondition(state.pageDocuments[pageID]!.blocks.map(\.id) == [a, b])
}

func checkHorizontalLevelClamped() {
    precondition(BlockDropResolver.horizontalLevelDelta(offsetX: 0, indentWidth: 18) == 0)
    precondition(BlockDropResolver.horizontalLevelDelta(offsetX: 20, indentWidth: 18) == 1)
    precondition(BlockDropResolver.horizontalLevelDelta(offsetX: 40, indentWidth: 18) == 1)
    precondition(BlockDropResolver.horizontalLevelDelta(offsetX: -20, indentWidth: 18) == -1)
    precondition(BlockDropResolver.horizontalLevelDelta(offsetX: -40, indentWidth: 18) == -1)
}
