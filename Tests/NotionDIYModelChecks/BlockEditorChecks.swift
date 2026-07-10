import Foundation
import NotionDIYCore

func runBlockEditorChecks() throws {
    checkSlashCatalogContainsAllBlockKinds()
    checkIndentTargetUsesPreviousSibling()
    checkIndentTargetNilForFirstSibling()
    checkOutdentTargetPromotesAfterParent()
    checkOutdentTargetNilAtRoot()
    checkMergeTextConcatenates()
    checkContentForPrototypeReferenceIsUnresolved()
    checkContentForCommonKindsPreservesText()
    checkSlashCatalogFilteredByQuery()
}

func checkSlashCatalogContainsAllBlockKinds() {
    let kinds = SlashCatalog.all.map(\.kind)
    precondition(kinds.contains(.paragraph))
    precondition(kinds.contains(.heading1))
    precondition(kinds.contains(.heading2))
    precondition(kinds.contains(.heading3))
    precondition(kinds.contains(.bulleted))
    precondition(kinds.contains(.numbered))
    precondition(kinds.contains(.task))
    precondition(kinds.contains(.quote))
    precondition(kinds.contains(.code))
    precondition(kinds.contains(.designTask))
    precondition(kinds.contains(.prototypeReference))
}

func checkIndentTargetUsesPreviousSibling() {
    let a = UUID(uuidString: "00000000-0000-0000-0000-000000000402")!
    let b = UUID(uuidString: "00000000-0000-0000-0000-000000000403")!
    let blocks = [
        Block(id: a, content: .paragraph(text: "A"), createdAt: .distantPast, updatedAt: .distantPast),
        Block(id: b, content: .paragraph(text: "B"), createdAt: .distantPast, updatedAt: .distantPast)
    ]
    let target = BlockEditorActions.indentTarget(for: b, in: blocks)
    precondition(target?.newParentID == a)
    precondition(target?.newPosition == 0)
}

func checkIndentTargetNilForFirstSibling() {
    let a = UUID(uuidString: "00000000-0000-0000-0000-000000000410")!
    let blocks = [
        Block(id: a, content: .paragraph(text: "A"), createdAt: .distantPast, updatedAt: .distantPast)
    ]
    precondition(BlockEditorActions.indentTarget(for: a, in: blocks) == nil)
}

func checkOutdentTargetPromotesAfterParent() {
    let parent = UUID(uuidString: "00000000-0000-0000-0000-000000000420")!
    let child = UUID(uuidString: "00000000-0000-0000-0000-000000000421")!
    let uncle = UUID(uuidString: "00000000-0000-0000-0000-000000000422")!
    let blocks = [
        Block(
            id: parent,
            content: .paragraph(text: "Parent"),
            children: [
                Block(id: child, content: .paragraph(text: "Child"), createdAt: .distantPast, updatedAt: .distantPast)
            ],
            createdAt: .distantPast,
            updatedAt: .distantPast
        ),
        Block(id: uncle, content: .paragraph(text: "Uncle"), createdAt: .distantPast, updatedAt: .distantPast)
    ]
    let target = BlockEditorActions.outdentTarget(for: child, in: blocks)
    precondition(target?.newParentID == nil)
    precondition(target?.newPosition == 1)
}

func checkOutdentTargetNilAtRoot() {
    let a = UUID(uuidString: "00000000-0000-0000-0000-000000000430")!
    let blocks = [
        Block(id: a, content: .paragraph(text: "A"), createdAt: .distantPast, updatedAt: .distantPast)
    ]
    precondition(BlockEditorActions.outdentTarget(for: a, in: blocks) == nil)
}

func checkMergeTextConcatenates() {
    precondition(BlockEditorActions.mergeText("Hello", with: "World") == "HelloWorld")
    precondition(BlockEditorActions.mergeText("", with: "Only") == "Only")
}

func checkContentForPrototypeReferenceIsUnresolved() {
    let prototypeID = UUID(uuidString: "00000000-0000-0000-0000-000000000440")!
    let content = BlockEditorActions.content(
        for: .prototypeReference,
        text: "ignored",
        prototypeID: prototypeID
    )
    guard case let .prototypeReference(designDocumentID: designDocumentID, isResolved: isResolved) = content else {
        preconditionFailure("Expected prototypeReference content")
    }
    precondition(designDocumentID == prototypeID)
    precondition(isResolved == false)
}

func checkContentForCommonKindsPreservesText() {
    precondition(BlockEditorActions.content(for: .paragraph, text: "P") == .paragraph(text: "P"))
    precondition(BlockEditorActions.content(for: .heading1, text: "H1") == .heading(level: .one, text: "H1"))
    precondition(BlockEditorActions.content(for: .heading2, text: "H2") == .heading(level: .two, text: "H2"))
    precondition(BlockEditorActions.content(for: .heading3, text: "H3") == .heading(level: .three, text: "H3"))
    precondition(BlockEditorActions.content(for: .bulleted, text: "B") == .bulletedListItem(text: "B"))
    precondition(BlockEditorActions.content(for: .numbered, text: "N") == .numberedListItem(text: "N"))
    precondition(BlockEditorActions.content(for: .task, text: "T") == .task(text: "T", isCompleted: false))
    precondition(BlockEditorActions.content(for: .quote, text: "Q") == .quote(text: "Q"))
    precondition(BlockEditorActions.content(for: .code, text: "C") == .code(language: nil, text: "C"))
    precondition(BlockEditorActions.content(for: .designTask, text: "D") == .designTask(prompt: "D"))
}

func checkSlashCatalogFilteredByQuery() {
    let headingMatches = SlashCatalog.filtered(query: "h1", languageCode: "en")
    precondition(headingMatches.contains(where: { $0.kind == .heading1 }))
    precondition(!headingMatches.contains(where: { $0.kind == .paragraph }))

    let chineseMatches = SlashCatalog.filtered(query: "引用", languageCode: "zh-Hans")
    precondition(chineseMatches.contains(where: { $0.kind == .quote }))

    let emptyQuery = SlashCatalog.filtered(query: "", languageCode: "en")
    precondition(emptyQuery.count == SlashCatalog.all.count)
}
