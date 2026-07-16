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
