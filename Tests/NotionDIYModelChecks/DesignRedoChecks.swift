import Foundation
import NotionDIYCore

func runDesignRedoChecks() throws {
    try checkDesignRedoRestoresAfterUndo()
    try checkDesignRedoTwoSteps()
    try checkDesignRedoClearedOnNewEdit()
    try checkDesignRedoAfterChangeSet()
    try checkDesignLocalEditClearsRedoOnPush()
}

func checkDesignRedoRestoresAfterUndo() throws {
    var (state, pageID, designID, titleNodeID) = redoFixture()
    var coalesce = DesignUndoCoalesceState()
    let originalFill = state.designDocuments[designID]?.node(id: titleNodeID)?.fill
    let key = DesignUndoCoalesceKey.fill(nodeID: titleNodeID)

    let edit = DesignLocalEditor.updateNode(
        designID: designID,
        pageID: pageID,
        nodeID: titleNodeID,
        coalesceKey: key,
        coalesce: &coalesce,
        now: Date(timeIntervalSince1970: 8000),
        in: &state
    ) { node in
        node.fill = "#REDO01"
    }
    try check(edit.succeeded, "fill edit before undo/redo should succeed")

    let undo = DesignChangeSetApplier.undoLast(in: &state, now: Date(timeIntervalSince1970: 8001))
    try check(undo.succeeded, "undoLast should succeed after local edit")
    try check(
        state.designDocuments[designID]?.node(id: titleNodeID)?.fill == originalFill,
        "undoLast should restore previous fill"
    )
    try check(state.designRedoStack.count == 1, "undo should push one redo entry")

    let redo = DesignChangeSetApplier.redoLast(in: &state, now: Date(timeIntervalSince1970: 8002))
    try check(redo.succeeded, "redoLast should succeed after undo")
    try check(
        state.designDocuments[designID]?.node(id: titleNodeID)?.fill == "#REDO01",
        "redoLast should restore edited fill"
    )
    try check(!state.designUndoStack.isEmpty, "redo should leave undo stack non-empty")
    try check(state.designRedoStack.isEmpty, "redo should consume the redo entry")
    try check(state.lastMutationKind == .design, "redo should mark lastMutationKind design")
}

func checkDesignRedoTwoSteps() throws {
    var (state, pageID, designID, titleNodeID) = redoFixture()
    var coalesce = DesignUndoCoalesceState()
    let originalFill = state.designDocuments[designID]?.node(id: titleNodeID)?.fill
    let key = DesignUndoCoalesceKey.fill(nodeID: titleNodeID)
    let t0 = Date(timeIntervalSince1970: 8100)

    let first = DesignLocalEditor.updateNode(
        designID: designID,
        pageID: pageID,
        nodeID: titleNodeID,
        coalesceKey: key,
        coalesce: &coalesce,
        now: t0,
        in: &state
    ) { node in
        node.fill = "#STEP1A"
    }
    try check(first.succeeded, "first step fill should succeed")

    let second = DesignLocalEditor.updateNode(
        designID: designID,
        pageID: pageID,
        nodeID: titleNodeID,
        coalesceKey: key,
        coalesce: &coalesce,
        now: t0.addingTimeInterval(0.5),
        in: &state
    ) { node in
        node.fill = "#STEP2B"
    }
    try check(second.succeeded, "second step fill should succeed")
    try check(state.designUndoStack.count == 2, "two timed edits should push two undo entries")

    let undo2 = DesignChangeSetApplier.undoLast(in: &state, now: t0.addingTimeInterval(0.6))
    try check(undo2.succeeded, "first undo should succeed")
    try check(
        state.designDocuments[designID]?.node(id: titleNodeID)?.fill == "#STEP1A",
        "first undo should restore step-1 fill"
    )

    let undo1 = DesignChangeSetApplier.undoLast(in: &state, now: t0.addingTimeInterval(0.7))
    try check(undo1.succeeded, "second undo should succeed")
    try check(
        state.designDocuments[designID]?.node(id: titleNodeID)?.fill == originalFill,
        "second undo should restore original fill"
    )
    try check(state.designRedoStack.count == 2, "two undos should leave two redo entries")

    let redo1 = DesignChangeSetApplier.redoLast(in: &state, now: t0.addingTimeInterval(0.8))
    try check(redo1.succeeded, "first redo should succeed")
    try check(
        state.designDocuments[designID]?.node(id: titleNodeID)?.fill == "#STEP1A",
        "first redo should restore step-1 fill"
    )

    let redo2 = DesignChangeSetApplier.redoLast(in: &state, now: t0.addingTimeInterval(0.9))
    try check(redo2.succeeded, "second redo should succeed")
    try check(
        state.designDocuments[designID]?.node(id: titleNodeID)?.fill == "#STEP2B",
        "second redo should restore step-2 fill"
    )
    try check(state.designRedoStack.isEmpty, "both redo entries should be consumed")
}

func checkDesignRedoClearedOnNewEdit() throws {
    var (state, pageID, designID, titleNodeID) = redoFixture()
    var coalesce = DesignUndoCoalesceState()
    let key = DesignUndoCoalesceKey.fill(nodeID: titleNodeID)
    let t0 = Date(timeIntervalSince1970: 8200)

    let first = DesignLocalEditor.updateNode(
        designID: designID,
        pageID: pageID,
        nodeID: titleNodeID,
        coalesceKey: key,
        coalesce: &coalesce,
        now: t0,
        in: &state
    ) { node in
        node.fill = "#CLEAR1"
    }
    try check(first.succeeded, "initial fill before clear-redo check should succeed")

    let undo = DesignChangeSetApplier.undoLast(in: &state, now: t0.addingTimeInterval(0.1))
    try check(undo.succeeded, "undo before new edit should succeed")
    try check(state.designRedoStack.count == 1, "undo should leave one redo entry")

    let again = DesignLocalEditor.updateNode(
        designID: designID,
        pageID: pageID,
        nodeID: titleNodeID,
        coalesceKey: key,
        coalesce: &coalesce,
        now: t0.addingTimeInterval(0.2),
        in: &state
    ) { node in
        node.fill = "#CLEAR2"
    }
    try check(again.succeeded, "new fill after undo should succeed")
    try check(state.designRedoStack.isEmpty, "new edit that appends undo should clear redo")

    let redo = DesignChangeSetApplier.redoLast(in: &state, now: t0.addingTimeInterval(0.3))
    try check(!redo.succeeded, "redo after cleared stack should fail")
}

