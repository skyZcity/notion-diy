import Foundation
import NotionDIYCore

func runBlockRedoChecks() throws {
    try checkBlockRedoRestoresAfterUndo()
    try checkBlockRedoTwoSteps()
    try checkBlockRedoClearedOnNewEdit()
    try checkBlockRedoNotPersistedInJSON()
}

func checkBlockRedoRestoresAfterUndo() throws {
    var state = blockRedoFixture()
    let pageID = state.manifest.pages[0].id
    let blockID = state.pageDocuments[pageID]!.blocks[0].id
    let originalText = "Hello"
    let editedText = "HelloRedo"

    let update = BlockCommands.updateBlockContent(
        pageID: pageID,
        blockID: blockID,
        content: .paragraph(text: .plain(editedText)),
        now: Date(timeIntervalSince1970: 1_700_001_000),
        in: &state
    )
    try check(update.succeeded, "block update before undo/redo should succeed")
    try check(
        state.pageDocuments[pageID]!.blocks[0].content == .paragraph(text: .plain(editedText)),
        "update should change block text"
    )
    try check(state.pageDocuments[pageID]!.undoStack.count == 1, "update should push one undo entry")

    let undo = BlockCommands.undoLastBlockChange(pageID: pageID, in: &state)
    try check(undo.succeeded, "undo should succeed after block update")
    try check(
        state.pageDocuments[pageID]!.blocks[0].content == .paragraph(text: .plain(originalText)),
        "undo should restore previous block text"
    )
    try check(state.pageDocuments[pageID]!.redoStack.count == 1, "undo should push one redo entry")
    try check(state.pageDocuments[pageID]!.undoStack.isEmpty, "undo should consume the undo entry")

    let redo = BlockCommands.redoLastBlockChange(pageID: pageID, in: &state)
    try check(redo.succeeded, "redo should succeed after undo")
    try check(
        state.pageDocuments[pageID]!.blocks[0].content == .paragraph(text: .plain(editedText)),
        "redo should restore edited block text"
    )
    try check(state.pageDocuments[pageID]!.redoStack.isEmpty, "redo should consume the redo entry")
    try check(state.pageDocuments[pageID]!.undoStack.count == 1, "redo should leave one undo entry")
}

func checkBlockRedoTwoSteps() throws {
    var state = blockRedoFixture()
    let pageID = state.manifest.pages[0].id
    let blockID = state.pageDocuments[pageID]!.blocks[0].id
    let originalText = "Hello"
    let step1 = "Step1"
    let step2 = "Step2"
    let t0 = Date(timeIntervalSince1970: 1_700_001_100)

    let first = BlockCommands.updateBlockContent(
        pageID: pageID,
        blockID: blockID,
        content: .paragraph(text: .plain(step1)),
        now: t0,
        in: &state
    )
    try check(first.succeeded, "first block update should succeed")

    let second = BlockCommands.updateBlockContent(
        pageID: pageID,
        blockID: blockID,
        content: .paragraph(text: .plain(step2)),
        now: t0.addingTimeInterval(1),
        in: &state
    )
    try check(second.succeeded, "second block update should succeed")
    try check(state.pageDocuments[pageID]!.undoStack.count == 2, "two updates should push two undo entries")

    let undo2 = BlockCommands.undoLastBlockChange(pageID: pageID, in: &state)
    try check(undo2.succeeded, "first undo should succeed")
    try check(
        state.pageDocuments[pageID]!.blocks[0].content == .paragraph(text: .plain(step1)),
        "first undo should restore step-1 text"
    )

    let undo1 = BlockCommands.undoLastBlockChange(pageID: pageID, in: &state)
    try check(undo1.succeeded, "second undo should succeed")
    try check(
        state.pageDocuments[pageID]!.blocks[0].content == .paragraph(text: .plain(originalText)),
        "second undo should restore original text"
    )
    try check(state.pageDocuments[pageID]!.redoStack.count == 2, "two undos should leave two redo entries")

    let redo1 = BlockCommands.redoLastBlockChange(pageID: pageID, in: &state)
    try check(redo1.succeeded, "first redo should succeed")
    try check(
        state.pageDocuments[pageID]!.blocks[0].content == .paragraph(text: .plain(step1)),
        "first redo should restore step-1 text"
    )

    let redo2 = BlockCommands.redoLastBlockChange(pageID: pageID, in: &state)
    try check(redo2.succeeded, "second redo should succeed")
    try check(
        state.pageDocuments[pageID]!.blocks[0].content == .paragraph(text: .plain(step2)),
        "second redo should restore step-2 text"
    )
    try check(state.pageDocuments[pageID]!.redoStack.isEmpty, "both redo entries should be consumed")
}

