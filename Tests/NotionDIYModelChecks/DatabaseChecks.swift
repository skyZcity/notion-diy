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
    try checkDateFilterAndCalendar()
    try checkSelectOptionMutation()
    try checkNamedViews()
    try checkBoardCardMove()
    try checkRelationProperty()
    try checkFormulaProperty()
    try checkRollupProperty()
}

private func checkDefaultDatabaseValid() throws {
    let document = DatabaseDocument.makeDefault(pageID: UUID())
    switch document.validate() {
    case .success: break
    case .failure(let error):
        throw CheckFailure(description: "default database should validate: \(error)")
    }
    precondition(document.schemaVersion == 11, "default schema should be v11")
    precondition(document.properties.contains { $0.type == .date }, "default needs date")
    precondition(document.properties.contains { $0.type == .select }, "default needs select")
    precondition(document.properties.count == 5, "default should have 5 properties")
    precondition(document.views.count == 1, "default has one view")
    precondition(document.activeViewID == document.views[0].id, "active view bound")
    precondition(document.calendarDatePropertyID != nil, "calendar date set")
}

private func checkDatabaseRoundTrip() throws {
    let pageID = UUID(uuidString: "00000000-0000-0000-0000-000000000301")!
    let dbID = UUID(uuidString: "00000000-0000-0000-0000-000000000db1")!
    var document = DatabaseDocument.makeDefault(
        id: dbID,
        pageID: pageID,
        now: Date(timeIntervalSince1970: 1_700_000_000)
    )
    let titleProp = document.sortedProperties.first { $0.type == .title }!
    let dueProp = document.sortedProperties.first { $0.type == .date }!
    var row = DatabaseRow(position: 0, createdAt: document.createdAt, updatedAt: document.updatedAt)
    row.setCell(.title("Alpha"), for: titleProp.id, now: document.createdAt)
    row.setCell(.date(Date(timeIntervalSince1970: 1_700_100_000)), for: dueProp.id, now: document.createdAt)
    document.rows = [row]

    let data = try JSONEncoder.projectEncoder.encode(document)
    let decoded = try JSONDecoder.projectDecoder.decode(DatabaseDocument.self, from: data)
    precondition(decoded == document, "database JSON round-trip mismatch")
    precondition(decoded.rows[0].cell(for: dueProp.id).date != nil, "date cell lost")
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
    precondition(state.databaseDocuments[databaseID]?.views.isEmpty == false, "created db has views")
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
    row.setCell(.title("Ship M3-5"), for: titleProp.id)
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
    guard let reloadedDB = reloaded.databaseDocuments[databaseID] else {
        throw CheckFailure(description: "reloaded database missing")
    }
    precondition(reloadedDB.rows[0].cell(for: titleProp.id).text == "Ship M3-5", "cell lost")
    precondition(!reloadedDB.views.isEmpty, "views persisted/normalized")
}