func checkDesignRedoAfterChangeSet() throws {
    var (state, pageID, designID, _) = redoFixture()
    guard var replacement = state.designDocuments[designID] else {
        preconditionFailure("fixture design must exist before ChangeSet apply")
    }
    replacement.name = "Redo ChangeSet Replacement"

    let apply = DesignChangeSetApplier.apply(
        DesignChangeSet(pageID: pageID, document: replacement),
        in: &state,
        now: Date(timeIntervalSince1970: 8300)
    )
    try check(apply.succeeded, "ChangeSet apply before undo/redo should succeed")
    try check(state.designDocuments[designID]?.name == "Redo ChangeSet Replacement", "apply should rewrite name")

    let undo = DesignChangeSetApplier.undoLast(in: &state, now: Date(timeIntervalSince1970: 8301))
    try check(undo.succeeded, "undo after ChangeSet should succeed")
    try check(state.designDocuments[designID]?.name == "Local Redo", "undo should restore bound document name")
    try check(state.designRedoStack.count == 1, "undo after ChangeSet should push redo")

    let redo = DesignChangeSetApplier.redoLast(in: &state, now: Date(timeIntervalSince1970: 8302))
    try check(redo.succeeded, "redo after ChangeSet undo should succeed")
    try check(
        state.manifest.pages.first(where: { $0.id == pageID })?.designID == designID,
        "redo should keep page bound to design"
    )
    try check(
        state.designDocuments[designID]?.name == "Redo ChangeSet Replacement",
        "redo should restore ChangeSet document"
    )
    try check(state.designRedoStack.isEmpty, "redo should consume ChangeSet redo entry")
}

func checkDesignLocalEditClearsRedoOnPush() throws {
    var (state, pageID, designID, titleNodeID) = redoFixture()
    var coalesce = DesignUndoCoalesceState()
    let key = DesignUndoCoalesceKey.fill(nodeID: titleNodeID)
    let t0 = Date(timeIntervalSince1970: 8400)

    let first = DesignLocalEditor.updateNode(
        designID: designID,
        pageID: pageID,
        nodeID: titleNodeID,
        coalesceKey: key,
        coalesce: &coalesce,
        now: t0,
        in: &state
    ) { node in
        node.fill = "#PUSH1"
    }
    try check(first.succeeded, "first fill before coalesce/clear check should succeed")

    let second = DesignLocalEditor.updateNode(
        designID: designID,
        pageID: pageID,
        nodeID: titleNodeID,
        coalesceKey: key,
        coalesce: &coalesce,
        now: t0.addingTimeInterval(0.5),
        in: &state
    ) { node in
        node.fill = "#PUSH2"
    }
    try check(second.succeeded, "second timed fill should succeed")
    try check(state.designUndoStack.count == 2, "two timed fills should push two undo entries")

    let undo = DesignChangeSetApplier.undoLast(in: &state, now: t0.addingTimeInterval(0.6))
    try check(undo.succeeded, "undo before coalesce check should succeed")
    try check(state.designUndoStack.count == 1, "one undo entry must remain so coalesce can hit")
    try check(state.designRedoStack.count == 1, "undo should leave redo for coalesce check")

    // Seed coalesce so a same-key hit within the window does not append undo.
    coalesce.lastKey = key
    coalesce.lastPushAt = t0.addingTimeInterval(0.65)

    let coalesced = DesignLocalEditor.updateNode(
        designID: designID,
        pageID: pageID,
        nodeID: titleNodeID,
        coalesceKey: key,
        coalesce: &coalesce,
        now: t0.addingTimeInterval(0.7),
        in: &state
    ) { node in
        node.fill = "#PUSHCO"
    }
    try check(coalesced.succeeded, "coalesced fill should succeed")
    try check(
        state.designRedoStack.count == 1,
        "coalesce hit must not clear redo when undo is not appended"
    )

    let push = DesignLocalEditor.updateNode(
        designID: designID,
        pageID: pageID,
        nodeID: titleNodeID,
        coalesceKey: key,
        coalesce: &coalesce,
        now: t0.addingTimeInterval(1.2),
        in: &state
    ) { node in
        node.fill = "#PUSH3"
    }
    try check(push.succeeded, "non-coalesced fill should succeed")
    try check(state.designRedoStack.isEmpty, "appending undo must clear redo")
}

private func redoFixture() -> (ProjectState, UUID, UUID, UUID) {
    let pageID = fixedUUID("00000000-0000-0000-0000-00000000d501")
    var state = ProjectState.sample(pages: [(pageID, nil, "Local Redo Page")])
    let document = DesignDocument.sample(pageID: pageID, name: "Local Redo")
    let designID = document.id
    guard let titleNodeID = document.root.children.first(where: { $0.name == "Title" })?.id else {
        preconditionFailure("DesignDocument.sample must include a Title child")
    }
    state.designDocuments[designID] = document
    state.manifest.pages[0].designID = designID
    return (state, pageID, designID, titleNodeID)
}
