import Foundation
import NotionDIYCore

private let designChangeSetPageID = fixedUUID("00000000-0000-0000-0000-00000000d201")
private let otherDesignPageID = fixedUUID("00000000-0000-0000-0000-00000000d2ff")

func runDesignChangeSetChecks() throws {
    try checkDesignChangeSetDecodeRoundTrip()
    try checkDesignChangeSetValidateRejectsPageMismatch()
    try checkDesignChangeSetValidateRejectsDocumentPageMismatch()
    try checkDesignChangeSetValidateRejectsInvalidDocument()
    try checkDesignChangeSetValidateAcceptsSample()
    try checkDesignChangeSetApplyCreatesAndBinds()
    try checkDesignChangeSetApplyPreservesExistingID()
    try checkDesignChangeSetUndoRestoresPrevious()
    try checkDesignChangeSetUndoClearsWhenCreatedFromNil()
}

private func sampleDesignProjectState(pageID: UUID = designChangeSetPageID) -> ProjectState {
    ProjectState.sample(pages: [(pageID, nil, "Design Page")])
}

func checkDesignChangeSetApplyCreatesAndBinds() throws {
    var state = sampleDesignProjectState()
    let doc = DesignDocument.sample(pageID: designChangeSetPageID, name: "New Design")
    let changeSet = DesignChangeSet(pageID: designChangeSetPageID, document: doc)

    let result = DesignChangeSetApplier.apply(changeSet, in: &state, now: .distantFuture)
    try check(result.succeeded, "Apply should succeed")
    try check(result.dirtyManifest, "Apply should dirty manifest")

    let page = state.manifest.pages.first { $0.id == designChangeSetPageID }!
    try check(page.designID == doc.id, "Page should bind to new design ID")
    try check(state.designDocuments[doc.id] != nil, "Design document should be stored")
    try check(state.designDocuments[doc.id]?.name == "New Design", "Stored design should match")
    try check(state.lastMutationKind == .design, "lastMutationKind should be design")
    try check(state.designUndoStack.count == 1, "Undo stack should have one entry")
}

func checkDesignChangeSetApplyPreservesExistingID() throws {
    let existingID = fixedUUID("00000000-0000-0000-0000-00000000d301")
    var state = sampleDesignProjectState()
    var existingDoc = DesignDocument.sample(pageID: designChangeSetPageID, name: "Original")
    existingDoc.id = existingID
    state.designDocuments[existingID] = existingDoc
    state.manifest.pages[0].designID = existingID

    let newDoc = DesignDocument.sample(pageID: designChangeSetPageID, name: "Replacement")
    let newDocID = newDoc.id
    try check(newDocID != existingID, "Test setup: document ids should differ")
    let changeSet = DesignChangeSet(pageID: designChangeSetPageID, document: newDoc)

    let result = DesignChangeSetApplier.apply(changeSet, in: &state, now: .distantFuture)
    try check(result.succeeded, "Apply should succeed")

    try check(state.manifest.pages[0].designID == existingID, "Bound design ID should be preserved")
    try check(state.designDocuments[existingID] != nil, "Design should still exist at existing ID")
    try check(state.designDocuments[existingID]?.name == "Replacement", "Content should be replaced")
    try check(state.designDocuments[newDocID] == nil, "New document ID should not be stored separately")
}

func checkDesignChangeSetUndoRestoresPrevious() throws {
    let existingID = fixedUUID("00000000-0000-0000-0000-00000000d302")
    var state = sampleDesignProjectState()
    var originalDoc = DesignDocument.sample(pageID: designChangeSetPageID, name: "Original")
    originalDoc.id = existingID
    state.designDocuments[existingID] = originalDoc
    state.manifest.pages[0].designID = existingID

    let changeSet = DesignChangeSet(
        pageID: designChangeSetPageID,
        document: DesignDocument.sample(pageID: designChangeSetPageID, name: "Replacement")
    )
    _ = DesignChangeSetApplier.apply(changeSet, in: &state, now: .distantFuture)

    let undoResult = DesignChangeSetApplier.undoLast(in: &state, now: .distantFuture)
    try check(undoResult.succeeded, "Undo should succeed")
    try check(state.manifest.pages[0].designID == existingID, "designID should remain")
    try check(state.designDocuments[existingID]?.name == "Original", "Original document should be restored")
}

