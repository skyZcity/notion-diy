import NotionDIYCore
import SwiftUI

@MainActor
private final class DatabaseTableUIModel: ObservableObject {
    @Published var textFilterProperty: DatabaseProperty?
    @Published var textFilterDraft = ""
    @Published var isTextFilterPresented = false
}

/// Editable table for a page-bound `DatabaseDocument`.
struct DatabaseTableView: View {
    @ObservedObject var store: ProjectWorkspaceStore
    @StateObject private var ui = DatabaseTableUIModel()

    private var document: DatabaseDocument? {
        store.selectedDatabaseDocument
    }

    private var textFilterPresentedBinding: Binding<Bool> {
        Binding(
            get: { ui.isTextFilterPresented },
            set: { ui.isTextFilterPresented = $0 }
        )
    }

    private var textFilterDraftBinding: Binding<String> {
        Binding(
            get: { ui.textFilterDraft },
            set: { ui.textFilterDraft = $0 }
        )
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
            isPresented: textFilterPresentedBinding
        ) {
            TextField("包含…", text: textFilterDraftBinding)
            Button("取消", role: .cancel) {
                ui.textFilterProperty = nil
                ui.textFilterDraft = ""
            }
            Button("应用") {
                commitTextFilter()
            }
            .keyboardShortcut(.defaultAction)
        } message: {
            Text(ui.textFilterProperty.map { "按「\($0.name)」包含匹配。" } ?? "输入要匹配的文本。")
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
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 180)

                Spacer(minLength: 0)
                queryMenus(document: document, properties: properties)
                Menu {
                    Button("文本列") {
                        store.addDatabaseProperty(name: "Text", type: .text)
                    }
                    Button("数字列") {
                        store.addDatabaseProperty(name: "Number", type: .number)
                    }
                    Button("勾选列") {
                        store.addDatabaseProperty(name: "Checkbox", type: .checkbox)
                    }
                    Button("选择列") {
                        store.addDatabaseProperty(name: "Status", type: .select)
                    }
                } label: {
                    Label("添加列", systemImage: "plus.rectangle.on.rectangle")
                }
                .menuStyle(.borderlessButton)

                Button {
                    store.addDatabaseRow()
                } label: {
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
            }
        }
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
            ScrollView([.horizontal, .vertical]) {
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

                    Divider()
                        .gridCellColumns(properties.count + 1)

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
                }
            }
            if !document.filters.isEmpty {
                Divider()
                Button("清除筛选", role: .destructive) {
                    store.setDatabaseFilters([])
                }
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
                Button("清除排序", role: .destructive) {
                    store.setDatabaseSort(nil)
                }
            }
        } label: {
            Label(document.sort == nil ? "排序" : "已排序", systemImage: "arrow.up.arrow.down")
        }
        .menuStyle(.borderlessButton)

        if !document.filters.isEmpty || document.sort != nil {
            Button("清除条件") {
                store.clearDatabaseQuery()
            }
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
        for filter in document.filters {
            let name = propertyNames[filter.propertyID] ?? "列"
            switch filter.op {
            case .contains:
                parts.append("\(name) 含 “\(filter.textValue ?? "")”")
            case .equals:
                if let number = filter.numberValue {
                    parts.append("\(name) = \(number)")
                } else {
                    parts.append("\(name) =")
                }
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
        case .checkbox:
            return 72
        case .number:
            return 100
        case .select:
            return 140
        case .title, .text:
            return 160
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
                        if let number = value.number {
                            if number.rounded() == number {
                                return String(Int(number))
                            }
                            return String(number)
                        }
                        return ""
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
                        let optionID = UUID(uuidString: raw)
                        store.updateDatabaseCell(
                            rowID: row.id,
                            propertyID: property.id,
                            value: .select(optionID)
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
        }
    }
}
