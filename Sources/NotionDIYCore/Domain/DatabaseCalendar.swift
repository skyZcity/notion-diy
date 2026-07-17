import Foundation

public struct DatabaseCalendarDay: Identifiable, Equatable, Sendable {
    public var id: Date { dayStart }
    public let dayStart: Date
    public let rows: [DatabaseRow]

    public init(dayStart: Date, rows: [DatabaseRow]) {
        self.dayStart = dayStart
        self.rows = rows
    }
}

/// Month calendar projection over filtered/sorted rows for a date property.
public enum DatabaseCalendar {
    public static func dateProperties(in document: DatabaseDocument) -> [DatabaseProperty] {
        document.sortedProperties.filter { $0.type == .date }
    }

    public static func resolvedDateProperty(in document: DatabaseDocument) -> DatabaseProperty? {
        if let id = document.calendarDatePropertyID,
           let property = document.properties.first(where: { $0.id == id && $0.type == .date })
        {
            return property
        }
        return dateProperties(in: document).first
    }

    public static func monthGrid(
        containing month: Date,
        calendar: Calendar = .current
    ) -> [Date?] {
        let monthStart = calendar.date(from: calendar.dateComponents([.year, .month], from: month))!
        let weekday = calendar.component(.weekday, from: monthStart)
        // Convert to Monday-first offset: weekday 1=Sun ... 7=Sat
        let leading = (weekday + 5) % 7
        let daysInMonth = calendar.range(of: .day, in: .month, for: monthStart)!.count
        var cells: [Date?] = Array(repeating: nil, count: leading)
        for day in 1...daysInMonth {
            let date = calendar.date(byAdding: .day, value: day - 1, to: monthStart)!
            cells.append(DatabaseQuery.startOfDay(date, calendar: calendar))
        }
        while cells.count % 7 != 0 {
            cells.append(nil)
        }
        return cells
    }

    public static func days(
        in document: DatabaseDocument,
        month: Date,
        calendar: Calendar = .current
    ) -> [DatabaseCalendarDay]? {
        guard let property = resolvedDateProperty(in: document) else {
            return nil
        }
        let visible = DatabaseQuery.visibleRows(in: document)
        var buckets: [Date: [DatabaseRow]] = [:]
        for row in visible {
            guard let date = row.cell(for: property.id).date else { continue }
            let key = DatabaseQuery.startOfDay(date, calendar: calendar)
            buckets[key, default: []].append(row)
        }

        return monthGrid(containing: month, calendar: calendar).compactMap { cell in
            guard let cell else { return nil }
            return DatabaseCalendarDay(dayStart: cell, rows: buckets[cell] ?? [])
        }
    }

    public static func rows(
        on day: Date,
        in document: DatabaseDocument,
        calendar: Calendar = .current
    ) -> [DatabaseRow] {
        guard let property = resolvedDateProperty(in: document) else { return [] }
        let key = DatabaseQuery.startOfDay(day, calendar: calendar)
        return DatabaseQuery.visibleRows(in: document).filter { row in
            guard let date = row.cell(for: property.id).date else { return false }
            return DatabaseQuery.startOfDay(date, calendar: calendar) == key
        }
    }
}
