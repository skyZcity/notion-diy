import Foundation
import NotionDIYCore

func runDatabaseChecks() throws {
    try checkDefaultDatabaseValid()
    try checkDatabaseRoundTrip()
    try checkCreateDatabasePage()
    try checkDatabasePersistenceRoundTrip()
    try checkDatabaseQueryFilterAndSort()
    try checkDatabaseSchemaV1LoadsWithEmptyQuery()
    try checkDatabaseBoardColumns()
    try checkSelectBoardAndFilter()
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
    precondition(document.schemaVersion == 4, "default schema should be v4")
    precondition(document.viewKind == .table, "default view is table")
    precondition(document.boardGroupPropertyID != nil, "default board group set")
    precondition(document.properties.contains { $0.type == .select }, "default needs select")
    precondition(document.properties.count == 4, "default should have 4 properties")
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

private func checkDatabaseQueryFilterAndSort() throws {
    let pageID = UUID()
    var document = DatabaseDocument.makeDefault(pageID: pageID)
    let titleProp = document.sortedProperties.first { $0.type == .title }!
    let doneProp = document.sortedProperties.first { $0.type == .checkbox }!

    var alpha = DatabaseRow(position: 0)
    alpha.setCell(.title("Alpha"), for: titleProp.id)
    alpha.setCell(.checkbox(false), for: doneProp.id)

    var beta = DatabaseRow(position: 1)
    beta.setCell(.title("Beta"), for: titleProp.id)
    beta.setCell(.checkbox(true), for: doneProp.id)

    var gamma = DatabaseRow(position: 2)
    gamma.setCell(.title("Alpine"), for: titleProp.id)
    gamma.setCell(.checkbox(true), for: doneProp.id)

    document.rows = [alpha, beta, gamma]
    document.filters = [
        DatabaseFilter(propertyID: titleProp.id, op: .contains, textValue: "Al"),
        DatabaseFilter(propertyID: doneProp.id, op: .isChecked)
    ]
    document.sort = DatabaseSort(propertyID: titleProp.id, ascending: false)

    let visible = DatabaseQuery.visibleRows(in: document)
    precondition(visible.count == 1, "AND filter should leave Alpine only")
    precondition(visible[0].cell(for: titleProp.id).text == "Alpine", "wrong filtered row")

    document.filters = []
    document.sort = DatabaseSort(propertyID: titleProp.id, ascending: true)
    let sorted = DatabaseQuery.visibleRows(in: document).map { $0.cell(for: titleProp.id).text ?? "" }
    precondition(sorted == ["Alpha", "Alpine", "Beta"], "ascending title sort failed: \(sorted)")
}

private func checkDatabaseSchemaV1LoadsWithEmptyQuery() throws {
    let json = """
    {
      "schemaVersion" : 1,
      "id" : "00000000-0000-0000-0000-0000000000aa",
      "pageID" : "00000000-0000-0000-0000-0000000000bb",
      "properties" : [
        {
          "id" : "00000000-0000-0000-0000-0000000000cc",
          "name" : "Name",
          "type" : "title",
          "position" : 0
        }
      ],
      "rows" : [],
      "createdAt" : "2023-11-14T22:13:20Z",
      "updatedAt" : "2023-11-14T22:13:20Z"
    }
    """
    let data = Data(json.utf8)
    var document = try JSONDecoder.projectDecoder.decode(DatabaseDocument.self, from: data)
    precondition(document.filters.isEmpty, "v1 missing filters should decode empty")
    precondition(document.sort == nil, "v1 missing sort should decode nil")
    document.schemaVersion = DatabaseDocument.currentSchemaVersion
    switch document.validate() {
    case .success:
        break
    case .failure(let error):
        throw CheckFailure(description: "migrated v1 database should validate: \(error)")
    }
}

private func checkDatabaseBoardColumns() throws {
    var document = DatabaseDocument.makeDefault(pageID: UUID())
    let titleProp = document.sortedProperties.first { $0.type == .title }!
    let doneProp = document.sortedProperties.first { $0.type == .checkbox }!
    document.boardGroupPropertyID = doneProp.id

    var open = DatabaseRow(position: 0)
    open.setCell(.title("Open"), for: titleProp.id)
    open.setCell(.checkbox(false), for: doneProp.id)

    var done = DatabaseRow(position: 1)
    done.setCell(.title("Done item"), for: titleProp.id)
    done.setCell(.checkbox(true), for: doneProp.id)

    var other = DatabaseRow(position: 2)
    other.setCell(.title("ZZZ"), for: titleProp.id)
    other.setCell(.checkbox(false), for: doneProp.id)

    document.rows = [open, done, other]
    document.viewKind = .board
    document.filters = [
        DatabaseFilter(propertyID: titleProp.id, op: .contains, textValue: "Done")
    ]

    guard let columns = DatabaseBoard.columns(in: document) else {
        throw CheckFailure(description: "board columns should resolve")
    }
    precondition(columns.count == 2, "two checkbox board columns")
    precondition(columns[0].rows.isEmpty, "unchecked filtered rows empty")
    precondition(columns[1].rows.count == 1, "checked filtered row")
    precondition(
        DatabaseBoard.cardTitle(for: columns[1].rows[0], in: document) == "Done item",
        "card title"
    )

    document.filters = []
    guard let allColumns = DatabaseBoard.columns(in: document) else {
        throw CheckFailure(description: "board columns without filter")
    }
    precondition(allColumns[0].rows.count == 2, "two unchecked")
    precondition(allColumns[1].rows.count == 1, "one checked")
}

private func checkSelectBoardAndFilter() throws {
    var document = DatabaseDocument.makeDefault(pageID: UUID())
    let titleProp = document.sortedProperties.first { $0.type == .title }!
    let statusProp = document.sortedProperties.first { $0.type == .select }!
    precondition(document.boardGroupPropertyID == statusProp.id, "default groups by Status")
    let todo = statusProp.sortedOptions.first { $0.name == "Todo" }!
    let doing = statusProp.sortedOptions.first { $0.name == "Doing" }!

    var rowA = DatabaseRow(position: 0)
    rowA.setCell(.title("A"), for: titleProp.id)
    rowA.setCell(.select(todo.id), for: statusProp.id)

    var rowB = DatabaseRow(position: 1)
    rowB.setCell(.title("B"), for: titleProp.id)
    rowB.setCell(.select(doing.id), for: statusProp.id)

    var rowC = DatabaseRow(position: 2)
    rowC.setCell(.title("C"), for: titleProp.id)

    document.rows = [rowA, rowB, rowC]
    guard let columns = DatabaseBoard.columns(in: document) else {
        throw CheckFailure(description: "select board columns missing")
    }
    // Todo, Doing, Done, 未选择
    precondition(columns.count == 4, "select board has option columns + unset")
    precondition(columns[0].title == "Todo" && columns[0].rows.count == 1, "todo column")
    precondition(columns[1].title == "Doing" && columns[1].rows.count == 1, "doing column")
    precondition(columns[2].title == "Done" && columns[2].rows.isEmpty, "done empty")
    precondition(columns[3].title == "未选择" && columns[3].rows.count == 1, "unset column")

    document.filters = [
        DatabaseFilter(propertyID: statusProp.id, op: .optionEquals, selectOptionID: doing.id)
    ]
    let filtered = DatabaseQuery.visibleRows(in: document)
    precondition(filtered.count == 1 && filtered[0].id == rowB.id, "optionEquals filter")
}
