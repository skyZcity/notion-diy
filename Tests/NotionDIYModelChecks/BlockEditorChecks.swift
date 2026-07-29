import Foundation
import NotionDIYCore
import NotionDIYEditor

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
    checkMergeWithPreviousBlockIsAtomicForUndo()
    checkMergeConcatenatesRichTextMarks()
    checkConvertBlockTypePreservesChildrenAndText()
    checkConvertBetweenRichTypesPreservesRichText()
    checkConvertToCodeKeepsPlainOnly()
    checkFlushBeforeStructureKeepsDraftText()
    checkDraftFlushTargetsOriginatingPageAfterUnmount()
    checkFailedDraftWriteKeepsDraftBuffered()
    checkEditorRestorationStateSurvivesReconstruction()
    checkDelayedScrollObservationDoesNotContaminateNewPage()
    checkSearchScrollRemainsAuthoritativeAcrossRepresentableUpdates()
}

func checkDraftFlushTargetsOriginatingPageAfterUnmount() {
    let oldPageID = UUID(uuidString: "00000000-0000-0000-0000-000000000561")!
    let newPageID = UUID(uuidString: "00000000-0000-0000-0000-000000000562")!
    let oldBlockID = UUID(uuidString: "00000000-0000-0000-0000-000000000563")!
    let newBlockID = UUID(uuidString: "00000000-0000-0000-0000-000000000564")!
    let now = Date(timeIntervalSince1970: 1_700_000_560)
    var state = ProjectState.sample(pages: [
        (oldPageID, nil, "Old"),
        (newPageID, nil, "New")
    ])
    state.pageDocuments[oldPageID] = PageDocument(
        pageID: oldPageID,
        contentVersion: 1,
        blocks: [
            Block(
                id: oldBlockID,
                content: .paragraph(text: .plain("Old stored")),
                createdAt: now,
                updatedAt: now
            )
        ]
    )
    state.pageDocuments[newPageID] = PageDocument(
        pageID: newPageID,
        contentVersion: 1,
        blocks: [
            Block(
                id: newBlockID,
                content: .paragraph(text: .plain("New stored")),
                createdAt: now,
                updatedAt: now
            )
        ]
    )

    var drafts = BlockEditorDraftBuffer()
    drafts.setText("Old pending draft", pageID: oldPageID, blockID: oldBlockID)

    // Simulate the editor unmounting and the selected page changing before the
    // 300 ms debounce fires. The commit target must come from the draft key.
    let selectedPageIDAfterUnmount = newPageID
    drafts.flushAll { pageID, blockID, richText in
        BlockCommands.updateBlockContent(
            pageID: pageID,
            blockID: blockID,
            content: .paragraph(text: richText),
            now: now,
            in: &state
        ).succeeded
    }

    precondition(selectedPageIDAfterUnmount == newPageID)
    precondition(
        state.pageDocuments[oldPageID]?.blocks.first?.content
            == .paragraph(text: .plain("Old pending draft"))
    )
    precondition(
        state.pageDocuments[newPageID]?.blocks.first?.content
            == .paragraph(text: .plain("New stored"))
    )
    precondition(!drafts.hasDraft(pageID: oldPageID, blockID: oldBlockID))
}

func checkFailedDraftWriteKeepsDraftBuffered() {
    let pageID = UUID(uuidString: "00000000-0000-0000-0000-000000000571")!
    let blockID = UUID(uuidString: "00000000-0000-0000-0000-000000000572")!
    var drafts = BlockEditorDraftBuffer()
    drafts.setText("Retry me", pageID: pageID, blockID: blockID)

    let succeeded = drafts.flush(pageID: pageID, blockID: blockID) { _, _, _ in false }

    precondition(!succeeded)
    precondition(drafts.text(pageID: pageID, blockID: blockID) == "Retry me")
    precondition(drafts.hasDraft(pageID: pageID, blockID: blockID))
}

