import NotionDIYCore
import SwiftUI

@MainActor
private final class DatabaseTableUIModel: ObservableObject {
    @Published var textFilterProperty: DatabaseProperty?
    @Published var textFilterDraft = ""
    @Published var isTextFilterPresented = false
    @Published var optionsEditorProperty: DatabaseProperty?
    @Published var isOptionsEditorPresented = false
    @Published var renameViewDraft = ""
    @Published var isRenameViewPresented = false
    @Published var formulaEditorProperty: DatabaseProperty?
    @Published var formulaDraft = ""
    @Published var isFormulaEditorPresented = false
}

/// Editable database surface: table / board / calendar + query and named views.
struct DatabaseTableView: View {
    @ObservedObject var store: ProjectWorkspaceStore
    @StateObject private var ui = DatabaseTableUIModel()

    private var document: DatabaseDocument? {
        store.selectedDatabaseDocument
    }

    var body: some View {
        Group {
            if let issue = store.selectedDatabaseIssue {
                ContentUnavailableView(
                    "数据库无法打开",
                    systemImage: "exclamationmark.triangle",
                    description: Text(String(describing: issue))
                )
            } else if let document {
                databaseContent(document)
            } else {
                ContentUnavailableView(
                    "无数据库",
                    systemImage: "tablecells",
                    description: Text("此页面未绑定数据库文档。")
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .alert(
            "筛选包含文本",
            isPresented: Binding(
                get: { ui.isTextFilterPresented },
                set: { ui.isTextFilterPresented = $0 }
            )
        ) {
            TextField(
                "包含…",
                text: Binding(get: { ui.textFilterDraft }, set: { ui.textFilterDraft = $0 })
            )
            Button("取消", role: .cancel) {
                ui.textFilterProperty = nil
                ui.textFilterDraft = ""
            }
            Button("应用") { commitTextFilter() }
                .keyboardShortcut(.defaultAction)
        } message: {
            Text(ui.textFilterProperty.map { "按「\($0.name)」包含匹配。" } ?? "输入要匹配的文本。")
        }
        .sheet(
            isPresented: Binding(
                get: { ui.isOptionsEditorPresented },
                set: { ui.isOptionsEditorPresented = $0 }
            )
        ) {
            if let property = ui.optionsEditorProperty {
                DatabaseSelectOptionsEditor(store: store, property: property)
            }
        }
        .alert(
            "重命名视图",
            isPresented: Binding(
                get: { ui.isRenameViewPresented },
                set: { ui.isRenameViewPresented = $0 }
            )
        ) {
            TextField(
                "视图名",
                text: Binding(get: { ui.renameViewDraft }, set: { ui.renameViewDraft = $0 })
            )
            Button("取消", role: .cancel) {}
            Button("存储") {
                if let id = document?.activeViewID {
                    store.renameDatabaseView(viewID: id, name: ui.renameViewDraft)
                }
            }
            .keyboardShortcut(.defaultAction)
        }
        .alert(
            "编辑公式",
            isPresented: Binding(
                get: { ui.isFormulaEditorPresented },
                set: { ui.isFormulaEditorPresented = $0 }
            )
        ) {
            TextField(
                #"例如 prop("Done")"#,
                text: Binding(get: { ui.formulaDraft }, set: { ui.formulaDraft = $0 })
            )
            Button("取消", role: .cancel) {
                ui.formulaEditorProperty = nil
            }
            Button("存储") {
                if let property = ui.formulaEditorProperty {
                    store.updateFormulaExpression(propertyID: property.id, expression: ui.formulaDraft)
                }
                ui.formulaEditorProperty = nil
            }
            .keyboardShortcut(.defaultAction)
        } message: {
            Text("支持 prop(\"列名\")、数字运算与 if(条件, 真, 假)。")
        }
    }

    @ViewBuilder
    private func databaseContent(_ document: DatabaseDocument) -> some View {
        let properties = document.sortedProperties
        let hasQuery = !document.filters.isEmpty || document.sort != nil

        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(store.selectedPageTitle ?? "数据库")
                    .font(.title2.weight(.semibold))

                Picker("视图", selection: viewKindBinding(for: document)) {
                    Text("表格").tag(DatabaseViewKind.table)
                    Text("看板").tag(DatabaseViewKind.board)
                    Text("日历").tag(DatabaseViewKind.calendar)
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 260)

                viewsMenu(document)
                Spacer(minLength: 0)
                queryMenus(document: document, properties: properties)
                Menu {
                    Button("文本列") { store.addDatabaseProperty(name: "Text", type: .text) }
                    Button("数字列") { store.addDatabaseProperty(name: "Number", type: .number) }
                    Button("勾选列") { store.addDatabaseProperty(name: "Checkbox", type: .checkbox) }
                    Button("选择列") { store.addDatabaseProperty(name: "Status", type: .select) }
                    Button("日期列") { store.addDatabaseProperty(name: "Due", type: .date) }
                    Menu("关联列") {
                        Button("本库") {
                            store.addDatabaseProperty(name: "Related", type: .relation)
                        }
                        ForEach(store.relationTargetDatabases) { target in
                            Button(target.title) {
                                store.addDatabaseProperty(
                                    name: "Related",
                                    type: .relation,
                                    relatedDatabaseID: target.databaseID
                                )
                            }
                        }
                    }
                    Button("公式列") {
                        store.addDatabaseProperty(
                            name: "Formula",
                            type: .formula,
                            formulaExpression: #"prop("Name")"#
                        )
                    }
                    let relationProperties = properties.filter { $0.type == .relation }
                    Menu("汇总列") {
                        if relationProperties.isEmpty {
                            Text("请先添加关联列")
                        } else {
                            ForEach(relationProperties) { relation in
                                Button("计数 · \(relation.name)") {
                                    store.addDatabaseProperty(
                                        name: "Rollup",
                                        type: .rollup,
                                        rollupRelationPropertyID: relation.id,
                                        rollupAggregation: .count
                                    )
                                }
                            }
                        }
                    }
                    let selectProperties = properties.filter { $0.type == .select }
                    let formulaProperties = properties.filter { $0.type == .formula }
                    let rollupProperties = properties.filter { $0.type == .rollup }
                    if !selectProperties.isEmpty || !formulaProperties.isEmpty || !rollupProperties.isEmpty {
                        Divider()
                        ForEach(selectProperties) { property in
                            Button("编辑「\(property.name)」选项…") {
                                ui.optionsEditorProperty = property
                                ui.isOptionsEditorPresented = true
                            }
                        }
                        ForEach(formulaProperties) { property in
                            Button("编辑「\(property.name)」公式…") {
                                ui.formulaEditorProperty = property
                                ui.formulaDraft = property.formulaExpression ?? ""
                                ui.isFormulaEditorPresented = true
                            }
                        }
                        ForEach(rollupProperties) { property in
                            rollupEditMenu(property, in: document)
                        }
                    }
                } label: {
                    Label("添加列", systemImage: "plus.rectangle.on.rectangle")
                }
                .menuStyle(.borderlessButton)

                Button { store.addDatabaseRow() } label: {
                    Label("添加行", systemImage: "plus")
                }
                .buttonStyle(.borderless)
            }

            if hasQuery {
                let visibleCount = DatabaseQuery.visibleRows(in: document).count
                querySummary(document: document, properties: properties, visibleCount: visibleCount)
            }

            switch document.viewKind {
            case .table:
                tableBody(document, properties: properties)
            case .board:
                DatabaseBoardView(store: store, document: document)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            case .calendar:
                DatabaseCalendarView(store: store, document: document)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
    }

    @ViewBuilder
    private func viewsMenu(_ document: DatabaseDocument) -> some View {
        Menu {
            ForEach(document.views) { view in
                Button {
                    store.activateDatabaseView(viewID: view.id)
                } label: {
                    if view.id == document.activeViewID {
                        Label(view.name, systemImage: "checkmark")
                    } else {
                        Text(view.name)
                    }
                }
            }
            Divider()
            Button("新建视图") { store.createDatabaseView() }
            Button("重命名当前视图…") {
                ui.renameViewDraft = document.views.first { $0.id == document.activeViewID }?.name ?? ""
                ui.isRenameViewPresented = true
            }
            if document.views.count > 1, let active = document.activeViewID {
                Button("删除当前视图", role: .destructive) {
                    store.deleteDatabaseView(viewID: active)
                }
            }
        } label: {
            let name = document.views.first { $0.id == document.activeViewID }?.name ?? "视图"
            Label(name, systemImage: "rectangle.on.rectangle")
        }
        .menuStyle(.borderlessButton)
    }

    private func viewKindBinding(for document: DatabaseDocument) -> Binding<DatabaseViewKind> {
        Binding(
            get: { document.viewKind },
            set: { store.setDatabaseViewKind($0) }
        )
    }

    @ViewBuilder
    private func tableBody(_ document: DatabaseDocument, properties: [DatabaseProperty]) -> some View {
        let rows = DatabaseQuery.visibleRows(in: document)
        if document.rows.isEmpty {
            Text("尚无行。点击「添加行」开始录入。")
                .foregroundStyle(.secondary)
                .padding(.vertical, 24)
        } else if rows.isEmpty {
            Text("没有符合筛选条件的行。")
                .foregroundStyle(.secondary)
                .padding(.vertical, 24)
        } else {
            WorkspaceScrollView([.horizontal, .vertical]) {
                Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 8) {
                    GridRow {
                        Text("#")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: 28, alignment: .leading)
                        ForEach(properties) { property in
                            Text(property.name)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .frame(minWidth: columnWidth(for: property), alignment: .leading)
                        }
                    }
                    Divider().gridCellColumns(properties.count + 1)
                    ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                        GridRow {
                            Text("\(index + 1)")
                                .foregroundStyle(.secondary)
                                .frame(width: 28, alignment: .leading)
                            ForEach(properties) { property in
                                cellEditor(row: row, property: property)
                                    .frame(minWidth: columnWidth(for: property), alignment: .leading)
                            }
                        }
                    }
                }
                .padding(4)
            }
        }
    }

