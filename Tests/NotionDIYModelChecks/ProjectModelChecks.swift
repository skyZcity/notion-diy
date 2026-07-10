import Foundation
import NotionDIYCore

func runProjectModelChecks() throws {
    let timestamp = Date(timeIntervalSince1970: 1_700_000_000)
    let pageID = fixedUUID("00000000-0000-0000-0000-000000000001")
    let nestedBlockID = fixedUUID("00000000-0000-0000-0000-000000000011")

    let blocks = [
        Block(
            id: fixedUUID("00000000-0000-0000-0000-000000000010"),
            content: .paragraph(text: .plain("Overview")),
            children: [
                Block(
                    id: nestedBlockID,
                    content: .quote(text: .plain("Nested quote")),
                    createdAt: timestamp,
                    updatedAt: timestamp
                )
            ],
            createdAt: timestamp,
            updatedAt: timestamp
        ),
        Block(
            id: fixedUUID("00000000-0000-0000-0000-000000000012"),
            content: .heading(level: .two, text: .plain("Details")),
            createdAt: timestamp,
            updatedAt: timestamp
        ),
        Block(
            id: fixedUUID("00000000-0000-0000-0000-000000000013"),
            content: .bulletedListItem(text: .plain("Bullet")),
            createdAt: timestamp,
            updatedAt: timestamp
        ),
        Block(
            id: fixedUUID("00000000-0000-0000-0000-000000000014"),
            content: .numberedListItem(text: .plain("Number")),
            createdAt: timestamp,
            updatedAt: timestamp
        ),
        Block(
            id: fixedUUID("00000000-0000-0000-0000-000000000015"),
            content: .task(text: .plain("Ship"), isCompleted: false),
            createdAt: timestamp,
            updatedAt: timestamp
        ),
        Block(
            id: fixedUUID("00000000-0000-0000-0000-000000000016"),
            content: .code(language: nil, text: "let value = 1"),
            createdAt: timestamp,
            updatedAt: timestamp
        ),
        Block(
            id: fixedUUID("00000000-0000-0000-0000-000000000017"),
            content: .designTask(prompt: "Refine spacing"),
            createdAt: timestamp,
            updatedAt: timestamp
        ),
        Block(
            id: fixedUUID("00000000-0000-0000-0000-000000000018"),
            content: .prototypeReference(designDocumentID: pageID, isResolved: false),
            createdAt: timestamp,
            updatedAt: timestamp
        ),
        Block(
            id: fixedUUID("00000000-0000-0000-0000-000000000019"),
            content: .heading(level: .three, text: .plain("Summary")),
            createdAt: timestamp,
            updatedAt: timestamp
        )
    ]

    let undoStack: [PageUndoEntry] = [
        PageUndoEntry(blocks: [blocks[0]]),
        PageUndoEntry(blocks: Array(blocks.prefix(2))),
        PageUndoEntry(blocks: Array(blocks.prefix(3)))
    ]
    let document = PageDocument(
        pageID: pageID,
        contentVersion: 3,
        blocks: blocks,
        undoStack: undoStack
    )

    let documentData = try JSONEncoder.projectEncoder.encode(document)
    let decodedDocument = try JSONDecoder.projectDecoder.decode(PageDocument.self, from: documentData)
    try check(decodedDocument == document, "PageDocument should survive a JSON round trip")
    try check(decodedDocument.blocks[0].children[0].content == .quote(text: .plain("Nested quote")), "Nested block content should survive decoding")
    try check(
        document.flattenedBlocks.map(\.id) == [blocks[0].id, nestedBlockID] + blocks.dropFirst().map(\.id),
        "Flattened blocks should use depth-first pre-order"
    )
    let flattenedIDs = document.flattenedBlocks.map(\.id)
    try check(Set(flattenedIDs).count == flattenedIDs.count, "Fixture block IDs should be unique")
    try check(decodedDocument.undoStack == undoStack, "Undo history should survive a JSON round trip")
    guard case let .code(language: language, text: text) = decodedDocument.blocks[5].content else {
        throw CheckFailure(description: "Code content should retain its labeled associated values")
    }
    try check(language == nil, "Code content should round trip a nil language")
    try check(text == "let value = 1", "Code content should round trip its text")
    guard case let .prototypeReference(designDocumentID: designDocumentID, isResolved: isResolved) = decodedDocument.blocks[7].content else {
        throw CheckFailure(description: "Prototype reference should retain its designDocumentID and isResolved labels")
    }
    try check(designDocumentID == pageID, "Prototype reference should round trip its document ID")
    try check(isResolved == false, "Unresolved prototype reference should remain unresolved after a JSON round trip")
    try check(
        decodedDocument.undoStack[0].blocks.map(\.id) == [blocks[0].id],
        "Page undo snapshots should round trip their block IDs"
    )

    let page = PageRecord(
        id: pageID,
        title: "Home",
        parentID: nil,
        position: 0,
        createdAt: timestamp,
        updatedAt: timestamp
    )
    let trashed = TrashedPageRecord(
        page: page,
        originalParentID: fixedUUID("00000000-0000-0000-0000-000000000002"),
        originalPosition: 2,
        deletedAt: timestamp
    )
    let manifest = ProjectManifest(
        id: fixedUUID("00000000-0000-0000-0000-000000000003"),
        title: "Local Project",
        createdAt: timestamp,
        updatedAt: timestamp,
        pages: [page],
        trash: [trashed]
    )
    let manifestData = try JSONEncoder.projectEncoder.encode(manifest)
    let decodedManifest = try JSONDecoder.projectDecoder.decode(ProjectManifest.self, from: manifestData)
    try check(decodedManifest == manifest, "ProjectManifest should survive a JSON round trip")
    try check(decodedManifest.trash[0].id == page.id, "Trashed page ID should forward its page ID")

    let snapshot = ProjectSnapshot(
        manifest: manifest,
        pages: [pageID: document],
        trashedPages: [trashed.id: document]
    )
    try check(snapshot.manifest == manifest, "ProjectSnapshot should retain its manifest")
    try check(snapshot.pages[pageID] == document, "ProjectSnapshot should retain page documents")
    try check(snapshot.trashedPages[trashed.id] == document, "ProjectSnapshot should retain trashed page documents")

    let json = try checkJSONText(documentData)
    try check(json.contains("\n"), "Project JSON should be pretty printed")
    try check(json.contains("\"text\""), "BlockContent JSON should use named text keys")
    try check(json.contains("\"prompt\""), "Design task JSON should use a named prompt key")
    try check(!json.contains("\"_0\""), "BlockContent JSON should not use positional _0 keys")
    try check(ProjectManifest.currentSchemaVersion == 1, "Project schema version should stay at 1")
    try check(PageDocument.currentSchemaVersion == 3, "Page document schema version should be 3")
    try check(HeadingLevel.allCases.map(\.rawValue) == [1, 2, 3], "Heading levels should use stable integer values")

    try checkPageMoveRejectsCycles()
    try checkPageMoveKeepsSiblingPositionsContiguous()
    try checkTrashPagePreservesSubtreeRelationships()
    try checkRestorePageFallsBackToRootWhenParentMissing()
    try checkValidatePageTreeReportsDuplicateIDWithoutCrashing()
    try checkRestorePageBringsBackEntireTrashedSubtree()
    try checkCreatePageRejectsEmptyTitle()
    try checkRenamePageRejectsMissingTarget()
    try checkNormalizePositionsBreaksTiesByUUID()
    try checkBlockDeleteAndUndoPreservesSubtree()
    try checkMoveBlockRejectsCycles()
    try checkMoveBlockPreservesSubtree()
    try checkUndoLastBlockChangeFailsOnEmptyStack()
    try checkInsertBlockRejectsDuplicateNestedIDs()
    try checkUnresolvedPrototypeReferenceStaysUnresolved()
}

