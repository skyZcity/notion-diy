import Foundation

public enum DatabaseRollupAggregation: String, Codable, Equatable, Sendable, CaseIterable {
    case count
    case sum
    case checkedCount
    case showOriginal

    public var displayName: String {
        switch self {
        case .count: return "计数"
        case .sum: return "求和"
        case .checkedCount: return "已勾选数"
        case .showOriginal: return "显示原文"
        }
    }
}

/// Evaluates read-only rollup columns from relation targets.
public enum DatabaseRollup {
    public static func display(
        for property: DatabaseProperty,
        row: DatabaseRow,
        in document: DatabaseDocument,
        databases: [UUID: DatabaseDocument]
    ) -> String {
        switch evaluate(
            for: property,
            row: row,
            in: document,
            databases: databases
        ) {
        case .empty:
            return ""
        case .number(let value):
            if value.rounded() == value, value >= Double(Int.min), value <= Double(Int.max) {
                return String(Int(value))
            }
            return String(value)
        case .text(let value):
            return value
        case .error(let message):
            return "⚠️ \(message)"
        }
    }

    public enum Value: Equatable, Sendable {
        case empty
        case number(Double)
        case text(String)
        case error(String)
    }

    public static func evaluate(
        for property: DatabaseProperty,
        row: DatabaseRow,
        in document: DatabaseDocument,
        databases: [UUID: DatabaseDocument]
    ) -> Value {
        guard property.type == .rollup else {
            return .error("非汇总列")
        }
        guard let relationPropertyID = property.rollupRelationPropertyID,
              let relationProperty = document.properties.first(where: {
                  $0.id == relationPropertyID && $0.type == .relation
              })
        else {
            return .error("缺少关联列")
        }

        let targetDatabaseID = DatabaseRelation.resolvedTargetDatabaseID(
            for: relationProperty,
            in: document
        )
        guard let targetDocument = databases[targetDatabaseID] else {
            return .error("目标库缺失")
        }

        let relatedIDs = DatabaseRelation.normalizedRowIDs(
            row.cell(for: relationPropertyID).relatedRowIDs
        )
        let relatedRows = relatedIDs.compactMap { id in
            targetDocument.rows.first(where: { $0.id == id })
        }

        let aggregation = property.rollupAggregation ?? .count
        switch aggregation {
        case .count:
            return .number(Double(relatedRows.count))
        case .sum:
            guard let targetPropertyID = property.rollupTargetPropertyID,
                  let targetProperty = targetDocument.properties.first(where: {
                      $0.id == targetPropertyID && $0.type == .number
                  })
            else {
                return .error("求和需要数字列")
            }
            let total = relatedRows.compactMap { $0.cell(for: targetProperty.id).number }.reduce(0, +)
            return .number(total)
        case .checkedCount:
            guard let targetPropertyID = property.rollupTargetPropertyID,
                  let targetProperty = targetDocument.properties.first(where: {
                      $0.id == targetPropertyID && $0.type == .checkbox
                  })
            else {
                return .error("已勾选数需要勾选列")
            }
            let count = relatedRows.filter { $0.cell(for: targetProperty.id).checkbox == true }.count
            return .number(Double(count))
        case .showOriginal:
            guard let targetPropertyID = property.rollupTargetPropertyID,
                  let targetProperty = targetDocument.properties.first(where: {
                      $0.id == targetPropertyID
                  })
            else {
                return .error("显示原文需要目标列")
            }
            let parts = relatedRows.map { relatedRow -> String in
                originalText(for: relatedRow, property: targetProperty, in: targetDocument)
            }
            .filter { !$0.isEmpty }
            if parts.isEmpty { return .empty }
            return .text(parts.joined(separator: "、"))
        }
    }

    private static func originalText(
        for row: DatabaseRow,
        property: DatabaseProperty,
        in document: DatabaseDocument
    ) -> String {
        let cell = row.cell(for: property.id)
        switch property.type {
        case .title, .text:
            return cell.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        case .number:
            guard let number = cell.number else { return "" }
            if number.rounded() == number {
                return String(Int(number))
            }
            return String(number)
        case .checkbox:
            return cell.checkbox == true ? "true" : "false"
        case .select:
            guard let optionID = cell.selectOptionID,
                  let option = property.options.first(where: { $0.id == optionID })
            else {
                return ""
            }
            return option.name
        case .date:
            guard let date = cell.date else { return "" }
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.dateFormat = "yyyy-MM-dd"
            return formatter.string(from: date)
        case .relation:
            return String(cell.relatedRowIDs.count)
        case .formula:
            return DatabaseFormula.display(for: property, row: row, in: document)
        case .rollup:
            return ""
        }
    }
}
