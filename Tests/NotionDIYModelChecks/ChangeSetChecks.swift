import Foundation
import NotionDIYCore

private let changeSetPageID = fixedUUID("00000000-0000-0000-0000-00000000c201")
private let sampleBlockID = fixedUUID("00000000-0000-0000-0000-00000000c202")
private let unknownBlockID = fixedUUID("00000000-0000-0000-0000-00000000c299")
private let otherPageID = fixedUUID("00000000-0000-0000-0000-00000000c2ff")

func runChangeSetChecks() throws {
    try checkChangeSetDecodeRoundTrip()
    try checkValidateRejectsEmptyOperations()
    try checkValidateRejectsPageMismatch()
    try checkValidateRejectsUnknownBlock()
    try checkValidateRejectsEmptyPlain()
    try checkValidateRejectsBadHeadingLevel()
    try checkValidateAcceptsInsertAndUpdate()
    try checkPageContextBuilderTruncatesAtBudget()
    try checkApplierInsertsParagraphAtEnd()
    try checkApplierUpdatesPlain()
    try checkApplierInsertHeading()
    try checkApplierUndoRestores()
}

private func sampleDocument() -> PageDocument {
    PageDocument(
        pageID: changeSetPageID,
        contentVersion: 1,
        blocks: [
            Block(
                id: sampleBlockID,
                content: .paragraph(text: .plain("Hello")),
                createdAt: .distantPast,
                updatedAt: .distantPast
            )
        ]
    )
}

func checkChangeSetDecodeRoundTrip() throws {
    let original = BlockChangeSet(
        pageID: changeSetPageID,
        operations: [
            .insertParagraph(afterBlockID: sampleBlockID, plain: "New paragraph"),
            .insertHeading(level: 2, afterBlockID: nil, plain: "Title"),
            .updateBlockPlain(blockID: sampleBlockID, plain: "Updated")
        ]
    )
    let data = try JSONEncoder().encode(original)
    let decoded = try JSONDecoder().decode(BlockChangeSet.self, from: data)
    try check(decoded == original, "BlockChangeSet should survive a JSON round trip")
}

func checkValidateRejectsEmptyOperations() throws {
    let changeSet = BlockChangeSet(pageID: changeSetPageID, operations: [])
    let result = ChangeSetValidator.validate(
        changeSet,
        selectedPageID: changeSetPageID,
        document: sampleDocument()
    )
    guard case .failure(.emptyOperations) = result else {
        try check(false, "Empty operations should be rejected")
        return
    }
}

func checkValidateRejectsPageMismatch() throws {
    let changeSet = BlockChangeSet(
        pageID: changeSetPageID,
        operations: [.updateBlockPlain(blockID: sampleBlockID, plain: "OK")]
    )
    let result = ChangeSetValidator.validate(
        changeSet,
        selectedPageID: otherPageID,
        document: sampleDocument()
    )
    guard case .failure(.pageMismatch) = result else {
        try check(false, "Page mismatch should be rejected")
        return
    }
}

func checkValidateRejectsUnknownBlock() throws {
    let changeSet = BlockChangeSet(
        pageID: changeSetPageID,
        operations: [.updateBlockPlain(blockID: unknownBlockID, plain: "OK")]
    )
    let result = ChangeSetValidator.validate(
        changeSet,
        selectedPageID: changeSetPageID,
        document: sampleDocument()
    )
    guard case .failure(.unknownBlockID(unknownBlockID)) = result else {
        try check(false, "Unknown block ID should be rejected")
        return
    }
}

func checkValidateRejectsEmptyPlain() throws {
    let changeSet = BlockChangeSet(
        pageID: changeSetPageID,
        operations: [.updateBlockPlain(blockID: sampleBlockID, plain: "   ")]
    )
    let result = ChangeSetValidator.validate(
        changeSet,
        selectedPageID: changeSetPageID,
        document: sampleDocument()
    )
    guard case .failure(.emptyPlain) = result else {
        try check(false, "Whitespace-only plain should be rejected")
        return
    }
}

func checkValidateRejectsBadHeadingLevel() throws {
    let changeSet = BlockChangeSet(
        pageID: changeSetPageID,
        operations: [.insertHeading(level: 4, afterBlockID: nil, plain: "Bad")]
    )
    let result = ChangeSetValidator.validate(
        changeSet,
        selectedPageID: changeSetPageID,
        document: sampleDocument()
    )
    guard case .failure(.unsupportedHeadingLevel(4)) = result else {
        try check(false, "Heading level outside 1...3 should be rejected")
        return
    }
}