func checkPageMoveRejectsCycles() throws {
    let root = UUID(uuidString: "00000000-0000-0000-0000-000000000201")!
    let child = UUID(uuidString: "00000000-0000-0000-0000-000000000202")!
    var state = ProjectState.sample(pages: [
        (root, nil, "Root"),
        (child, root, "Child")
    ])

    let result = ProjectCommands.movePage(id: root, newParentID: child, newPosition: 0, in: &state)
    try check(result.isFailure, "Moving a page under its descendant must fail")
    try check(result.error == .cycleDetected, "Cycle moves should report cycleDetected")
}

func checkPageMoveKeepsSiblingPositionsContiguous() throws {
    let a = UUID(uuidString: "00000000-0000-0000-0000-000000000211")!
    let b = UUID(uuidString: "00000000-0000-0000-0000-000000000212")!
    let c = UUID(uuidString: "00000000-0000-0000-0000-000000000213")!
    var state = ProjectState.sample(pages: [
        (a, nil, "A"),
        (b, nil, "B"),
        (c, nil, "C")
    ])

    let result = ProjectCommands.movePage(id: c, newParentID: nil, newPosition: 0, in: &state)
    try check(result.succeeded, "Reordering siblings should succeed")

    let roots = state.manifest.pages
        .filter { $0.parentID == nil }
        .sorted { $0.position < $1.position }
    try check(roots.map(\.id) == [c, a, b], "Moved page should land at the requested sibling index")
    try check(roots.map(\.position) == [0, 1, 2], "Sibling positions should stay contiguous after movePage")
}

