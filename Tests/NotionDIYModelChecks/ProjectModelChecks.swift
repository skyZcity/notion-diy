import Foundation
import NotionDIYCore

func runProjectModelChecks() throws {
    let timestamp = Date(timeIntervalSince1970: 1_700_000_000)
    let pageID = fixedUUID("00000000-0000-0000-0000-000000000001")
    let nestedBlockID = fixedUUID("00000000-0000-0000-0000-000000000011")

    let blocks = [
        Block(
            id: fixedUUID("00000000-0000-0000-0000-000000000010"),
            content: .paragraph("Overview"),
            children: [
                Block(
                    id: nestedBlockID,
                    content: .quote("Nested quote"),
                    createdAt: timestamp,
                    updatedAt: timestamp
                )
            ],
            createdAt: timestamp,
            updatedAt: timestamp
        ),
        Block(
            id: fixedUUID("00000000-0000-0000-0000-000000000012"),
            content: .heading(level: .two, text: "Details"),
            createdAt: timestamp,
            updatedAt: timestamp
        ),
        Block(
            id: fixedUUID("00000000-0000-0000-0000-000000000013"),
            content: .bulletedListItem("Bullet"),
            createdAt: timestamp,
            updatedAt: timestamp
        ),
        Block(
            id: fixedUUID("00000000-0000-0000-0000-000000000014"),
            content: .numberedListItem("Number"),
            createdAt: timestamp,
            updatedAt: timestamp
        ),
        Block(
            id: fixedUUID("00000000-0000-0000-0000-000000000015"),
            content: .task(text: "Ship", isCompleted: false),
            createdAt: timestamp,
            updatedAt: timestamp
        ),
        Block(
            id: fixedUUID("00000000-0000-0000-0000-000000000016"),
            content: .code(language: "swift", source: "let value = 1"),
            createdAt: timestamp,
            updatedAt: timestamp
        ),
        Block(
            id: fixedUUID("00000000-0000-0000-0000-000000000017"),
            content: .designTask("Refine spacing"),
            createdAt: timestamp,
            updatedAt: timestamp
        ),
        Block(
            id: fixedUUID("00000000-0000-0000-0000-000000000018"),
            content: .prototypeReference(pageID),
            createdAt: timestamp,
            updatedAt: timestamp
        ),
        Block(
            id: fixedUUID("00000000-0000-0000-0000-000000000019"),
            content: .heading(level: .three, text: "Summary"),
            createdAt: timestamp,
            updatedAt: timestamp
        )
    ]

    let undoStack: [BlockHistoryEntry] = [
        .inserted(blocks[0]),
        .deleted(block: blocks[1], parentID: blocks[0].id, position: 0),
        .moved(blockID: blocks[2].id, previousParentID: nil, previousPosition: 1),
        .updated(blockID: blocks[3].id, previousContent: .numberedListItem("Earlier"))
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
    try check(decodedDocument.blocks[0].children[0].content == .quote("Nested quote"), "Nested block content should survive decoding")
    try check(
        document.flattenedBlocks.map(\.id) == [blocks[0].id, nestedBlockID] + blocks.dropFirst().map(\.id),
        "Flattened blocks should use depth-first pre-order"
    )
    let flattenedIDs = document.flattenedBlocks.map(\.id)
    try check(Set(flattenedIDs).count == flattenedIDs.count, "Fixture block IDs should be unique")
    try check(decodedDocument.undoStack == undoStack, "Undo history should survive a JSON round trip")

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
    let snapshotData = try JSONEncoder.projectEncoder.encode(snapshot)
    let decodedSnapshot = try JSONDecoder.projectDecoder.decode(ProjectSnapshot.self, from: snapshotData)
    try check(decodedSnapshot == snapshot, "ProjectSnapshot should survive a JSON round trip")

    let json = try checkJSONText(documentData)
    try check(json.contains("\n"), "Project JSON should be pretty printed")
    try check(ProjectManifest.currentSchemaVersion == 1, "Project schema version should start at 1")
    try check(PageDocument.currentSchemaVersion == 1, "Page document schema version should start at 1")
    try check(HeadingLevel.allCases.map(\.rawValue) == [1, 2, 3], "Heading levels should use stable integer values")
}

private func checkJSONText(_ data: Data) throws -> String {
    guard let value = String(data: data, encoding: .utf8) else {
        throw CheckFailure(description: "Encoded project JSON should be UTF-8")
    }
    return value
}
