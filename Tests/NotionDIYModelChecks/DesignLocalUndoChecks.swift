import Foundation
import NotionDIYCore

func runDesignLocalUndoChecks() throws {
    try checkDesignLocalUndoShouldCoalesceWindow()
    try checkDesignLocalUndoCoalescesInspectorEdits()
    try checkDesignLocalUndoSeparateWhenWindowElapsed()
    try checkDesignLocalUndoNilKeyNeverCoalesces()
    try checkDesignLocalUndoRestoresPreviousDocument()
}

func checkDesignLocalUndoShouldCoalesceWindow() throws {
    let nodeID = UUID()
    let key = DesignUndoCoalesceKey.fill(nodeID: nodeID)
    let t0 = Date(timeIntervalSince1970: 1000)
    try check(
        DesignLocalEditor.shouldCoalesce(
            key: key,
            lastKey: key,
            lastPushAt: t0,
            now: t0.addingTimeInterval(0.3),
            stackIsEmpty: false
        ),
        "same key within 0.4s should coalesce"
    )
    try check(
        !DesignLocalEditor.shouldCoalesce(
            key: key,
            lastKey: key,
            lastPushAt: t0,
            now: t0.addingTimeInterval(0.5),
            stackIsEmpty: false
        ),
        "same key after 0.4s should not coalesce"
    )
    try check(
        !DesignLocalEditor.shouldCoalesce(
            key: nil,
            lastKey: key,
            lastPushAt: t0,
            now: t0.addingTimeInterval(0.1),
            stackIsEmpty: false
        ),
        "nil key should never coalesce"
    )
}

func checkDesignLocalUndoCoalescesInspectorEdits() throws {
    var (state, pageID, designID, titleNodeID) = localUndoFixture()
    var coalesce = DesignUndoCoalesceState()
    let key = DesignUndoCoalesceKey.fill(nodeID: titleNodeID)
    let t0 = Date(timeIntervalSince1970: 2000)

    let first = DesignLocalEditor.updateNode(
        designID: designID,
        pageID: pageID,
        nodeID: titleNodeID,
        coalesceKey: key,
        coalesce: &coalesce,
        now: t0,
        in: &state
    ) { node in
        node.fill = "#111111"
    }
    try check(first.succeeded, "first fill edit should succeed")
    try check(state.designUndoStack.count == 1, "first fill edit should push one undo entry")

    let second = DesignLocalEditor.updateNode(
        designID: designID,
        pageID: pageID,
        nodeID: titleNodeID,
        coalesceKey: key,
        coalesce: &coalesce,
        now: t0.addingTimeInterval(0.2),
        in: &state
    ) { node in
        node.fill = "#222222"
    }
    try check(second.succeeded, "coalesced fill edit should succeed")
    try check(state.designUndoStack.count == 1, "same key within window should not push again")
    try check(
        state.designDocuments[designID]?.node(id: titleNodeID)?.fill == "#222222",
        "document should keep latest coalesced fill"
    )
}

func checkDesignLocalUndoSeparateWhenWindowElapsed() throws {
    var (state, pageID, designID, titleNodeID) = localUndoFixture()
    var coalesce = DesignUndoCoalesceState()
    let key = DesignUndoCoalesceKey.fill(nodeID: titleNodeID)
    let t0 = Date(timeIntervalSince1970: 3000)

    let first = DesignLocalEditor.updateNode(
        designID: designID,
        pageID: pageID,
        nodeID: titleNodeID,
        coalesceKey: key,
        coalesce: &coalesce,
        now: t0,
        in: &state
    ) { node in
        node.fill = "#333333"
    }
    try check(first.succeeded, "first timed fill edit should succeed")

    let second = DesignLocalEditor.updateNode(
        designID: designID,
        pageID: pageID,
        nodeID: titleNodeID,
        coalesceKey: key,
        coalesce: &coalesce,
        now: t0.addingTimeInterval(0.5),
        in: &state
    ) { node in
        node.fill = "#444444"
    }
    try check(second.succeeded, "second timed fill edit should succeed")
    try check(state.designUndoStack.count == 2, "same key after window should push second entry")
}

func checkDesignLocalUndoNilKeyNeverCoalesces() throws {
    var (state, pageID, designID, titleNodeID) = localUndoFixture()
    var coalesce = DesignUndoCoalesceState()
    let t0 = Date(timeIntervalSince1970: 4000)

    let first = DesignLocalEditor.updateNode(
        designID: designID,
        pageID: pageID,
        nodeID: titleNodeID,
        coalesceKey: nil,
        coalesce: &coalesce,
        now: t0,
        in: &state
    ) { node in
        node.fill = "#555555"
    }
    try check(first.succeeded, "first nil-key edit should succeed")

    let second = DesignLocalEditor.updateNode(
        designID: designID,
        pageID: pageID,
        nodeID: titleNodeID,
        coalesceKey: nil,
        coalesce: &coalesce,
        now: t0.addingTimeInterval(0.1),
        in: &state
    ) { node in
        node.fill = "#666666"
    }
    try check(second.succeeded, "second nil-key edit should succeed")
    try check(state.designUndoStack.count == 2, "nil key edits should never coalesce")
}

func checkDesignLocalUndoRestoresPreviousDocument() throws {
    var (state, pageID, designID, titleNodeID) = localUndoFixture()
    var coalesce = DesignUndoCoalesceState()
    let originalFill = state.designDocuments[designID]?.node(id: titleNodeID)?.fill
    let key = DesignUndoCoalesceKey.fill(nodeID: titleNodeID)

    let edit = DesignLocalEditor.updateNode(
        designID: designID,
        pageID: pageID,
        nodeID: titleNodeID,
        coalesceKey: key,
        coalesce: &coalesce,
        now: Date(timeIntervalSince1970: 5000),
        in: &state
    ) { node in
        node.fill = "#ABCDEF"
    }
    try check(edit.succeeded, "fill edit before undo should succeed")
    try check(
        state.designDocuments[designID]?.node(id: titleNodeID)?.fill == "#ABCDEF",
        "fill should update before undo"
    )

    let undo = DesignChangeSetApplier.undoLast(in: &state, now: Date(timeIntervalSince1970: 5001))
    try check(undo.succeeded, "undoLast should succeed after local edit")
    try check(
        state.designDocuments[designID]?.node(id: titleNodeID)?.fill == originalFill,
        "undoLast should restore previous fill"
    )
}

private func localUndoFixture() -> (ProjectState, UUID, UUID, UUID) {
    let pageID = fixedUUID("00000000-0000-0000-0000-00000000d401")
    var state = ProjectState.sample(pages: [(pageID, nil, "Local Undo Page")])
    let document = DesignDocument.sample(pageID: pageID, name: "Local Undo")
    let designID = document.id
    guard let titleNodeID = document.root.children.first(where: { $0.name == "Title" })?.id else {
        preconditionFailure("DesignDocument.sample must include a Title child")
    }
    state.designDocuments[designID] = document
    state.manifest.pages[0].designID = designID
    return (state, pageID, designID, titleNodeID)
}