func checkTrashPagePreservesSubtreeRelationships() throws {
    let root = UUID(uuidString: "00000000-0000-0000-0000-000000000221")!
    let child = UUID(uuidString: "00000000-0000-0000-0000-000000000222")!
    let grandchild = UUID(uuidString: "00000000-0000-0000-0000-000000000223")!
    var state = ProjectState.sample(pages: [
        (root, nil, "Root"),
        (child, root, "Child"),
        (grandchild, child, "Grandchild")
    ])

    let result = ProjectCommands.trashPage(id: root, in: &state)
    try check(result.succeeded, "Trashing a page subtree should succeed")
    try check(
        result.movedToTrash == Set([root, child, grandchild]),
        "Trash should move the whole descendant subtree"
    )
    try check(state.manifest.pages.isEmpty, "Active pages should be empty after trashing the only root")
    try check(state.manifest.trash.count == 3, "Trash index should contain the whole subtree")

    let trashedChild = state.manifest.trash.first { $0.id == child }
    let trashedGrandchild = state.manifest.trash.first { $0.id == grandchild }
    try check(trashedChild?.page.parentID == root, "Trashed child should keep its parent relationship")
    try check(trashedGrandchild?.page.parentID == child, "Trashed grandchild should keep its parent relationship")
}

func checkRestorePageFallsBackToRootWhenParentMissing() throws {
    let missingParent = UUID(uuidString: "00000000-0000-0000-0000-000000000231")!
    let orphan = UUID(uuidString: "00000000-0000-0000-0000-000000000232")!
    let existingRoot = UUID(uuidString: "00000000-0000-0000-0000-000000000233")!
    var state = ProjectState.sample(pages: [
        (existingRoot, nil, "Existing")
    ])

    let now = Date(timeIntervalSince1970: 1_700_000_100)
    let orphanRecord = PageRecord(
        id: orphan,
        title: "Orphan",
        parentID: missingParent,
        position: 0,
        createdAt: now,
        updatedAt: now
    )
    state.manifest.trash.append(
        TrashedPageRecord(
            page: orphanRecord,
            originalParentID: missingParent,
            originalPosition: 0,
            deletedAt: now
        )
    )
    state.pageDocuments[orphan] = PageDocument(
        pageID: orphan,
        contentVersion: 1,
        blocks: []
    )

    let result = ProjectCommands.restorePage(id: orphan, in: &state)
    try check(result.succeeded, "Restoring a page with a missing parent should succeed")
    try check(result.restoredFromTrash == [orphan], "Restore should report the restored page")

    let restored = state.manifest.pages.first { $0.id == orphan }
    try check(restored?.parentID == nil, "Missing original parent should restore to root")
    try check(restored?.position == 1, "Missing original parent should append at the root end")
}

