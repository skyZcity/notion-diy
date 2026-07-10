import Foundation
import NotionDIYCore

func runMentionChecks() throws {
    checkMentionNormalizeDropsMissingPageID()
    checkInsertMentionWritesMarkAndPlainTitle()
    checkInsertMentionUndoRestoresPriorRichText()
    checkMentionDisplayTitlePrefersLiveAndFallbacks()
    checkBacklinkIndexIncludesSourceOmitsSelfAndInactive()
    try checkPageSchemaAcceptsV3()
}

func checkMentionNormalizeDropsMissingPageID() {
    let pageID = UUID(uuidString: "00000000-0000-0000-0000-000000000801")!
    let raw = RichText(plain: "Hello", marks: [
        TextMark(type: .mention, start: 0, end: 5, href: nil, pageID: nil),
        TextMark(type: .mention, start: 0, end: 5, href: nil, pageID: pageID)
    ])
    let normalized = RichTextEditing.normalize(raw)
    precondition(normalized.marks.count == 1)
    precondition(normalized.marks[0].pageID == pageID)
}

func checkInsertMentionWritesMarkAndPlainTitle() {
    let pageID = UUID(uuidString: "00000000-0000-0000-0000-000000000802")!
    let base = RichText.plain("Say ")
    let rich = RichTextEditing.insertMention(base, at: 4, pageID: pageID, title: "Specs")
    precondition(rich.plain == "Say Specs")
    precondition(rich.marks.contains { $0.type == .mention && $0.pageID == pageID && $0.start == 4 && $0.end == 9 })
}

func checkInsertMentionUndoRestoresPriorRichText() {
    let now = Date(timeIntervalSince1970: 1_700_000_840)
    let pageID = UUID(uuidString: "00000000-0000-0000-0000-000000000803")!
    let targetPageID = UUID(uuidString: "00000000-0000-0000-0000-000000000804")!
    let blockID = UUID(uuidString: "00000000-0000-0000-0000-000000000805")!
    let original = RichText.plain("Say ")
    var state = ProjectState.sample(pages: [(pageID, nil, "Mentions")])
    state.pageDocuments[pageID] = PageDocument(
        pageID: pageID,
        contentVersion: 1,
        blocks: [
            Block(id: blockID, content: .paragraph(text: original), createdAt: now, updatedAt: now)
        ]
    )

    let mentioned = RichTextEditing.insertMention(original, at: 4, pageID: targetPageID, title: "Specs")
    let update = BlockCommands.updateBlockContent(
        pageID: pageID,
        blockID: blockID,
        content: .paragraph(text: mentioned),
        now: now,
        in: &state
    )
    precondition(update.succeeded)
    precondition(state.pageDocuments[pageID]!.undoStack.count == 1)

    let undo = BlockCommands.undoLastBlockChange(pageID: pageID, in: &state)
    precondition(undo.succeeded)
    guard case .paragraph(let restored) = state.pageDocuments[pageID]!.blocks[0].content else {
        preconditionFailure("Expected paragraph content after undo")
    }
    precondition(restored == original)
}

func checkMentionDisplayTitlePrefersLiveAndFallbacks() {
    precondition(RichTextEditing.mentionDisplayTitle(snapshot: "Old", liveTitle: "Live") == "Live")
    precondition(RichTextEditing.mentionDisplayTitle(snapshot: "Snapshot", liveTitle: nil) == "Snapshot")
    precondition(RichTextEditing.mentionDisplayTitle(snapshot: "", liveTitle: nil) == "未知页面")
    precondition(
        RichTextEditing.mentionDisplayTitle(snapshot: "", liveTitle: nil, brokenPlaceholder: "Missing") == "Missing"
    )
}

func checkBacklinkIndexIncludesSourceOmitsSelfAndInactive() {
    let a = UUID(uuidString: "00000000-0000-0000-0000-000000000810")!
    let b = UUID(uuidString: "00000000-0000-0000-0000-000000000811")!
    let c = UUID(uuidString: "00000000-0000-0000-0000-000000000813")!
    let blockOnA = UUID(uuidString: "00000000-0000-0000-0000-000000000812")!
    let blockOnB = UUID(uuidString: "00000000-0000-0000-0000-000000000814")!
    let now = Date.distantPast
    let aMentionsB = RichText(plain: "See B", marks: [
        TextMark(type: .mention, start: 4, end: 5, pageID: b)
    ])
    let bMentionsB = RichText(plain: "Self", marks: [
        TextMark(type: .mention, start: 0, end: 4, pageID: b)
    ])
    let aMentionsC = RichText(plain: "See C", marks: [
        TextMark(type: .mention, start: 4, end: 5, pageID: c)
    ])
    let pages: [(id: UUID, title: String, blocks: [Block])] = [
        (a, "A", [
            Block(id: blockOnA, content: .paragraph(text: aMentionsB), createdAt: now, updatedAt: now),
            Block(id: UUID(), content: .paragraph(text: aMentionsC), createdAt: now, updatedAt: now)
        ]),
        (b, "B", [
            Block(id: blockOnB, content: .paragraph(text: bMentionsB), createdAt: now, updatedAt: now)
        ])
    ]
    let index = BacklinkIndex.build(pages: pages, activePageIDs: [a, b])
    let refsToB = index[b] ?? []
    precondition(refsToB.contains { $0.sourcePageID == a && $0.blockID == blockOnA })
    precondition(!refsToB.contains { $0.sourcePageID == b })
    precondition(index[c] == nil || index[c]?.isEmpty == true)
}

func checkPageSchemaAcceptsV3() throws {
    try ProjectPackageMigrator.preparePageDocumentForOpen(schemaVersion: 3)
    try ProjectPackageMigrator.preparePageDocumentForOpen(schemaVersion: 2)
}
