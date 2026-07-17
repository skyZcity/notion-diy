import NotionDIYCore
import SwiftUI

@MainActor
private final class DatabaseCalendarUIModel: ObservableObject {
    @Published var visibleMonth: Date = Date()
}

/// Month calendar for rows keyed by a date property.
struct DatabaseCalendarView: View {
    @ObservedObject var store: ProjectWorkspaceStore
    let document: DatabaseDocument
    @StateObject private var ui = DatabaseCalendarUIModel()

    private let weekdays = ["一", "二", "三", "四", "五", "六", "日"]

    var body: some View {
        if let property = DatabaseCalendar.resolvedDateProperty(in: document) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Button {
                        shiftMonth(-1)
                    } label: {
                        Image(systemName: "chevron.left")
                    }
                    .buttonStyle(.borderless)

                    Text(monthTitle(ui.visibleMonth))
                        .font(.headline)
                        .frame(minWidth: 120)

                    Button {
                        shiftMonth(1)
                    } label: {
                        Image(systemName: "chevron.right")
                    }
                    .buttonStyle(.borderless)

                    Spacer(minLength: 0)

                    Text("日期列：\(property.name)")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    Menu("日期列") {
                        ForEach(DatabaseCalendar.dateProperties(in: document)) { candidate in
                            Button(candidate.name) {
                                store.setCalendarDatePropertyID(candidate.id)
                            }
                        }
                    }
                    .menuStyle(.borderlessButton)
                }

                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7), spacing: 6) {
                    ForEach(weekdays, id: \.self) { day in
                        Text(day)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity)
                    }

                    ForEach(Array(DatabaseCalendar.monthGrid(containing: ui.visibleMonth).enumerated()), id: \.offset) { _, cell in
                        if let cell {
                            dayCell(day: cell, property: property)
                        } else {
                            Color.clear.frame(minHeight: 72)
                        }
                    }
                }
            }
        } else {
            ContentUnavailableView(
                "无法显示日历",
                systemImage: "calendar",
                description: Text("请先添加一个日期列。")
            )
        }
    }

    @ViewBuilder
    private func dayCell(day: Date, property: DatabaseProperty) -> some View {
        let rows = DatabaseCalendar.rows(on: day, in: document)
        VStack(alignment: .leading, spacing: 4) {
            Text(dayNumber(day))
                .font(.caption.weight(.semibold))
            ForEach(rows.prefix(3)) { row in
                Text(DatabaseBoard.cardTitle(for: row, in: document))
                    .font(.caption2)
                    .lineLimit(1)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 2)
                    .background(.quaternary, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
            }
            if rows.count > 3 {
                Text("+\(rows.count - 3)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(6)
        .frame(maxWidth: .infinity, minHeight: 72, alignment: .topLeading)
        .background(.background, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(.quaternary, lineWidth: 1)
        )
        .contextMenu {
            Button("新建行并设为这一天") {
                store.addDatabaseRow(datePropertyID: property.id, date: day)
            }
        }
    }

    private func shiftMonth(_ delta: Int) {
        if let next = Calendar.current.date(byAdding: .month, value: delta, to: ui.visibleMonth) {
            ui.visibleMonth = next
        }
    }

    private func monthTitle(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "yyyy年M月"
        return formatter.string(from: date)
    }

    private func dayNumber(_ date: Date) -> String {
        String(Calendar.current.component(.day, from: date))
    }
}