func checkValidatePageTreeReportsDuplicateIDWithoutCrashing() throws {
    let now = Date(timeIntervalSince1970: 1_700_000_000)
    let duplicateID = UUID(uuidString: "00000000-0000-0000-0000-000000000241")!
    let pages = [
        PageRecord(id: duplicateID, title: "A", parentID: nil, position: 0, createdAt: now, updatedAt: now),
        PageRecord(id: duplicateID, title: "B", parentID: nil, position: 1, createdAt: now, updatedAt: now)
    ]
    let manifest = ProjectManifest(
        id: UUID(uuidString: "00000000-0000-0000-0000-000000000240")!,
        title: "Dupes",
        createdAt: now,
        updatedAt: now,
        pages: pages,
        trash: []
    )

    let errors = ProjectValidation.validatePageTree(manifest)
    try check(errors.contains(.duplicateID), "Duplicate page IDs should report duplicateID without crashing")
}

func checkRestorePageBringsBackEntireTrashedSubtree() throws {
    let root = UUID(uuidString: "00000000-0000-0000-0000-000000000251")!
    let child = UUID(uuidString: "00000000-0000-0000-0000-000000000252")!
    let grandchild = UUID(uuidString: "00000000-0000-0000-0000-000000000253")!
    var state = ProjectState.sample(pages: [
        (root, nil, "Root"),
        (child, root, "Child"),
        (grandchild, child, "Grandchild")
    ])

    let trashResult = ProjectCommands.trashPage(id: root, in: &state)
    try check(trashResult.succeeded, "Trashing the parent subtree should succeed before restore")

    let restoreResult = ProjectCommands.restorePage(id: root, in: &state)
    try check(restoreResult.succeeded, "Restoring a trashed parent should succeed")
    try check(
        restoreResult.restoredFromTrash == Set([root, child, grandchild]),
        "restoredFromTrash should include the full descendant subtree"
    )
    try check(state.manifest.trash.isEmpty, "Trash should be empty after restoring the subtree root")
    try check(Set(state.manifest.pages.map(\.id)) == Set([root, child, grandchild]), "All subtree pages should return to active pages")

    let restoredChild = state.manifest.pages.first { $0.id == child }
    let restoredGrandchild = state.manifest.pages.first { $0.id == grandchild }
    try check(restoredChild?.parentID == root, "Restored child parentID should still point within the subtree")
    try check(restoredGrandchild?.parentID == child, "Restored grandchild parentID should still point within the subtree")
}

func checkCreatePageRejectsEmptyTitle() throws {
    var state = ProjectState.sample(pages: [
        (UUID(uuidString: "00000000-0000-0000-0000-000000000261")!, nil, "Root")
    ])
    let result = ProjectCommands.createPage(title: "   ", parentID: nil, in: &state)
    try check(result.isFailure, "Creating a page with a blank title must fail")
    try check(result.error == .emptyTitle, "Blank titles should report emptyTitle")
}

func checkRenamePageRejectsMissingTarget() throws {
    var state = ProjectState.sample(pages: [
        (UUID(uuidString: "00000000-0000-0000-0000-000000000271")!, nil, "Root")
    ])
    let missing = UUID(uuidString: "00000000-0000-0000-0000-000000000272")!
    let result = ProjectCommands.renamePage(id: missing, newTitle: "Nope", in: &state)
    try check(result.isFailure, "Renaming a missing page must fail")
    try check(result.error == .targetNotFound, "Missing rename targets should report targetNotFound")
}