func checkEditorRestorationStateSurvivesReconstruction() {
    let pageID = UUID(uuidString: "00000000-0000-0000-0000-000000000581")!
    let otherPageID = UUID(uuidString: "00000000-0000-0000-0000-000000000582")!
    let blockID = UUID(uuidString: "00000000-0000-0000-0000-000000000583")!
    let selection = NSRange(location: 4, length: 3)
    let offset = CGPoint(x: 0, y: 218)
    var state = BlockEditorRestorationState()

    state.setFocusedBlockID(blockID, pageID: pageID)
    state.setSelection(selection, blockID: blockID, pageID: pageID)
    state.setScrollOffset(offset, pageID: pageID)

    precondition(state.focusedBlockID(pageID: pageID) == blockID)
    precondition(state.selection(blockID: blockID, pageID: pageID) == selection)
    precondition(state.scrollOffset(pageID: pageID) == offset)
    precondition(state.focusedBlockID(pageID: otherPageID) == nil)
    precondition(state.selection(blockID: blockID, pageID: otherPageID) == NSRange())
    precondition(state.scrollOffset(pageID: otherPageID) == .zero)
}

func checkDelayedScrollObservationDoesNotContaminateNewPage() {
    let pageA = UUID(uuidString: "00000000-0000-0000-0000-000000000591")!
    let pageB = UUID(uuidString: "00000000-0000-0000-0000-000000000592")!
    let capturedA = CGPoint(x: 0, y: 164)
    let delayedA = CGPoint(x: 0, y: 312)
    var restoration = BlockEditorRestorationState()
    var gate = BlockEditorScrollObservationGate()

    let tokenA = gate.bind(pageID: pageA)
    restoration.setScrollOffset(capturedA, pageID: pageA)

    let tokenB = gate.bind(pageID: pageB)
    if gate.accepts(tokenA) {
        restoration.setScrollOffset(delayedA, pageID: tokenA.pageID)
    }

    precondition(restoration.scrollOffset(pageID: pageA) == capturedA)
    precondition(restoration.scrollOffset(pageID: pageB) == .zero)
    precondition(!gate.accepts(tokenA))
    precondition(gate.accepts(tokenB))
}

func checkSearchScrollRemainsAuthoritativeAcrossRepresentableUpdates() {
    let pageA = UUID(uuidString: "00000000-0000-0000-0000-000000000593")!
    let pageB = UUID(uuidString: "00000000-0000-0000-0000-000000000594")!
    var gate = BlockEditorScrollRestoreGate()

    precondition(
        gate.shouldRestore(
            pageID: pageA,
            attachmentID: 1,
            searchNavigationActive: false
        )
    )
    precondition(
        !gate.shouldRestore(
            pageID: pageA,
            attachmentID: 1,
            searchNavigationActive: false
        ),
        "An ordinary update on the same page and scroll view must not restore"
    )

    var searchGate = BlockEditorScrollRestoreGate()
    precondition(
        !searchGate.shouldRestore(
            pageID: pageA,
            attachmentID: 1,
            searchNavigationActive: true
        )
    )
    precondition(
        !searchGate.shouldRestore(
            pageID: pageA,
            attachmentID: 1,
            searchNavigationActive: false
        ),
        "Clearing the search ID on the same attachment must not restore the old offset"
    )
    precondition(
        searchGate.shouldRestore(
            pageID: pageA,
            attachmentID: 2,
            searchNavigationActive: false
        ),
        "A reconstructed scroll view must restore"
    )
    precondition(
        searchGate.shouldRestore(
            pageID: pageB,
            attachmentID: 2,
            searchNavigationActive: false
        ),
        "A page rebind must restore even when an attachment identity is reused"
    )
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
    precondition(kinds.contains(.designAnnotation))
    precondition(kinds.contains(.prototypeReference))
}

