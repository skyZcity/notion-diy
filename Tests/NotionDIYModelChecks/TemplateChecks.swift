import Foundation
import NotionDIYCore

func runTemplateChecks() throws {
    try checkPageTemplateRoundTrip()
    try checkDatabaseTemplateStripsRowsAndRemaps()
    try checkTemplatePersistenceRoundTrip()
    try checkTemplatePackExportImport()
}

private func checkPageTemplateRoundTrip() throws {
    var state = ProjectState.sample(pages: [
        (UUID(uuidString: "00000000-0000-0000-0000-000000000001")!, nil, "Home")
    ])
    let pageID = state.manifest.pages[0].id
    let blockID = UUID(uuidString: "00000000-0000-0000-0000-0000000000b1")!
    state.pageDocuments[pageID] = PageDocument(
        pageID: pageID,
        contentVersion: 1,
        blocks: [
            Block(
                id: blockID,
                content: .paragraph(text: .plain("Hello template")),
                children: [],
                createdAt: Date(timeIntervalSince1970: 1_700_000_000),
                updatedAt: Date(timeIntervalSince1970: 1_700_000_000)
            )
        ]
    )

    let templateID = UUID(uuidString: "00000000-0000-0000-0000-0000000000a1")!
    let save = TemplateCommands.savePageAsTemplate(
        pageID: pageID,
        name: "Greeting",
        templateID: templateID,
        now: Date(timeIntervalSince1970: 1_700_000_100),
        in: &state
    )
    precondition(save.succeeded, "savePageAsTemplate should succeed")
    precondition(state.templateDocuments[templateID]?.blocks.count == 1, "template keeps blocks")

    let newPageID = UUID(uuidString: "00000000-0000-0000-0000-0000000000a2")!
    let create = TemplateCommands.createFromTemplate(
        templateID: templateID,
        parentID: nil,
        pageID: newPageID,
        now: Date(timeIntervalSince1970: 1_700_000_200),
        in: &state
    )
    precondition(create.succeeded, "createFromTemplate page should succeed")
    let newBlocks = state.pageDocuments[newPageID]?.blocks ?? []
    precondition(newBlocks.count == 1, "materialized page has blocks")
    precondition(newBlocks[0].id != blockID, "block IDs remapped")
    if case .paragraph(let text) = newBlocks[0].content {
        precondition(text.plain == "Hello template", "block text preserved")
    } else {
        throw CheckFailure(description: "expected paragraph block")
    }
}

private func checkDatabaseTemplateStripsRowsAndRemaps() throws {
    var state = ProjectState.sample(pages: [
        (UUID(uuidString: "00000000-0000-0000-0000-000000000001")!, nil, "Home")
    ])
    let pageID = UUID(uuidString: "00000000-0000-0000-0000-0000000000d0")!
    let databaseID = UUID(uuidString: "00000000-0000-0000-0000-0000000000db")!
    let createDB = ProjectCommands.createDatabasePage(
        title: "Tasks",
        parentID: nil,
        pageID: pageID,
        databaseID: databaseID,
        in: &state
    )
    precondition(createDB.succeeded)

    guard var document = state.databaseDocuments[databaseID] else {
        throw CheckFailure(description: "missing database")
    }
    let titleProp = document.sortedProperties.first { $0.type == .title }!
    var row = DatabaseRow(position: 0)
    row.setCell(.title("Should not persist in template"), for: titleProp.id)
    document.rows = [row]
    state.databaseDocuments[databaseID] = document

    let templateID = UUID(uuidString: "00000000-0000-0000-0000-0000000000a3")!
    let save = TemplateCommands.saveDatabaseAsTemplate(
        pageID: pageID,
        name: "Task Schema",
        templateID: templateID,
        in: &state
    )
    precondition(save.succeeded)
    precondition(state.templateDocuments[templateID]?.database?.rows.isEmpty == true, "rows stripped")
    precondition(state.databaseDocuments[databaseID]?.rows.count == 1, "live rows untouched")

    let newPageID = UUID(uuidString: "00000000-0000-0000-0000-0000000000a4")!
    let newDatabaseID = UUID(uuidString: "00000000-0000-0000-0000-0000000000a5")!
    let create = TemplateCommands.createFromTemplate(
        templateID: templateID,
        parentID: nil,
        pageID: newPageID,
        databaseID: newDatabaseID,
        in: &state
    )
    precondition(create.succeeded)
    guard let remapped = state.databaseDocuments[newDatabaseID] else {
        throw CheckFailure(description: "remapped database missing")
    }
    precondition(remapped.id == newDatabaseID)
    precondition(remapped.pageID == newPageID)
    precondition(remapped.rows.isEmpty)
    precondition(remapped.properties.count == document.properties.count)
    let oldIDs = Set(document.properties.map(\.id))
    let newIDs = Set(remapped.properties.map(\.id))
    precondition(oldIDs.isDisjoint(with: newIDs), "property IDs remapped")
}