private func checkDatabaseQueryFilterAndSort() throws {
    var document = DatabaseDocument.makeDefault(pageID: UUID())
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
    document.normalizeViewsAndWorkingState()
    document.schemaVersion = DatabaseDocument.currentSchemaVersion
    precondition(!document.views.isEmpty, "normalize should create default view")
    switch document.validate() {
    case .success: break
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
    document.filters = [
        DatabaseFilter(propertyID: titleProp.id, op: .contains, textValue: "Done")
    ]

    guard let columns = DatabaseBoard.columns(in: document) else {
        throw CheckFailure(description: "board columns should resolve")
    }
    precondition(columns.count == 2, "two checkbox board columns")
    precondition(columns[0].rows.isEmpty, "unchecked filtered rows empty")
    precondition(columns[1].rows.count == 1, "checked filtered row")
}

private func checkSelectBoardAndFilter() throws {
    var document = DatabaseDocument.makeDefault(pageID: UUID())
    let titleProp = document.sortedProperties.first { $0.type == .title }!
    let statusProp = document.sortedProperties.first { $0.type == .select }!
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
    precondition(columns.count == 4, "select board has option columns + unset")
    document.filters = [
        DatabaseFilter(propertyID: statusProp.id, op: .optionEquals, selectOptionID: doing.id)
    ]
    let filtered = DatabaseQuery.visibleRows(in: document)
    precondition(filtered.count == 1 && filtered[0].id == rowB.id, "optionEquals filter")
}

private func checkDateFilterAndCalendar() throws {
    var document = DatabaseDocument.makeDefault(pageID: UUID())
    let titleProp = document.sortedProperties.first { $0.type == .title }!
    let dueProp = document.sortedProperties.first { $0.type == .date }!
    let calendar = Calendar(identifier: .gregorian)
    let day = calendar.date(from: DateComponents(year: 2024, month: 6, day: 15))!

    var row = DatabaseRow(position: 0)
    row.setCell(.title("Meetup"), for: titleProp.id)
    row.setCell(.date(day), for: dueProp.id)
    document.rows = [row]
    document.calendarDatePropertyID = dueProp.id
    document.filters = [
        DatabaseFilter(propertyID: dueProp.id, op: .dateOn, dateValue: day)
    ]
    precondition(DatabaseQuery.visibleRows(in: document).count == 1, "dateOn match")

    document.filters = [
        DatabaseFilter(propertyID: dueProp.id, op: .dateBefore, dateValue: day)
    ]
    precondition(DatabaseQuery.visibleRows(in: document).isEmpty, "dateBefore excludes same day")

    document.filters = []
    let days = DatabaseCalendar.days(in: document, month: day, calendar: calendar)
    precondition(days != nil, "calendar days resolve")
    let hit = days?.first { calendar.isDate($0.dayStart, inSameDayAs: day) }
    precondition(hit?.rows.count == 1, "calendar buckets row")
    precondition(DatabaseCalendar.monthGrid(containing: day, calendar: calendar).count % 7 == 0)
}

private func checkSelectOptionMutation() throws {
    var document = DatabaseDocument.makeDefault(pageID: UUID())
    guard let statusIndex = document.properties.firstIndex(where: { $0.type == .select }) else {
        throw CheckFailure(description: "missing status")
    }
    let statusID = document.properties[statusIndex].id
    document.properties[statusIndex].options.append(
        DatabaseSelectOption(name: "Blocked", position: 99)
    )
    precondition(document.properties[statusIndex].options.contains { $0.name == "Blocked" })

    let blockedID = document.properties[statusIndex].options.first { $0.name == "Blocked" }!.id
    var row = DatabaseRow(position: 0)
    row.setCell(.select(blockedID), for: statusID)
    document.rows = [row]
    document.properties[statusIndex].options.removeAll { $0.id == blockedID }
    if document.rows[0].cell(for: statusID).selectOptionID == blockedID {
        document.rows[0].setCell(.select(nil), for: statusID)
    }
    precondition(document.rows[0].cell(for: statusID).selectOptionID == nil)
    switch document.validate() {
    case .success: break
    case .failure(let error):
        throw CheckFailure(description: "after option delete: \(error)")
    }
}

private func checkNamedViews() throws {
    var document = DatabaseDocument.makeDefault(pageID: UUID())
    let titleProp = document.sortedProperties.first { $0.type == .title }!
    document.filters = [
        DatabaseFilter(propertyID: titleProp.id, op: .contains, textValue: "x")
    ]
    document.syncWorkingStateToActiveView()
    precondition(document.views[0].filters.count == 1, "sync to active view")

    let boardView = DatabaseSavedView(
        name: "看板",
        viewKind: .board,
        boardGroupPropertyID: document.boardGroupPropertyID,
        calendarDatePropertyID: document.calendarDatePropertyID
    )
    document.views.append(boardView)
    document.activeViewID = boardView.id
    document.applyActiveViewToWorkingState()
    precondition(document.viewKind == .board, "apply board view")
    precondition(document.filters.isEmpty, "board view filters empty")
}

private func checkBoardCardMove() throws {
    var document = DatabaseDocument.makeDefault(pageID: UUID())
    let titleProp = document.sortedProperties.first { $0.type == .title }!
    let statusProp = document.sortedProperties.first { $0.type == .select }!
    let todo = statusProp.sortedOptions.first { $0.name == "Todo" }!
    let doing = statusProp.sortedOptions.first { $0.name == "Doing" }!
    document.boardGroupPropertyID = statusProp.id

    var row = DatabaseRow(position: 0)
    row.setCell(.title("Ship drag"), for: titleProp.id)
    row.setCell(.select(todo.id), for: statusProp.id)
    document.rows = [row]

    guard let columns = DatabaseBoard.columns(in: document),
          let doingColumn = columns.first(where: { $0.title == "Doing" })
    else {
        throw CheckFailure(description: "expected Doing column")
    }
    precondition(columns.first(where: { $0.title == "Todo" })?.rows.count == 1)
    precondition(doingColumn.rows.isEmpty)

    let moved = DatabaseBoard.moveRow(
        row.id,
        to: doingColumn.destinationValue,
        groupPropertyID: statusProp.id,
        in: &document
    )
    precondition(moved, "moveRow should succeed")
    precondition(document.rows[0].cell(for: statusProp.id).selectOptionID == doing.id)

    guard let after = DatabaseBoard.columns(in: document) else {
        throw CheckFailure(description: "columns after move")
    }
    precondition(after.first(where: { $0.title == "Todo" })?.rows.isEmpty == true)
    precondition(after.first(where: { $0.title == "Doing" })?.rows.count == 1)

    let rejected = DatabaseBoard.moveRow(
        row.id,
        to: .checkbox(true),
        groupPropertyID: statusProp.id,
        in: &document
    )
    precondition(!rejected, "type mismatch move should fail")
}

private func checkRelationProperty() throws {
    var document = DatabaseDocument.makeDefault(
        id: UUID(uuidString: "00000000-0000-0000-0000-0000000000db")!,
        pageID: UUID()
    )
    let titleProp = document.sortedProperties.first { $0.type == .title }!
    let relation = DatabaseProperty.makeRelation(
        name: "Blocked By",
        position: document.properties.count,
        relatedDatabaseID: document.id
    )
    document.properties.append(relation)

    var alpha = DatabaseRow(position: 0)
    alpha.setCell(.title("Alpha"), for: titleProp.id)
    var beta = DatabaseRow(position: 1)
    beta.setCell(.title("Beta"), for: titleProp.id)
    document.rows = [alpha, beta]

    let toggled = DatabaseRelation.toggle(rowID: beta.id, in: [])
    precondition(toggled == [beta.id])
    alpha.setCell(.relation(toggled), for: relation.id)
    document.rows[0] = alpha

    let summary = DatabaseRelation.summaryLabel(
        relatedRowIDs: alpha.cell(for: relation.id).relatedRowIDs,
        target: document
    )
    precondition(summary == "Beta", "summary should use related title")

    let again = DatabaseRelation.toggle(rowID: beta.id, in: toggled)
    precondition(again.isEmpty, "toggle off")

    let data = try JSONEncoder.projectEncoder.encode(document)
    let decoded = try JSONDecoder.projectDecoder.decode(DatabaseDocument.self, from: data)
    precondition(decoded.schemaVersion == 11)
    precondition(decoded.properties.contains { $0.type == .relation && $0.relatedDatabaseID == document.id })
    precondition(decoded.rows[0].cell(for: relation.id).relatedRowIDs == [beta.id])

    // Schema v8 payloads without relatedRowIDs still decode.
    var legacy = document
    legacy.schemaVersion = 8
    legacy.properties.removeAll { $0.type == .relation }
    legacy.rows[0].setCell(.title("Alpha"), for: titleProp.id)
    let legacyData = try JSONEncoder.projectEncoder.encode(legacy)
    var legacyJSON = try JSONSerialization.jsonObject(with: legacyData) as! [String: Any]
    legacyJSON["schemaVersion"] = 8
    let rewritten = try JSONSerialization.data(withJSONObject: legacyJSON)
    let migrated = try JSONDecoder.projectDecoder.decode(DatabaseDocument.self, from: rewritten)
    precondition(migrated.rows[0].cell(for: titleProp.id).relatedRowIDs.isEmpty)
}

private func checkFormulaProperty() throws {
    var document = DatabaseDocument.makeDefault(pageID: UUID())
    let titleProp = document.sortedProperties.first { $0.type == .title }!
    let doneProp = document.sortedProperties.first { $0.type == .checkbox }!
    let formula = DatabaseProperty.makeFormula(
        name: "Label",
        position: document.properties.count,
        expression: #"if(prop("Done"), "Done", prop("Name"))"#
    )
    document.properties.append(formula)

    var row = DatabaseRow(position: 0)
    row.setCell(.title("Ship"), for: titleProp.id)
    row.setCell(.checkbox(false), for: doneProp.id)
    document.rows = [row]

    let open = DatabaseFormula.display(for: formula, row: row, in: document)
    precondition(open == "Ship", "unchecked uses name")

    row.setCell(.checkbox(true), for: doneProp.id)
    let done = DatabaseFormula.display(for: formula, row: row, in: document)
    precondition(done == "Done", "checked uses literal")

    let sumProp = DatabaseProperty.makeFormula(
        name: "Sum",
        position: document.properties.count,
        expression: "1 + 2 * 3"
    )
    precondition(
        DatabaseFormula.evaluate(expression: sumProp.formulaExpression!, row: row, properties: document.properties)
            == .number(7),
        "precedence"
    )

    switch document.validate() {
    case .success: break
    case .failure(let error):
        throw CheckFailure(description: "formula document should validate: \(error)")
    }

    var emptyFormula = formula
    emptyFormula.formulaExpression = "   "
    document.properties[document.properties.count - 1] = emptyFormula
    switch document.validate() {
    case .success:
        throw CheckFailure(description: "empty formula should fail validation")
    case .failure(let error):
        precondition(error == .formulaMissingExpression(emptyFormula.id))
    }

    let data = try JSONEncoder.projectEncoder.encode(DatabaseDocument.makeDefault(pageID: UUID()))
    let decoded = try JSONDecoder.projectDecoder.decode(DatabaseDocument.self, from: data)
    precondition(decoded.schemaVersion == 11)
}

private func checkRollupProperty() throws {
    let databaseID = UUID(uuidString: "00000000-0000-0000-0000-0000000000db")!
    var document = DatabaseDocument.makeDefault(id: databaseID, pageID: UUID())
    let titleProp = document.sortedProperties.first { $0.type == .title }!
    let doneProp = document.sortedProperties.first { $0.type == .checkbox }!
    let relation = DatabaseProperty.makeRelation(
        name: "Deps",
        position: document.properties.count,
        relatedDatabaseID: databaseID
    )
    document.properties.append(relation)
    let rollup = DatabaseProperty.makeRollup(
        name: "Dep Count",
        position: document.properties.count,
        relationPropertyID: relation.id,
        aggregation: .count
    )
    document.properties.append(rollup)

    var alpha = DatabaseRow(position: 0)
    alpha.setCell(.title("Alpha"), for: titleProp.id)
    var beta = DatabaseRow(position: 1)
    beta.setCell(.title("Beta"), for: titleProp.id)
    beta.setCell(.checkbox(true), for: doneProp.id)
    alpha.setCell(.relation([beta.id]), for: relation.id)
    document.rows = [alpha, beta]

    let databases = [databaseID: document]
    let countDisplay = DatabaseRollup.display(
        for: rollup,
        row: alpha,
        in: document,
        databases: databases
    )
    precondition(countDisplay == "1", "count related rows")

    var checkedRollup = rollup
    checkedRollup.name = "Done Count"
    checkedRollup.rollupAggregation = .checkedCount
    checkedRollup.rollupTargetPropertyID = doneProp.id
    let checked = DatabaseRollup.evaluate(
        for: checkedRollup,
        row: alpha,
        in: document,
        databases: databases
    )
    precondition(checked == .number(1))

    var show = rollup
    show.rollupAggregation = .showOriginal
    show.rollupTargetPropertyID = titleProp.id
    let shown = DatabaseRollup.display(for: show, row: alpha, in: document, databases: databases)
    precondition(shown == "Beta")

    switch document.validate() {
    case .success: break
    case .failure(let error):
        throw CheckFailure(description: "rollup document should validate: \(error)")
    }

    var broken = rollup
    broken.rollupRelationPropertyID = nil
    document.properties[document.properties.count - 1] = broken
    switch document.validate() {
    case .success:
        throw CheckFailure(description: "rollup without relation should fail")
    case .failure(let error):
        precondition(error == .rollupMissingRelation(broken.id))
    }
}