func checkDesignChangeSetUndoClearsWhenCreatedFromNil() throws {
    var state = sampleDesignProjectState()
    let doc = DesignDocument.sample(pageID: designChangeSetPageID, name: "Created")
    let designID = doc.id
    let changeSet = DesignChangeSet(pageID: designChangeSetPageID, document: doc)

    _ = DesignChangeSetApplier.apply(changeSet, in: &state, now: .distantFuture)
    try check(state.manifest.pages[0].designID == designID, "Precondition: design should be bound")

    let undoResult = DesignChangeSetApplier.undoLast(in: &state, now: .distantFuture)
    try check(undoResult.succeeded, "Undo should succeed")
    try check(state.manifest.pages[0].designID == nil, "designID should be cleared")
    try check(state.designDocuments[designID] == nil, "Design document should be removed")
}

func checkDesignChangeSetDecodeRoundTrip() throws {
    let original = DesignChangeSet(
        pageID: designChangeSetPageID,
        document: DesignDocument.sample(pageID: designChangeSetPageID, name: "Home")
    )
    let data = try JSONEncoder().encode(original)
    let decoded = try JSONDecoder().decode(DesignChangeSet.self, from: data)
    try check(decoded == original, "DesignChangeSet should survive a JSON round trip")

    let json = String(decoding: data, as: UTF8.self)
    let fromArguments = try DesignChangeSetDecoding.decode(fromArgumentsJSON: json)
    try check(fromArguments == original, "DesignChangeSetDecoding should round trip")
}

func checkDesignChangeSetValidateRejectsPageMismatch() throws {
    let pageA = designChangeSetPageID
    let pageB = otherDesignPageID
    var doc = DesignDocument.sample(pageID: pageA, name: "A")
    doc.pageID = pageA
    let changeSet = DesignChangeSet(pageID: pageA, document: doc)
    let result = DesignChangeSetValidator.validate(changeSet, selectedPageID: pageB)
    guard case .failure(.pageMismatch) = result else {
        try check(false, "Page mismatch should be rejected")
        return
    }
}

func checkDesignChangeSetValidateRejectsDocumentPageMismatch() throws {
    let pageA = designChangeSetPageID
    let pageB = otherDesignPageID
    let doc = DesignDocument.sample(pageID: pageA, name: "A")
    let changeSet = DesignChangeSet(pageID: pageB, document: doc)
    let result = DesignChangeSetValidator.validate(changeSet, selectedPageID: pageB)
    guard case .failure(.documentPageMismatch) = result else {
        try check(false, "Document page mismatch should be rejected")
        return
    }
}

func checkDesignChangeSetValidateRejectsInvalidDocument() throws {
    var doc = DesignDocument.sample(pageID: designChangeSetPageID, name: "Bad")
    doc.root.type = .text
    let changeSet = DesignChangeSet(pageID: designChangeSetPageID, document: doc)
    let result = DesignChangeSetValidator.validate(changeSet, selectedPageID: designChangeSetPageID)
    guard case .failure(.invalidDocument(.rootMustBeFrame)) = result else {
        try check(false, "Invalid document should be rejected")
        return
    }
}

func checkDesignChangeSetValidateAcceptsSample() throws {
    let doc = DesignDocument.sample(pageID: designChangeSetPageID, name: "Welcome")
    let changeSet = DesignChangeSet(pageID: designChangeSetPageID, document: doc)
    let result = DesignChangeSetValidator.validate(changeSet, selectedPageID: designChangeSetPageID)
    guard case .success = result else {
        try check(false, "Valid sample design should be accepted")
        return
    }
}