func checkIndentTargetUsesPreviousSibling() {
    let a = UUID(uuidString: "00000000-0000-0000-0000-000000000402")!
    let b = UUID(uuidString: "00000000-0000-0000-0000-000000000403")!
    let blocks = [
        Block(id: a, content: .paragraph(text: .plain("A")), createdAt: .distantPast, updatedAt: .distantPast),
        Block(id: b, content: .paragraph(text: .plain("B")), createdAt: .distantPast, updatedAt: .distantPast)
    ]
    let target = BlockEditorActions.indentTarget(for: b, in: blocks)
    precondition(target?.newParentID == a)
    precondition(target?.newPosition == 0)
}

func checkIndentTargetNilForFirstSibling() {
    let a = UUID(uuidString: "00000000-0000-0000-0000-000000000410")!
    let blocks = [
        Block(id: a, content: .paragraph(text: .plain("A")), createdAt: .distantPast, updatedAt: .distantPast)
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
            content: .paragraph(text: .plain("Parent")),
            children: [
                Block(id: child, content: .paragraph(text: .plain("Child")), createdAt: .distantPast, updatedAt: .distantPast)
            ],
            createdAt: .distantPast,
            updatedAt: .distantPast
        ),
        Block(id: uncle, content: .paragraph(text: .plain("Uncle")), createdAt: .distantPast, updatedAt: .distantPast)
    ]
    let target = BlockEditorActions.outdentTarget(for: child, in: blocks)
    precondition(target?.newParentID == nil)
    precondition(target?.newPosition == 1)
}

