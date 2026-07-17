import NotionDIYCore
import SwiftUI

/// Checkbox-grouped board for a `DatabaseDocument`.
struct DatabaseBoardView: View {
    @ObservedObject var store: ProjectWorkspaceStore
    let document: DatabaseDocument

    var body: some View {
        if let columns = DatabaseBoard.columns(in: document),
           let group = DatabaseBoard.resolvedGroupProperty(in: document)
        {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("分组：\(group.name)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                    Menu("分组列") {
                        ForEach(document.sortedProperties.filter { $0.type == .checkbox }) { property in
                            Button(property.name) {
                                store.setBoardGroupPropertyID(property.id)
                            }
                        }
                    }
                    .menuStyle(.borderlessButton)
                }

                HStack(alignment: .top, spacing: 14) {
                    ForEach(columns, id: \.isChecked) { column in
                        boardColumn(column, group: group)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        } else {
            ContentUnavailableView(
                "无法显示看板",
                systemImage: "rectangle.split.3x1",
                description: Text("请先添加一个勾选列，再切换到看板视图。")
            )
        }
    }

    @ViewBuilder
    private func boardColumn(_ column: DatabaseBoardColumn, group: DatabaseProperty) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(column.title)
                    .font(.subheadline.weight(.semibold))
                Text("\(column.rows.count)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
            }

            if column.rows.isEmpty {
                Text("空")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 8) {
                        ForEach(column.rows) { row in
                            boardCard(row: row, group: group, isCheckedColumn: column.isChecked)
                        }
                    }
                }
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    @ViewBuilder
    private func boardCard(row: DatabaseRow, group: DatabaseProperty, isCheckedColumn: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(DatabaseBoard.cardTitle(for: row, in: document))
                .font(.body.weight(.medium))
                .lineLimit(2)
            Button(isCheckedColumn ? "移到未勾选" : "移到已勾选") {
                store.updateDatabaseCell(
                    rowID: row.id,
                    propertyID: group.id,
                    value: .checkbox(!isCheckedColumn)
                )
            }
            .buttonStyle(.borderless)
            .font(.caption)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}
