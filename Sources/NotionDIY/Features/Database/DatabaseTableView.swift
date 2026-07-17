import NotionDIYCore
import SwiftUI

/// Editable table for a page-bound `DatabaseDocument`.
struct DatabaseTableView: View {
    @ObservedObject var store: ProjectWorkspaceStore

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
                tableContent(document)
            } else {
                ContentUnavailableView(
                    "无数据库",
                    systemImage: "tablecells",
                    description: Text("此页面未绑定数据库文档。")
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    @ViewBuilder
    private func tableContent(_ document: DatabaseDocument) -> some View {
        let properties = document.sortedProperties
        let rows = document.sortedRows

        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(store.selectedPageTitle ?? "数据库")
                    .font(.title2.weight(.semibold))
                Spacer(minLength: 0)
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

            if rows.isEmpty {
                Text("尚无行。点击「添加行」开始录入。")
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

                        ForEach(rows) { row in
                            GridRow {
                                Text("\(row.position + 1)")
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
    }

    private func columnWidth(for property: DatabaseProperty) -> CGFloat {
        switch property.type {
        case .checkbox:
            return 72
        case .number:
            return 100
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
        }
    }
}