func checkOutdentTargetNilAtRoot() {
    let a = UUID(uuidString: "00000000-0000-0000-0000-000000000430")!
    let blocks = [
        Block(id: a, content: .paragraph(text: .plain("A")), createdAt: .distantPast, updatedAt: .distantPast)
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
    precondition(BlockEditorActions.content(for: .paragraph, text: "P") == .paragraph(text: .plain("P")))
    precondition(BlockEditorActions.content(for: .heading1, text: "H1") == .heading(level: .one, text: .plain("H1")))
    precondition(BlockEditorActions.content(for: .heading2, text: "H2") == .heading(level: .two, text: .plain("H2")))
    precondition(BlockEditorActions.content(for: .heading3, text: "H3") == .heading(level: .three, text: .plain("H3")))
    precondition(BlockEditorActions.content(for: .bulleted, text: "B") == .bulletedListItem(text: .plain("B")))
    precondition(BlockEditorActions.content(for: .numbered, text: "N") == .numberedListItem(text: .plain("N")))
    precondition(BlockEditorActions.content(for: .task, text: "T") == .task(text: .plain("T"), isCompleted: false))
    precondition(BlockEditorActions.content(for: .quote, text: "Q") == .quote(text: .plain("Q")))
    precondition(BlockEditorActions.content(for: .code, text: "C") == .code(language: nil, text: "C"))
    precondition(BlockEditorActions.content(for: .designTask, text: "D") == .designTask(prompt: "D"))
    precondition(
        BlockEditorActions.content(for: .designAnnotation, text: "A")
            == .designAnnotation(text: "A", targetNodeID: nil)
    )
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

func checkMergeWithPreviousBlockIsAtomicForUndo() {
    var state = ProjectState.sampleWithTwoParagraphs()
    let pageID = state.homePageIDForChecks
    let secondID = state.pageDocuments[pageID]!.blocks[1].id

    let merge = BlockCommands.mergeWithPreviousBlock(pageID: pageID, blockID: secondID, in: &state)
    precondition(merge.succeeded)
    precondition(state.pageDocuments[pageID]!.blocks.count == 1)
    precondition(state.pageDocuments[pageID]!.blocks[0].content == .paragraph(text: .plain("HelloWorld")))
    precondition(state.pageDocuments[pageID]!.undoStack.count == 1)

    let undo = BlockCommands.undoLastBlockChange(pageID: pageID, in: &state)
    precondition(undo.succeeded)
    precondition(state.pageDocuments[pageID]!.blocks.count == 2)
}

func checkConvertBlockTypePreservesChildrenAndText() {
    let now = Date(timeIntervalSince1970: 1_700_000_510)
    let pageID = UUID(uuidString: "00000000-0000-0000-0000-000000000511")!
    let parentID = UUID(uuidString: "00000000-0000-0000-0000-000000000512")!
    let childID = UUID(uuidString: "00000000-0000-0000-0000-000000000513")!
    var state = ProjectState.sample(pages: [(pageID, nil, "Convert")])
    state.pageDocuments[pageID] = PageDocument(
        pageID: pageID,
        contentVersion: 1,
        blocks: [
            Block(
                id: parentID,
                content: .paragraph(text: .plain("Keep me")),
                children: [
                    Block(
                        id: childID,
                        content: .quote(text: .plain("Child")),
                        createdAt: now,
                        updatedAt: now
                    )
                ],
                createdAt: now,
                updatedAt: now
            )
        ]
    )

    let convert = BlockCommands.convertBlockType(
        pageID: pageID,
        blockID: parentID,
        kind: .heading1,
        preservedRichText: .plain("Keep me"),
        now: now,
        in: &state
    )
    precondition(convert.succeeded)
    let document = state.pageDocuments[pageID]!
    precondition(document.undoStack.count == 1)
    precondition(document.blocks.count == 1)
    precondition(document.blocks[0].content == .heading(level: .one, text: .plain("Keep me")))
    precondition(document.blocks[0].children.count == 1)
    precondition(document.blocks[0].children[0].id == childID)
    precondition(document.blocks[0].children[0].content == .quote(text: .plain("Child")))
}

func checkFlushBeforeStructureKeepsDraftText() {
    // Documents the editor contract: commit draft text before a structure command
    // so convert/indent/merge see the latest characters, not the stale stored content.
    let now = Date(timeIntervalSince1970: 1_700_000_520)
    let pageID = UUID(uuidString: "00000000-0000-0000-0000-000000000521")!
    let blockID = UUID(uuidString: "00000000-0000-0000-0000-000000000522")!
    var state = ProjectState.sample(pages: [(pageID, nil, "Draft")])
    state.pageDocuments[pageID] = PageDocument(
        pageID: pageID,
        contentVersion: 1,
        blocks: [
            Block(
                id: blockID,
                content: .paragraph(text: .plain("Stale")),
                createdAt: now,
                updatedAt: now
            )
        ]
    )

    let draftText = "Fresh draft"
    let flush = BlockCommands.updateBlockContent(
        pageID: pageID,
        blockID: blockID,
        content: .paragraph(text: .plain(draftText)),
        now: now,
        in: &state
    )
    precondition(flush.succeeded)

    let convert = BlockCommands.convertBlockType(
        pageID: pageID,
        blockID: blockID,
        kind: .heading1,
        preservedRichText: .plain(draftText),
        now: now,
        in: &state
    )
    precondition(convert.succeeded)
    precondition(state.pageDocuments[pageID]!.blocks[0].content == .heading(level: .one, text: .plain(draftText)))
    precondition(state.pageDocuments[pageID]!.undoStack.count == 2)
}

func checkMergeConcatenatesRichTextMarks() {
    let now = Date(timeIntervalSince1970: 1_700_000_530)
    let pageID = UUID(uuidString: "00000000-0000-0000-0000-000000000531")!
    let firstID = UUID(uuidString: "00000000-0000-0000-0000-000000000532")!
    let secondID = UUID(uuidString: "00000000-0000-0000-0000-000000000533")!
    let leftRich = RichText(plain: "Hi", marks: [TextMark(type: .bold, start: 0, end: 2, href: nil)])
    let rightRich = RichText(plain: "Yo", marks: [TextMark(type: .italic, start: 0, end: 2, href: nil)])
    var state = ProjectState.sample(pages: [(pageID, nil, "Merge Rich")])
    state.pageDocuments[pageID] = PageDocument(
        pageID: pageID,
        contentVersion: 1,
        blocks: [
            Block(id: firstID, content: .paragraph(text: leftRich), createdAt: now, updatedAt: now),
            Block(id: secondID, content: .paragraph(text: rightRich), createdAt: now, updatedAt: now)
        ]
    )

    let merge = BlockCommands.mergeWithPreviousBlock(pageID: pageID, blockID: secondID, in: &state)
    precondition(merge.succeeded)
    guard case .paragraph(let merged) = state.pageDocuments[pageID]!.blocks[0].content else {
        preconditionFailure("Expected merged paragraph content")
    }
    precondition(merged.plain == "HiYo")
    precondition(merged.marks.contains { $0.type == .bold && $0.start == 0 && $0.end == 2 })
    precondition(merged.marks.contains { $0.type == .italic && $0.start == 2 && $0.end == 4 })
}

func checkConvertBetweenRichTypesPreservesRichText() {
    let now = Date(timeIntervalSince1970: 1_700_000_540)
    let pageID = UUID(uuidString: "00000000-0000-0000-0000-000000000541")!
    let blockID = UUID(uuidString: "00000000-0000-0000-0000-000000000542")!
    let rich = RichText(plain: "Styled", marks: [TextMark(type: .bold, start: 0, end: 6, href: nil)])
    var state = ProjectState.sample(pages: [(pageID, nil, "Convert Rich")])
    state.pageDocuments[pageID] = PageDocument(
        pageID: pageID,
        contentVersion: 1,
        blocks: [
            Block(id: blockID, content: .paragraph(text: rich), createdAt: now, updatedAt: now)
        ]
    )

    let convert = BlockCommands.convertBlockType(
        pageID: pageID,
        blockID: blockID,
        kind: .heading2,
        preservedRichText: rich,
        now: now,
        in: &state
    )
    precondition(convert.succeeded)
    precondition(state.pageDocuments[pageID]!.blocks[0].content == .heading(level: .two, text: rich))
}

func checkConvertToCodeKeepsPlainOnly() {
    let now = Date(timeIntervalSince1970: 1_700_000_550)
    let pageID = UUID(uuidString: "00000000-0000-0000-0000-000000000551")!
    let blockID = UUID(uuidString: "00000000-0000-0000-0000-000000000552")!
    let rich = RichText(plain: "Bold", marks: [TextMark(type: .bold, start: 0, end: 4, href: nil)])
    var state = ProjectState.sample(pages: [(pageID, nil, "Code Plain")])
    state.pageDocuments[pageID] = PageDocument(
        pageID: pageID,
        contentVersion: 1,
        blocks: [
            Block(id: blockID, content: .heading(level: .one, text: rich), createdAt: now, updatedAt: now)
        ]
    )

    let convert = BlockCommands.convertBlockType(
        pageID: pageID,
        blockID: blockID,
        kind: .code,
        preservedRichText: rich,
        now: now,
        in: &state
    )
    precondition(convert.succeeded)
    precondition(state.pageDocuments[pageID]!.blocks[0].content == .code(language: nil, text: "Bold"))
}

private extension ProjectState {
    var homePageIDForChecks: UUID {
        manifest.pages[0].id
    }

    static func sampleWithTwoParagraphs() -> ProjectState {
        let pageID = UUID(uuidString: "00000000-0000-0000-0000-000000000501")!
        let firstID = UUID(uuidString: "00000000-0000-0000-0000-000000000502")!
        let secondID = UUID(uuidString: "00000000-0000-0000-0000-000000000503")!
        let now = Date(timeIntervalSince1970: 1_700_000_500)
        var state = ProjectState.sample(pages: [(pageID, nil, "Home")])
        state.pageDocuments[pageID] = PageDocument(
            pageID: pageID,
            contentVersion: 1,
            blocks: [
                Block(id: firstID, content: .paragraph(text: .plain("Hello")), createdAt: now, updatedAt: now),
                Block(id: secondID, content: .paragraph(text: .plain("World")), createdAt: now, updatedAt: now)
            ]
        )
        return state
    }
}
