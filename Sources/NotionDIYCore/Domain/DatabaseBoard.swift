import Foundation

public enum DatabaseViewKind: String, Codable, Equatable, Sendable, CaseIterable {
    case table
    case board
}

public struct DatabaseBoardColumn: Equatable, Sendable {
    public let isChecked: Bool
    public let title: String
    public let rows: [DatabaseRow]

    public init(isChecked: Bool, title: String, rows: [DatabaseRow]) {
        self.isChecked = isChecked
        self.title = title
        self.rows = rows
    }
}

/// Groups filtered/sorted rows into checkbox board columns.
public enum DatabaseBoard {
    public static func resolvedGroupProperty(in document: DatabaseDocument) -> DatabaseProperty? {
        if let id = document.boardGroupPropertyID,
           let property = document.properties.first(where: { $0.id == id && $0.type == .checkbox })
        {
            return property
        }
        return document.sortedProperties.first { $0.type == .checkbox }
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
        let unchecked = visible.filter { $0.cell(for: group.id).checkbox != true }
        let checked = visible.filter { $0.cell(for: group.id).checkbox == true }
        return [
            DatabaseBoardColumn(isChecked: false, title: "未勾选", rows: unchecked),
            DatabaseBoardColumn(isChecked: true, title: "已勾选", rows: checked)
        ]
    }
}
