import NotionDIYCore
import SwiftUI

/// Board view grouped by checkbox or select property.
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
                        ForEach(DatabaseBoard.boardGroupableProperties(in: document)) { property in
                            Button(property.name) {
                                store.setBoardGroupPropertyID(property.id)
                            }
                        }
                    }
                    .menuStyle(.borderlessButton)
                }

                ScrollView(.horizontal) {
                    HStack(alignment: .top, spacing: 14) {
                        ForEach(columns) { column in
                            boardColumn(column, group: group, allColumns: columns)
                                .frame(width: 220)
                        }
                    }
                    .padding(.vertical, 2)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        } else {
            ContentUnavailableView(
                "无法显示看板",
                systemImage: "rectangle.split.3x1",
                description: Text("请先添加勾选列或选择列，再切换到看板视图。")
            )
        }
    }

    @ViewBuilder
    private func boardColumn(
        _ column: DatabaseBoardColumn,
        group: DatabaseProperty,
        allColumns: [DatabaseBoardColumn]
    ) -> some View {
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
                            boardCard(row: row, group: group, column: column, allColumns: allColumns)
                        }
                    }
                }
            }
        }
        .padding(10)
        .frame(maxHeight: .infinity, alignment: .topLeading)
        .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    @ViewBuilder
    private func boardCard(
        row: DatabaseRow,
        group: DatabaseProperty,
        column: DatabaseBoardColumn,
        allColumns: [DatabaseBoardColumn]
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(DatabaseBoard.cardTitle(for: row, in: document))
                .font(.body.weight(.medium))
                .lineLimit(2)

            let destinations = allColumns.filter { $0.id != column.id }
            if destinations.count == 1, let only = destinations.first {
                Button("移到\(only.title)") {
                    store.updateDatabaseCell(
                        rowID: row.id,
                        propertyID: group.id,
                        value: only.destinationValue
                    )
                }
                .buttonStyle(.borderless)
                .font(.caption)
            } else if !destinations.isEmpty {
                Menu("移动到…") {
                    ForEach(destinations) { destination in
                        Button(destination.title) {
                            store.updateDatabaseCell(
                                rowID: row.id,
                                propertyID: group.id,
                                value: destination.destinationValue
                            )
                        }
                    }
                }
                .menuStyle(.borderlessButton)
                .font(.caption)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}
