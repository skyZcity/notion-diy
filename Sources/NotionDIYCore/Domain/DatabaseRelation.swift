import Foundation

/// Helpers for relation properties that point at rows in a target database.
public enum DatabaseRelation {
    public static func resolvedTargetDatabaseID(
        for property: DatabaseProperty,
        in document: DatabaseDocument
    ) -> UUID {
        property.relatedDatabaseID ?? document.id
    }

    public static func isSelfRelation(
        property: DatabaseProperty,
        in document: DatabaseDocument
    ) -> Bool {
        resolvedTargetDatabaseID(for: property, in: document) == document.id
    }

    /// Unique, stable order: keep existing order, append new IDs at end.
    public static func normalizedRowIDs(_ ids: [UUID]) -> [UUID] {
        var seen = Set<UUID>()
        var result: [UUID] = []
        for id in ids {
            if seen.insert(id).inserted {
                result.append(id)
            }
        }
        return result
    }

    public static func toggle(
        rowID: UUID,
        in relatedRowIDs: [UUID]
    ) -> [UUID] {
        var ids = normalizedRowIDs(relatedRowIDs)
        if let index = ids.firstIndex(of: rowID) {
            ids.remove(at: index)
        } else {
            ids.append(rowID)
        }
        return ids
    }

    public static func displayTitles(
        relatedRowIDs: [UUID],
        target: DatabaseDocument
    ) -> [String] {
        let ids = normalizedRowIDs(relatedRowIDs)
        return ids.map { id in
            guard let row = target.rows.first(where: { $0.id == id }) else {
                return "已缺失"
            }
            return DatabaseBoard.cardTitle(for: row, in: target)
        }
    }

    public static func summaryLabel(
        relatedRowIDs: [UUID],
        target: DatabaseDocument?
    ) -> String {
        let ids = normalizedRowIDs(relatedRowIDs)
        guard !ids.isEmpty else { return "未关联" }
        guard let target else {
            return "\(ids.count) 项"
        }
        let titles = displayTitles(relatedRowIDs: ids, target: target)
        if titles.count <= 2 {
            return titles.joined(separator: "、")
        }
        return "\(titles[0])、\(titles[1]) 等\(titles.count)项"
    }
}