func checkValidateAcceptsInsertAndUpdate() throws {
    let changeSet = BlockChangeSet(
        pageID: changeSetPageID,
        operations: [
            .insertParagraph(afterBlockID: nil, plain: "Appended"),
            .updateBlockPlain(blockID: sampleBlockID, plain: "Revised")
        ]
    )
    let result = ChangeSetValidator.validate(
        changeSet,
        selectedPageID: changeSetPageID,
        document: sampleDocument()
    )
    guard case .success = result else {
        try check(false, "Valid insert and update should be accepted")
        return
    }
}

private func sampleProjectState() -> ProjectState {
    var state = ProjectState.sample(pages: [(changeSetPageID, nil, "ChangeSet Page")])
    state.pageDocuments[changeSetPageID] = sampleDocument()
    return state
}

func checkPageContextBuilderTruncatesAtBudget() throws {
    let filler = String(repeating: "x", count: 500)
    var blocks: [Block] = []
    for index in 0..<30 {
        blocks.append(
            Block(
                id: fixedUUID(String(format: "00000000-0000-0000-0000-00000000c3%02x", index)),
                content: .paragraph(text: .plain(filler)),
                createdAt: .distantPast,
                updatedAt: .distantPast
            )
        )
    }

    let built = PageContextBuilder.build(
        pageID: changeSetPageID,
        title: "Long Page",
        blocks: blocks
    )

    try check(built.truncated, "Page context should truncate when exceeding the default budget")
    try check(built.text.count <= PageContextBuilder.defaultBudget, "Built text should stay within budget")
    try check(built.text.contains("|page|Long Page"), "Page context should include the page title line")
}

func checkApplierInsertsParagraphAtEnd() throws {
    var state = sampleProjectState()
    let changeSet = BlockChangeSet(
        pageID: changeSetPageID,
        operations: [.insertParagraph(afterBlockID: nil, plain: "Appended")]
    )

    let result = ChangeSetApplier.apply(changeSet, in: &state, now: .distantFuture)
    try check(result.succeeded, "Insert paragraph at end should succeed")

    let blocks = state.pageDocuments[changeSetPageID]!.blocks
    try check(blocks.count == 2, "Apply should append a root-level paragraph")
    try check(blocks[1].content == .paragraph(text: .plain("Appended")), "Appended block should match inserted plain text")
}

func checkApplierUpdatesPlain() throws {
    var state = sampleProjectState()
    let changeSet = BlockChangeSet(
        pageID: changeSetPageID,
        operations: [.updateBlockPlain(blockID: sampleBlockID, plain: "Revised")]
    )

    let result = ChangeSetApplier.apply(changeSet, in: &state, now: .distantFuture)
    try check(result.succeeded, "Update plain should succeed")

    let block = state.pageDocuments[changeSetPageID]!.blocks[0]
    try check(block.content == .paragraph(text: .plain("Revised")), "Block plain text should update while keeping paragraph type")
}

func checkApplierInsertHeading() throws {
    var state = sampleProjectState()
    let changeSet = BlockChangeSet(
        pageID: changeSetPageID,
        operations: [.insertHeading(level: 2, afterBlockID: sampleBlockID, plain: "Section")]
    )

    let result = ChangeSetApplier.apply(changeSet, in: &state, now: .distantFuture)
    try check(result.succeeded, "Insert heading should succeed")

    let blocks = state.pageDocuments[changeSetPageID]!.blocks
    try check(blocks.count == 2, "Apply should insert a heading sibling")
    try check(
        blocks[1].content == .heading(level: .two, text: .plain("Section")),
        "Inserted block should be a level-2 heading"
    )
}

func checkApplierUndoRestores() throws {
    var state = sampleProjectState()
    let originalBlocks = state.pageDocuments[changeSetPageID]!.blocks
    let changeSet = BlockChangeSet(
        pageID: changeSetPageID,
        operations: [
            .updateBlockPlain(blockID: sampleBlockID, plain: "Revised"),
            .insertParagraph(afterBlockID: nil, plain: "Appended")
        ]
    )

    let applyResult = ChangeSetApplier.apply(changeSet, in: &state, now: .distantFuture)
    try check(applyResult.succeeded, "Apply should succeed before undo")

    let undoInsert = BlockCommands.undoLastBlockChange(pageID: changeSetPageID, in: &state)
    try check(undoInsert.succeeded, "Undo after insert should succeed")
    try check(
        state.pageDocuments[changeSetPageID]!.blocks.count == 1,
        "Undo should remove the inserted paragraph"
    )

    let undoUpdate = BlockCommands.undoLastBlockChange(pageID: changeSetPageID, in: &state)
    try check(undoUpdate.succeeded, "Undo after update should succeed")
    try check(
        state.pageDocuments[changeSetPageID]!.blocks == originalBlocks,
        "Undo should restore the original block content"
    )
}