private func checkTemplatePersistenceRoundTrip() throws {
    let root = FileManager.default.temporaryDirectory
        .appendingPathComponent("notiondiy-tpl-check-\(UUID().uuidString)", isDirectory: true)
    let packageURL = root.appendingPathComponent("Demo.notdiy", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: root) }

    let homePageID = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
    var state = try ProjectPackageWriter.createDefaultProject(
        at: packageURL,
        title: "Template Demo",
        now: Date(timeIntervalSince1970: 1_700_000_100),
        id: UUID(uuidString: "00000000-0000-0000-0000-000000000200")!,
        homePageID: homePageID
    )

    let templateID = UUID(uuidString: "00000000-0000-0000-0000-0000000000a6")!
    let save = TemplateCommands.savePageAsTemplate(
        pageID: homePageID,
        name: "Home Snapshot",
        templateID: templateID,
        in: &state
    )
    precondition(save.succeeded)

    try ProjectPackageWriter.save(
        dirtyManifest: false,
        dirtyPageIDs: [],
        dirtyDesignIDs: [],
        dirtyDatabaseIDs: [],
        dirtyTemplateIDs: [templateID],
        from: state,
        packageURL: packageURL
    )

    let reloaded = try ProjectPackageReader.load(from: packageURL)
    guard let template = reloaded.templateDocuments[templateID] else {
        throw CheckFailure(description: "reloaded template missing")
    }
    precondition(template.name == "Home Snapshot")
    precondition(template.kind == .page)

    let templatesDir = packageURL.appendingPathComponent(
        ProjectPackagePaths.templatesDirectoryName,
        isDirectory: true
    )
    precondition(
        FileManager.default.fileExists(atPath: templatesDir.path),
        "templates/ directory should exist"
    )
}

private func checkTemplatePackExportImport() throws {
    let root = FileManager.default.temporaryDirectory
        .appendingPathComponent("notiondiy-tpl-pack-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }

    let templateID = UUID(uuidString: "00000000-0000-0000-0000-0000000000b1")!
    let template = TemplateDocument(
        id: templateID,
        name: "Packable",
        kind: .page,
        blocks: [
            Block(
                id: UUID(uuidString: "00000000-0000-0000-0000-0000000000b2")!,
                content: .paragraph(text: .plain("Packed")),
                children: [],
                createdAt: Date(timeIntervalSince1970: 1_700_000_000),
                updatedAt: Date(timeIntervalSince1970: 1_700_000_000)
            )
        ],
        createdAt: Date(timeIntervalSince1970: 1_700_000_000),
        updatedAt: Date(timeIntervalSince1970: 1_700_000_000)
    )

    switch TemplatePackIO.makePack(name: "", templates: [template]) {
    case .success:
        throw CheckFailure(description: "empty pack name should fail")
    case .failure(let error):
        precondition(error == .emptyName)
    }

    let pack = try TemplatePackIO.makePack(name: "Demo Pack", templates: [template]).get()
    let fileURL = root.appendingPathComponent("demo.\(TemplatePackDocument.fileExtension)")
    try TemplatePackIO.write(pack, to: fileURL)

    let reloaded = try TemplatePackIO.read(from: fileURL)
    precondition(reloaded.templates.count == 1)
    precondition(reloaded.templates[0].id == templateID)

    let prepared = TemplatePackIO.templatesPreparedForImport(from: reloaded)
    precondition(prepared.count == 1)
    precondition(prepared[0].id != templateID, "import remaps template id")
    precondition(prepared[0].name == "Packable")

    var state = ProjectState.sample(pages: [
        (UUID(uuidString: "00000000-0000-0000-0000-000000000001")!, nil, "Home")
    ])
    state.templateDocuments[templateID] = template
    let imported = TemplateCommands.importTemplates(prepared, in: &state)
    precondition(imported.succeeded)
    precondition(state.templateDocuments.count == 2)
    precondition(state.templateDocuments[prepared[0].id] != nil)
}

private extension Result where Failure == TemplatePackError {
    func get() throws -> Success {
        switch self {
        case .success(let value):
            return value
        case .failure(let error):
            throw CheckFailure(description: String(describing: error))
        }
    }
}
