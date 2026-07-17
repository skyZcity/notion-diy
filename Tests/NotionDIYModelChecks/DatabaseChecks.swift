import Foundation
import NotionDIYCore

func runDatabaseChecks() throws {
    try checkDefaultDatabaseValid()
    try checkDatabaseRoundTrip()
    try checkCreateDatabasePage()
    try checkDatabasePersistenceRoundTrip()
}

private func checkDefaultDatabaseValid() throws {
    let pageID = UUID()
    let document = DatabaseDocument.makeDefault(pageID: pageID)
    switch document.validate() {
    case .success:
        break
    case .failure(let error):
        throw CheckFailure(description: "default database should validate: \(error)")
    }
    precondition(document.properties.contains { $0.type == .title }, "default needs title property")
    precondition(document.properties.count == 3, "default should have 3 properties")
}

private func checkDatabaseRoundTrip() throws {
    let pageID = UUID(uuidString: "00000000-0000-0000-0000-000000000301")!
    let dbID = UUID(uuidString: "00000000-0000-0000-0000-000000000db1")!
    var document = DatabaseDocument.makeDefault(id: dbID, pageID: pageID, now: Date(timeIntervalSince1970: 1_700_000_000))
    let titleProp = document.sortedProperties.first { $0.type == .title }!
    var row = DatabaseRow(position: 0, createdAt: document.createdAt, updatedAt: document.updatedAt)
    row.setCell(.title("Alpha"), for: titleProp.id, now: document.createdAt)
    document.rows = [row]

    let data = try JSONEncoder.projectEncoder.encode(document)
    let decoded = try JSONDecoder.projectDecoder.decode(DatabaseDocument.self, from: data)
    precondition(decoded == document, "database JSON round-trip mismatch")
    precondition(decoded.rows[0].cell(for: titleProp.id).text == "Alpha", "title cell lost")
}

private func checkCreateDatabasePage() throws {
    var state = ProjectState.sample(pages: [
        (UUID(uuidString: "00000000-0000-0000-0000-000000000001")!, nil, "Home")
    ])
    let pageID = UUID(uuidString: "00000000-0000-0000-0000-000000000010")!
    let databaseID = UUID(uuidString: "00000000-0000-0000-0000-0000000000db")!
    let result = ProjectCommands.createDatabasePage(
        title: "Tasks",
        parentID: nil,
        pageID: pageID,
        databaseID: databaseID,
        in: &state
    )
    precondition(result.succeeded, "createDatabasePage should succeed")
    let record = state.manifest.pages.first { $0.id == pageID }
    precondition(record?.databaseID == databaseID, "page should bind databaseID")
    precondition(state.databaseDocuments[databaseID]?.pageID == pageID, "database doc should exist")
    switch state.databaseDocuments[databaseID]?.validate() {
    case .success:
        break
    default:
        throw CheckFailure(description: "created database should validate")
    }
}

private func checkDatabasePersistenceRoundTrip() throws {
    let root = FileManager.default.temporaryDirectory
        .appendingPathComponent("notiondiy-db-check-\(UUID().uuidString)", isDirectory: true)
    let packageURL = root.appendingPathComponent("Demo.notdiy", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: root) }

    let homePageID = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
    var state = try ProjectPackageWriter.createDefaultProject(
        at: packageURL,
        title: "DB Demo",
        now: Date(timeIntervalSince1970: 1_700_000_100),
        id: UUID(uuidString: "00000000-0000-0000-0000-000000000200")!,
        homePageID: homePageID
    )

    let pageID = UUID(uuidString: "00000000-0000-0000-0000-000000000020")!
    let databaseID = UUID(uuidString: "00000000-0000-0000-0000-0000000000d2")!
    let createResult = ProjectCommands.createDatabasePage(
        title: "Backlog",
        parentID: homePageID,
        pageID: pageID,
        databaseID: databaseID,
        in: &state
    )
    precondition(createResult.succeeded)

    guard var document = state.databaseDocuments[databaseID] else {
        throw CheckFailure(description: "missing database after create")
    }
    let titleProp = document.sortedProperties.first { $0.type == .title }!
    var row = DatabaseRow(position: 0)
    row.setCell(.title("Ship M3-1"), for: titleProp.id)
    document.rows = [row]
    document.updatedAt = Date(timeIntervalSince1970: 1_700_000_200)
    state.databaseDocuments[databaseID] = document

    try ProjectPackageWriter.save(
        dirtyManifest: true,
        dirtyPageIDs: createResult.dirtyPageIDs,
        dirtyDesignIDs: [],
        dirtyDatabaseIDs: [databaseID],
        from: state,
        packageURL: packageURL
    )

    let reloaded = try ProjectPackageReader.load(from: packageURL)
    let reloadedRecord = reloaded.manifest.pages.first { $0.id == pageID }
    precondition(reloadedRecord?.databaseID == databaseID, "reloaded page missing databaseID")
    guard let reloadedDB = reloaded.databaseDocuments[databaseID] else {
        throw CheckFailure(description: "reloaded database missing")
    }
    precondition(reloadedDB.rows.count == 1, "row not persisted")
    precondition(
        reloadedDB.rows[0].cell(for: titleProp.id).text == "Ship M3-1",
        "cell value not persisted"
    )
}
