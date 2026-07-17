import Foundation

public enum DatabaseFilterOperator: String, Codable, Equatable, Sendable {
    case contains
    case equals
    case isChecked
    case isUnchecked
    case optionEquals
    case dateOn
    case dateBefore
    case dateAfter
}

public struct DatabaseFilter: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public var propertyID: UUID
    public var op: DatabaseFilterOperator
    public var textValue: String?
    public var numberValue: Double?
    public var selectOptionID: UUID?
    public var dateValue: Date?

    public init(
        id: UUID = UUID(),
        propertyID: UUID,
        op: DatabaseFilterOperator,
        textValue: String? = nil,
        numberValue: Double? = nil,
        selectOptionID: UUID? = nil,
        dateValue: Date? = nil
    ) {
        self.id = id
        self.propertyID = propertyID
        self.op = op
        self.textValue = textValue
        self.numberValue = numberValue
        self.selectOptionID = selectOptionID
        self.dateValue = dateValue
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
    public static func startOfDay(_ date: Date, calendar: Calendar = .current) -> Date {
        calendar.startOfDay(for: date)
    }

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
            let comparison: ComparisonResult
            if property.type == .formula {
                let left = DatabaseFormula.display(for: property, row: lhs, in: document)
                let right = DatabaseFormula.display(for: property, row: rhs, in: document)
                comparison = left.localizedStandardCompare(right)
            } else if property.type == .rollup {
                // Sort uses count of related IDs when target DBs are unavailable in query context.
                let left = lhs.cell(
                    for: property.rollupRelationPropertyID ?? property.id
                ).relatedRowIDs.count
                let right = rhs.cell(
                    for: property.rollupRelationPropertyID ?? property.id
                ).relatedRowIDs.count
                if left == right {
                    comparison = .orderedSame
                } else {
                    comparison = left < right ? .orderedAscending : .orderedDescending
                }
            } else {
                comparison = compare(
                    lhs: lhs.cell(for: property.id),
                    rhs: rhs.cell(for: property.id),
                    property: property
                )
            }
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
        case .optionEquals:
            guard property.type == .select else { return true }
            return cell.selectOptionID == filter.selectOptionID
        case .dateOn:
            guard property.type == .date, let expected = filter.dateValue else { return true }
            guard let actual = cell.date else { return false }
            return startOfDay(actual) == startOfDay(expected)
        case .dateBefore:
            guard property.type == .date, let expected = filter.dateValue else { return true }
            guard let actual = cell.date else { return false }
            return startOfDay(actual) < startOfDay(expected)
        case .dateAfter:
            guard property.type == .date, let expected = filter.dateValue else { return true }
            guard let actual = cell.date else { return false }
            return startOfDay(actual) > startOfDay(expected)
        }
    }

    private static func compare(
        lhs: DatabaseCellValue,
        rhs: DatabaseCellValue,
        property: DatabaseProperty
    ) -> ComparisonResult {
        switch property.type {
        case .title, .text:
            return (lhs.text ?? "").localizedStandardCompare(rhs.text ?? "")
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
        case .select:
            let leftName = optionName(for: lhs.selectOptionID, in: property) ?? ""
            let rightName = optionName(for: rhs.selectOptionID, in: property) ?? ""
            return leftName.localizedStandardCompare(rightName)
        case .date:
            switch (lhs.date, rhs.date) {
            case (nil, nil):
                return .orderedSame
            case (nil, _):
                return .orderedAscending
            case (_, nil):
                return .orderedDescending
            case let (l?, r?):
                let left = startOfDay(l)
                let right = startOfDay(r)
                if left < right { return .orderedAscending }
                if left > right { return .orderedDescending }
                return .orderedSame
            }
        case .relation:
            let left = lhs.relatedRowIDs.map(\.uuidString).joined(separator: ",")
            let right = rhs.relatedRowIDs.map(\.uuidString).joined(separator: ",")
            return left.localizedStandardCompare(right)
        case .formula:
            return .orderedSame
        case .rollup:
            return .orderedSame
        }
    }

    private static func optionName(for optionID: UUID?, in property: DatabaseProperty) -> String? {
        guard let optionID else { return nil }
        return property.options.first { $0.id == optionID }?.name
    }
}
