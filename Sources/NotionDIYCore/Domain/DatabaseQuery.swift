import Foundation

public enum DatabaseFilterOperator: String, Codable, Equatable, Sendable {
    case contains
    case equals
    case isChecked
    case isUnchecked
}

public struct DatabaseFilter: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public var propertyID: UUID
    public var op: DatabaseFilterOperator
    public var textValue: String?
    public var numberValue: Double?

    public init(
        id: UUID = UUID(),
        propertyID: UUID,
        op: DatabaseFilterOperator,
        textValue: String? = nil,
        numberValue: Double? = nil
    ) {
        self.id = id
        self.propertyID = propertyID
        self.op = op
        self.textValue = textValue
        self.numberValue = numberValue
    }
}

public struct DatabaseSort: Codable, Equatable, Sendable {
    public var propertyID: UUID
    public var ascending: Bool

    public init(propertyID: UUID, ascending: Bool = true) {
        self.propertyID = propertyID
        self.ascending = ascending
    }
}

/// Applies persisted filters (AND) and optional single-column sort.
public enum DatabaseQuery {
    public static func visibleRows(in document: DatabaseDocument) -> [DatabaseRow] {
        let propertiesByID = Dictionary(uniqueKeysWithValues: document.properties.map { ($0.id, $0) })
        let filtered = document.rows.filter { row in
            document.filters.allSatisfy { filter in
                matches(row: row, filter: filter, propertiesByID: propertiesByID)
            }
        }

        guard let sort = document.sort,
              let property = propertiesByID[sort.propertyID]
        else {
            return filtered.sorted {
                if $0.position != $1.position { return $0.position < $1.position }
                return $0.id.uuidString < $1.id.uuidString
            }
        }

        return filtered.sorted { lhs, rhs in
            let comparison = compare(
                lhs: lhs.cell(for: property.id),
                rhs: rhs.cell(for: property.id),
                type: property.type
            )
            if comparison == .orderedSame {
                if lhs.position != rhs.position { return lhs.position < rhs.position }
                return lhs.id.uuidString < rhs.id.uuidString
            }
            return sort.ascending
                ? comparison == .orderedAscending
                : comparison == .orderedDescending
        }
    }

    private static func matches(
        row: DatabaseRow,
        filter: DatabaseFilter,
        propertiesByID: [UUID: DatabaseProperty]
    ) -> Bool {
        guard let property = propertiesByID[filter.propertyID] else {
            return true
        }
        let cell = row.cell(for: property.id)
        switch filter.op {
        case .contains:
            guard property.type == .title || property.type == .text else { return true }
            let needle = (filter.textValue ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if needle.isEmpty { return true }
            let haystack = (cell.text ?? "").lowercased()
            return haystack.contains(needle.lowercased())
        case .equals:
            guard property.type == .number else { return true }
            guard let expected = filter.numberValue else { return true }
            guard let actual = cell.number else { return false }
            return actual == expected
        case .isChecked:
            guard property.type == .checkbox else { return true }
            return cell.checkbox == true
        case .isUnchecked:
            guard property.type == .checkbox else { return true }
            return cell.checkbox != true
        }
    }

    private static func compare(
        lhs: DatabaseCellValue,
        rhs: DatabaseCellValue,
        type: DatabasePropertyType
    ) -> ComparisonResult {
        switch type {
        case .title, .text:
            let left = (lhs.text ?? "").localizedStandardCompare(rhs.text ?? "")
            return left
        case .number:
            switch (lhs.number, rhs.number) {
            case (nil, nil):
                return .orderedSame
            case (nil, _):
                return .orderedAscending
            case (_, nil):
                return .orderedDescending
            case let (l?, r?):
                if l < r { return .orderedAscending }
                if l > r { return .orderedDescending }
                return .orderedSame
            }
        case .checkbox:
            let l = lhs.checkbox == true
            let r = rhs.checkbox == true
            if l == r { return .orderedSame }
            return l ? .orderedDescending : .orderedAscending
        }
    }
}
