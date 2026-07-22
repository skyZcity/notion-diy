import Foundation
import NotionDIYCore

func runPersistenceChecks() async throws {
    try checkAtomicWriterReplacesTargetContentOnSuccess()
    try checkAtomicWriterPreservesExistingFileOnFailure()
    try checkAtomicWriterSucceedsWithSpacedDirectory()
    try checkProjectPackagePaths()
    try checkProjectPackageRoundTrip()
    try checkProjectPackageSelectivePageWrite()
    try checkProjectPackageIgnoresTemporaryFiles()
    try checkProjectPackageRejectsUnsupportedSchema()
    try checkProjectPackageLoadsHealthyPagesWhenOneIsCorrupt()
    try checkProjectPackageSavesHealthyPagesWhenOneIsCorrupt()
    try checkProjectPackageTrashAndRestoreMoves()
    try checkIsValidPackageDetectsStructure()
    try checkPageSchemaV1MigratesToV2OnLoad()
    try checkPageSchemaV2MigratesToV3OnLoad()
    try await checkPageSchemaMigrationMarksSessionDirty()
    try checkManifestSchemaV1MigratesToV2OnLoad()
    try await checkManifestSchemaMigrationMarksSessionDirty()
    try checkDesignDocumentRoundTrip()
    try checkDesignSaveCreatesMissingDesignsDirectory()
}

func checkAtomicWriterReplacesTargetContentOnSuccess() throws {
    let directory = try makeTemporaryCheckDirectory(named: "atomic-success")
    defer { try? FileManager.default.removeItem(at: directory) }

    let target = directory.appendingPathComponent("project.json")
    try Data("{\"schemaVersion\":1}".utf8).write(to: target)

    let replacement = Data("{\"schemaVersion\":2,\"title\":\"updated\"}".utf8)
    try AtomicFileWriter.write(replacement, to: target)

    let written = try Data(contentsOf: target)
    try check(written == replacement, "Atomic writer success path must replace target with new data")
    let leftoverTemps = try temporaryFiles(in: directory)
    try check(leftoverTemps.isEmpty, "Atomic writer success path must leave no temporary files")
}

func checkAtomicWriterPreservesExistingFileOnFailure() throws {
    let directory = try makeTemporaryCheckDirectory(named: "atomic-failure")
    defer { try? FileManager.default.removeItem(at: directory) }

    let target = directory.appendingPathComponent("project.json")
    let original = Data("{\"schemaVersion\":1}".utf8)
    try original.write(to: target)

    do {
        try AtomicFileWriter.write(Data("not-json".utf8), to: target, simulateFailureAfterWrite: true)
        throw CheckFailure(description: "Expected simulated failure")
    } catch AtomicFileWriter.Error.simulatedFailure {
        let preserved = try Data(contentsOf: target)
        try check(preserved == original, "Atomic writer must preserve old file on failure")
        let leftoverTemps = try temporaryFiles(in: directory)
        try check(leftoverTemps.isEmpty, "Atomic writer failure path must leave no temporary files")
    }
}

