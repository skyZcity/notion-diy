import NotionDIYCore
import SwiftUI
import UniformTypeIdentifiers

/// Board view grouped by checkbox or select property; cards can be dragged across columns.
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

                WorkspaceScrollView(.horizontal) {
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

            WorkspaceScrollView {
                LazyVStack(alignment: .leading, spacing: 8) {
                    if column.rows.isEmpty {
                        Text("拖到此处")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                    } else {
                        ForEach(column.rows) { row in
                            boardCard(row: row, group: group, column: column, allColumns: allColumns)
                        }
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 48, alignment: .topLeading)
            }
            .onDrop(
                of: [UTType.text, UTType.plainText, UTType.utf8PlainText],
                delegate: BoardColumnDropDelegate(
                    destinationValue: column.destinationValue,
                    groupPropertyID: group.id,
                    store: store
                )
            )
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
                    store.moveBoardCard(
                        rowID: row.id,
                        groupPropertyID: group.id,
                        destinationValue: only.destinationValue
                    )
                }
                .buttonStyle(.borderless)
                .font(.caption)
            } else if !destinations.isEmpty {
                Menu("移动到…") {
                    ForEach(destinations) { destination in
                        Button(destination.title) {
                            store.moveBoardCard(
                                rowID: row.id,
                                groupPropertyID: group.id,
                                destinationValue: destination.destinationValue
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
        .onDrag {
            NSItemProvider(object: row.id.uuidString as NSString)
        }
        .accessibilityHint("拖到其他列以更改状态")
    }
}

@MainActor
private struct BoardColumnDropDelegate: DropDelegate {
    let destinationValue: DatabaseCellValue
    let groupPropertyID: UUID
    let store: ProjectWorkspaceStore

    func validateDrop(info: DropInfo) -> Bool {
        info.hasItemsConforming(to: [UTType.text, UTType.plainText, UTType.utf8PlainText])
    }

    func performDrop(info: DropInfo) -> Bool {
        let providers = info.itemProviders(for: [UTType.text, UTType.plainText, UTType.utf8PlainText])
        guard let provider = providers.first else { return false }

        _ = provider.loadObject(ofClass: NSString.self) { object, _ in
            guard let string = (object as? String)?
                .trimmingCharacters(in: .whitespacesAndNewlines)
                ?? (object as? NSString).map({ $0 as String })?
                .trimmingCharacters(in: .whitespacesAndNewlines),
                  let rowID = UUID(uuidString: string)
            else {
                return
            }
            Task { @MainActor in
                store.moveBoardCard(
                    rowID: rowID,
                    groupPropertyID: groupPropertyID,
                    destinationValue: destinationValue
                )
            }
        }
        return true
    }
}