func checkBlockRedoClearedOnNewEdit() throws {
    var state = blockRedoFixture()
    let pageID = state.manifest.pages[0].id
    let blockID = state.pageDocuments[pageID]!.blocks[0].id
    let t0 = Date(timeIntervalSince1970: 1_700_001_200)

    let edit = BlockCommands.updateBlockContent(
        pageID: pageID,
        blockID: blockID,
        content: .paragraph(text: .plain("Edited")),
        now: t0,
        in: &state
    )
    try check(edit.succeeded, "initial edit should succeed")

    let undo = BlockCommands.undoLastBlockChange(pageID: pageID, in: &state)
    try check(undo.succeeded, "undo before new edit should succeed")
    try check(state.pageDocuments[pageID]!.redoStack.count == 1, "undo should leave a redo entry")

    let newEdit = BlockCommands.updateBlockContent(
        pageID: pageID,
        blockID: blockID,
        content: .paragraph(text: .plain("Branch")),
        now: t0.addingTimeInterval(1),
        in: &state
    )
    try check(newEdit.succeeded, "new edit after undo should succeed")
    try check(
        state.pageDocuments[pageID]!.redoStack.isEmpty,
        "new edit should clear the redo stack"
    )
    try check(
        state.pageDocuments[pageID]!.blocks[0].content == .paragraph(text: .plain("Branch")),
        "new edit should apply branched text"
    )
}

func checkBlockRedoNotPersistedInJSON() throws {
    var state = blockRedoFixture()
    let pageID = state.manifest.pages[0].id
    let blockID = state.pageDocuments[pageID]!.blocks[0].id
    let originalBlocks = state.pageDocuments[pageID]!.blocks

    let update = BlockCommands.updateBlockContent(
        pageID: pageID,
        blockID: blockID,
        content: .paragraph(text: .plain("Persisted?")),
        now: Date(timeIntervalSince1970: 1_700_001_300),
        in: &state
    )
    try check(update.succeeded, "update before JSON check should succeed")

    let undo = BlockCommands.undoLastBlockChange(pageID: pageID, in: &state)
    try check(undo.succeeded, "undo before JSON check should succeed")
    try check(state.pageDocuments[pageID]!.redoStack.count == 1, "redo stack should be non-empty before encode")
    try check(state.pageDocuments[pageID]!.blocks == originalBlocks, "undo should restore original blocks before encode")

    let document = state.pageDocuments[pageID]!
    let data = try JSONEncoder.projectEncoder.encode(document)
    let jsonObject = try JSONSerialization.jsonObject(with: data) as? [String: Any]
    try check(jsonObject?["redoStack"] == nil, "encoded PageDocument JSON must omit redoStack")

    let decoded = try JSONDecoder.projectDecoder.decode(PageDocument.self, from: data)
    try check(decoded.redoStack.isEmpty, "decoded PageDocument must always start with empty redoStack")
    try check(decoded.blocks == originalBlocks, "decoded blocks should match restored blocks")
    try check(decoded.undoStack.isEmpty, "decoded undoStack should remain empty after undo + encode")
    try check(decoded.schemaVersion == PageDocument.currentSchemaVersion, "schema version should stay 3")
}

private func blockRedoFixture() -> ProjectState {
    let pageID = fixedUUID("00000000-0000-0000-0000-000000000601")
    let blockID = fixedUUID("00000000-0000-0000-0000-000000000602")
    let now = Date(timeIntervalSince1970: 1_700_000_600)
    var state = ProjectState.sample(pages: [(pageID, nil, "Redo Home")])
    state.pageDocuments[pageID] = PageDocument(
        pageID: pageID,
        contentVersion: 1,
        blocks: [
            Block(id: blockID, content: .paragraph(text: .plain("Hello")), createdAt: now, updatedAt: now)
        ]
    )
    return state
}