    @ViewBuilder
    private func queryMenus(document: DatabaseDocument, properties: [DatabaseProperty]) -> some View {
        Menu {
            ForEach(properties) { property in
                switch property.type {
                case .title, .text:
                    Button("包含「\(property.name)」…") {
                        ui.textFilterProperty = property
                        ui.textFilterDraft = ""
                        ui.isTextFilterPresented = true
                    }
                case .number:
                    Button("\(property.name) = 0") {
                        store.setDatabaseFilters([
                            DatabaseFilter(propertyID: property.id, op: .equals, numberValue: 0)
                        ])
                    }
                case .checkbox:
                    Button("\(property.name) 已勾选") {
                        store.setDatabaseFilters([
                            DatabaseFilter(propertyID: property.id, op: .isChecked)
                        ])
                    }
                    Button("\(property.name) 未勾选") {
                        store.setDatabaseFilters([
                            DatabaseFilter(propertyID: property.id, op: .isUnchecked)
                        ])
                    }
                case .select:
                    ForEach(property.sortedOptions) { option in
                        Button("\(property.name) = \(option.name)") {
                            store.setDatabaseFilters([
                                DatabaseFilter(
                                    propertyID: property.id,
                                    op: .optionEquals,
                                    selectOptionID: option.id
                                )
                            ])
                        }
                    }
                    Button("\(property.name) 未选择") {
                        store.setDatabaseFilters([
                            DatabaseFilter(
                                propertyID: property.id,
                                op: .optionEquals,
                                selectOptionID: nil
                            )
                        ])
                    }
                case .date:
                    Button("\(property.name) = 今天") {
                        store.setDatabaseFilters([
                            DatabaseFilter(
                                propertyID: property.id,
                                op: .dateOn,
                                dateValue: Date()
                            )
                        ])
                    }
                    Button("\(property.name) 早于今天") {
                        store.setDatabaseFilters([
                            DatabaseFilter(
                                propertyID: property.id,
                                op: .dateBefore,
                                dateValue: Date()
                            )
                        ])
                    }
                    Button("\(property.name) 晚于今天") {
                        store.setDatabaseFilters([
                            DatabaseFilter(
                                propertyID: property.id,
                                op: .dateAfter,
                                dateValue: Date()
                            )
                        ])
                    }
                case .relation:
                    EmptyView()
                case .formula:
                    EmptyView()
                case .rollup:
                    EmptyView()
                }
            }
            if !document.filters.isEmpty {
                Divider()
                Button("清除筛选", role: .destructive) { store.setDatabaseFilters([]) }
            }
        } label: {
            Label(
                document.filters.isEmpty ? "筛选" : "筛选 (\(document.filters.count))",
                systemImage: "line.3.horizontal.decrease.circle"
            )
        }
        .menuStyle(.borderlessButton)

        Menu {
            ForEach(properties) { property in
                Button("\(property.name) ↑") {
                    store.setDatabaseSort(DatabaseSort(propertyID: property.id, ascending: true))
                }
                Button("\(property.name) ↓") {
                    store.setDatabaseSort(DatabaseSort(propertyID: property.id, ascending: false))
                }
            }
            if document.sort != nil {
                Divider()
                Button("清除排序", role: .destructive) { store.setDatabaseSort(nil) }
            }
        } label: {
            Label(document.sort == nil ? "排序" : "已排序", systemImage: "arrow.up.arrow.down")
        }
        .menuStyle(.borderlessButton)

        if !document.filters.isEmpty || document.sort != nil {
            Button("清除条件") { store.clearDatabaseQuery() }
                .buttonStyle(.borderless)
        }
    }