func checkNormalizePositionsBreaksTiesByUUID() throws {
    let now = Date(timeIntervalSince1970: 1_700_000_000)
    let lower = UUID(uuidString: "00000000-0000-0000-0000-000000000281")!
    let higher = UUID(uuidString: "00000000-0000-0000-0000-000000000282")!
    let anchor = UUID(uuidString: "00000000-0000-0000-0000-000000000283")!
    var state = ProjectState(
        manifest: ProjectManifest(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000000280")!,
            title: "Ties",
            createdAt: now,
            updatedAt: now,
            pages: [
                PageRecord(id: higher, title: "Higher", parentID: nil, position: 0, createdAt: now, updatedAt: now),
                PageRecord(id: lower, title: "Lower", parentID: nil, position: 0, createdAt: now, updatedAt: now)
            ],
            trash: []
        ),
        pageDocuments: [
            higher: PageDocument(pageID: higher, contentVersion: 1, blocks: []),
            lower: PageDocument(pageID: lower, contentVersion: 1, blocks: [])
        ]
    )

    let result = ProjectCommands.createPage(
        title: "Anchor",
        parentID: nil,
        position: 2,
        now: now,
        id: anchor,
        in: &state
    )
    try check(result.succeeded, "Creating a sibling should succeed and normalize positions")

    let roots = state.manifest.pages
        .filter { $0.parentID == nil }
        .sorted { $0.position < $1.position }
    try check(
        roots.map(\.id) == [lower, higher, anchor],
        "Equal positions should break ties by ascending UUID during normalizePositions"
    )
}

