import Foundation

public enum DatabaseViewKind: String, Codable, Equatable, Sendable, CaseIterable {
    case table
    case board
    case calendar
}

public struct DatabaseBoardColumn: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let rows: [DatabaseRow]
    /// Cell value to apply when moving a card into this column.
    public let destinationValue: DatabaseCellValue

    public init(
        id: String,
        title: String,
        rows: [DatabaseRow],
        destinationValue: DatabaseCellValue
    ) {
        self.id = id
        self.title = title
        self.rows = rows
        self.destinationValue = destinationValue
    }
}

/// Groups filtered/sorted rows into board columns by checkbox or select property.
public enum DatabaseBoard {
    public static func boardGroupableProperties(in document: DatabaseDocument) -> [DatabaseProperty] {
        document.sortedProperties.filter { $0.type == .checkbox || $0.type == .select }
    }

    public static func resolvedGroupProperty(in document: DatabaseDocument) -> DatabaseProperty? {
        if let id = document.boardGroupPropertyID,
           let property = document.properties.first(where: {
               $0.id == id && ($0.type == .checkbox || $0.type == .select)
           })
        {
            return property
        }
        return boardGroupableProperties(in: document).first
    }

    public static func titleProperty(in document: DatabaseDocument) -> DatabaseProperty? {
        document.sortedProperties.first { $0.type == .title }
    }

    public static func cardTitle(for row: DatabaseRow, in document: DatabaseDocument) -> String {
        guard let titleProperty = titleProperty(in: document) else {
            return "未命名"
        }
        let text = row.cell(for: titleProperty.id).text?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return text.isEmpty ? "未命名" : text
    }

    public static func columns(in document: DatabaseDocument) -> [DatabaseBoardColumn]? {
        guard let group = resolvedGroupProperty(in: document) else {
            return nil
        }
        let visible = DatabaseQuery.visibleRows(in: document)
        switch group.type {
        case .checkbox:
            let unchecked = visible.filter { $0.cell(for: group.id).checkbox != true }
            let checked = visible.filter { $0.cell(for: group.id).checkbox == true }
            return [
                DatabaseBoardColumn(
                    id: "checkbox:false",
                    title: "未勾选",
                    rows: unchecked,
                    destinationValue: .checkbox(false)
                ),
                DatabaseBoardColumn(
                    id: "checkbox:true",
                    title: "已勾选",
                    rows: checked,
                    destinationValue: .checkbox(true)
                )
            ]
        case .select:
            var columns: [DatabaseBoardColumn] = group.sortedOptions.map { option in
                let rows = visible.filter { $0.cell(for: group.id).selectOptionID == option.id }
                return DatabaseBoardColumn(
                    id: "select:\(option.id.uuidString.lowercased())",
                    title: option.name,
                    rows: rows,
                    destinationValue: .select(option.id)
                )
            }
            let unset = visible.filter { $0.cell(for: group.id).selectOptionID == nil }
            columns.append(
                DatabaseBoardColumn(
                    id: "select:none",
                    title: "未选择",
                    rows: unset,
                    destinationValue: .select(nil)
                )
            )
            return columns
        case .title, .text, .number, .date, .relation, .formula, .rollup:
            return nil
        }
    }

    /// Moves a row into a board column by writing `destinationValue` on the group property.
    @discardableResult
    public static func moveRow(
        _ rowID: UUID,
        to destinationValue: DatabaseCellValue,
        groupPropertyID: UUID,
        in document: inout DatabaseDocument,
        now: Date = Date()
    ) -> Bool {
        guard let index = document.rows.firstIndex(where: { $0.id == rowID }) else {
            return false
        }
        guard let group = document.properties.first(where: { $0.id == groupPropertyID }),
              group.type == .checkbox || group.type == .select
        else {
            return false
        }
        switch group.type {
        case .checkbox:
            guard destinationValue.checkbox != nil else { return false }
        case .select:
            guard destinationValue.text == nil,
                  destinationValue.number == nil,
                  destinationValue.checkbox == nil,
                  destinationValue.date == nil
            else {
                return false
            }
        case .title, .text, .number, .date, .relation, .formula, .rollup:
            return false
        }
        document.rows[index].setCell(destinationValue, for: groupPropertyID, now: now)
        document.updatedAt = now
        return true
    }
}