    private func querySummary(
        document: DatabaseDocument,
        properties: [DatabaseProperty],
        visibleCount: Int
    ) -> some View {
        let propertyNames = Dictionary(uniqueKeysWithValues: properties.map { ($0.id, $0.name) })
        var parts: [String] = []
        let dayFormatter = DateFormatter()
        dayFormatter.locale = Locale(identifier: "zh_CN")
        dayFormatter.dateStyle = .medium
        for filter in document.filters {
            let name = propertyNames[filter.propertyID] ?? "列"
            switch filter.op {
            case .contains:
                parts.append("\(name) 含 “\(filter.textValue ?? "")”")
            case .equals:
                parts.append(filter.numberValue.map { "\(name) = \($0)" } ?? "\(name) =")
            case .isChecked:
                parts.append("\(name) 已勾选")
            case .isUnchecked:
                parts.append("\(name) 未勾选")
            case .optionEquals:
                if let optionID = filter.selectOptionID,
                   let property = properties.first(where: { $0.id == filter.propertyID }),
                   let optionName = property.options.first(where: { $0.id == optionID })?.name
                {
                    parts.append("\(name) = \(optionName)")
                } else {
                    parts.append("\(name) 未选择")
                }
            case .dateOn:
                parts.append("\(name) = \(filter.dateValue.map(dayFormatter.string) ?? "?")")
            case .dateBefore:
                parts.append("\(name) < \(filter.dateValue.map(dayFormatter.string) ?? "?")")
            case .dateAfter:
                parts.append("\(name) > \(filter.dateValue.map(dayFormatter.string) ?? "?")")
            }
        }
        if let sort = document.sort {
            let name = propertyNames[sort.propertyID] ?? "列"
            parts.append("按 \(name) \(sort.ascending ? "升序" : "降序")")
        }
        return Text("显示 \(visibleCount)/\(document.rows.count) 行 · " + parts.joined(separator: " · "))
            .font(.caption)
            .foregroundStyle(.secondary)
    }