func checkBlockDeleteAndUndoPreservesSubtree() throws {
    let now = Date(timeIntervalSince1970: 1_700_000_300)
    let pageID = UUID(uuidString: "00000000-0000-0000-0000-000000000301")!
    let parentBlockID = UUID(uuidString: "00000000-0000-0000-0000-000000000302")!
    let childBlockID = UUID(uuidString: "00000000-0000-0000-0000-000000000303")!
    var state = ProjectState.sample(pages: [(pageID, nil, "Blocks")])
    state.pageDocuments[pageID] = PageDocument(
        pageID: pageID,
        contentVersion: 1,
        blocks: [
            Block(
                id: parentBlockID,
                content: .paragraph(text: .plain("Parent")),
                children: [
                    Block(
                        id: childBlockID,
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

    let deleteResult = BlockCommands.deleteBlock(pageID: pageID, blockID: parentBlockID, in: &state)
    try check(deleteResult.succeeded, "Delete block should succeed")
    try check(deleteResult.dirtyPageIDs == [pageID], "Delete should mark the page dirty")
    try check(state.pageDocuments[pageID]?.blocks.isEmpty == true, "Deleted parent should remove the whole subtree from the page")
    try check(state.pageDocuments[pageID]?.contentVersion == 2, "Delete should bump contentVersion")

    let undoResult = BlockCommands.undoLastBlockChange(pageID: pageID, in: &state)
    try check(undoResult.succeeded, "Undo block change should succeed")
    try check(undoResult.dirtyPageIDs == [pageID], "Undo should mark the page dirty")

    let restored = state.pageDocuments[pageID]
    try check(restored?.blocks.count == 1, "Undone page should contain the parent block")
    try check(restored?.blocks[0].id == parentBlockID, "Undone parent block ID should match")
    try check(restored?.blocks[0].children.count == 1, "Undone block should keep its subtree")
    try check(restored?.blocks[0].children[0].id == childBlockID, "Undone child block ID should match")
    try check(restored?.contentVersion == 3, "Undo should bump contentVersion")
}

func checkMoveBlockRejectsCycles() throws {
    let now = Date(timeIntervalSince1970: 1_700_000_330)
    let pageID = UUID(uuidString: "00000000-0000-0000-0000-000000000331")!
    let parentID = UUID(uuidString: "00000000-0000-0000-0000-000000000332")!
    let childID = UUID(uuidString: "00000000-0000-0000-0000-000000000333")!
    var state = ProjectState.sample(pages: [(pageID, nil, "Cycles")])
    let originalBlocks = [
        Block(
            id: parentID,
            content: .paragraph(text: .plain("Parent")),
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
    state.pageDocuments[pageID] = PageDocument(
        pageID: pageID,
        contentVersion: 1,
        blocks: originalBlocks
    )

    let result = BlockCommands.moveBlock(
        pageID: pageID,
        blockID: parentID,
        newParentID: childID,
        newPosition: 0,
        now: now,
        in: &state
    )
    try check(result.isFailure, "Moving a block under its own descendant must fail")
    try check(result.error == .cycleDetected, "Cycle moves should report cycleDetected")
    try check(state.pageDocuments[pageID]?.blocks == originalBlocks, "Failed cycle move must not mutate blocks")
    try check(state.pageDocuments[pageID]?.contentVersion == 1, "Failed cycle move must not bump contentVersion")
    try check(state.pageDocuments[pageID]?.undoStack.isEmpty == true, "Failed cycle move must not push undo")
}

func checkMoveBlockPreservesSubtree() throws {
    let now = Date(timeIntervalSince1970: 1_700_000_340)
    let pageID = UUID(uuidString: "00000000-0000-0000-0000-000000000341")!
    let rootA = UUID(uuidString: "00000000-0000-0000-0000-000000000342")!
    let rootB = UUID(uuidString: "00000000-0000-0000-0000-000000000343")!
    let childID = UUID(uuidString: "00000000-0000-0000-0000-000000000344")!
    let grandChildID = UUID(uuidString: "00000000-0000-0000-0000-000000000345")!
    var state = ProjectState.sample(pages: [(pageID, nil, "Move")])
    state.pageDocuments[pageID] = PageDocument(
        pageID: pageID,
        contentVersion: 1,
        blocks: [
            Block(
                id: rootA,
                content: .paragraph(text: .plain("A")),
                children: [
                    Block(
                        id: childID,
                        content: .quote(text: .plain("Child")),
                        children: [
                            Block(
                                id: grandChildID,
                                content: .paragraph(text: .plain("Grandchild")),
                                createdAt: now,
                                updatedAt: now
                            )
                        ],
                        createdAt: now,
                        updatedAt: now
                    )
                ],
                createdAt: now,
                updatedAt: now
            ),
            Block(
                id: rootB,
                content: .paragraph(text: .plain("B")),
                createdAt: now,
                updatedAt: now
            )
        ]
    )

    let result = BlockCommands.moveBlock(
        pageID: pageID,
        blockID: childID,
        newParentID: rootB,
        newPosition: 0,
        now: now,
        in: &state
    )
    try check(result.succeeded, "Moving a block with children should succeed")
    try check(result.dirtyPageIDs == [pageID], "Move should mark the page dirty")

    let document = state.pageDocuments[pageID]
    try check(document?.blocks.map(\.id) == [rootA, rootB], "Root order should stay stable after nested move")
    try check(document?.blocks[0].children.isEmpty == true, "Source parent should lose the moved block")
    try check(document?.blocks[1].children.map(\.id) == [childID], "Target parent should receive the moved block")
    try check(
        document?.blocks[1].children[0].children.map(\.id) == [grandChildID],
        "Moved block should keep its subtree"
    )
    try check(document?.contentVersion == 2, "Move should bump contentVersion")
}

func checkUndoLastBlockChangeFailsOnEmptyStack() throws {
    let pageID = UUID(uuidString: "00000000-0000-0000-0000-000000000351")!
    var state = ProjectState.sample(pages: [(pageID, nil, "EmptyUndo")])
    state.pageDocuments[pageID] = PageDocument(
        pageID: pageID,
        contentVersion: 4,
        blocks: []
    )

    let before = state.pageDocuments[pageID]
    let result = BlockCommands.undoLastBlockChange(pageID: pageID, in: &state)
    try check(result.isFailure, "Undo with an empty stack must fail")
    try check(state.pageDocuments[pageID]?.contentVersion == before?.contentVersion, "Empty undo must not bump contentVersion")
    try check(state.pageDocuments[pageID]?.blocks == before?.blocks, "Empty undo must not mutate blocks")
    try check(state.pageDocuments[pageID]?.undoStack.isEmpty == true, "Empty undo must leave the stack empty")
}

func checkInsertBlockRejectsDuplicateNestedIDs() throws {
    let now = Date(timeIntervalSince1970: 1_700_000_310)
    let pageID = UUID(uuidString: "00000000-0000-0000-0000-000000000311")!
    let existingID = UUID(uuidString: "00000000-0000-0000-0000-000000000312")!
    var state = ProjectState.sample(pages: [(pageID, nil, "Dupes")])
    state.pageDocuments[pageID] = PageDocument(
        pageID: pageID,
        contentVersion: 1,
        blocks: [
            Block(
                id: existingID,
                content: .paragraph(text: .plain("Existing")),
                createdAt: now,
                updatedAt: now
            )
        ]
    )

    let duplicateNested = Block(
        id: UUID(uuidString: "00000000-0000-0000-0000-000000000313")!,
        content: .paragraph(text: .plain("Outer")),
        children: [
            Block(
                id: existingID,
                content: .quote(text: .plain("Duplicate nested ID")),
                createdAt: now,
                updatedAt: now
            )
        ],
        createdAt: now,
        updatedAt: now
    )

    let result = BlockCommands.insertBlock(
        pageID: pageID,
        block: duplicateNested,
        parentID: nil,
        position: 1,
        now: now,
        in: &state
    )
    try check(result.isFailure, "Inserting a nested duplicate block ID must fail")
    try check(result.error == .duplicateID, "Nested duplicate IDs should report duplicateID")
    try check(state.pageDocuments[pageID]?.blocks.count == 1, "Failed insert must not mutate blocks")
    try check(state.pageDocuments[pageID]?.contentVersion == 1, "Failed insert must not bump contentVersion")
}

func checkUnresolvedPrototypeReferenceStaysUnresolved() throws {
    let now = Date(timeIntervalSince1970: 1_700_000_320)
    let pageID = UUID(uuidString: "00000000-0000-0000-0000-000000000321")!
    let blockID = UUID(uuidString: "00000000-0000-0000-0000-000000000322")!
    let designID = UUID(uuidString: "00000000-0000-0000-0000-000000000323")!
    var state = ProjectState.sample(pages: [(pageID, nil, "Prototype")])
    state.pageDocuments[pageID] = PageDocument(pageID: pageID, contentVersion: 1, blocks: [])

    let insertResult = BlockCommands.insertBlock(
        pageID: pageID,
        block: Block(
            id: blockID,
            content: .prototypeReference(designDocumentID: designID, isResolved: false),
            createdAt: now,
            updatedAt: now
        ),
        parentID: nil,
        position: 0,
        now: now,
        in: &state
    )
    try check(insertResult.succeeded, "Inserting an unresolved prototype reference should succeed")

    let updateResult = BlockCommands.updateBlockContent(
        pageID: pageID,
        blockID: blockID,
        content: .prototypeReference(designDocumentID: designID, isResolved: false),
        now: now,
        in: &state
    )
    try check(updateResult.succeeded, "Updating an unresolved prototype reference should succeed")

    guard case let .prototypeReference(_, isResolved) = state.pageDocuments[pageID]?.blocks[0].content else {
        throw CheckFailure(description: "Block content should remain a prototype reference")
    }
    try check(isResolved == false, "Unresolved prototype references must stay unresolved after insert/update")
}

private func checkJSONText(_ data: Data) throws -> String {
    guard let value = String(data: data, encoding: .utf8) else {
        throw CheckFailure(description: "Encoded project JSON should be UTF-8")
    }
    return value
}