func checkAtomicWriterSucceedsWithSpacedDirectory() throws {
    let parent = try makeTemporaryCheckDirectory(named: "atomic-spaced-parent")
    defer { try? FileManager.default.removeItem(at: parent) }

    let directory = parent.appendingPathComponent("project package dir", isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

    let target = directory.appendingPathComponent("project.json")
    try Data("old".utf8).write(to: target)

    let replacement = Data("new-with-spaces".utf8)
    try AtomicFileWriter.write(replacement, to: target)

    let written = try Data(contentsOf: target)
    try check(written == replacement, "Atomic writer must succeed when directory path contains spaces")
    let leftoverTemps = try temporaryFiles(in: directory)
    try check(leftoverTemps.isEmpty, "Spaced-path write must leave no temporary files")
}

func checkProjectPackagePaths() throws {
    let packageURL = URL(fileURLWithPath: "/tmp/Demo Project.notdiy", isDirectory: true)
    let pageID = fixedUUID("00000000-0000-4000-8000-00000000000A")

    try check(
        ProjectPackagePaths.manifestFileName == "project.json",
        "Manifest file name must be project.json"
    )
    try check(
        ProjectPackagePaths.pagesDirectoryName == "pages",
        "Pages directory name must be pages"
    )
    try check(
        ProjectPackagePaths.trashDirectoryName == "trash",
        "Trash directory name must be trash"
    )
    try check(
        ProjectPackagePaths.assetsDirectoryName == "assets",
        "Assets directory name must be assets"
    )
    try check(
        ProjectPackagePaths.designsDirectoryName == "designs",
        "Designs directory name must be designs"
    )
    try check(
        ProjectPackagePaths.manifestURL(in: packageURL).lastPathComponent == "project.json",
        "manifestURL must append project.json"
    )
    try check(
        ProjectPackagePaths.pageURL(pageID: pageID, in: packageURL, isTrashed: false).path
            .hasSuffix("/pages/\(pageID.uuidString.lowercased()).json"),
        "Active pageURL must live under pages/ with lowercase UUID"
    )
    try check(
        ProjectPackagePaths.pageURL(pageID: pageID, in: packageURL, isTrashed: true).path
            .hasSuffix("/trash/\(pageID.uuidString.lowercased()).json"),
        "Trashed pageURL must live under trash/ with lowercase UUID"
    )
}

func checkProjectPackageRoundTrip() throws {
    let packageURL = try makeTemporaryPackageURL()
    defer { try? FileManager.default.removeItem(at: packageURL) }

    let now = Date(timeIntervalSince1970: 1_700_000_000)
    let projectID = fixedUUID("00000000-0000-0000-0000-000000000301")
    let created = try ProjectPackageWriter.createDefaultProject(
        at: packageURL,
        title: "Demo",
        now: now,
        id: projectID
    )

    try check(created.manifest.id == projectID, "Created project must use injected id")
    try check(created.manifest.title == "Demo", "Created project must use title")
    try check(created.manifest.pages.count == 1, "Default project must include one home page")
    try check(created.pageDocuments.count == 1, "Default project must include one page document")

    let homeID = created.manifest.pages[0].id
    let home = try unwrap(created.pageDocuments[homeID], "Home page document must exist")
    try check(!home.blocks.isEmpty, "Default home page must include sample blocks")
    try check(
        home.blocks.contains(where: {
            if case .heading = $0.content { return true }
            return false
        }),
        "Sample blocks must include a heading"
    )
    try check(
        home.blocks.contains(where: {
            if case .paragraph = $0.content { return true }
            return false
        }),
        "Sample blocks must include a paragraph"
    )
    try check(
        home.blocks.contains(where: {
            if case .task = $0.content { return !$0.children.isEmpty }
            return false
        }),
        "Sample blocks must include a task with a child"
    )
    try check(
        home.blocks.contains(where: {
            if case .designTask = $0.content { return true }
            return false
        }),
        "Sample blocks must include a design task"
    )

    let fm = FileManager.default
    try check(fm.fileExists(atPath: ProjectPackagePaths.manifestURL(in: packageURL).path), "project.json must exist")
    try check(
        fm.fileExists(atPath: packageURL.appendingPathComponent("pages", isDirectory: true).path),
        "pages/ must exist"
    )
    try check(
        fm.fileExists(atPath: packageURL.appendingPathComponent("assets", isDirectory: true).path),
        "assets/ must exist"
    )
    try check(
        fm.fileExists(atPath: packageURL.appendingPathComponent("trash", isDirectory: true).path),
        "trash/ must exist"
    )
    try check(
        fm.fileExists(atPath: packageURL.appendingPathComponent("designs", isDirectory: true).path),
        "designs/ must exist"
    )
    try check(
        created.manifest.schemaVersion == ProjectManifest.currentSchemaVersion,
        "Created project manifest must use current schema version"
    )
    try check(
        fm.fileExists(
            atPath: ProjectPackagePaths.pageURL(pageID: homeID, in: packageURL, isTrashed: false).path
        ),
        "Home page JSON must exist under pages/"
    )

    let loaded = try ProjectPackageReader.load(from: packageURL)
    try check(loaded.manifest == created.manifest, "Loaded manifest must match created manifest")
    try check(loaded.pageDocuments.count == 1, "Default project must include one home page")
    try check(loaded.pageDocuments[homeID] == home, "Loaded home page must match created document")
    try check(loaded.pageIssues.isEmpty, "Healthy package must have no page issues")
}

func checkProjectPackageSelectivePageWrite() throws {
    let packageURL = try makeTemporaryPackageURL()
    defer { try? FileManager.default.removeItem(at: packageURL) }

    let now = Date(timeIntervalSince1970: 1_700_000_000)
    var state = try ProjectPackageWriter.createDefaultProject(
        at: packageURL,
        title: "Selective",
        now: now,
        id: fixedUUID("00000000-0000-0000-0000-000000000302")
    )

    let homeID = state.manifest.pages[0].id
    let secondID = fixedUUID("00000000-0000-0000-0000-000000000303")
    let createResult = ProjectCommands.createPage(
        title: "Second",
        parentID: nil,
        now: now,
        id: secondID,
        in: &state
    )
    try check(createResult.succeeded, "Creating second page must succeed")
    try ProjectPackageWriter.save(
        dirtyManifest: true,
        dirtyPageIDs: [secondID],
        from: state,
        packageURL: packageURL
    )

    let homeURL = ProjectPackagePaths.pageURL(pageID: homeID, in: packageURL, isTrashed: false)
    let secondURL = ProjectPackagePaths.pageURL(pageID: secondID, in: packageURL, isTrashed: false)
    let manifestURL = ProjectPackagePaths.manifestURL(in: packageURL)

    let homeBefore = try fileFingerprint(at: homeURL)
    let secondBefore = try fileFingerprint(at: secondURL)
    let manifestBefore = try fileFingerprint(at: manifestURL)

    // Ensure mtime resolution has room to change on subsequent writes.
    Thread.sleep(forTimeInterval: 1.05)

    state.pageDocuments[secondID]?.blocks = [
        Block(
            id: fixedUUID("00000000-0000-0000-0000-000000000304"),
            content: .paragraph(text: .plain("Updated second page")),
            createdAt: now,
            updatedAt: now
        )
    ]
    state.pageDocuments[secondID]?.contentVersion += 1
    state.manifest.updatedAt = Date(timeIntervalSince1970: 1_700_000_100)

    try ProjectPackageWriter.save(
        dirtyManifest: true,
        dirtyPageIDs: [secondID],
        from: state,
        packageURL: packageURL
    )

    let homeAfter = try fileFingerprint(at: homeURL)
    let secondAfter = try fileFingerprint(at: secondURL)
    let manifestAfter = try fileFingerprint(at: manifestURL)

    try check(homeAfter == homeBefore, "Unmodified page file must not be rewritten")
    try check(secondAfter != secondBefore, "Dirty page file must be rewritten")
    try check(manifestAfter != manifestBefore, "Dirty manifest must be rewritten")
}

func checkProjectPackageIgnoresTemporaryFiles() throws {
    let packageURL = try makeTemporaryPackageURL()
    defer { try? FileManager.default.removeItem(at: packageURL) }

    let state = try ProjectPackageWriter.createDefaultProject(
        at: packageURL,
        title: "Temps",
        now: Date(timeIntervalSince1970: 1_700_000_000),
        id: fixedUUID("00000000-0000-0000-0000-000000000305")
    )
    let homeID = state.manifest.pages[0].id

    let pagesDir = packageURL.appendingPathComponent("pages", isDirectory: true)
    let tmpURL = pagesDir.appendingPathComponent("orphan.tmp", isDirectory: false)
    try Data("{\"not\":\"a-page\"}".utf8).write(to: tmpURL)

    let loaded = try ProjectPackageReader.load(from: packageURL)
    try check(loaded.pageDocuments.keys.sorted(by: { $0.uuidString < $1.uuidString }) == [homeID],
              "Reader must ignore *.tmp and only load indexed pages")
    try check(loaded.pageIssues.isEmpty, "Temporary files must not create page issues")
}

func checkProjectPackageRejectsUnsupportedSchema() throws {
    let packageURL = try makeTemporaryPackageURL()
    defer { try? FileManager.default.removeItem(at: packageURL) }

    var state = try ProjectPackageWriter.createDefaultProject(
        at: packageURL,
        title: "Future",
        now: Date(timeIntervalSince1970: 1_700_000_000),
        id: fixedUUID("00000000-0000-0000-0000-000000000306")
    )

    state.manifest.schemaVersion = 99
    do {
        try ProjectPackageWriter.save(
            dirtyManifest: true,
            dirtyPageIDs: [],
            from: state,
            packageURL: packageURL
        )
        throw CheckFailure(description: "Save must reject unsupported schema")
    } catch ProjectPackageError.schemaUnsupported(let found, let supported) {
        try check(found == 99, "Unsupported schema found version must be 99")
        try check(supported == ProjectManifest.currentSchemaVersion, "Supported schema must be current")
    }

    // Corrupt on-disk manifest to a future schema and ensure open is blocked.
    var diskManifest = state.manifest
    diskManifest.schemaVersion = 99
    diskManifest.title = "Future"
    let data = try JSONEncoder.projectEncoder.encode(diskManifest)
    try AtomicFileWriter.write(data, to: ProjectPackagePaths.manifestURL(in: packageURL))

    do {
        _ = try ProjectPackageReader.load(from: packageURL)
        throw CheckFailure(description: "Load must reject unsupported schema")
    } catch ProjectPackageError.schemaUnsupported(let found, let supported) {
        try check(found == 99, "Load unsupported schema found version must be 99")
        try check(supported == ProjectManifest.currentSchemaVersion, "Load supported schema must be current")
    }
}

func checkProjectPackageLoadsHealthyPagesWhenOneIsCorrupt() throws {
    let packageURL = try makeTemporaryPackageURL()
    defer { try? FileManager.default.removeItem(at: packageURL) }

    let now = Date(timeIntervalSince1970: 1_700_000_000)
    var state = try ProjectPackageWriter.createDefaultProject(
        at: packageURL,
        title: "Partial",
        now: now,
        id: fixedUUID("00000000-0000-0000-0000-000000000307")
    )

    let homeID = state.manifest.pages[0].id
    let secondID = fixedUUID("00000000-0000-0000-0000-000000000308")
    let createResult = ProjectCommands.createPage(
        title: "Healthy",
        parentID: nil,
        now: now,
        id: secondID,
        in: &state
    )
    try check(createResult.succeeded, "Creating healthy page must succeed")
    try ProjectPackageWriter.save(
        dirtyManifest: true,
        dirtyPageIDs: [secondID],
        from: state,
        packageURL: packageURL
    )

    let corruptURL = ProjectPackagePaths.pageURL(pageID: homeID, in: packageURL, isTrashed: false)
    try Data("{not-json".utf8).write(to: corruptURL)

    let loaded = try ProjectPackageReader.load(from: packageURL)
    let loadedIDs = loaded.manifest.pages.map { $0.id }.sorted(by: uuidSort)
    try check(loadedIDs == [homeID, secondID].sorted(by: uuidSort),
              "Manifest must still list both pages")
    try check(loaded.pageDocuments[secondID] != nil, "Healthy page must still load")
    try check(loaded.pageDocuments[homeID] == nil, "Corrupt page must not appear in pageDocuments")
    try check(loaded.pageIssues[homeID] != nil, "Corrupt page must be recorded in pageIssues")
    try check(loaded.pageIssues[secondID] == nil, "Healthy page must not have issues")
}

func checkProjectPackageSavesHealthyPagesWhenOneIsCorrupt() throws {
    let packageURL = try makeTemporaryPackageURL()
    defer { try? FileManager.default.removeItem(at: packageURL) }

    let now = Date(timeIntervalSince1970: 1_700_000_000)
    var state = try ProjectPackageWriter.createDefaultProject(
        at: packageURL,
        title: "PartialSave",
        now: now,
        id: fixedUUID("00000000-0000-0000-0000-00000000030A")
    )

    let corruptPageID = state.manifest.pages[0].id
    let healthyPageID = fixedUUID("00000000-0000-0000-0000-00000000030B")
    let createResult = ProjectCommands.createPage(
        title: "Healthy",
        parentID: nil,
        now: now,
        id: healthyPageID,
        in: &state
    )
    try check(createResult.succeeded, "Creating healthy page must succeed")
    try ProjectPackageWriter.save(
        dirtyManifest: true,
        dirtyPageIDs: [healthyPageID],
        from: state,
        packageURL: packageURL
    )

    let corruptURL = ProjectPackagePaths.pageURL(pageID: corruptPageID, in: packageURL, isTrashed: false)
    let corruptPayload = Data("{not-json-corrupt-page".utf8)
    try corruptPayload.write(to: corruptURL)

    var loaded = try ProjectPackageReader.load(from: packageURL)
    try check(loaded.pageDocuments[healthyPageID] != nil, "Healthy page must load before save")
    try check(loaded.pageDocuments[corruptPageID] == nil, "Corrupt page must stay out of pageDocuments")
    try check(loaded.pageIssues[corruptPageID] != nil, "Corrupt page must remain diagnosed")

    let corruptBefore = try Data(contentsOf: corruptURL)
    try check(corruptBefore == corruptPayload, "Corrupt payload must be on disk before save")

    Thread.sleep(forTimeInterval: 1.05)

    loaded.pageDocuments[healthyPageID]?.blocks = [
        Block(
            id: fixedUUID("00000000-0000-0000-0000-00000000030C"),
            content: .paragraph(text: .plain("Healthy page updated while sibling is corrupt")),
            createdAt: now,
            updatedAt: now
        )
    ]
    loaded.pageDocuments[healthyPageID]?.contentVersion += 1
    loaded.manifest.updatedAt = Date(timeIntervalSince1970: 1_700_000_200)

    try ProjectPackageWriter.save(
        dirtyManifest: true,
        dirtyPageIDs: [healthyPageID],
        from: loaded,
        packageURL: packageURL
    )

    let corruptAfter = try Data(contentsOf: corruptURL)
    try check(corruptAfter == corruptBefore, "Save must not overwrite or rewrite the corrupt page file")

    let reloaded = try ProjectPackageReader.load(from: packageURL)
    try check(reloaded.pageDocuments[healthyPageID]?.contentVersion == loaded.pageDocuments[healthyPageID]?.contentVersion,
              "Healthy page changes must persist")
    try check(reloaded.pageIssues[corruptPageID] != nil, "Corrupt page must still be diagnosed after save")
    try check(reloaded.pageDocuments[corruptPageID] == nil, "Corrupt page must still be absent from pageDocuments")
}

func checkProjectPackageTrashAndRestoreMoves() throws {
    let packageURL = try makeTemporaryPackageURL()
    defer { try? FileManager.default.removeItem(at: packageURL) }

    let now = Date(timeIntervalSince1970: 1_700_000_000)
    var state = try ProjectPackageWriter.createDefaultProject(
        at: packageURL,
        title: "TrashMove",
        now: now,
        id: fixedUUID("00000000-0000-0000-0000-000000000309")
    )
    let homeID = state.manifest.pages[0].id

    let trashResult = ProjectCommands.trashPage(id: homeID, now: now, in: &state)
    try check(trashResult.succeeded, "Trash command must succeed")
    try ProjectPackageWriter.save(
        dirtyManifest: true,
        dirtyPageIDs: [],
        movedToTrash: trashResult.movedToTrash,
        restoredFromTrash: [],
        from: state,
        packageURL: packageURL
    )

    let activeURL = ProjectPackagePaths.pageURL(pageID: homeID, in: packageURL, isTrashed: false)
    let trashURL = ProjectPackagePaths.pageURL(pageID: homeID, in: packageURL, isTrashed: true)
    try check(!FileManager.default.fileExists(atPath: activeURL.path), "Trashed page must leave pages/")
    try check(FileManager.default.fileExists(atPath: trashURL.path), "Trashed page must exist under trash/")

    let restoreResult = ProjectCommands.restorePage(id: homeID, now: now, in: &state)
    try check(restoreResult.succeeded, "Restore command must succeed")
    try ProjectPackageWriter.save(
        dirtyManifest: true,
        dirtyPageIDs: [],
        movedToTrash: [],
        restoredFromTrash: restoreResult.restoredFromTrash,
        from: state,
        packageURL: packageURL
    )

    try check(FileManager.default.fileExists(atPath: activeURL.path), "Restored page must exist under pages/")
    try check(!FileManager.default.fileExists(atPath: trashURL.path), "Restored page must leave trash/")

    let loaded = try ProjectPackageReader.load(from: packageURL)
    try check(loaded.manifest.trash.isEmpty, "Restored package trash index must be empty")
    try check(loaded.pageDocuments[homeID] != nil, "Restored page document must load")
}

func checkIsValidPackageDetectsStructure() throws {
    let missingURL = try makeTemporaryPackageURL()
    try check(
        !ProjectPackageValidator.isValidPackage(at: missingURL),
        "Missing path must not count as a valid package"
    )

    let emptyDirectory = try makeTemporaryCheckDirectory(named: "empty-package")
    defer { try? FileManager.default.removeItem(at: emptyDirectory) }
    let emptyPackage = emptyDirectory.appendingPathComponent("empty.notdiy", isDirectory: true)
    try FileManager.default.createDirectory(at: emptyPackage, withIntermediateDirectories: true)
    try check(
        !ProjectPackageValidator.isValidPackage(at: emptyPackage),
        "Empty directory must not count as a valid package"
    )

    let packageURL = try makeTemporaryPackageURL()
    defer { try? FileManager.default.removeItem(at: packageURL) }
    _ = try ProjectPackageWriter.createDefaultProject(
        at: packageURL,
        title: "Valid",
        now: Date(timeIntervalSince1970: 1_700_000_000),
        id: fixedUUID("00000000-0000-0000-0000-000000000701")
    )
    try check(
        ProjectPackageValidator.isValidPackage(at: packageURL),
        "Created default project must count as a valid package"
    )
}

func checkPageSchemaV1MigratesToV2OnLoad() throws {
    let packageURL = try makeTemporaryPackageURL()
    defer { try? FileManager.default.removeItem(at: packageURL) }

    let now = Date(timeIntervalSince1970: 1_700_000_710)
    let homeID = fixedUUID("00000000-0000-0000-0000-000000000711")
    _ = try ProjectPackageWriter.createDefaultProject(
        at: packageURL,
        title: "Schema Migrate",
        now: now,
        id: fixedUUID("00000000-0000-0000-0000-000000000710"),
        homePageID: homeID
    )

    let legacyPageJSON = """
    {
      "schemaVersion": 1,
      "pageID": "\(homeID.uuidString)",
      "contentVersion": 1,
      "blocks": [
        {
          "id": "\(fixedUUID("00000000-0000-0000-0000-000000000712").uuidString)",
          "content": {
            "paragraph": {
              "text": "Legacy page body"
            }
          },
          "children": [],
          "createdAt": "2024-11-14T22:13:20Z",
          "updatedAt": "2024-11-14T22:13:20Z"
        }
      ],
      "undoStack": []
    }
    """
    try AtomicFileWriter.write(
        Data(legacyPageJSON.utf8),
        to: ProjectPackagePaths.pageURL(pageID: homeID, in: packageURL, isTrashed: false)
    )

    let loaded = try ProjectPackageReader.load(from: packageURL)
    try check(
        loaded.pageDocuments[homeID]?.schemaVersion == PageDocument.currentSchemaVersion,
        "Loaded v1 page should be bumped to current schema in memory"
    )
    try check(
        loaded.schemaMigratedPageIDs.contains(homeID),
        "Reader should record schema-migrated page IDs"
    )
    try check(
        loaded.pageDocuments[homeID]?.blocks[0].content.plainString == "Legacy page body",
        "Legacy paragraph text should survive schema migration"
    )
}

func checkPageSchemaV2MigratesToV3OnLoad() throws {
    let packageURL = try makeTemporaryPackageURL()
    defer { try? FileManager.default.removeItem(at: packageURL) }

    let now = Date(timeIntervalSince1970: 1_700_000_730)
    let homeID = fixedUUID("00000000-0000-0000-0000-000000000731")
    _ = try ProjectPackageWriter.createDefaultProject(
        at: packageURL,
        title: "Schema V2 Migrate",
        now: now,
        id: fixedUUID("00000000-0000-0000-0000-000000000730"),
        homePageID: homeID
    )

    let v2PageJSON = """
    {
      "schemaVersion": 2,
      "pageID": "\(homeID.uuidString)",
      "contentVersion": 1,
      "blocks": [
        {
          "id": "\(fixedUUID("00000000-0000-0000-0000-000000000732").uuidString)",
          "content": {
            "paragraph": {
              "text": {
                "plain": "Rich text v2 body",
                "marks": []
              }
            }
          },
          "children": [],
          "createdAt": "2024-11-14T22:13:20Z",
          "updatedAt": "2024-11-14T22:13:20Z"
        }
      ],
      "undoStack": []
    }
    """
    try AtomicFileWriter.write(
        Data(v2PageJSON.utf8),
        to: ProjectPackagePaths.pageURL(pageID: homeID, in: packageURL, isTrashed: false)
    )

    let loaded = try ProjectPackageReader.load(from: packageURL)
    try check(
        loaded.pageDocuments[homeID]?.schemaVersion == PageDocument.currentSchemaVersion,
        "Loaded v2 page should be bumped to current schema in memory"
    )
    try check(
        loaded.schemaMigratedPageIDs.contains(homeID),
        "Reader should record v2 schema-migrated page IDs"
    )
    try check(
        loaded.pageDocuments[homeID]?.blocks[0].content.plainString == "Rich text v2 body",
        "V2 rich text body should survive schema migration"
    )
}

@MainActor
func checkPageSchemaMigrationMarksSessionDirty() async throws {
    let packageURL = try makeTemporaryPackageURL()
    defer { try? FileManager.default.removeItem(at: packageURL) }

    let now = Date(timeIntervalSince1970: 1_700_000_720)
    let homeID = fixedUUID("00000000-0000-0000-0000-000000000721")
    _ = try ProjectPackageWriter.createDefaultProject(
        at: packageURL,
        title: "Dirty Migrate",
        now: now,
        id: fixedUUID("00000000-0000-0000-0000-000000000720"),
        homePageID: homeID
    )

    let legacyPageJSON = """
    {
      "schemaVersion": 1,
      "pageID": "\(homeID.uuidString)",
      "contentVersion": 1,
      "blocks": [],
      "undoStack": []
    }
    """
    try AtomicFileWriter.write(
        Data(legacyPageJSON.utf8),
        to: ProjectPackagePaths.pageURL(pageID: homeID, in: packageURL, isTrashed: false)
    )

    let session = try ProjectSession.open(at: packageURL)
    try check(session.isDirty, "Opening a v1 page should mark the session dirty for autosave")
    try check(session.dirtyPageIDs.contains(homeID), "Migrated page ID should be tracked as dirty")
    try check(
        session.state.pageDocuments[homeID]?.schemaVersion == PageDocument.currentSchemaVersion,
        "Session state should hold bumped page schema version"
    )
}

func checkManifestSchemaV1MigratesToV2OnLoad() throws {
    let packageURL = try makeTemporaryPackageURL()
    defer { try? FileManager.default.removeItem(at: packageURL) }

    let now = Date(timeIntervalSince1970: 1_700_000_740)
    let homeID = fixedUUID("00000000-0000-0000-0000-000000000741")
    _ = try ProjectPackageWriter.createDefaultProject(
        at: packageURL,
        title: "Manifest Migrate",
        now: now,
        id: fixedUUID("00000000-0000-0000-0000-000000000740"),
        homePageID: homeID
    )

    var diskManifest = try ProjectPackageReader.loadManifest(from: packageURL)
    diskManifest.schemaVersion = 1
    let data = try JSONEncoder.projectEncoder.encode(diskManifest)
    try AtomicFileWriter.write(data, to: ProjectPackagePaths.manifestURL(in: packageURL))

    let loaded = try ProjectPackageReader.load(from: packageURL)
    try check(
        loaded.manifest.schemaVersion == ProjectManifest.currentSchemaVersion,
        "Loaded v1 manifest should be bumped to current schema in memory"
    )
    try check(loaded.schemaMigratedManifest, "Reader should record manifest schema migration")
}

@MainActor
func checkManifestSchemaMigrationMarksSessionDirty() async throws {
    let packageURL = try makeTemporaryPackageURL()
    defer { try? FileManager.default.removeItem(at: packageURL) }

    let now = Date(timeIntervalSince1970: 1_700_000_750)
    let homeID = fixedUUID("00000000-0000-0000-0000-000000000751")
    _ = try ProjectPackageWriter.createDefaultProject(
        at: packageURL,
        title: "Manifest Dirty",
        now: now,
        id: fixedUUID("00000000-0000-0000-0000-000000000750"),
        homePageID: homeID
    )

    var diskManifest = try ProjectPackageReader.loadManifest(from: packageURL)
    diskManifest.schemaVersion = 1
    let data = try JSONEncoder.projectEncoder.encode(diskManifest)
    try AtomicFileWriter.write(data, to: ProjectPackagePaths.manifestURL(in: packageURL))

    let session = try ProjectSession.open(at: packageURL)
    try check(session.isDirty, "Opening a v1 manifest should mark the session dirty for autosave")
    try check(session.dirtyManifest, "Migrated manifest should be tracked as dirty")
    try check(
        session.state.manifest.schemaVersion == ProjectManifest.currentSchemaVersion,
        "Session state should hold bumped manifest schema version"
    )
}


func checkDesignSaveCreatesMissingDesignsDirectory() throws {
    let packageURL = try makeTemporaryPackageURL()
    defer { try? FileManager.default.removeItem(at: packageURL) }

    let now = Date(timeIntervalSince1970: 1_700_000_900)
    let homeID = fixedUUID("00000000-0000-0000-0000-000000000901")
    let designID = fixedUUID("00000000-0000-0000-0000-000000000902")
    var state = try ProjectPackageWriter.createDefaultProject(
        at: packageURL,
        title: "Legacy No Designs Dir",
        now: now,
        id: fixedUUID("00000000-0000-0000-0000-000000000900"),
        homePageID: homeID
    )

    let designsDir = packageURL.appendingPathComponent(
        ProjectPackagePaths.designsDirectoryName,
        isDirectory: true
    )
    if FileManager.default.fileExists(atPath: designsDir.path) {
        try FileManager.default.removeItem(at: designsDir)
    }
    try check(
        !FileManager.default.fileExists(atPath: designsDir.path),
        "Precondition: designs/ must be absent"
    )

    let design = DesignDocument(
        id: designID,
        pageID: homeID,
        name: "Home Screen",
        root: DesignNode(
            id: fixedUUID("00000000-0000-0000-0000-000000000903"),
            type: .frame,
            name: "Screen",
            x: 0, y: 0, width: 390, height: 844,
            children: []
        )
    )
    state.designDocuments[designID] = design
    state.manifest.pages[0].designID = designID

    try ProjectPackageWriter.save(
        dirtyManifest: true,
        dirtyPageIDs: [],
        dirtyDesignIDs: [designID],
        from: state,
        packageURL: packageURL
    )

    let designURL = ProjectPackagePaths.designURL(designID: designID, in: packageURL)
    try check(
        FileManager.default.fileExists(atPath: designURL.path),
        "Design JSON must be written even when designs/ was missing"
    )
}

func checkDesignDocumentRoundTrip() throws {
    let packageURL = try makeTemporaryPackageURL()
    defer { try? FileManager.default.removeItem(at: packageURL) }

    let now = Date(timeIntervalSince1970: 1_700_000_760)
    let homeID = fixedUUID("00000000-0000-0000-0000-000000000761")
    let designID = fixedUUID("00000000-0000-0000-0000-000000000762")
    var state = try ProjectPackageWriter.createDefaultProject(
        at: packageURL,
        title: "Design Round Trip",
        now: now,
        id: fixedUUID("00000000-0000-0000-0000-000000000760"),
        homePageID: homeID
    )

    let design = DesignDocument(
        id: designID,
        pageID: homeID,
        name: "Home Screen",
        root: DesignNode(
            id: fixedUUID("00000000-0000-0000-0000-000000000763"),
            type: .frame,
            name: "Screen",
            x: 0,
            y: 0,
            width: 390,
            height: 844,
            children: []
        )
    )
    state.designDocuments[designID] = design
    state.manifest.pages[0].designID = designID
    state.manifest.updatedAt = Date(timeIntervalSince1970: 1_700_000_800)

    try ProjectPackageWriter.save(
        dirtyManifest: true,
        dirtyPageIDs: [],
        dirtyDesignIDs: [designID],
        from: state,
        packageURL: packageURL
    )

    let designURL = ProjectPackagePaths.designURL(designID: designID, in: packageURL)
    try check(
        FileManager.default.fileExists(atPath: designURL.path),
        "Design JSON must exist under designs/"
    )

    let loaded = try ProjectPackageReader.load(from: packageURL)
    try check(loaded.manifest.pages[0].designID == designID, "Loaded page must retain designID link")
    try check(loaded.designDocuments[designID] == design, "Loaded design must match saved document")
    try check(loaded.designIssues.isEmpty, "Healthy design link must have no issues")
}

private func makeTemporaryPackageURL() throws -> URL {
    FileManager.default.temporaryDirectory
        .appendingPathComponent("notion-diy-package-\(UUID().uuidString).notdiy", isDirectory: true)
}

private func fileFingerprint(at url: URL) throws -> (contentHash: Int, modificationTime: Date) {
    let data = try Data(contentsOf: url)
    let values = try url.resourceValues(forKeys: [.contentModificationDateKey])
    let modified = try unwrap(values.contentModificationDate, "Missing modification date for \(url.lastPathComponent)")
    return (data.hashValue, modified)
}

private func uuidSort(_ lhs: UUID, _ rhs: UUID) -> Bool {
    lhs.uuidString < rhs.uuidString
}

func unwrap<T>(_ value: T?, _ message: String) throws -> T {
    guard let value else {
        throw CheckFailure(description: message)
    }
    return value
}

private func makeTemporaryCheckDirectory(named prefix: String) throws -> URL {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("notion-diy-\(prefix)-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    return directory
}

private func temporaryFiles(in directory: URL) throws -> [URL] {
    try FileManager.default.contentsOfDirectory(
        at: directory,
        includingPropertiesForKeys: nil,
        options: []
    )
    .filter { $0.lastPathComponent.hasSuffix(".tmp") }
}