    private func commitTextFilter() {
        defer {
            ui.textFilterProperty = nil
            ui.textFilterDraft = ""
        }
        guard let property = ui.textFilterProperty else { return }
        let needle = ui.textFilterDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty else { return }
        store.setDatabaseFilters([
            DatabaseFilter(propertyID: property.id, op: .contains, textValue: needle)
        ])
    }

    private func columnWidth(for property: DatabaseProperty) -> CGFloat {
        switch property.type {
        case .checkbox: return 72
        case .number: return 100
        case .select: return 140
        case .date: return 150
        case .relation: return 180
        case .formula: return 160
        case .rollup: return 140
        case .title, .text: return 160
        }
    }

    @ViewBuilder
    private func cellEditor(row: DatabaseRow, property: DatabaseProperty) -> some View {
        let value = row.cell(for: property.id)
        switch property.type {
        case .title, .text:
            TextField(
                property.type == .title ? "标题" : "文本",
                text: Binding(
                    get: { value.text ?? "" },
                    set: { store.updateDatabaseCell(rowID: row.id, propertyID: property.id, value: .text($0)) }
                )
            )
            .textFieldStyle(.roundedBorder)
        case .number:
            TextField(
                "数字",
                text: Binding(
                    get: {
                        guard let number = value.number else { return "" }
                        return number.rounded() == number ? String(Int(number)) : String(number)
                    },
                    set: { raw in
                        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                        if trimmed.isEmpty {
                            store.updateDatabaseCell(rowID: row.id, propertyID: property.id, value: .number(nil))
                        } else if let parsed = Double(trimmed) {
                            store.updateDatabaseCell(rowID: row.id, propertyID: property.id, value: .number(parsed))
                        }
                    }
                )
            )
            .textFieldStyle(.roundedBorder)
        case .checkbox:
            Toggle(
                "",
                isOn: Binding(
                    get: { value.checkbox ?? false },
                    set: { store.updateDatabaseCell(rowID: row.id, propertyID: property.id, value: .checkbox($0)) }
                )
            )
            .labelsHidden()
            .toggleStyle(.checkbox)
        case .select:
            Picker(
                "",
                selection: Binding(
                    get: { value.selectOptionID.map(\.uuidString) ?? "" },
                    set: { raw in
                        store.updateDatabaseCell(
                            rowID: row.id,
                            propertyID: property.id,
                            value: .select(UUID(uuidString: raw))
                        )
                    }
                )
            ) {
                Text("未选择").tag("")
                ForEach(property.sortedOptions) { option in
                    Text(option.name).tag(option.id.uuidString)
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .frame(maxWidth: 140, alignment: .leading)
        case .date:
            HStack(spacing: 4) {
                DatePicker(
                    "",
                    selection: Binding(
                        get: { value.date ?? Date() },
                        set: { store.updateDatabaseCell(rowID: row.id, propertyID: property.id, value: .date($0)) }
                    ),
                    displayedComponents: .date
                )
                .labelsHidden()
                .frame(maxWidth: 130, alignment: .leading)
                if value.date != nil {
                    Button("清除") {
                        store.updateDatabaseCell(rowID: row.id, propertyID: property.id, value: .date(nil))
                    }
                    .buttonStyle(.borderless)
                    .font(.caption)
                }
            }
        case .relation:
            relationCell(row: row, property: property, value: value)
        case .formula:
            if let document = store.selectedDatabaseDocument {
                Text(DatabaseFormula.display(for: property, row: row, in: document))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .help(property.formulaExpression ?? "")
            } else {
                Text("—")
                    .foregroundStyle(.tertiary)
            }
        case .rollup:
            if let document = store.selectedDatabaseDocument {
                Text(
                    DatabaseRollup.display(
                        for: property,
                        row: row,
                        in: document,
                        databases: store.session.state.databaseDocuments
                    )
                )
                .foregroundStyle(.secondary)
                .lineLimit(2)
            } else {
                Text("—")
                    .foregroundStyle(.tertiary)
            }
        }
    }

    @ViewBuilder
    private func rollupEditMenu(_ property: DatabaseProperty, in document: DatabaseDocument) -> some View {
        let relationID = property.rollupRelationPropertyID
        let relation = document.properties.first { $0.id == relationID && $0.type == .relation }
        Menu("编辑「\(property.name)」汇总") {
            if let relation {
                Button("计数") {
                    store.updateRollupConfiguration(
                        propertyID: property.id,
                        relationPropertyID: relation.id,
                        aggregation: .count,
                        targetPropertyID: nil
                    )
                }
                if let target = store.relationTargetDocument(for: relation) {
                    ForEach(target.sortedProperties.filter { $0.type == .title || $0.type == .text || $0.type == .select }) { targetProperty in
                        Button("显示原文 · \(targetProperty.name)") {
                            store.updateRollupConfiguration(
                                propertyID: property.id,
                                relationPropertyID: relation.id,
                                aggregation: .showOriginal,
                                targetPropertyID: targetProperty.id
                            )
                        }
                    }
                    ForEach(target.sortedProperties.filter { $0.type == .number }) { targetProperty in
                        Button("求和 · \(targetProperty.name)") {
                            store.updateRollupConfiguration(
                                propertyID: property.id,
                                relationPropertyID: relation.id,
                                aggregation: .sum,
                                targetPropertyID: targetProperty.id
                            )
                        }
                    }
                    ForEach(target.sortedProperties.filter { $0.type == .checkbox }) { targetProperty in
                        Button("已勾选数 · \(targetProperty.name)") {
                            store.updateRollupConfiguration(
                                propertyID: property.id,
                                relationPropertyID: relation.id,
                                aggregation: .checkedCount,
                                targetPropertyID: targetProperty.id
                            )
                        }
                    }
                } else {
                    Text("目标库缺失")
                }
            } else {
                Text("关联列缺失")
            }
        }
    }

    @ViewBuilder
    private func relationCell(
        row: DatabaseRow,
        property: DatabaseProperty,
        value: DatabaseCellValue
    ) -> some View {
        let target = store.relationTargetDocument(for: property)
        let linked = Set(value.relatedRowIDs)
        let document = store.selectedDatabaseDocument
        Menu {
            if let target, let document {
                let isSelf = DatabaseRelation.isSelfRelation(property: property, in: document)
                let candidates = target.sortedRows.filter { candidate in
                    !(isSelf && candidate.id == row.id)
                }
                if candidates.isEmpty {
                    Text("目标库暂无行")
                } else {
                    ForEach(candidates) { candidate in
                        Button {
                            store.toggleDatabaseRelation(
                                rowID: row.id,
                                propertyID: property.id,
                                relatedRowID: candidate.id
                            )
                        } label: {
                            if linked.contains(candidate.id) {
                                Label(
                                    DatabaseBoard.cardTitle(for: candidate, in: target),
                                    systemImage: "checkmark"
                                )
                            } else {
                                Text(DatabaseBoard.cardTitle(for: candidate, in: target))
                            }
                        }
                    }
                }
            } else {
                Text("目标库缺失")
            }
        } label: {
            Text(DatabaseRelation.summaryLabel(relatedRowIDs: value.relatedRowIDs, target: target))
                .lineLimit(1)
                .frame(maxWidth: 180, alignment: .leading)
        }
        .menuStyle(.borderlessButton)
    }
}
