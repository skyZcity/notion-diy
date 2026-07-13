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
